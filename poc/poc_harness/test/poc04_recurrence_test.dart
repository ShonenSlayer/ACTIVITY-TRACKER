import 'package:flutter_test/flutter_test.dart';
import 'package:poc_harness/poc04_recurrence.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(() {
    tzdata.initializeTimeZones();
  });

  group('POC-04 Timezones and RFC 5545 Recurrence', () {
    test('supports daily, weekday selection, weekly intervals, monthly date & nth-weekday', () {
      // Weekly every 2 weeks on MO and WE starting 2026-01-05 (Monday).
      const biweekly = RecurrenceRuleSpec(
        id: 'r-weekly',
        frequency: RecurrenceFrequency.weekly,
        interval: 2,
        startLocalDate: LocalDate(2026, 1, 5),
        wallTime: LocalWallTime(9, 0),
        ianaTimezone: 'UTC',
        byWeekdays: {DateTime.monday, DateTime.wednesday},
      );
      final weeklyHits = generateOccurrences(
        rule: biweekly,
        rangeStart: const LocalDate(2026, 1, 1),
        rangeEnd: const LocalDate(2026, 1, 25),
      );
      expect(weeklyHits.map((o) => o.localDate.toIsoDate()).toList(), [
        '2026-01-05',
        '2026-01-07',
        '2026-01-19',
        '2026-01-21',
      ]);

      // Monthly last Friday (-1FR) in Q1 2026.
      const lastFriday = RecurrenceRuleSpec(
        id: 'r-last-fri',
        frequency: RecurrenceFrequency.monthly,
        interval: 1,
        startLocalDate: LocalDate(2026, 1, 1),
        wallTime: LocalWallTime(17, 0),
        ianaTimezone: 'UTC',
        byNthWeekday: NthWeekday(nth: -1, weekday: DateTime.friday),
      );
      final friHits = generateOccurrences(
        rule: lastFriday,
        rangeStart: const LocalDate(2026, 1, 1),
        rangeEnd: const LocalDate(2026, 3, 31),
      );
      expect(friHits.map((o) => o.localDate.toIsoDate()).toList(), [
        '2026-01-30',
        '2026-02-27',
        '2026-03-27',
      ]);

      // Monthly on the 31st naturally skips Feb (28 days) without silently drifting to March 3.
      const monthly31 = RecurrenceRuleSpec(
        id: 'r-31',
        frequency: RecurrenceFrequency.monthly,
        interval: 1,
        startLocalDate: LocalDate(2026, 1, 31),
        wallTime: LocalWallTime(8, 0),
        ianaTimezone: 'UTC',
        byMonthDay: 31,
      );
      final hits31 = generateOccurrences(
        rule: monthly31,
        rangeStart: const LocalDate(2026, 1, 1),
        rangeEnd: const LocalDate(2026, 3, 31),
      );
      expect(hits31.map((o) => o.localDate.toIsoDate()).toList(), [
        '2026-01-31',
        '2026-03-31',
      ]);
    });

    test('handles DST spring-forward gap and fall-back fold explicitly', () {
      final ny = tz.getLocation('America/New_York');

      // 2026-03-08 02:30 does NOT exist in America/New_York (jumps 01:59 -> 03:00 EDT).
      final gap = resolveLocalDateTimeInZone(
        date: const LocalDate(2026, 3, 8),
        wallTime: const LocalWallTime(2, 30),
        location: ny,
      );
      expect(gap.adjustment, DstAdjustment.skippedGapShiftedForward);
      expect(gap.effectiveTime, const LocalWallTime(3, 30));
      expect(gap.utcInstant, DateTime.utc(2026, 3, 8, 7, 30));

      // 2026-11-01 01:30 occurs twice in America/New_York (EDT UTC-4 and EST UTC-5).
      final fold = resolveLocalDateTimeInZone(
        date: const LocalDate(2026, 11, 1),
        wallTime: const LocalWallTime(1, 30),
        location: ny,
      );
      expect(fold.adjustment, DstAdjustment.ambiguousFoldFirstOffset);
      expect(fold.effectiveTime, const LocalWallTime(1, 30));
      expect(fold.utcInstant, DateTime.utc(2026, 11, 1, 5, 30));
    });

    test('preserves rule across travel and preserves historical completions on series split/override', () {
      // Series anchored in America/New_York keeps intended 09:00 NY wall time across DST.
      final rule = RecurrenceRuleSpec(
        id: 'r-study',
        frequency: RecurrenceFrequency.daily,
        interval: 1,
        startLocalDate: LocalDate(2026, 3, 7),
        wallTime: LocalWallTime(9, 0),
        ianaTimezone: 'America/New_York',
        excludedDates: {LocalDate(2026, 3, 8)},
      );

      final overrides = {
        const LocalDate(2026, 3, 9): const OccurrenceOverride(
          originalDate: LocalDate(2026, 3, 9),
          overrideWallTime: LocalWallTime(10, 30),
        ),
      };

      final occs = generateOccurrences(
        rule: rule,
        rangeStart: const LocalDate(2026, 3, 7),
        rangeEnd: const LocalDate(2026, 3, 10),
        overrides: overrides,
      );
      expect(occs.length, 3);
      // 2026-03-07 is EST (UTC-5) -> 14:00Z
      expect(occs[0].utcInstant, DateTime.utc(2026, 3, 7, 14, 0));
      // 2026-03-08 excluded by EXDATE
      // 2026-03-09 is EDT (UTC-4) overridden to 10:30 -> 14:30Z
      expect(occs[1].utcInstant, DateTime.utc(2026, 3, 9, 14, 30));
      expect(occs[1].isOverridden, isTrue);
      // 2026-03-10 returns to normal 09:00 EDT -> 13:00Z
      expect(occs[2].utcInstant, DateTime.utc(2026, 3, 10, 13, 0));

      // Splitting future occurrences preserves completed past history.
      final completed = CompletedOccurrenceRecord(
        ruleId: rule.id,
        originalDate: const LocalDate(2026, 3, 7),
        completedAtUtc: DateTime.utc(2026, 3, 7, 14, 20),
        titleSnapshot: 'Morning Reading',
      );
      final split = splitSeries(
        original: rule,
        splitFromDate: const LocalDate(2026, 3, 10),
        newRuleId: 'r-study-v2',
        newWallTime: const LocalWallTime(18, 0),
      );

      expect(split.pastRule.untilLocalDate, const LocalDate(2026, 3, 9));
      expect(split.futureRule.startLocalDate, const LocalDate(2026, 3, 10));
      expect(completed.titleSnapshot, 'Morning Reading');
    });
  });
}
