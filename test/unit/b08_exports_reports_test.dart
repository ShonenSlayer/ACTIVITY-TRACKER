@TestOn('vm')
library;

import 'dart:convert';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/domain/services/analytics_report_codec.dart';
import 'package:activity_learning_tracker/domain/services/document_export_codec.dart';
import 'package:activity_learning_tracker/domain/services/note_rich_content_codec.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_preferences_repository.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('B08 DocumentExportCodec generates valid multi-page PDF 1.4 and formula-safe OOXML XLSX', () {
    final lines = [for (var i = 1; i <= 95; i++) 'Metric row #$i: value=$i'];
    final pdf = DocumentExportCodec.generatePdfBytes(
      title: 'Test Report (Parens) & \\ Slash',
      subtitle: 'Offline Verification',
      lines: lines,
      generatedAtUtc: DateTime.utc(2026, 12, 26, 10, 0),
    );
    final pdfAscii = latin1.decode(pdf);
    expect(pdfAscii.startsWith('%PDF-1.4\n'), isTrue);
    expect(pdfAscii.contains('/Type /Catalog'), isTrue);
    expect(pdfAscii.contains('Page 1 of 3'), isTrue);
    expect(pdfAscii.contains('Page 3 of 3'), isTrue);
    expect(pdfAscii.contains('xref\n'), isTrue);
    expect(pdfAscii.endsWith('%%EOF\n'), isTrue);

    final xlsx = DocumentExportCodec.generateXlsxBytes(
      sheetName: 'Report:Test/2026',
      headers: ['Title', 'FormulaInjection', 'Count'],
      rows: [
        ['Alpha', '=cmd|calc', 42],
        ['Beta', '+1+1', 7.5],
        ['Gamma', '@SUM(A1:A2)', 0],
      ],
    );
    expect(xlsx.length, greaterThan(200));
    expect(xlsx[0], equals(0x50));
    expect(xlsx[1], equals(0x4B));
    expect(xlsx[2], equals(0x03));
    expect(xlsx[3], equals(0x04));

    final xlsxRaw = utf8.decode(xlsx, allowMalformed: true);
    expect(xlsxRaw.contains('[Content_Types].xml'), isTrue);
    expect(xlsxRaw.contains('xl/worksheets/sheet1.xml'), isTrue);
    expect(xlsxRaw.contains('&apos;=cmd|calc'), isTrue);
    expect(xlsxRaw.contains('&apos;+1+1'), isTrue);
    expect(xlsxRaw.contains('&apos;@SUM(A1:A2)'), isTrue);
    expect(xlsxRaw.contains('<c r="C2" t="n"><v>42</v></c>'), isTrue);
  });

  test('B08 Analytics PDF/XLSX & Note PDF export preserve data boundaries & SavedAnalyticsReports persists', () async {
    final db = db_schema.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    const ids = UuidV4Generator();
    final nowUtc = DateTime.utc(2026, 12, 26, 12, 0);

    final note = Note(
      id: 'n_b08_1',
      title: 'B08 Secret Note Title',
      body: 'PRIVATE_BODY_DO_NOT_LEAK <script>alert(1)</script> Clean text',
      contentFormat: NoteContentFormat.markdown,
      isJournalEntry: true,
      journalDate: const LocalDate(2026, 12, 26),
      lifecycle: LifecycleMetadata.created(nowUtc),
    );
    await DriftNoteJournalRepository(db, ids).saveNote(note);

    final analyticsService = createAnalyticsService(db);
    final report = await analyticsService.computeReport(
      filter: const AnalyticsFilter(preset: AnalyticsDateRangePreset.thisWeek),
      today: const LocalDate(2026, 12, 26),
      nowUtc: nowUtc,
      displayTimezone: 'UTC',
    );

    final reportPdf = AnalyticsReportCodec.toPdfBytes(report);
    final reportXlsx = AnalyticsReportCodec.toXlsxBytes(report);
    final reportPdfStr = latin1.decode(reportPdf);
    expect(reportPdfStr.startsWith('%PDF-1.4\n'), isTrue);
    expect(reportPdfStr.contains('PRIVATE_BODY_DO_NOT_LEAK'), isFalse);
    expect(
      utf8
          .decode(reportXlsx, allowMalformed: true)
          .contains('PRIVATE_BODY_DO_NOT_LEAK'),
      isFalse,
    );

    final notePdf = NoteRichContentCodec.toPdfBytes(notes: [note]);
    final notePdfStr = latin1.decode(notePdf);
    expect(notePdfStr.startsWith('%PDF-1.4\n'), isTrue);
    expect(notePdfStr.contains('B08 Secret Note Title'), isTrue);
    expect(notePdfStr.contains('Clean text'), isTrue);
    expect(notePdfStr.contains('<script>'), isFalse);

    await db
        .into(db.savedAnalyticsReports)
        .insert(
          db_schema.SavedAnalyticsReportsCompanion.insert(
            id: 'rep_1',
            name: 'Weekly Focus',
            periodKind: const Value('thisWeek'),
            moduleFilter: const Value('focusRoutines'),
            metricsJson: const Value('{"focusOnly":true}'),
            createdAtUtcMs: nowUtc.millisecondsSinceEpoch,
            updatedAtUtcMs: nowUtc.millisecondsSinceEpoch,
          ),
        );
    final loadedReports = await db.select(db.savedAnalyticsReports).get();
    expect(loadedReports.length, equals(1));
    expect(loadedReports.first.name, equals('Weekly Focus'));

    final prefRepo = DriftPreferencesRepository(db);
    await prefRepo.saveDashboardLayout(
      widgetOrder: const ['dailyOverview', 'quickActions'],
      hiddenWidgetIds: const {'habitStreaks'},
      wideWidgetIds: const {'dailyOverview'},
      widgetSizes: const {'dailyOverview': 'wide', 'quickActions': 'compact'},
      showSamplePreview: false,
      nowUtc: nowUtc,
    );
    final loadedPrefs = await prefRepo.loadDashboardPreferences();
    expect(loadedPrefs, isNotNull);
    expect(loadedPrefs!.widgetSizes['dailyOverview'], equals('wide'));
    expect(loadedPrefs.widgetSizes['quickActions'], equals('compact'));
    expect(loadedPrefs.hiddenWidgetIds, contains('habitStreaks'));
  });
}
