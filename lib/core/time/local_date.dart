import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

bool _tzInitialized = false;

/// Initializes IANA timezone database idempotently (pure Dart).
void ensureTimeZonesInitialized() {
  if (_tzInitialized) return;
  tzdata.initializeTimeZones();
  _tzInitialized = true;
}

int daysInCalendarMonth(int year, int month) {
  final next = month == 12
      ? DateTime.utc(year + 1, 1, 0)
      : DateTime.utc(year, month + 1, 0);
  return next.day;
}

/// Immutable calendar date without time or timezone offset (`YYYY-MM-DD`).
final class LocalDate implements Comparable<LocalDate> {
  const LocalDate(this.year, this.month, this.day);

  factory LocalDate.fromDateTime(DateTime dt) =>
      LocalDate(dt.year, dt.month, dt.day);

  factory LocalDate.parse(String isoDate) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(isoDate);
    if (match == null) {
      throw ValidationException(
        'Invalid ISO date format: $isoDate',
        field: 'localDate',
      );
    }
    final y = int.parse(match.group(1)!);
    final m = int.parse(match.group(2)!);
    final d = int.parse(match.group(3)!);
    final dt = DateTime.utc(y, m, d);
    if (dt.year != y || dt.month != m || dt.day != d) {
      throw ValidationException(
        'Non-existent calendar date: $isoDate',
        field: 'localDate',
      );
    }
    return LocalDate(y, m, d);
  }

  final int year;
  final int month;
  final int day;

  DateTime toUtcMidnight() => DateTime.utc(year, month, day);

  LocalDate addDays(int days) {
    final dt = DateTime.utc(year, month, day + days);
    return LocalDate(dt.year, dt.month, dt.day);
  }

  /// ISO weekday: `1` = Monday .. `7` = Sunday.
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

/// Intended local wall-clock time (`HH:mm`).
final class LocalWallTime {
  const LocalWallTime(this.hour, this.minute);

  final int hour;
  final int minute;

  void validate() {
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw ValidationException(
        'Invalid wall time $hour:$minute',
        field: 'wallTime',
      );
    }
  }

  String toIsoTime() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is LocalWallTime && hour == other.hour && minute == other.minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => toIsoTime();
}

/// Describes explicit DST adjustments applied when resolving local time.
enum DstAdjustment { none, skippedGapShiftedForward, ambiguousFoldFirstOffset }

/// Resolves an IANA timezone identifier, mapping UTC explicitly to `tz.UTC`.
tz.Location resolveIanaLocation(String ianaTimezone) {
  ensureTimeZonesInitialized();
  if (ianaTimezone == 'UTC' || ianaTimezone == 'Etc/UTC') {
    return tz.UTC;
  }
  try {
    return tz.getLocation(ianaTimezone);
  } catch (e) {
    throw ValidationException(
      'Unknown IANA timezone identifier: $ianaTimezone',
      field: 'ianaTimezone',
    );
  }
}

/// Resolves local [date] and [wallTime] into a UTC instant with DST detection.
({DateTime utcInstant, LocalWallTime effectiveTime, DstAdjustment adjustment})
resolveLocalDateTimeInZone({
  required LocalDate date,
  required LocalWallTime wallTime,
  required tz.Location location,
}) {
  wallTime.validate();
  final probe = tz.TZDateTime(
    location,
    date.year,
    date.month,
    date.day,
    wallTime.hour,
    wallTime.minute,
  );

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
