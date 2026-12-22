import 'dart:io';

import 'package:activity_learning_tracker/application/services/analytics_service.dart';
import 'package:activity_learning_tracker/application/services/backup_recovery_service.dart';
import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/domain/services/analytics_report_codec.dart';
import 'package:activity_learning_tracker/domain/services/csv_portability_codec.dart';
import 'package:activity_learning_tracker/domain/services/ics_codec.dart';
import 'package:activity_learning_tracker/domain/services/note_rich_content_codec.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('SensitiveDataRedactor masks OS user paths, 64-hex keys, and credential pairs', () {
    const fakeKey =
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
    const raw =
        r'Failed reading C:\Users\alice\Documents\secret.altbak '
        'and /home/bob/.config key $fakeKey passphrase=MySecretValue123';
    final redacted = SensitiveDataRedactor.redactText(raw);
    expect(redacted, isNot(contains('alice')));
    expect(redacted, isNot(contains('bob')));
    expect(redacted, isNot(contains(fakeKey)));
    expect(redacted, isNot(contains('MySecretValue123')));
    expect(redacted, contains('<local-user>'));
    expect(redacted, contains('<redacted-hex>'));
    expect(redacted, contains('passphrase=<redacted>'));
  });

  test('CSV injection hardening neutralizes OWASP prefixes & leading whitespace while preserving negative numbers', () {
    expect(CsvPortabilityCodec.escapeCell('=CMD()'), "'=CMD()");
    expect(CsvPortabilityCodec.escapeCell('+1+1'), "'+1+1");
    expect(CsvPortabilityCodec.escapeCell('-CMD|calc'), "'-CMD|calc");
    expect(CsvPortabilityCodec.escapeCell('@SUM(A1)'), "'@SUM(A1)");
    expect(CsvPortabilityCodec.escapeCell('\t=1+1'), "'\t=1+1");
    expect(CsvPortabilityCodec.escapeCell('  =CMD()'), "'  =CMD()");
    // Legitimate negative numbers remain intact for numeric CSV columns.
    expect(CsvPortabilityCodec.escapeCell('-42.5'), '-42.5');

    // AnalyticsReportCodec shares the same injection guard via category breakdowns.
    const catId = '11111111-1111-4111-8111-111111111111';
    const actId = '22222222-2222-4222-8222-222222222222';
    final t = DateTime.utc(2026, 12, 18, 12);
    final report = UnifiedAnalyticsEngine.compute(
      filter: const AnalyticsFilter(preset: AnalyticsDateRangePreset.today),
      today: const LocalDate(2026, 12, 18),
      nowUtc: t,
      displayTimezone: 'UTC',
      activities: [
        ActivityDefinition(
          id: actId,
          title: 'Seed Activity',
          categoryId: catId,
          kind: ActivityKind.oneTime,
          measurement: const MeasurementDefinition(
            kind: MeasurementKind.boolean,
            unit: 'done',
          ),
          lifecycle: LifecycleMetadata.created(t),
        ),
      ],
      occurrences: const [],
      completionEvents: const [],
      activitySessions: const [],
      activityTagIds: const {},
      categories: [
        Category(
          id: catId,
          name: '=HYPERLINK("http://evil")',
          lifecycle: LifecycleMetadata.created(t),
        ),
      ],
      tags: const [],
      learningItems: const [],
      learningSessions: const [],
      learningAssessments: const [],
      goals: const [],
      milestones: const [],
      projects: const [],
      tasks: const [],
      taskCorrections: const [],
      taskTagIds: const {},
      focusSessions: const [],
      routineRuns: const [],
      notes: const [],
      noteFolders: const [],
      noteCollections: const [],
      noteTagIds: const {},
      noteInternalLinks: const [],
      noteEntityLinks: const [],
    );
    final csv = AnalyticsReportCodec.toCsvReport(report);
    expect(csv, isNot(contains(',=HYPERLINK')));
  });

  test('NoteRichContentCodec prevents entity-encoded tag reconstruction and blocks vbscript/javascript links', () {
    final entityAttack = NoteRichContentCodec.sanitizeRichContentToSafeMarkdown(
      '&lt;script&gt;alert(1)&lt;/script&gt; '
      '[bad](vbscript:msgbox(1)) [bad2](  java\nscript:alert(2))',
    );
    expect(entityAttack.toLowerCase(), isNot(contains('<script')));
    expect(entityAttack.toLowerCase(), isNot(contains('vbscript:')));
    expect(entityAttack.toLowerCase(), isNot(contains('javascript:')));
  });

  test('Attachment validator rejects executable extensions and spoofed PE/ELF/Mach-O headers', () {
    expect(
      () => InputValidators.validateAttachmentUpload(
        fileName: 'payload.exe',
        bytes: const [1, 2, 3, 4],
      ),
      throwsA(isA<SecurityValidationException>()),
    );
    expect(
      () => InputValidators.validateAttachmentUpload(
        fileName: 'script.ps1',
        bytes: const [1, 2, 3],
      ),
      throwsA(isA<SecurityValidationException>()),
    );
    // Disguised PE/MZ header named .png must be rejected.
    expect(
      () => InputValidators.validateAttachmentUpload(
        fileName: 'fake_diagram.png',
        bytes: const [0x4D, 0x5A, 0x90, 0x00],
      ),
      throwsA(isA<SecurityValidationException>()),
    );
    // Disguised ELF header named .txt must be rejected.
    expect(
      () => InputValidators.validateAttachmentUpload(
        fileName: 'elf.txt',
        bytes: const [0x7F, 0x45, 0x4C, 0x46, 0x02],
      ),
      throwsA(isA<SecurityValidationException>()),
    );
    // Real PNG header succeeds cleanly.
    InputValidators.validateAttachmentUpload(
      fileName: 'diagram.png',
      bytes: const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
    );
  });

  test('ICS parser reports oversized SUMMARY cleanly in preview without crashing', () {
    final longSummary = 'A' * 600;
    final preview = IcsCodec.parseWithPreview(
      rawIcs:
          'BEGIN:VCALENDAR\nBEGIN:VEVENT\nSUMMARY:$longSummary\nDTSTART:20261218\nEND:VEVENT\nEND:VCALENDAR',
      ids: const UuidV4Generator(),
      defaultTimezone: 'UTC',
      nowUtc: DateTime.utc(2026, 12, 18),
    );
    expect(preview.validEvents, isEmpty);
    expect(preview.hasErrors, isTrue);
    expect(preview.errors.single, contains('exceeds 500 characters'));
  });

  test('NativeBackupFileAdapter & BackupRecoveryService redact OS user paths and enforce VACUUM/read safety', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final tempDir = Directory.systemTemp.createTempSync('alt_sec_p12_');
    addTearDown(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    final conn = await openPlatformDatabase(
      databaseName: 'sec_test_db',
      nativeDirectoryPath: tempDir.path,
    );
    final db = db_schema.AppDatabase(conn.executor);
    addTearDown(db.close);

    const ids = UuidV4Generator();
    final tx = DriftTransactionRunner(db);
    final activityRepo = DriftActivityRepository(db, ids);
    final learningRepo = DriftLearningRepository(db, ids);
    final planningRepo = DriftGoalProjectRepository(db, ids);
    final calendarRepo = DriftCalendarReminderRepository(db, ids);
    final focusRepo = DriftFocusRepository(db, ids);
    final routineRepo = DriftRoutineRepository(db, ids);
    final notesRepo = DriftNoteJournalRepository(db, ids);
    final fileAdapter = NativeBackupFileAdapter(
      baseDirectoryPath: p.join(tempDir.path, 'backups'),
    );
    final attachmentStorage = NativeAttachmentStorageAdapter(
      baseDirectoryPath: p.join(tempDir.path, 'attachments'),
    );

    final service = BackupRecoveryService(
      db: db,
      ids: ids,
      fileAdapter: fileAdapter,
      attachmentStorage: attachmentStorage,
      foundationService: DomainFoundationService(
        tx: tx,
        ids: ids,
        activities: activityRepo,
        learning: learningRepo,
        planning: planningRepo,
      ),
      activityRepo: activityRepo,
      planningRepo: planningRepo,
      calendarService: CalendarReminderService(
        tx: tx,
        ids: ids,
        calendarRepo: calendarRepo,
        activities: activityRepo,
        learning: learningRepo,
        planning: planningRepo,
        focus: focusRepo,
        routines: routineRepo,
        notes: notesRepo,
      ),
      notesService: NotesJournalService(
        tx: tx,
        ids: ids,
        notesRepo: notesRepo,
        activityRepo: activityRepo,
        attachmentStorage: attachmentStorage,
      ),
      analyticsService: AnalyticsService(
        activities: activityRepo,
        learning: learningRepo,
        planning: planningRepo,
        calendarRepo: calendarRepo,
        focusRepo: focusRepo,
        routineRepo: routineRepo,
        notesRepo: notesRepo,
      ),
    );

    // Verify missing path error redacts local OS username if present
    const fakeUserPath = r'C:\Users\SensitivePerson\missing_backup_file.altbak';
    final res = await service.verifyAndPreview(filePath: fakeUserPath);
    expect(res.isValid, isFalse);
    expect(res.errors.single, isNot(contains('SensitivePerson')));

    // Verify NUL in readBackupText path is rejected cleanly
    await expectLater(
      () => fileAdapter.readBackupText('bad\u0000path.altbak'),
      throwsA(isA<FileSystemException>()),
    );

    // Verify NUL in VACUUM INTO path is rejected cleanly
    await expectLater(
      () => createNativePreMigrationBackup(db, File('bad\u0000snap.sqlite')),
      throwsArgumentError,
    );
  });
}
