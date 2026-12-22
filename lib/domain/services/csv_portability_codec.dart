import '../entities/activity.dart';
import '../entities/project_task.dart';

/// Conflict policy applied when importing CSV rows alongside existing records.
enum CsvImportConflictPolicy {
  skipDuplicates('skip_duplicates', 'Skip Duplicates (by ID or exact title)'),
  keepAsNewCopy('keep_as_new_copy', 'Import as New Copy with Fresh ID');

  const CsvImportConflictPolicy(this.wireValue, this.label);

  final String wireValue;
  final String label;
}

/// Preview entry produced before committing imported CSV records.
class CsvImportRowPreview {
  const CsvImportRowPreview({
    required this.rowNumber,
    required this.entityType,
    required this.title,
    required this.sourceId,
    required this.isValid,
    required this.isDuplicate,
    this.error,
    this.status,
    this.priority,
    this.scheduledDate,
    this.notes,
  });

  final int rowNumber;
  final String entityType; // 'activity' or 'task'
  final String title;
  final String? sourceId;
  final bool isValid;
  final bool isDuplicate;
  final String? error;
  final String? status;
  final String? priority;
  final String? scheduledDate;
  final String? notes;
}

/// Aggregated validated preview returned before writing any imported CSV data.
class CsvImportPreviewResult {
  const CsvImportPreviewResult({
    required this.entityType,
    required this.rows,
    required this.validCount,
    required this.duplicateCount,
    required this.invalidCount,
    required this.lossinessDisclosure,
  });

  final String entityType;
  final List<CsvImportRowPreview> rows;
  final int validCount;
  final int duplicateCount;
  final int invalidCount;
  final String lossinessDisclosure;
}

/// RFC 4180 pure-Dart portability codec for Activities and Tasks.
///
/// Clearly marks exported files as portable representations that omit internal
/// cross-module relations, attachment binaries, and revision history.
class CsvPortabilityCodec {
  const CsvPortabilityCodec();

  static const List<String> activityHeaders = <String>[
    'id',
    'title',
    'kind',
    'measurement_kind',
    'status',
    'target_value',
    'target_unit',
    'description',
    'created_at_utc_ms',
  ];

  static const List<String> taskHeaders = <String>[
    'id',
    'title',
    'status',
    'priority',
    'scheduled_date',
    'planned_effort_minutes',
    'notes',
    'created_at_utc_ms',
  ];

  String exportActivitiesCsv(List<ActivityDefinition> activities) {
    final buffer = StringBuffer()
      ..writeln(activityHeaders.map(escapeCell).join(','));
    for (final a in activities) {
      buffer.writeln(
        <String>[
          a.id,
          a.title,
          a.kind.name,
          a.measurement.kind.name,
          a.status.name,
          a.measurement.targetValue?.toString() ?? '',
          a.measurement.unit,
          a.description,
          a.lifecycle.createdAtUtc.millisecondsSinceEpoch.toString(),
        ].map(escapeCell).join(','),
      );
    }
    return buffer.toString();
  }

  String exportTasksCsv(List<TaskItem> tasks) {
    final buffer = StringBuffer()
      ..writeln(taskHeaders.map(escapeCell).join(','));
    for (final t in tasks) {
      buffer.writeln(
        <String>[
          t.id,
          t.title,
          t.status.name,
          t.priority.name,
          t.scheduledDate?.toIsoDate() ?? '',
          t.plannedEffortMinutes?.toString() ?? '',
          t.notes,
          t.lifecycle.createdAtUtc.millisecondsSinceEpoch.toString(),
        ].map(escapeCell).join(','),
      );
    }
    return buffer.toString();
  }

  /// Parses [csvText] for `'task'` or `'activity'` rows and returns a detailed
  /// preview without mutating any repository.
  CsvImportPreviewResult previewImport({
    required String csvText,
    required String expectedEntityType,
    required Set<String> existingIds,
    required Set<String> existingNormalizedTitles,
  }) {
    final table = parseCsv(csvText);
    if (table.isEmpty) {
      return CsvImportPreviewResult(
        entityType: expectedEntityType,
        rows: const <CsvImportRowPreview>[],
        validCount: 0,
        duplicateCount: 0,
        invalidCount: 1,
        lossinessDisclosure:
            'CSV contains no header or data rows. Use Full Application Backup '
            '(.altbak) to preserve all links, attachments, and history.',
      );
    }

    final headers = table.first.map((h) => h.trim().toLowerCase()).toList();
    final titleIdx = headers.indexOf('title');
    if (titleIdx < 0) {
      return CsvImportPreviewResult(
        entityType: expectedEntityType,
        rows: const <CsvImportRowPreview>[
          CsvImportRowPreview(
            rowNumber: 1,
            entityType: 'unknown',
            title: '',
            sourceId: null,
            isValid: false,
            isDuplicate: false,
            error: 'Missing required "title" column in CSV header.',
          ),
        ],
        validCount: 0,
        duplicateCount: 0,
        invalidCount: 1,
        lossinessDisclosure:
            'CSV requires a "title" header column. Portable CSV imports '
            'create independent records without attachment binaries.',
      );
    }

    final idIdx = headers.indexOf('id');
    final statusIdx = headers.indexOf('status');
    final priorityIdx = headers.indexOf('priority');
    final scheduledIdx = headers.indexOf('scheduled_date');
    final notesIdx = headers.indexOf('notes');
    final descriptionIdx = headers.indexOf('description');

    final previews = <CsvImportRowPreview>[];
    var validCount = 0;
    var duplicateCount = 0;
    var invalidCount = 0;

    for (var i = 1; i < table.length; i++) {
      final row = table[i];
      if (row.every((c) => c.trim().isEmpty)) {
        continue;
      }
      final title = titleIdx < row.length ? row[titleIdx].trim() : '';
      final sourceId =
          idIdx >= 0 && idIdx < row.length && row[idIdx].trim().isNotEmpty
          ? row[idIdx].trim()
          : null;
      final status = statusIdx >= 0 && statusIdx < row.length
          ? row[statusIdx].trim()
          : null;
      final priority = priorityIdx >= 0 && priorityIdx < row.length
          ? row[priorityIdx].trim()
          : null;
      final scheduledDate = scheduledIdx >= 0 && scheduledIdx < row.length
          ? row[scheduledIdx].trim()
          : null;
      final notes = notesIdx >= 0 && notesIdx < row.length
          ? row[notesIdx]
          : (descriptionIdx >= 0 && descriptionIdx < row.length
                ? row[descriptionIdx]
                : null);

      if (title.isEmpty) {
        invalidCount++;
        previews.add(
          CsvImportRowPreview(
            rowNumber: i + 1,
            entityType: expectedEntityType,
            title: '',
            sourceId: sourceId,
            isValid: false,
            isDuplicate: false,
            error: 'Row ${i + 1}: title cannot be empty.',
          ),
        );
        continue;
      }

      if (scheduledDate != null &&
          scheduledDate.isNotEmpty &&
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(scheduledDate)) {
        invalidCount++;
        previews.add(
          CsvImportRowPreview(
            rowNumber: i + 1,
            entityType: expectedEntityType,
            title: title,
            sourceId: sourceId,
            isValid: false,
            isDuplicate: false,
            error:
                'Row ${i + 1}: scheduled_date "$scheduledDate" must be YYYY-MM-DD.',
          ),
        );
        continue;
      }

      final normalizedTitle = title.toLowerCase();
      final isDup =
          (sourceId != null && existingIds.contains(sourceId)) ||
          existingNormalizedTitles.contains(normalizedTitle);
      if (isDup) {
        duplicateCount++;
      }
      validCount++;
      previews.add(
        CsvImportRowPreview(
          rowNumber: i + 1,
          entityType: expectedEntityType,
          title: title,
          sourceId: sourceId,
          isValid: true,
          isDuplicate: isDup,
          status: status,
          priority: priority,
          scheduledDate: scheduledDate,
          notes: notes,
        ),
      );
    }

    return CsvImportPreviewResult(
      entityType: expectedEntityType,
      rows: previews,
      validCount: validCount,
      duplicateCount: duplicateCount,
      invalidCount: invalidCount,
      lossinessDisclosure:
          'CSV is a portable format: custom fields, cross-module links, '
          'recurrence histories, and attachments are not represented.',
    );
  }

  /// Escapes a single CSV cell per RFC 4180 and neutralizes OWASP spreadsheet
  /// formula injection prefixes (`=`, `+`, `-`, `@`, tab, CR, including after
  /// leading whitespace) while preserving pure negative numeric literals (`-5`).
  static String escapeCell(String raw) {
    final cleaned = raw.replaceAll('\u0000', '');
    final trimmedLeft = cleaned.trimLeft();
    final startsControl = cleaned.startsWith('\t') || cleaned.startsWith('\r');
    final isPureNegativeNumber = RegExp(r'^-\d+(?:\.\d+)?$')
        .hasMatch(trimmedLeft.trimRight());
    final startsFormulaPrefix =
        trimmedLeft.isNotEmpty &&
        ('=+@'.contains(trimmedLeft[0]) ||
            (trimmedLeft[0] == '-' && !isPureNegativeNumber));
    final safe = (startsControl || startsFormulaPrefix) ? "'$cleaned" : cleaned;
    if (safe.contains(',') ||
        safe.contains('"') ||
        safe.contains('\n') ||
        safe.contains('\r')) {
      return '"${safe.replaceAll('"', '""')}"';
    }
    return safe;
  }

  static const int maxCsvBytes = 10 * 1024 * 1024; // 10 MiB safety limit

  /// Parses RFC 4180 CSV text handling quoted fields, escaped quotes (`""`),
  /// and embedded newlines.
  static List<List<String>> parseCsv(String input) {
    if (input.length > maxCsvBytes) {
      throw const FormatException(
        'CSV input exceeds maximum 10 MiB safety bound.',
      );
    }
    if (input.contains('\u0000')) {
      throw const FormatException('CSV input contains invalid NUL bytes.');
    }
    final rows = <List<String>>[];
    var currentRow = <String>[];
    final cell = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          cell.write(ch);
        }
        continue;
      }

      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        currentRow.add(cell.toString());
        cell.clear();
      } else if (ch == '\r') {
        if (i + 1 < input.length && input[i + 1] == '\n') {
          i++;
        }
        currentRow.add(cell.toString());
        cell.clear();
        rows.add(currentRow);
        currentRow = <String>[];
      } else if (ch == '\n') {
        currentRow.add(cell.toString());
        cell.clear();
        rows.add(currentRow);
        currentRow = <String>[];
      } else {
        cell.write(ch);
      }
    }

    if (cell.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(cell.toString());
      rows.add(currentRow);
    }
    return rows;
  }
}
