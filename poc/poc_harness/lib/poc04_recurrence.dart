import 'package:timezone/timezone.dart' as tz;

/// Immutable calendar date without time or timezone offset (YYYY-MM-DD).
final class LocalDate implements Comparable<LocalDate> {
  const LocalDate(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  DateTime toUtcMidnight() => DateTime.utc(year, month, day);

  LocalDate addDays(int days) {
    final dt = DateTime.utc(year, month, day + days);
    return LocalDate(dt.year, dt.month, dt.day);
  }

  /// Dart DateTime.weekday: 1 = Monday .. 7 = Sunday.
  int get weekday => toUtcMidnight().weekday;

  String toIsoDate() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  @override
  int compareTo(LocalDate other) {
    final y = year.compareTo(other.year);
    if (y != 0) return y;
    final m = month.compareTo(other.month);
    if (m != 0) return m;
    return day.compareTo(other.day);
  }

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      year == other.year &&
      month == other.month &&
      day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIsoDate();
}

/// Intended local wall-clock time (HH:mm).
final class LocalWallTime {
  const LocalWallTime(this.hour, this.minute);

  final int hour;
  final int minute;

  @override
  bool operator ==(Object other) =>
      other is LocalWallTime && hour == other.hour && minute == other.minute;

  @override
  int get hashCode => Object.hash(hour, minute);
}

enum RecurrenceFrequency { daily, weekly, monthly, customDays }

enum DstAdjustment { none, skippedGapShiftedForward, ambiguousFoldFirstOffset }

/// Monthly weekday selector, e.g. 2nd Monday (nth = 2, weekday = 1) or last Friday (nth = -1, weekday = 5).
final class NthWeekday {
  const NthWeekday({required this.nth, required this.weekday});

  final int nth;
  final int weekday;
}

/// RFC 5545-inspired recurrence rule anchored to an IANA timezone.
final class RecurrenceRuleSpec {
  const RecurrenceRuleSpec({
    required this.id,
    required this.frequency,
    required this.interval,
    required this.startLocalDate,
    required this.wallTime,
    required this.ianaTimezone,
    this.untilLocalDate,
    this.byWeekdays = const {},
    this.byMonthDay,
    this.byNthWeekday,
    this.excludedDates = const {},
  });

  final String id;
  final RecurrenceFrequency frequency;
  final int interval;
  final LocalDate startLocalDate;
  final LocalWallTime wallTime;
  final String ianaTimezone;
  final LocalDate? untilLocalDate;
  final Set<int> byWeekdays;
  final int? byMonthDay;
  final NthWeekday? byNthWeekday;
  final Set<LocalDate> excludedDates;

  RecurrenceRuleSpec copyWith({
    RecurrenceFrequency? frequency,
    int? interval,
    LocalDate? startLocalDate,
    LocalWallTime? wallTime,
    String? ianaTimezone,
    LocalDate? untilLocalDate,
    Set<int>? byWeekdays,
    int? byMonthDay,
    NthWeekday? byNthWeekday,
    Set<LocalDate>? excludedDates,
  }) {
    return RecurrenceRuleSpec(
      id: id,
      frequency: frequency ?? this.frequency,
      interval: interval ?? this.interval,
      startLocalDate: startLocalDate ?? this.startLocalDate,
      wallTime: wallTime ?? this.wallTime,
      ianaTimezone: ianaTimezone ?? this.ianaTimezone,
      untilLocalDate: untilLocalDate ?? this.untilLocalDate,
      byWeekdays: byWeekdays ?? this.byWeekdays,
      byMonthDay: byMonthDay ?? this.byMonthDay,
      byNthWeekday: byNthWeekday ?? this.byNthWeekday,
      excludedDates: excludedDates ?? this.excludedDates,
    );
  }
}

final class OccurrenceOverride {
  const OccurrenceOverride({
    required this.originalDate,
    this.rescheduledDate,
    this.overrideWallTime,
    this.cancelled = false,
  });

  final LocalDate originalDate;
  final LocalDate? rescheduledDate;
  final LocalWallTime? overrideWallTime;
  final bool cancelled;
}

final class CompletedOccurrenceRecord {
  const CompletedOccurrenceRecord({
    required this.ruleId,
    required this.originalDate,
    required this.completedAtUtc,
    required this.titleSnapshot,
  });

  final String ruleId;
  final LocalDate originalDate;
  final DateTime completedAtUtc;
  final String titleSnapshot;
}

final class ResolvedOccurrence {
  const ResolvedOccurrence({
    required this.ruleId,
    required this.localDate,
    required this.localWallTime,
    required this.utcInstant,
    required this.ianaTimezone,
    required this.dstAdjustment,
    this.isOverridden = false,
  });

  final String ruleId;
  final LocalDate localDate;
  final LocalWallTime localWallTime;
  final DateTime utcInstant;
  final String ianaTimezone;
  final DstAdjustment dstAdjustment;
  final bool isOverridden;
}

/// Resolves a local date + wall time in an IANA timezone with explicit DST gap/fold detection.
({DateTime utcInstant, LocalWallTime effectiveTime, DstAdjustment adjustment})
resolveLocalDateTimeInZone({
  required LocalDate date,
  required LocalWallTime wallTime,
  required tz.Location location,
}) {
  final probe = tz.TZDateTime(
    location,
    date.year,
    date.month,
    date.day,
    wallTime.hour,
    wallTime.minute,
  );

  // Detect spring-forward gap: TZDateTime shifts forward when local time doesn't exist.
  if (probe.year != date.year ||
      probe.month != date.month ||
      probe.day != date.day ||
      probe.hour != wallTime.hour ||
      probe.minute != wallTime.minute) {
    return (
      utcInstant: probe.toUtc(),
      effectiveTime: LocalWallTime(probe.hour, probe.minute),
      adjustment: DstAdjustment.skippedGapShiftedForward,
    );
  }

  // Detect fall-back fold: check if subtracting or adding 1 hour yields the same wall time.
  final oneHourEarlier = probe.subtract(const Duration(hours: 1));
  final oneHourLater = probe.add(const Duration(hours: 1));
  final isFold =
      (oneHourEarlier.hour == wallTime.hour &&
          oneHourEarlier.minute == wallTime.minute) ||
      (oneHourLater.hour == wallTime.hour &&
          oneHourLater.minute == wallTime.minute);

  return (
    utcInstant: probe.toUtc(),
    effectiveTime: wallTime,
    adjustment: isFold
        ? DstAdjustment.ambiguousFoldFirstOffset
        : DstAdjustment.none,
  );
}

/// Resolves an IANA timezone identifier, handling UTC explicitly because
/// `package:timezone` `latest.dart` exposes `tz.UTC` rather than `getLocation('UTC')`.
tz.Location resolveIanaLocation(String ianaTimezone) {
  if (ianaTimezone == 'UTC' || ianaTimezone == 'Etc/UTC') {
    return tz.UTC;
  }
  return tz.getLocation(ianaTimezone);
}

/// Generates logical occurrences in [rangeStart, rangeEnd] without storing infinite rows.
List<ResolvedOccurrence> generateOccurrences({
  required RecurrenceRuleSpec rule,
  required LocalDate rangeStart,
  required LocalDate rangeEnd,
  Map<LocalDate, OccurrenceOverride> overrides = const {},
}) {
  final location = resolveIanaLocation(rule.ianaTimezone);
  final effectiveStart = rangeStart.compareTo(rule.startLocalDate) < 0
      ? rule.startLocalDate
      : rangeStart;
  final effectiveEnd =
      rule.untilLocalDate != null &&
          rule.untilLocalDate!.compareTo(rangeEnd) < 0
      ? rule.untilLocalDate!
      : rangeEnd;

  if (effectiveEnd.compareTo(effectiveStart) < 0) {
    return const [];
  }

  final results = <ResolvedOccurrence>[];
  var cursor = effectiveStart;
  while (cursor.compareTo(effectiveEnd) <= 0) {
    if (_matchesRule(rule, cursor) && !rule.excludedDates.contains(cursor)) {
      final override = overrides[cursor];
      if (override == null || !override.cancelled) {
        final targetDate = override?.rescheduledDate ?? cursor;
        final targetTime = override?.overrideWallTime ?? rule.wallTime;
        final resolved = resolveLocalDateTimeInZone(
          date: targetDate,
          wallTime: targetTime,
          location: location,
        );
        results.add(
          ResolvedOccurrence(
            ruleId: rule.id,
            localDate: targetDate,
            localWallTime: resolved.effectiveTime,
            utcInstant: resolved.utcInstant,
            ianaTimezone: rule.ianaTimezone,
            dstAdjustment: resolved.adjustment,
            isOverridden: override != null,
          ),
        );
      }
    }
    cursor = cursor.addDays(1);
  }
  return results;
}

/// Splits a series at [splitFromDate] so past history stays intact under the old rule.
({RecurrenceRuleSpec pastRule, RecurrenceRuleSpec futureRule}) splitSeries({
  required RecurrenceRuleSpec original,
  required LocalDate splitFromDate,
  required String newRuleId,
  LocalWallTime? newWallTime,
  int? newInterval,
}) {
  final pastRule = original.copyWith(untilLocalDate: splitFromDate.addDays(-1));
  final futureRule = RecurrenceRuleSpec(
    id: newRuleId,
    frequency: original.frequency,
    interval: newInterval ?? original.interval,
    startLocalDate: splitFromDate,
    wallTime: newWallTime ?? original.wallTime,
    ianaTimezone: original.ianaTimezone,
    untilLocalDate: original.untilLocalDate,
    byWeekdays: original.byWeekdays,
    byMonthDay: original.byMonthDay,
    byNthWeekday: original.byNthWeekday,
  );
  return (pastRule: pastRule, futureRule: futureRule);
}

bool _matchesRule(RecurrenceRuleSpec rule, LocalDate date) {
  final daysSinceStart = date
      .toUtcMidnight()
      .difference(rule.startLocalDate.toUtcMidnight())
      .inDays;
  if (daysSinceStart < 0) return false;

  switch (rule.frequency) {
    case RecurrenceFrequency.daily:
    case RecurrenceFrequency.customDays:
      return daysSinceStart % rule.interval == 0;

    case RecurrenceFrequency.weekly:
      final startWeekAnchor = rule.startLocalDate.addDays(
        -(rule.startLocalDate.weekday - 1),
      );
      final dateWeekAnchor = date.addDays(-(date.weekday - 1));
      final weeksBetween =
          dateWeekAnchor
              .toUtcMidnight()
              .difference(startWeekAnchor.toUtcMidnight())
              .inDays ~/
          7;
      if (weeksBetween % rule.interval != 0) return false;
      final allowedWeekdays = rule.byWeekdays.isEmpty
          ? {rule.startLocalDate.weekday}
          : rule.byWeekdays;
      return allowedWeekdays.contains(date.weekday);

    case RecurrenceFrequency.monthly:
      final monthsBetween =
          (date.year - rule.startLocalDate.year) * 12 +
          (date.month - rule.startLocalDate.month);
      if (monthsBetween < 0 || monthsBetween % rule.interval != 0) {
        return false;
      }
      if (rule.byNthWeekday != null) {
        return _matchesNthWeekday(date, rule.byNthWeekday!);
      }
      final targetDom = rule.byMonthDay ?? rule.startLocalDate.day;
      return date.day == targetDom;
  }
}

bool _matchesNthWeekday(LocalDate date, NthWeekday selector) {
  if (date.weekday != selector.weekday) return false;
  if (selector.nth > 0) {
    final occurrenceIndex = ((date.day - 1) ~/ 7) + 1;
    return occurrenceIndex == selector.nth;
  }
  if (selector.nth == -1) {
    final nextWeekSameDay = date.addDays(7);
    return nextWeekSameDay.month != date.month;
  }
  return false;
}
