import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';

/// Structured preview produced before persisting any imported ICS entries.
final class IcsImportPreview {
  const IcsImportPreview({
    required this.validEvents,
    required this.warnings,
    required this.errors,
  });

  final List<CalendarEventEntry> validEvents;
  final List<String> warnings;
  final List<String> errors;

  bool get hasErrors => errors.isNotEmpty;
}

/// Pure-Dart RFC 5545 ICS exporter and security-validated importer with preview.
abstract final class IcsCodec {
  static const int maxIcsBytes = 2 * 1024 * 1024; // 2 MB DoS safety bound
  static const int maxVEvents = 5000;

  static String exportEvents(List<CalendarProjectedItem> items) {
    final buf = StringBuffer()
      ..writeln('BEGIN:VCALENDAR')
      ..writeln('VERSION:2.0')
      ..writeln('PRODID:-//Activity Learning Tracker//Local Calendar//EN')
      ..writeln('CALSCALE:GREGORIAN');

    for (final item in items) {
      buf.writeln('BEGIN:VEVENT');
      buf.writeln(
        'UID:${_escapeText(item.sourceId)}-${_escapeText(item.localDate.toIsoDate())}',
      );
      buf.writeln('SUMMARY:${_escapeText(item.title)}');
      if (item.subtitle.isNotEmpty) {
        buf.writeln('DESCRIPTION:${_escapeText(item.subtitle)}');
      }
      if (item.isAllDay) {
        buf.writeln('DTSTART;VALUE=DATE:${_compactDate(item.localDate)}');
        buf.writeln(
          'DTEND;VALUE=DATE:${_compactDate(item.endLocalDate.addDays(1))}',
        );
      } else {
        buf.writeln('DTSTART:${_formatUtcStamp(item.startUtc)}');
        buf.writeln('DTEND:${_formatUtcStamp(item.endUtc)}');
      }
      buf.writeln('CATEGORIES:${item.sourceModule.name.toUpperCase()}');
      buf.writeln('END:VEVENT');
    }

    buf.writeln('END:VCALENDAR');
    return buf.toString();
  }

  static IcsImportPreview parseWithPreview({
    required String rawIcs,
    required IdGenerator ids,
    required String defaultTimezone,
    required DateTime nowUtc,
  }) {
    if (rawIcs.length > maxIcsBytes) {
      throw const SecurityValidationException(
        'ICS payload exceeds maximum safe limit of 2 MB.',
      );
    }
    if (rawIcs.contains('\u0000')) {
      throw const SecurityValidationException(
        'ICS payload contains forbidden control characters.',
      );
    }

    final normalized = rawIcs
        .replaceAll('\r\n ', '')
        .replaceAll('\n ', '')
        .replaceAll('\r\n\t', '')
        .replaceAll('\n\t', '');
    final lines = normalized.split(RegExp(r'\r?\n'));

    if (!lines.any((l) => l.trim() == 'BEGIN:VCALENDAR') ||
        !lines.any((l) => l.trim() == 'END:VCALENDAR')) {
      return const IcsImportPreview(
        validEvents: [],
        warnings: [],
        errors: ['Missing required BEGIN:VCALENDAR / END:VCALENDAR envelope.'],
      );
    }

    final validEvents = <CalendarEventEntry>[];
    final warnings = <String>[];
    final errors = <String>[];

    var inEvent = false;
    Map<String, String> fields = {};

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      if (line == 'BEGIN:VEVENT') {
        if (inEvent) {
          errors.add('Line ${i + 1}: nested VEVENT is not allowed.');
        }
        if (validEvents.length >= maxVEvents) {
          errors.add('ICS exceeds maximum event limit ($maxVEvents).');
          break;
        }
        inEvent = true;
        fields = {};
        continue;
      }
      if (line == 'END:VEVENT') {
        if (!inEvent) {
          errors.add('Line ${i + 1}: unexpected END:VEVENT.');
          continue;
        }
        inEvent = false;
        final built = _buildEventFromFields(
          fields: fields,
          ids: ids,
          defaultTimezone: defaultTimezone,
          nowUtc: nowUtc,
        );
        if (built.error != null) {
          errors.add(built.error!);
        } else {
          if (built.warning != null) warnings.add(built.warning!);
          if (built.event != null) validEvents.add(built.event!);
        }
        continue;
      }
      if (inEvent) {
        final colon = line.indexOf(':');
        if (colon <= 0) continue;
        final keyPart = line.substring(0, colon);
        final keyName = keyPart.split(';').first.toUpperCase();
        final value = line.substring(colon + 1);
        fields[keyName] = _unescapeText(value);
        if (keyPart.contains('TZID=')) {
          final tzMatch = RegExp(r'TZID=([^;:]+)').firstMatch(keyPart);
          if (tzMatch != null) fields['_TZID_$keyName'] = tzMatch.group(1)!;
        }
      }
    }

    if (inEvent) {
      errors.add('Unterminated VEVENT block (missing END:VEVENT).');
    }

    return IcsImportPreview(
      validEvents: validEvents,
      warnings: warnings,
      errors: errors,
    );
  }

  static ({CalendarEventEntry? event, String? warning, String? error})
  _buildEventFromFields({
    required Map<String, String> fields,
    required IdGenerator ids,
    required String defaultTimezone,
    required DateTime nowUtc,
  }) {
    final summary = (fields['SUMMARY'] ?? '').trim();
    if (summary.isEmpty) {
      return (
        event: null,
        warning: null,
        error: 'VEVENT skipped: missing SUMMARY.',
      );
    }
    if (summary.length > 500) {
      return (
        event: null,
        warning: null,
        error: 'VEVENT skipped: SUMMARY exceeds 500 characters.',
      );
    }
    final rawStart = (fields['DTSTART'] ?? '').trim();
    if (rawStart.isEmpty) {
      return (
        event: null,
        warning: null,
        error: 'VEVENT "$summary" skipped: missing DTSTART.',
      );
    }

    final parsedStart = _parseIcsDateTime(rawStart);
    if (parsedStart == null) {
      return (
        event: null,
        warning: null,
        error: 'VEVENT "$summary" skipped: malformed DTSTART "$rawStart".',
      );
    }

    var tzId =
        fields['_TZID_DTSTART'] ??
        (parsedStart.isUtc ? 'UTC' : defaultTimezone);
    try {
      resolveIanaLocation(tzId);
    } catch (_) {
      tzId = defaultTimezone;
    }

    final rawEnd = (fields['DTEND'] ?? '').trim();
    final parsedEnd = rawEnd.isEmpty ? null : _parseIcsDateTime(rawEnd);

    String? warning;
    if ((fields['RRULE'] ?? '').isNotEmpty) {
      warning =
          'Imported "$summary" as a dated event; review recurrence rules in editor if repeating.';
    }

    final startDate = parsedStart.date;
    final endDate = parsedEnd == null
        ? startDate
        : (parsedStart.isAllDay && parsedEnd.date.compareTo(startDate) > 0
              ? parsedEnd.date.addDays(-1)
              : parsedEnd.date);

    return (
      event: CalendarEventEntry(
        id: ids.nextId(),
        title: summary,
        description: fields['DESCRIPTION'] ?? '',
        startDate: startDate,
        endDate: endDate.compareTo(startDate) < 0 ? startDate : endDate,
        isAllDay: parsedStart.isAllDay,
        startWallTime: parsedStart.isAllDay ? null : parsedStart.wallTime,
        endWallTime: parsedStart.isAllDay
            ? null
            : (parsedEnd?.wallTime ??
                  LocalWallTime(
                    (parsedStart.wallTime!.hour + 1) % 24,
                    parsedStart.wallTime!.minute,
                  )),
        ianaTimezone: tzId,
        lifecycle: LifecycleMetadata.created(nowUtc),
      ),
      warning: warning,
      error: null,
    );
  }

  static ({LocalDate date, LocalWallTime? wallTime, bool isAllDay, bool isUtc})?
  _parseIcsDateTime(String raw) {
    final dateOnly = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(raw);
    if (dateOnly != null) {
      try {
        final d = LocalDate(
          int.parse(dateOnly.group(1)!),
          int.parse(dateOnly.group(2)!),
          int.parse(dateOnly.group(3)!),
        );
        return (date: d, wallTime: null, isAllDay: true, isUtc: false);
      } catch (_) {
        return null;
      }
    }
    final dtMatch = RegExp(
      r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})?(Z)?$',
    ).firstMatch(raw);
    if (dtMatch != null) {
      try {
        final d = LocalDate(
          int.parse(dtMatch.group(1)!),
          int.parse(dtMatch.group(2)!),
          int.parse(dtMatch.group(3)!),
        );
        final wt = LocalWallTime(
          int.parse(dtMatch.group(4)!),
          int.parse(dtMatch.group(5)!),
        );
        wt.validate();
        return (
          date: d,
          wallTime: wt,
          isAllDay: false,
          isUtc: dtMatch.group(7) == 'Z',
        );
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static String _compactDate(LocalDate d) =>
      '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  static String _formatUtcStamp(DateTime dt) {
    final u = dt.toUtc();
    return '${u.year.toString().padLeft(4, '0')}'
        '${u.month.toString().padLeft(2, '0')}'
        '${u.day.toString().padLeft(2, '0')}T'
        '${u.hour.toString().padLeft(2, '0')}'
        '${u.minute.toString().padLeft(2, '0')}'
        '${u.second.toString().padLeft(2, '0')}Z';
  }

  static String _escapeText(String raw) => raw
      .replaceAll('\\', '\\\\')
      .replaceAll('\r', '\\r')
      .replaceAll('\n', '\\n')
      .replaceAll(',', '\\,')
      .replaceAll(';', '\\;');

  static String _unescapeText(String raw) => raw
      .replaceAll('\\r', '\r')
      .replaceAll('\\n', '\n')
      .replaceAll('\\,', ',')
      .replaceAll('\\;', ';')
      .replaceAll('\\\\', '\\');
}
