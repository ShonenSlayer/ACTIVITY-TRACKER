import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';

/// Generated logical occurrence (not stored as an infinite series row).
final class ResolvedOccurrence {
  const ResolvedOccurrence({
    required this.ruleId,
    required this.localDate,
    required this.originalDate,
    required this.localWallTime,
    required this.utcInstant,
    required this.ianaTimezone,
    required this.dstAdjustment,
    this.isOverridden = false,
  });

  final String ruleId;
  final LocalDate localDate;
  final LocalDate originalDate;
  final LocalWallTime localWallTime;
  final DateTime utcInstant;
  final String ianaTimezone;
  final DstAdjustment dstAdjustment;
  final bool isOverridden;
}

/// Pure-Dart RFC 5545 recurrence generator & series splitter.
abstract final class RecurrenceEngine {
  static List<ResolvedOccurrence> generateOccurrences({
    required RecurrenceRule rule,
    required LocalDate rangeStart,
    required LocalDate rangeEnd,
    Map<LocalDate, OccurrenceOverride> overrides = const {},
  }) {
    final location = resolveIanaLocation(rule.ianaTimezone);
    final effectiveEnd =
        rule.untilLocalDate != null &&
            rule.untilLocalDate!.compareTo(rangeEnd) < 0
        ? rule.untilLocalDate!
        : rangeEnd;

    if (effectiveEnd.compareTo(rule.startLocalDate) < 0) {
      // Still include any override that rescheduled cleanly into [rangeStart..rangeEnd].
      return _orphanRescheduledOverrides(
        rule: rule,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
        overrides: overrides,
        location: location,
      );
    }

    // Iterate from rule.startLocalDate when bounded by maxOccurrences, else fast-start at rangeStart.
    final scanStart =
        rule.maxOccurrences != null ||
            rangeStart.compareTo(rule.startLocalDate) < 0
        ? rule.startLocalDate
        : rangeStart;

    final results = <ResolvedOccurrence>[];
    var generatedCount = 0;
    var cursor = scanStart;
    while (cursor.compareTo(effectiveEnd) <= 0) {
      if (_matchesRule(rule, cursor) && !rule.excludedDates.contains(cursor)) {
        final override = overrides[cursor];
        if (override == null || !override.cancelled) {
          generatedCount++;
          if (rule.maxOccurrences != null &&
              generatedCount > rule.maxOccurrences!) {
            break;
          }
          final targetDate = override?.rescheduledDate ?? cursor;
          if (targetDate.compareTo(rangeStart) >= 0 &&
              targetDate.compareTo(rangeEnd) <= 0) {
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
                originalDate: cursor,
                localWallTime: resolved.effectiveTime,
                utcInstant: resolved.utcInstant,
                ianaTimezone: rule.ianaTimezone,
                dstAdjustment: resolved.adjustment,
                isOverridden: override != null,
              ),
            );
          }
        }
      }
      cursor = cursor.addDays(1);
    }

    // Include rescheduled overrides whose original date lay outside the loop window
    // (for instance, moved backward/forward into [rangeStart..rangeEnd]).
    final emittedOrigins = {for (final r in results) r.originalDate};
    for (final ov in overrides.values) {
      if (ov.cancelled || ov.rescheduledDate == null) continue;
      if (emittedOrigins.contains(ov.originalDate)) continue;
      final d = ov.rescheduledDate!;
      if (d.compareTo(rangeStart) >= 0 && d.compareTo(rangeEnd) <= 0) {
        final targetTime = ov.overrideWallTime ?? rule.wallTime;
        final resolved = resolveLocalDateTimeInZone(
          date: d,
          wallTime: targetTime,
          location: location,
        );
        results.add(
          ResolvedOccurrence(
            ruleId: rule.id,
            localDate: d,
            originalDate: ov.originalDate,
            localWallTime: resolved.effectiveTime,
            utcInstant: resolved.utcInstant,
            ianaTimezone: rule.ianaTimezone,
            dstAdjustment: resolved.adjustment,
            isOverridden: true,
          ),
        );
      }
    }

    results.sort((a, b) => a.utcInstant.compareTo(b.utcInstant));
    return results;
  }

  static List<ResolvedOccurrence> _orphanRescheduledOverrides({
    required RecurrenceRule rule,
    required LocalDate rangeStart,
    required LocalDate rangeEnd,
    required Map<LocalDate, OccurrenceOverride> overrides,
    required dynamic location,
  }) {
    final results = <ResolvedOccurrence>[];
    for (final ov in overrides.values) {
      if (ov.cancelled || ov.rescheduledDate == null) continue;
      final d = ov.rescheduledDate!;
      if (d.compareTo(rangeStart) >= 0 && d.compareTo(rangeEnd) <= 0) {
        final targetTime = ov.overrideWallTime ?? rule.wallTime;
        final resolved = resolveLocalDateTimeInZone(
          date: d,
          wallTime: targetTime,
          location: resolveIanaLocation(rule.ianaTimezone),
        );
        results.add(
          ResolvedOccurrence(
            ruleId: rule.id,
            localDate: d,
            originalDate: ov.originalDate,
            localWallTime: resolved.effectiveTime,
            utcInstant: resolved.utcInstant,
            ianaTimezone: rule.ianaTimezone,
            dstAdjustment: resolved.adjustment,
            isOverridden: true,
          ),
        );
      }
    }
    return results;
  }

  /// Splits future occurrences into a new rule while keeping historical rules intact.
  static ({RecurrenceRule pastRule, RecurrenceRule futureRule}) splitSeries({
    required RecurrenceRule original,
    required LocalDate splitFromDate,
    required String newRuleId,
    LocalWallTime? newWallTime,
    int? newInterval,
  }) {
    final pastRule = original.copyWith(
      untilLocalDate: splitFromDate.addDays(-1),
    );
    final futureRule = RecurrenceRule(
      id: newRuleId,
      frequency: original.frequency,
      interval: newInterval ?? original.interval,
      startLocalDate: splitFromDate,
      wallTime: newWallTime ?? original.wallTime,
      ianaTimezone: original.ianaTimezone,
      untilLocalDate: original.untilLocalDate,
      maxOccurrences: original.maxOccurrences,
      byWeekdays: original.byWeekdays,
      byMonthDay: original.byMonthDay,
      byNthWeekday: original.byNthWeekday,
      excludedDates: original.excludedDates
          .where((d) => d.compareTo(splitFromDate) >= 0)
          .toSet(),
    );
    return (pastRule: pastRule, futureRule: futureRule);
  }

  static bool _matchesRule(RecurrenceRule rule, LocalDate date) {
    final daysSinceStart = date
        .toUtcMidnight()
        .difference(rule.startLocalDate.toUtcMidnight())
        .inDays;
    if (daysSinceStart < 0) return false;

    switch (rule.frequency) {
      case RecurrenceFrequency.daily:
      case RecurrenceFrequency.customDays:
        return daysSinceStart % rule.interval == 0;

      case RecurrenceFrequency.weekdays:
        if (date.weekday < DateTime.monday || date.weekday > DateTime.friday) {
          return false;
        }
        return _matchesWeekInterval(rule, date);

      case RecurrenceFrequency.weekly:
        if (!_matchesWeekInterval(rule, date)) return false;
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
        final requestedDom = rule.byMonthDay ?? rule.startLocalDate.day;
        final maxDom = daysInCalendarMonth(date.year, date.month);
        final effectiveDom = requestedDom > maxDom ? maxDom : requestedDom;
        return date.day == effectiveDom;

      case RecurrenceFrequency.yearly:
        final yearsBetween = date.year - rule.startLocalDate.year;
        if (yearsBetween < 0 || yearsBetween % rule.interval != 0) {
          return false;
        }
        if (date.month != rule.startLocalDate.month) return false;
        final maxDom = daysInCalendarMonth(date.year, date.month);
        final effectiveDom = rule.startLocalDate.day > maxDom
            ? maxDom
            : rule.startLocalDate.day;
        return date.day == effectiveDom;
    }
  }

  static bool _matchesWeekInterval(RecurrenceRule rule, LocalDate date) {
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
    return weeksBetween >= 0 && weeksBetween % rule.interval == 0;
  }

  static bool _matchesNthWeekday(LocalDate date, NthWeekday selector) {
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
}
