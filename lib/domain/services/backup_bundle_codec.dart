import 'dart:convert';
import 'dart:typed_data';

import 'package:activity_learning_tracker/core/validation/input_validators.dart';
import 'package:crypto/crypto.dart';

/// Explicit backup/export classification distinguishing recoverable backups,
/// selective subsets, portable exports, and raw SQLite DB snapshots.
enum BackupKind {
  full('full', 'Full Application Backup'),
  selective('selective', 'Selective Module Backup'),
  portableExport('portableExport', 'Portable Data Export'),
  databaseSnapshot('databaseSnapshot', 'Database-Only SQLite Snapshot');

  const BackupKind(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static BackupKind? tryParse(String? raw) {
    for (final value in values) {
      if (value.wireValue == raw) {
        return value;
      }
    }
    return null;
  }
}

/// Top-level user-selectable categories for selective backup and restore.
enum BackupModuleCategory {
  coreTaxonomy('core_taxonomy', 'Categories, Tags & Recurrence'),
  activities('activities', 'Activities & Habits'),
  learning('learning', 'Learning Center'),
  goalsAndProjects('goals_projects', 'Goals, Projects & Tasks'),
  calendarAndReminders('calendar_reminders', 'Calendar & Reminders'),
  focusAndRoutines('focus_routines', 'Focus & Routines'),
  notesAndJournal('notes_journal', 'Notes & Daily Journal'),
  attachments('attachments', 'Attachment Files'),
  preferences('preferences', 'Dashboard, Appearance & Calendar Preferences'),
  aiAndAutomation('ai_automation', 'Optional AI & Automation Rules'),
  auditHistory('audit_history', 'Audit & Change History');

  const BackupModuleCategory(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static BackupModuleCategory? tryParse(String? raw) {
    for (final value in values) {
      if (value.wireValue == raw) {
        return value;
      }
    }
    return null;
  }
}

/// How selective backups resolve cross-module foreign key references without
/// silently pulling excluded private data.
enum BackupDependencyPolicy {
  /// Automatically include structural parent modules required by the selection
  /// when safe, or explicitly null out non-selected optional foreign keys and
  /// disclose every unresolved reference in the manifest. Never silently pulls
  /// excluded private modules such as Notes or Journal.
  preserveWithDisclosure('preserve_with_disclosure'),

  /// Require the user to explicitly include all referenced dependencies before
  /// proceeding.
  requireExplicitDependencies('require_explicit_dependencies');

  const BackupDependencyPolicy(this.wireValue);

  final String wireValue;

  static BackupDependencyPolicy tryParse(String? raw) {
    for (final value in values) {
      if (value.wireValue == raw) {
        return value;
      }
    }
    return BackupDependencyPolicy.preserveWithDisclosure;
  }
}

/// How a validated backup is applied to the local database.
enum BackupRestoreMode {
  replaceAll('replace_all', 'Full Replacement Restore'),
  mergePreserveExisting(
    'merge_preserve_existing',
    'Merge (Keep Existing on Conflict)',
  ),
  mergeUpdateNewer('merge_update_newer', 'Merge (Update When Backup Is Newer)'),
  selectiveModules('selective_modules', 'Selective Module Restore');

  const BackupRestoreMode(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static BackupRestoreMode? tryParse(String? raw) {
    for (final value in values) {
      if (value.wireValue == raw) {
        return value;
      }
    }
    return null;
  }
}

/// Validation failure surfaced during backup parsing or integrity checks.
class BackupBundleException implements Exception {
  const BackupBundleException(this.message, {this.failedComponent});

  final String message;
  final String? failedComponent;

  @override
  String toString() => failedComponent == null
      ? 'BackupBundleException: $message'
      : 'BackupBundleException ($failedComponent): $message';
}

/// Descriptor for an attachment payload packaged inside a backup bundle.
class BackupAttachmentPayload {
  const BackupAttachmentPayload({
    required this.attachmentId,
    required this.safeFileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.sha256Hex,
    required this.availability,
    this.contentBase64,
    this.note,
  });

  final String attachmentId;
  final String safeFileName;
  final String mimeType;
  final int sizeBytes;
  final String sha256Hex;

  /// `'embedded'`, `'missing_on_disk'`, or `'metadata_only_web'`.
  final String availability;
  final String? contentBase64;
  final String? note;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'attachmentId': attachmentId,
    'safeFileName': safeFileName,
    'mimeType': mimeType,
    'sizeBytes': sizeBytes,
    'sha256Hex': sha256Hex,
    'availability': availability,
    if (contentBase64 != null) 'contentBase64': contentBase64,
    if (note != null) 'note': note,
  };

  factory BackupAttachmentPayload.fromJson(Map<String, dynamic> json) {
    return BackupAttachmentPayload(
      attachmentId: _requireNonEmptyString(
        json['attachmentId'],
        'attachmentId',
      ),
      safeFileName: _validateSafeEntryName(
        _requireNonEmptyString(json['safeFileName'], 'safeFileName'),
      ),
      mimeType: (json['mimeType'] as String?) ?? 'application/octet-stream',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      sha256Hex: _requireNonEmptyString(json['sha256Hex'], 'sha256Hex'),
      availability: (json['availability'] as String?) ?? 'metadata_only_web',
      contentBase64: json['contentBase64'] as String?,
      note: json['note'] as String?,
    );
  }
}

/// Unresolved external reference summary produced when selective backups omit
/// target modules rather than silently pulling private data.
class UnresolvedReferenceNotice {
  const UnresolvedReferenceNotice({
    required this.sourceTable,
    required this.sourceColumn,
    required this.targetModule,
    required this.affectedRows,
  });

  final String sourceTable;
  final String sourceColumn;
  final BackupModuleCategory targetModule;
  final int affectedRows;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'sourceTable': sourceTable,
    'sourceColumn': sourceColumn,
    'targetModule': targetModule.wireValue,
    'affectedRows': affectedRows,
  };

  factory UnresolvedReferenceNotice.fromJson(Map<String, dynamic> json) {
    return UnresolvedReferenceNotice(
      sourceTable: _requireNonEmptyString(json['sourceTable'], 'sourceTable'),
      sourceColumn: _requireNonEmptyString(
        json['sourceColumn'],
        'sourceColumn',
      ),
      targetModule:
          BackupModuleCategory.tryParse(json['targetModule'] as String?) ??
          BackupModuleCategory.coreTaxonomy,
      affectedRows: (json['affectedRows'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Self-describing manifest header embedded in every `alt-backup/v1` bundle.
class BackupManifest {
  const BackupManifest({
    required this.bundleId,
    required this.bundleFormatVersion,
    required this.backupKind,
    required this.applicationVersion,
    required this.schemaVersion,
    required this.createdAtUtcMs,
    required this.sourcePlatform,
    required this.includedModules,
    required this.excludedModules,
    required this.dependencyPolicy,
    required this.tableRecordCounts,
    required this.totalRecordCount,
    required this.attachmentCount,
    required this.totalAttachmentBytes,
    required this.isEncrypted,
    required this.tableHashesSha256,
    required this.attachmentHashesSha256,
    required this.payloadSha256,
    required this.unresolvedReferences,
    required this.requiredRestoreCapabilities,
    this.encryptionInfo,
  });

  final String bundleId;
  final String bundleFormatVersion;
  final BackupKind backupKind;
  final String applicationVersion;
  final int schemaVersion;
  final int createdAtUtcMs;
  final String sourcePlatform;
  final List<BackupModuleCategory> includedModules;
  final List<BackupModuleCategory> excludedModules;
  final BackupDependencyPolicy dependencyPolicy;
  final Map<String, int> tableRecordCounts;
  final int totalRecordCount;
  final int attachmentCount;
  final int totalAttachmentBytes;
  final bool isEncrypted;
  final Map<String, String> tableHashesSha256;
  final Map<String, String> attachmentHashesSha256;
  final String payloadSha256;
  final List<UnresolvedReferenceNotice> unresolvedReferences;
  final List<String> requiredRestoreCapabilities;
  final Map<String, dynamic>? encryptionInfo;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'bundleId': bundleId,
    'bundleFormatVersion': bundleFormatVersion,
    'backupKind': backupKind.wireValue,
    'applicationVersion': applicationVersion,
    'schemaVersion': schemaVersion,
    'createdAtUtcMs': createdAtUtcMs,
    'sourcePlatform': sourcePlatform,
    'includedModules': includedModules.map((e) => e.wireValue).toList(),
    'excludedModules': excludedModules.map((e) => e.wireValue).toList(),
    'dependencyPolicy': dependencyPolicy.wireValue,
    'tableRecordCounts': tableRecordCounts,
    'totalRecordCount': totalRecordCount,
    'attachmentCount': attachmentCount,
    'totalAttachmentBytes': totalAttachmentBytes,
    'isEncrypted': isEncrypted,
    'tableHashesSha256': tableHashesSha256,
    'attachmentHashesSha256': attachmentHashesSha256,
    'payloadSha256': payloadSha256,
    'unresolvedReferences': unresolvedReferences
        .map((e) => e.toJson())
        .toList(),
    'requiredRestoreCapabilities': requiredRestoreCapabilities,
    if (encryptionInfo != null) 'encryptionInfo': encryptionInfo,
  };

  factory BackupManifest.fromJson(Map<String, dynamic> json) {
    final kind = BackupKind.tryParse(json['backupKind'] as String?);
    if (kind == null) {
      throw const BackupBundleException(
        'Backup manifest specifies an unknown backup kind.',
        failedComponent: 'manifest.backupKind',
      );
    }

    final rawIncluded = json['includedModules'];
    final rawExcluded = json['excludedModules'];
    if (rawIncluded is! List || rawExcluded is! List) {
      throw const BackupBundleException(
        'Backup manifest module lists are missing or malformed.',
        failedComponent: 'manifest.modules',
      );
    }

    final included = <BackupModuleCategory>[];
    for (final item in rawIncluded) {
      final parsed = BackupModuleCategory.tryParse(item as String?);
      if (parsed == null) {
        throw BackupBundleException(
          'Unsupported module category "$item" in manifest.',
          failedComponent: 'manifest.includedModules',
        );
      }
      included.add(parsed);
    }

    final excluded = <BackupModuleCategory>[];
    for (final item in rawExcluded) {
      final parsed = BackupModuleCategory.tryParse(item as String?);
      if (parsed != null) {
        excluded.add(parsed);
      }
    }

    final counts = _parseIntMap(
      json['tableRecordCounts'],
      'manifest.tableRecordCounts',
    );
    final tableHashes = _parseStringMap(
      json['tableHashesSha256'],
      'manifest.tableHashesSha256',
    );
    final attachmentHashes = _parseStringMap(
      json['attachmentHashesSha256'],
      'manifest.attachmentHashesSha256',
    );

    final rawUnresolved = (json['unresolvedReferences'] as List?) ?? const [];
    final unresolved = <UnresolvedReferenceNotice>[];
    for (final entry in rawUnresolved) {
      if (entry is! Map<String, dynamic>) {
        throw const BackupBundleException(
          'Malformed unresolved reference entry in manifest.',
          failedComponent: 'manifest.unresolvedReferences',
        );
      }
      unresolved.add(UnresolvedReferenceNotice.fromJson(entry));
    }

    final capabilities =
        ((json['requiredRestoreCapabilities'] as List?) ?? const <Object>[])
            .map((e) => e.toString())
            .toList();

    return BackupManifest(
      bundleId: _requireNonEmptyString(json['bundleId'], 'manifest.bundleId'),
      bundleFormatVersion: _requireNonEmptyString(
        json['bundleFormatVersion'],
        'manifest.bundleFormatVersion',
      ),
      backupKind: kind,
      applicationVersion: (json['applicationVersion'] as String?) ?? 'unknown',
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 0,
      createdAtUtcMs: (json['createdAtUtcMs'] as num?)?.toInt() ?? 0,
      sourcePlatform: (json['sourcePlatform'] as String?) ?? 'unknown',
      includedModules: included,
      excludedModules: excluded,
      dependencyPolicy: BackupDependencyPolicy.tryParse(
        json['dependencyPolicy'] as String?,
      ),
      tableRecordCounts: counts,
      totalRecordCount: (json['totalRecordCount'] as num?)?.toInt() ?? 0,
      attachmentCount: (json['attachmentCount'] as num?)?.toInt() ?? 0,
      totalAttachmentBytes:
          (json['totalAttachmentBytes'] as num?)?.toInt() ?? 0,
      isEncrypted: json['isEncrypted'] == true,
      tableHashesSha256: tableHashes,
      attachmentHashesSha256: attachmentHashes,
      payloadSha256: _requireNonEmptyString(
        json['payloadSha256'],
        'manifest.payloadSha256',
      ),
      unresolvedReferences: unresolved,
      requiredRestoreCapabilities: capabilities,
      encryptionInfo: json['encryptionInfo'] as Map<String, dynamic>?,
    );
  }
}

/// Complete decoded and integrity-verified backup bundle.
class BackupBundle {
  const BackupBundle({
    required this.manifest,
    required this.tables,
    required this.attachments,
  });

  final BackupManifest manifest;
  final Map<String, List<Map<String, dynamic>>> tables;
  final List<BackupAttachmentPayload> attachments;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'manifest': manifest.toJson(),
    'tables': tables,
    'attachments': attachments.map((e) => e.toJson()).toList(),
  };
}

/// Verification summary and pre-restore dry-run inspection result.
class BackupVerificationResult {
  const BackupVerificationResult({
    required this.isValid,
    required this.integrityNote,
    this.manifest,
    this.bundle,
    this.errors = const <String>[],
    this.warnings = const <String>[],
    this.existingConflictCount = 0,
    this.newRecordCount = 0,
    this.missingAttachmentsOnDisk = 0,
    this.metadataOnlyAttachments = 0,
  });

  final bool isValid;
  final String integrityNote;
  final BackupManifest? manifest;
  final BackupBundle? bundle;
  final List<String> errors;
  final List<String> warnings;
  final int existingConflictCount;
  final int newRecordCount;
  final int missingAttachmentsOnDisk;
  final int metadataOnlyAttachments;
}

/// Pure-Dart encoder, canonicalizer, and SHA-256 verifier for `alt-backup/v1`.
class BackupBundleCodec {
  const BackupBundleCodec();

  static const String currentBundleFormatVersion = 'alt-backup/v1';
  static const int currentSupportedSchemaVersion = 17;
  static const int maxBundleBytes = 64 * 1024 * 1024; // 64 MiB defensive limit
  static const int maxAttachmentBytes = 25 * 1024 * 1024;

  /// Topological insert order for all 64 user-data relational tables (`notes_fts` is
  /// regenerated deterministically from canonical `notes` records and never
  /// trusted verbatim from external imports; `backup_records` and
  /// `backup_preferences` store local backup bookkeeping and are excluded from
  /// user data snapshots so restores preserve local safety/backup history).
  static const List<String> topologicalTableOrder = <String>[
    // Core taxonomy & recurrence
    'categories',
    'tags',
    'custom_field_definitions',
    'recurrence_rules',
    // Activities & Habits
    'activity_definitions',
    'occurrence_overrides',
    'activity_occurrences',
    'activity_completion_events',
    'activity_corrections',
    'activity_sessions',
    'activity_session_transitions',
    'activity_session_corrections',
    'activity_tags',
    'activity_custom_field_values',
    // Goals & Learning foundations
    'learning_spaces',
    'goals',
    // Learning Center
    'learning_items',
    'learning_relationships',
    'learning_sessions',
    'learning_resources',
    'learning_assessments',
    'flashcard_decks',
    'flashcards',
    'flashcard_review_events',
    'skill_rubric_criteria',
    // Projects & Tasks
    'projects',
    'milestones',
    'tasks',
    'task_dependencies',
    'goal_progress_events',
    'planning_resources',
    'task_completion_events',
    'task_corrections',
    'task_tags',
    // Routines & Focus
    'routine_templates',
    'routine_runs',
    'focus_presets',
    'focus_sessions',
    'focus_segments',
    'focus_corrections',
    'routine_steps',
    'routine_step_runs',
    // Calendar & Reminders
    'calendar_events',
    'reminders',
    'reminder_history_events',
    'calendar_preferences',
    // Notes, Journal & Attachments
    'note_folders',
    'note_collections',
    'notes',
    'note_tags',
    'note_revisions',
    'note_internal_links',
    'journal_entries',
    'attachments',
    'note_links',
    // Preferences, AI/Automation Metadata & Audit History
    'dashboard_preferences',
    'appearance_preferences',
    'saved_analytics_reports',
    'achievement_preferences',
    'ai_preferences',
    'automation_rules',
    'automation_executions',
    'ai_conversations',
    'ai_messages',
    'achievement_unlock_events',
    'change_journal_entries',
    'audit_events',
  ];

  /// Maps every table in [topologicalTableOrder] to its owning module.
  static const Map<String, BackupModuleCategory> tableToModule =
      <String, BackupModuleCategory>{
        'categories': BackupModuleCategory.coreTaxonomy,
        'tags': BackupModuleCategory.coreTaxonomy,
        'custom_field_definitions': BackupModuleCategory.coreTaxonomy,
        'recurrence_rules': BackupModuleCategory.coreTaxonomy,
        'activity_definitions': BackupModuleCategory.activities,
        'occurrence_overrides': BackupModuleCategory.activities,
        'activity_occurrences': BackupModuleCategory.activities,
        'activity_completion_events': BackupModuleCategory.activities,
        'activity_corrections': BackupModuleCategory.activities,
        'activity_sessions': BackupModuleCategory.activities,
        'activity_session_transitions': BackupModuleCategory.activities,
        'activity_session_corrections': BackupModuleCategory.activities,
        'activity_tags': BackupModuleCategory.activities,
        'activity_custom_field_values': BackupModuleCategory.activities,
        'learning_spaces': BackupModuleCategory.learning,
        'learning_items': BackupModuleCategory.learning,
        'learning_relationships': BackupModuleCategory.learning,
        'learning_sessions': BackupModuleCategory.learning,
        'learning_resources': BackupModuleCategory.learning,
        'learning_assessments': BackupModuleCategory.learning,
        'flashcard_decks': BackupModuleCategory.learning,
        'flashcards': BackupModuleCategory.learning,
        'flashcard_review_events': BackupModuleCategory.learning,
        'skill_rubric_criteria': BackupModuleCategory.learning,
        'goals': BackupModuleCategory.goalsAndProjects,
        'projects': BackupModuleCategory.goalsAndProjects,
        'milestones': BackupModuleCategory.goalsAndProjects,
        'tasks': BackupModuleCategory.goalsAndProjects,
        'task_dependencies': BackupModuleCategory.goalsAndProjects,
        'goal_progress_events': BackupModuleCategory.goalsAndProjects,
        'planning_resources': BackupModuleCategory.goalsAndProjects,
        'task_completion_events': BackupModuleCategory.goalsAndProjects,
        'task_corrections': BackupModuleCategory.goalsAndProjects,
        'task_tags': BackupModuleCategory.goalsAndProjects,
        'routine_templates': BackupModuleCategory.focusAndRoutines,
        'routine_runs': BackupModuleCategory.focusAndRoutines,
        'focus_presets': BackupModuleCategory.focusAndRoutines,
        'focus_sessions': BackupModuleCategory.focusAndRoutines,
        'focus_segments': BackupModuleCategory.focusAndRoutines,
        'focus_corrections': BackupModuleCategory.focusAndRoutines,
        'routine_steps': BackupModuleCategory.focusAndRoutines,
        'routine_step_runs': BackupModuleCategory.focusAndRoutines,
        'calendar_events': BackupModuleCategory.calendarAndReminders,
        'reminders': BackupModuleCategory.calendarAndReminders,
        'reminder_history_events': BackupModuleCategory.calendarAndReminders,
        'calendar_preferences': BackupModuleCategory.preferences,
        'dashboard_preferences': BackupModuleCategory.preferences,
        'appearance_preferences': BackupModuleCategory.preferences,
        'saved_analytics_reports': BackupModuleCategory.preferences,
        'achievement_preferences': BackupModuleCategory.preferences,
        'ai_preferences': BackupModuleCategory.aiAndAutomation,
        'automation_rules': BackupModuleCategory.aiAndAutomation,
        'automation_executions': BackupModuleCategory.aiAndAutomation,
        'ai_conversations': BackupModuleCategory.aiAndAutomation,
        'ai_messages': BackupModuleCategory.aiAndAutomation,
        'note_folders': BackupModuleCategory.notesAndJournal,
        'note_collections': BackupModuleCategory.notesAndJournal,
        'notes': BackupModuleCategory.notesAndJournal,
        'note_tags': BackupModuleCategory.notesAndJournal,
        'note_revisions': BackupModuleCategory.notesAndJournal,
        'note_internal_links': BackupModuleCategory.notesAndJournal,
        'journal_entries': BackupModuleCategory.notesAndJournal,
        'note_links': BackupModuleCategory.notesAndJournal,
        'attachments': BackupModuleCategory.attachments,
        'achievement_unlock_events': BackupModuleCategory.auditHistory,
        'change_journal_entries': BackupModuleCategory.auditHistory,
        'audit_events': BackupModuleCategory.auditHistory,
      };

  static final Set<String> allowedTableNames = topologicalTableOrder.toSet();

  /// Encodes selected [rawTables] and [attachments] into a canonical,
  /// SHA-256 verified [BackupBundle].
  ///
  /// When [selectedModules] is a strict subset of [BackupModuleCategory.values],
  /// only rows belonging to selected modules are included; optional cross-module
  /// references targeting excluded modules are checked and explicitly recorded
  /// as [UnresolvedReferenceNotice] entries (never silently pulling excluded
  /// private records like Notes or Journal).
  BackupBundle buildBundle({
    required String bundleId,
    required BackupKind backupKind,
    required String applicationVersion,
    required int schemaVersion,
    required int createdAtUtcMs,
    required String sourcePlatform,
    required Set<BackupModuleCategory> selectedModules,
    required BackupDependencyPolicy dependencyPolicy,
    required Map<String, List<Map<String, dynamic>>> rawTables,
    required List<BackupAttachmentPayload> attachments,
    bool willEncrypt = false,
    Map<String, dynamic>? encryptionInfo,
  }) {
    final includedList = BackupModuleCategory.values
        .where(selectedModules.contains)
        .toList();
    final excludedList = BackupModuleCategory.values
        .where((m) => !selectedModules.contains(m))
        .toList();

    final filteredTables = <String, List<Map<String, dynamic>>>{};
    for (final table in topologicalTableOrder) {
      final owner = tableToModule[table]!;
      if (!selectedModules.contains(owner)) {
        continue;
      }
      final rows = rawTables[table] ?? const <Map<String, dynamic>>[];
      filteredTables[table] = _canonicalizeTableRows(table, rows);
    }

    // Detect and disclose cross-module references pointing outside the selection.
    final unresolved = _detectAndSanitizeCrossModuleRefs(
      filteredTables: filteredTables,
      selectedModules: selectedModules,
      dependencyPolicy: dependencyPolicy,
    );

    if (dependencyPolicy ==
            BackupDependencyPolicy.requireExplicitDependencies &&
        unresolved.isNotEmpty) {
      final targets = unresolved
          .map((e) => e.targetModule.label)
          .toSet()
          .join(', ');
      throw BackupBundleException(
        'Selected modules reference excluded dependencies ($targets). '
        'Include those dependencies or switch policy to disclose unresolved references.',
        failedComponent: 'selective.dependencies',
      );
    }

    final sortedAttachments = List<BackupAttachmentPayload>.from(attachments)
      ..sort((a, b) => a.attachmentId.compareTo(b.attachmentId));

    // Filter out attachment payloads unless Attachments module is selected.
    final includedAttachments =
        selectedModules.contains(BackupModuleCategory.attachments)
        ? sortedAttachments
        : const <BackupAttachmentPayload>[];

    final tableCounts = <String, int>{};
    final tableHashes = <String, String>{};
    var totalRecords = 0;
    for (final entry in filteredTables.entries) {
      tableCounts[entry.key] = entry.value.length;
      totalRecords += entry.value.length;
      tableHashes[entry.key] = _sha256Json(entry.value);
    }

    final attachmentHashes = <String, String>{};
    var totalAttachmentBytes = 0;
    for (final att in includedAttachments) {
      attachmentHashes[att.attachmentId] = att.sha256Hex;
      totalAttachmentBytes += att.sizeBytes;
    }

    final payloadSha256 = _computePayloadDigest(
      tableHashes: tableHashes,
      attachmentHashes: attachmentHashes,
    );

    final manifest = BackupManifest(
      bundleId: bundleId,
      bundleFormatVersion: currentBundleFormatVersion,
      backupKind: backupKind,
      applicationVersion: applicationVersion,
      schemaVersion: schemaVersion,
      createdAtUtcMs: createdAtUtcMs,
      sourcePlatform: sourcePlatform,
      includedModules: includedList,
      excludedModules: excludedList,
      dependencyPolicy: dependencyPolicy,
      tableRecordCounts: tableCounts,
      totalRecordCount: totalRecords,
      attachmentCount: includedAttachments.length,
      totalAttachmentBytes: totalAttachmentBytes,
      isEncrypted: willEncrypt,
      tableHashesSha256: tableHashes,
      attachmentHashesSha256: attachmentHashes,
      payloadSha256: payloadSha256,
      unresolvedReferences: unresolved,
      requiredRestoreCapabilities: <String>[
        'schemaVersion<=$schemaVersion',
        if (willEncrypt) 'aes256gcm',
      ],
      encryptionInfo: encryptionInfo,
    );

    return BackupBundle(
      manifest: manifest,
      tables: filteredTables,
      attachments: includedAttachments,
    );
  }

  /// Decodes and performs strict structural, schema, path-safety, count,
  /// and SHA-256 hash verification of a serialized plaintext JSON bundle.
  ///
  /// Throws [BackupBundleException] on any integrity mismatch or unsafe payload.
  BackupBundle decodeAndVerify(
    String jsonText, {
    int maxSupportedSchemaVersion = currentSupportedSchemaVersion,
  }) {
    final utf8Bytes = utf8.encode(jsonText);
    if (utf8Bytes.length > maxBundleBytes) {
      throw const BackupBundleException(
        'Backup bundle exceeds the 64 MB maximum safety limit.',
        failedComponent: 'bundle.size',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      throw const BackupBundleException(
        'Backup payload is truncated or invalid JSON.',
        failedComponent: 'bundle.json',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const BackupBundleException(
        'Backup payload must be a JSON object.',
        failedComponent: 'bundle.root',
      );
    }

    final rawManifest = decoded['manifest'];
    if (rawManifest is! Map<String, dynamic>) {
      throw const BackupBundleException(
        'Backup payload is missing its manifest section.',
        failedComponent: 'manifest',
      );
    }
    final manifest = BackupManifest.fromJson(rawManifest);

    if (manifest.bundleFormatVersion != currentBundleFormatVersion) {
      throw BackupBundleException(
        'Incompatible backup bundle version "${manifest.bundleFormatVersion}". '
        'Expected "$currentBundleFormatVersion".',
        failedComponent: 'manifest.bundleFormatVersion',
      );
    }
    if (manifest.schemaVersion <= 0 ||
        manifest.schemaVersion > maxSupportedSchemaVersion) {
      throw BackupBundleException(
        'Backup requires schema version v${manifest.schemaVersion}, which is '
        'newer than supported schema v$maxSupportedSchemaVersion.',
        failedComponent: 'manifest.schemaVersion',
      );
    }

    final rawTables = decoded['tables'];
    if (rawTables is! Map<String, dynamic>) {
      throw const BackupBundleException(
        'Backup payload is missing the relational tables section.',
        failedComponent: 'tables',
      );
    }

    // Reject unknown/unexpected tables and check count/hash match per manifest.
    final verifiedTables = <String, List<Map<String, dynamic>>>{};
    var computedTotalRecords = 0;

    for (final entry in rawTables.entries) {
      final tableName = entry.key;
      if (!allowedTableNames.contains(tableName)) {
        throw BackupBundleException(
          'Unexpected table "$tableName" found inside backup payload.',
          failedComponent: 'tables.$tableName',
        );
      }
      if (!manifest.tableRecordCounts.containsKey(tableName) ||
          !manifest.tableHashesSha256.containsKey(tableName)) {
        throw BackupBundleException(
          'Table "$tableName" is present in payload without manifest attestation.',
          failedComponent: 'tables.$tableName',
        );
      }
      final rawList = entry.value;
      if (rawList is! List) {
        throw BackupBundleException(
          'Rows for table "$tableName" are malformed.',
          failedComponent: 'tables.$tableName',
        );
      }
      final rows = <Map<String, dynamic>>[];
      for (final row in rawList) {
        if (row is! Map<String, dynamic>) {
          throw BackupBundleException(
            'Row in table "$tableName" must be a JSON object.',
            failedComponent: 'tables.$tableName',
          );
        }
        rows.add(row);
      }

      final expectedCount = manifest.tableRecordCounts[tableName]!;
      if (rows.length != expectedCount) {
        throw BackupBundleException(
          'Record count mismatch in "$tableName": expected $expectedCount, '
          'found ${rows.length}.',
          failedComponent: 'tables.$tableName',
        );
      }
      final actualHash = _sha256Json(rows);
      final expectedHash = manifest.tableHashesSha256[tableName]!;
      if (actualHash != expectedHash) {
        throw BackupBundleException(
          'SHA-256 verification failed for table "$tableName".',
          failedComponent: 'tables.$tableName',
        );
      }

      verifiedTables[tableName] = rows;
      computedTotalRecords += rows.length;
    }

    // Verify no manifest-declared table is missing.
    for (final declaredTable in manifest.tableRecordCounts.keys) {
      if (!verifiedTables.containsKey(declaredTable)) {
        throw BackupBundleException(
          'Manifest requires table "$declaredTable", but it is missing from bundle.',
          failedComponent: 'tables.$declaredTable',
        );
      }
    }
    if (computedTotalRecords != manifest.totalRecordCount) {
      throw BackupBundleException(
        'Total record count mismatch: manifest declared '
        '${manifest.totalRecordCount}, payload holds $computedTotalRecords.',
        failedComponent: 'manifest.totalRecordCount',
      );
    }

    // Verify attachment payloads (duplicates, missing, traversal, size, hash).
    final rawAttachments = decoded['attachments'];
    if (rawAttachments is! List) {
      throw const BackupBundleException(
        'Backup attachments section must be a JSON list.',
        failedComponent: 'attachments',
      );
    }

    final seenIds = <String>{};
    final verifiedAttachments = <BackupAttachmentPayload>[];
    var totalAttachmentBytes = 0;

    for (final item in rawAttachments) {
      if (item is! Map<String, dynamic>) {
        throw const BackupBundleException(
          'Attachment payload entry must be a JSON object.',
          failedComponent: 'attachments',
        );
      }
      final payload = BackupAttachmentPayload.fromJson(item);
      if (!seenIds.add(payload.attachmentId)) {
        throw BackupBundleException(
          'Duplicate attachment entry "${payload.attachmentId}".',
          failedComponent: 'attachments.${payload.attachmentId}',
        );
      }
      if (payload.sizeBytes < 0 || payload.sizeBytes > maxAttachmentBytes) {
        throw BackupBundleException(
          'Attachment "${payload.attachmentId}" size exceeds allowed bounds.',
          failedComponent: 'attachments.${payload.attachmentId}',
        );
      }
      final expectedHash =
          manifest.attachmentHashesSha256[payload.attachmentId];
      if (expectedHash == null) {
        throw BackupBundleException(
          'Unexpected attachment "${payload.attachmentId}" missing from manifest.',
          failedComponent: 'attachments.${payload.attachmentId}',
        );
      }
      if (payload.sha256Hex != expectedHash) {
        throw BackupBundleException(
          'Attachment hash mismatch for "${payload.attachmentId}".',
          failedComponent: 'attachments.${payload.attachmentId}',
        );
      }
      if (payload.availability == 'embedded') {
        final b64 = payload.contentBase64;
        if (b64 == null || b64.isEmpty) {
          throw BackupBundleException(
            'Embedded attachment "${payload.attachmentId}" has no payload bytes.',
            failedComponent: 'attachments.${payload.attachmentId}',
          );
        }
        final Uint8List bytes;
        try {
          bytes = Uint8List.fromList(base64Decode(b64));
        } catch (_) {
          throw BackupBundleException(
            'Embedded attachment "${payload.attachmentId}" has malformed base64 data.',
            failedComponent: 'attachments.${payload.attachmentId}',
          );
        }
        if (bytes.length != payload.sizeBytes) {
          throw BackupBundleException(
            'Attachment "${payload.attachmentId}" decoded size (${bytes.length}) '
            'does not match declared size (${payload.sizeBytes}).',
            failedComponent: 'attachments.${payload.attachmentId}',
          );
        }
        final byteHash = sha256.convert(bytes).toString();
        if (byteHash != payload.sha256Hex) {
          throw BackupBundleException(
            'Attachment "${payload.attachmentId}" payload bytes failed SHA-256 verification.',
            failedComponent: 'attachments.${payload.attachmentId}',
          );
        }
        try {
          InputValidators.validateAttachmentUpload(
            fileName: payload.safeFileName,
            bytes: bytes,
          );
        } catch (e) {
          throw BackupBundleException(
            'Attachment "${payload.attachmentId}" failed executable/type safety validation: $e',
            failedComponent: 'attachments.${payload.attachmentId}',
          );
        }
      }
      totalAttachmentBytes += payload.sizeBytes;
      verifiedAttachments.add(payload);
    }

    if (verifiedAttachments.length != manifest.attachmentCount) {
      throw BackupBundleException(
        'Attachment count mismatch: manifest declared '
        '${manifest.attachmentCount}, found ${verifiedAttachments.length}.',
        failedComponent: 'manifest.attachmentCount',
      );
    }
    if (totalAttachmentBytes != manifest.totalAttachmentBytes) {
      throw const BackupBundleException(
        'Attachment byte total mismatch.',
        failedComponent: 'manifest.totalAttachmentBytes',
      );
    }
    for (final declaredAtt in manifest.attachmentHashesSha256.keys) {
      if (!seenIds.contains(declaredAtt)) {
        throw BackupBundleException(
          'Manifest declares attachment "$declaredAtt" which is missing from payload.',
          failedComponent: 'attachments.$declaredAtt',
        );
      }
    }

    final actualPayloadDigest = _computePayloadDigest(
      tableHashes: manifest.tableHashesSha256,
      attachmentHashes: manifest.attachmentHashesSha256,
    );
    if (actualPayloadDigest != manifest.payloadSha256) {
      throw const BackupBundleException(
        'Overall payload digest does not match manifest payloadSha256.',
        failedComponent: 'manifest.payloadSha256',
      );
    }

    return BackupBundle(
      manifest: manifest,
      tables: verifiedTables,
      attachments: verifiedAttachments,
    );
  }

  /// Orders rows inside self-referential tables (`categories`, `tasks`,
  /// `note_folders`) so parent rows always appear before child rows when
  /// inserted sequentially under `PRAGMA foreign_keys = ON`.
  static List<Map<String, dynamic>> orderRowsForForeignKeys(
    String tableName,
    List<Map<String, dynamic>> rows,
  ) {
    final parentCol = switch (tableName) {
      'categories' => 'parent_id',
      'tasks' => 'parent_task_id',
      'note_folders' => 'parent_folder_id',
      _ => null,
    };
    if (parentCol == null || rows.length <= 1) {
      return rows;
    }
    final byId = <String, Map<String, dynamic>>{};
    for (final r in rows) {
      final id = r['id']?.toString();
      if (id != null) {
        byId[id] = r;
      }
    }
    final ordered = <Map<String, dynamic>>[];
    final visited = <String>{};
    final visiting = <String>{};

    void visit(Map<String, dynamic> row) {
      final id = row['id']?.toString();
      if (id == null) {
        ordered.add(row);
        return;
      }
      if (visited.contains(id)) {
        return;
      }
      if (visiting.contains(id)) {
        // Guard against unexpected cycle by placing remaining node safely.
        ordered.add(row);
        visited.add(id);
        return;
      }
      visiting.add(id);
      final parentId = row[parentCol]?.toString();
      if (parentId != null && byId.containsKey(parentId)) {
        visit(byId[parentId]!);
      }
      visiting.remove(id);
      visited.add(id);
      ordered.add(row);
    }

    for (final row in rows) {
      visit(row);
    }
    return ordered;
  }

  List<Map<String, dynamic>> _canonicalizeTableRows(
    String tableName,
    List<Map<String, dynamic>> rows,
  ) {
    final copied = rows
        .map((r) => Map<String, dynamic>.from(r))
        .toList(growable: false);
    if (copied.length > 1) {
      copied.sort((a, b) {
        final aId = (a['id'] ?? jsonEncode(a)).toString();
        final bId = (b['id'] ?? jsonEncode(b)).toString();
        return aId.compareTo(bId);
      });
    }
    return orderRowsForForeignKeys(tableName, copied);
  }

  List<UnresolvedReferenceNotice> _detectAndSanitizeCrossModuleRefs({
    required Map<String, List<Map<String, dynamic>>> filteredTables,
    required Set<BackupModuleCategory> selectedModules,
    required BackupDependencyPolicy dependencyPolicy,
  }) {
    final notices = <UnresolvedReferenceNotice>[];
    final checks =
        <({String table, String column, BackupModuleCategory target})>[
          (
            table: 'activity_definitions',
            column: 'category_id',
            target: BackupModuleCategory.coreTaxonomy,
          ),
          (
            table: 'activity_definitions',
            column: 'recurrence_rule_id',
            target: BackupModuleCategory.coreTaxonomy,
          ),
          (
            table: 'learning_items',
            column: 'linked_goal_id',
            target: BackupModuleCategory.goalsAndProjects,
          ),
          (
            table: 'tasks',
            column: 'linked_activity_id',
            target: BackupModuleCategory.activities,
          ),
          (
            table: 'tasks',
            column: 'linked_learning_item_id',
            target: BackupModuleCategory.learning,
          ),
          (
            table: 'focus_sessions',
            column: 'activity_id',
            target: BackupModuleCategory.activities,
          ),
          (
            table: 'focus_sessions',
            column: 'learning_item_id',
            target: BackupModuleCategory.learning,
          ),
          (
            table: 'focus_sessions',
            column: 'task_id',
            target: BackupModuleCategory.goalsAndProjects,
          ),
          (
            table: 'note_links',
            column: 'activity_id',
            target: BackupModuleCategory.activities,
          ),
          (
            table: 'note_links',
            column: 'learning_item_id',
            target: BackupModuleCategory.learning,
          ),
          (
            table: 'note_links',
            column: 'goal_id',
            target: BackupModuleCategory.goalsAndProjects,
          ),
          (
            table: 'note_links',
            column: 'project_id',
            target: BackupModuleCategory.goalsAndProjects,
          ),
          (
            table: 'note_links',
            column: 'task_id',
            target: BackupModuleCategory.goalsAndProjects,
          ),
          (
            table: 'note_links',
            column: 'calendar_event_id',
            target: BackupModuleCategory.calendarAndReminders,
          ),
        ];

    for (final rule in checks) {
      if (selectedModules.contains(rule.target)) {
        continue;
      }
      final rows = filteredTables[rule.table];
      if (rows == null || rows.isEmpty) {
        continue;
      }
      var count = 0;
      for (final row in rows) {
        if (row[rule.column] != null) {
          count++;
          if (dependencyPolicy ==
              BackupDependencyPolicy.preserveWithDisclosure) {
            row[rule.column] = null;
          }
        }
      }
      if (count > 0) {
        notices.add(
          UnresolvedReferenceNotice(
            sourceTable: rule.table,
            sourceColumn: rule.column,
            targetModule: rule.target,
            affectedRows: count,
          ),
        );
      }
    }
    return notices;
  }

  static String _sha256Json(Object value) {
    return sha256.convert(utf8.encode(jsonEncode(value))).toString();
  }

  static String _computePayloadDigest({
    required Map<String, String> tableHashes,
    required Map<String, String> attachmentHashes,
  }) {
    final sortedTables = tableHashes.keys.toList()..sort();
    final sortedAtts = attachmentHashes.keys.toList()..sort();
    final canonical = <String, dynamic>{
      'tables': <String, String>{
        for (final k in sortedTables) k: tableHashes[k]!,
      },
      'attachments': <String, String>{
        for (final k in sortedAtts) k: attachmentHashes[k]!,
      },
    };
    return _sha256Json(canonical);
  }
}

String _requireNonEmptyString(Object? value, String component) {
  if (value is! String || value.trim().isEmpty) {
    throw BackupBundleException(
      'Required field "$component" is missing or empty.',
      failedComponent: component,
    );
  }
  return value;
}

String _validateSafeEntryName(String raw) {
  if (raw.contains('..') ||
      raw.contains('/') ||
      raw.contains('\\') ||
      raw.contains(':') ||
      raw.contains('\u0000')) {
    throw BackupBundleException(
      'Rejected unsafe attachment path "$raw".',
      failedComponent: 'attachments.safeFileName',
    );
  }
  return raw;
}

Map<String, int> _parseIntMap(Object? raw, String component) {
  if (raw is! Map<String, dynamic>) {
    throw BackupBundleException(
      'Manifest map "$component" is missing or invalid.',
      failedComponent: component,
    );
  }
  final result = <String, int>{};
  for (final entry in raw.entries) {
    final val = entry.value;
    if (val is! num) {
      throw BackupBundleException(
        'Invalid numeric count in "$component.${entry.key}".',
        failedComponent: component,
      );
    }
    result[entry.key] = val.toInt();
  }
  return result;
}

Map<String, String> _parseStringMap(Object? raw, String component) {
  if (raw is! Map<String, dynamic>) {
    throw BackupBundleException(
      'Manifest map "$component" is missing or invalid.',
      failedComponent: component,
    );
  }
  final result = <String, String>{};
  for (final entry in raw.entries) {
    final val = entry.value;
    if (val is! String || val.isEmpty) {
      throw BackupBundleException(
        'Invalid hash string in "$component.${entry.key}".',
        failedComponent: component,
      );
    }
    result[entry.key] = val;
  }
  return result;
}
