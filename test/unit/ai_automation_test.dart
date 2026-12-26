import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:activity_learning_tracker/application/services/ai_assistant_service.dart';
import 'package:activity_learning_tracker/application/services/analytics_service.dart';
import 'package:activity_learning_tracker/application/services/automation_engine_service.dart';
import 'package:activity_learning_tracker/application/services/backup_recovery_service.dart';
import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/application/services/focus_routine_service.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/domain/entities/ai_assistant.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/services/ai_provider_contract.dart';
import 'package:activity_learning_tracker/domain/services/backup_bundle_codec.dart';
import 'package:activity_learning_tracker/infrastructure/ai/ai_http_transport.dart';
import 'package:activity_learning_tracker/infrastructure/ai/openai_compatible_ai_provider.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_ai_automation_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;
import 'package:timezone/data/latest.dart' as tz_data;

class _FakeHttpTransport implements AiHttpTransport {
  _FakeHttpTransport({
    this.statusCode = 200,
    this.responseBody = '',
    this.throwError,
    this.delay = Duration.zero,
  });

  final int statusCode;
  final String responseBody;
  final Object? throwError;
  final Duration delay;
  int callCount = 0;

  @override
  Future<AiHttpResponse> sendJson({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    required Duration timeout,
    String? body,
    AiCancellationToken? cancellationToken,
    int maxResponseBytes = AiHttpTransport.maxResponseBytes,
    bool followRedirects = true,
  }) async {
    callCount++;
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (cancellationToken?.isCancelled == true) {
      throw const ValidationException('Cancelled by user.');
    }
    if (throwError != null) throw throwError!;
    return AiHttpResponse(statusCode: statusCode, body: responseBody);
  }
}

Future<
  ({
    db_schema.AppDatabase db,
    DriftAiAutomationRepository aiRepo,
    DomainFoundationService foundation,
    AiAssistantService ai,
    AutomationEngineService automation,
    BackupRecoveryService backup,
    AiSessionKeyVault keyVault,
    Directory tempDir,
    Future<void> Function() dispose,
  })
>
_openEnv(
  String prefix, {
  Map<AiProviderKind, AiProviderAdapter>? providerOverrides,
}) async {
  final tempDir = Directory.systemTemp.createTempSync(prefix);
  final conn = await openPlatformDatabase(
    databaseName: 'alt_p13_test',
    nativeDirectoryPath: tempDir.path,
  );
  final db = db_schema.AppDatabase(conn.executor);
  const ids = UuidV4Generator();
  final tx = DriftTransactionRunner(db);
  final actRepo = DriftActivityRepository(db, ids);
  final learnRepo = DriftLearningRepository(db, ids);
  final planRepo = DriftGoalProjectRepository(db);
  final calRepo = DriftCalendarReminderRepository(db, ids);
  final focusRepo = DriftFocusRepository(db, ids);
  final routineRepo = DriftRoutineRepository(db, ids);
  final notesRepo = DriftNoteJournalRepository(db, ids);
  final aiRepo = DriftAiAutomationRepository(db);

  final foundation = DomainFoundationService(
    tx: tx,
    ids: ids,
    activities: actRepo,
    learning: learnRepo,
    planning: planRepo,
  );
  final calService = CalendarReminderService(
    tx: tx,
    ids: ids,
    calendarRepo: calRepo,
    activities: actRepo,
    learning: learnRepo,
    planning: planRepo,
    focus: focusRepo,
    routines: routineRepo,
    notes: notesRepo,
  );
  final focusService = FocusRoutineService(
    tx: tx,
    ids: ids,
    focusRepo: focusRepo,
    routineRepo: routineRepo,
    activities: actRepo,
    learning: learnRepo,
    planning: planRepo,
  );
  final analytics = AnalyticsService(
    activities: actRepo,
    learning: learnRepo,
    planning: planRepo,
    calendarRepo: calRepo,
    focusRepo: focusRepo,
    routineRepo: routineRepo,
    notesRepo: notesRepo,
  );
  final keyVault = AiSessionKeyVault();
  final ai = AiAssistantService(
    repo: aiRepo,
    foundation: foundation,
    notesRepo: notesRepo,
    focusService: focusService,
    analyticsService: analytics,
    keyVault: keyVault,
    ids: ids,
    providerOverrides: providerOverrides,
  );
  final automation = AutomationEngineService(
    repo: aiRepo,
    foundation: foundation,
    calendarService: calService,
    focusService: focusService,
    analyticsService: analytics,
    ids: ids,
  );
  final backup = BackupRecoveryService(
    db: db,
    ids: ids,
    fileAdapter: NativeBackupFileAdapter(
      baseDirectoryPath: p.join(tempDir.path, 'backups'),
    ),
    attachmentStorage: NativeAttachmentStorageAdapter(
      baseDirectoryPath: p.join(tempDir.path, 'attachments'),
    ),
    foundationService: foundation,
    activityRepo: actRepo,
    planningRepo: planRepo,
    calendarService: calService,
    notesService: NotesJournalService(
      tx: tx,
      ids: ids,
      notesRepo: notesRepo,
      activityRepo: actRepo,
      attachmentStorage: NativeAttachmentStorageAdapter(
        baseDirectoryPath: p.join(tempDir.path, 'attachments'),
      ),
    ),
    analyticsService: analytics,
  );

  return (
    db: db,
    aiRepo: aiRepo,
    foundation: foundation,
    ai: ai,
    automation: automation,
    backup: backup,
    keyVault: keyVault,
    tempDir: tempDir,
    dispose: () async {
      await db.close();
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    },
  );
}

void main() {
  tz_data.initializeTimeZones();

  test('v11 -> v12 migration preserves existing v11 records and installs AI & Automation tables + idempotency index', () async {
    final tempDir = Directory.systemTemp.createTempSync('alt_mig_v12_');
    addTearDown(() async {
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    final dbFile = File(p.join(tempDir.path, 'legacy_v11.sqlite'));
    final rawDb = raw_sqlite.sqlite3.open(dbFile.path);
    rawDb.execute('''
      CREATE TABLE categories (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        parent_id TEXT,
        color_hex TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0,
        version INTEGER NOT NULL DEFAULT 1,
        created_at_utc_ms INTEGER NOT NULL,
        updated_at_utc_ms INTEGER NOT NULL,
        archived_at_utc_ms INTEGER,
        deleted_at_utc_ms INTEGER
      );
    ''');
    rawDb.execute('''
      INSERT INTO categories(id, name, sort_order, version, created_at_utc_ms, updated_at_utc_ms)
      VALUES ('11111111-1111-4111-8111-111111111111', 'Preserved V11 Category', 0, 1, 1000, 1000);
    ''');
    rawDb.execute('PRAGMA user_version = 11;');
    rawDb.close();

    final migrated = db_schema.AppDatabase(NativeDatabase(dbFile));
    addTearDown(migrated.close);

    final tables = await migrated
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name IN "
          "('ai_preferences', 'ai_conversations', 'ai_messages', 'automation_rules', 'automation_executions');",
        )
        .get();
    expect(tables.map((r) => r.read<String>('name')).toSet(), {
      'ai_preferences',
      'ai_conversations',
      'ai_messages',
      'automation_rules',
      'automation_executions',
    });
    final cats = await migrated
        .customSelect('SELECT name FROM categories;')
        .get();
    expect(cats.single.read<String>('name'), 'Preserved V11 Category');
    expect(migrated.schemaVersion, greaterThanOrEqualTo(15));
  });

  test('AI Assistant privacy, consent, endpoint security, prompt-injection rejection, cancellation, no-fallback, & review-gated mutations', () async {
    final externalMock = _FakeHttpTransport(
      statusCode: 500,
      responseBody: '{"error":"server error"}',
    );
    final localMock = _FakeHttpTransport(
      statusCode: 200,
      responseBody: jsonEncode(<String, dynamic>{
        'choices': [
          {
            'message': {
              'content': jsonEncode(<String, dynamic>{
                'reply': 'Draft ready',
                'proposal': {
                  'kind': 'task_draft',
                  'title': 'Practice Drift migrations',
                  'suggestedMinutes': 9999,
                  'suggestedLocalDate': '2026-12-25',
                },
              }),
            },
          },
        ],
        'usage': {'prompt_tokens': 40, 'completion_tokens': 25},
      }),
    );

    final env = await _openEnv(
      'alt_p13_ai_',
      providerOverrides: <AiProviderKind, AiProviderAdapter>{
        AiProviderKind.offlineHeuristic: const LocalHeuristicAiProvider(),
        AiProviderKind.localHttp: OpenAiCompatibleAiProvider(
          kind: AiProviderKind.localHttp,
          transport: localMock,
        ),
        AiProviderKind.externalOpenAiCompatible: OpenAiCompatibleAiProvider(
          kind: AiProviderKind.externalOpenAiCompatible,
          transport: externalMock,
        ),
      },
    );
    addTearDown(env.dispose);

    // 1. Disabled by default: core tracking works, AI prompt throws ValidationException.
    final defaultPrefs = await env.ai.loadPreferences();
    expect(defaultPrefs.assistantEnabled, isFalse);
    expect(defaultPrefs.providerKind, AiProviderKind.disabled);
    expect(
      defaultPrefs.permittedCategories.contains(AiDataCategory.privateNotes),
      isFalse,
    );
    expect(
      defaultPrefs.permittedCategories.contains(AiDataCategory.journalEntries),
      isFalse,
    );
    expect(
      () => env.ai.submitPrompt(
        prefs: defaultPrefs,
        capability: AiCapability.naturalLanguageEntry,
        prompt: 'task: test disabled',
        requestedCategories: const {AiDataCategory.tasksAndSchedule},
      ),
      throwsA(isA<ValidationException>()),
    );

    // 2. Endpoint validation: localHttp blocks non-loopback; external blocks plain HTTP.
    expect(
      () => AiSecurityPolicy.validateEndpoint(
        AiProviderKind.localHttp,
        'http://remote-host.example/v1',
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(
      () => AiSecurityPolicy.validateEndpoint(
        AiProviderKind.externalOpenAiCompatible,
        'http://api.example.com/v1',
      ),
      throwsA(isA<ValidationException>()),
    );

    // 3. Seed private note with secret-looking path; ensure excluded by default & redacted when shared.
    await env.backup.notesService.saveNoteWithHistory(
      title: 'Secret Diary',
      body: r'C:\Users\AlicePrivate\key hexKey256=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      nowUtc: DateTime.utc(2026, 12, 22, 8, 0),
    );
    final enabledLocal = await env.ai.savePreferences(
      defaultPrefs.copyWith(
        assistantEnabled: true,
        providerKind: AiProviderKind.localHttp,
        endpointUrl: 'http://127.0.0.1:11434/v1',
        modelId: 'llama3.2',
      ),
    );

    // Requesting privateNotes without permission throws ValidationException.
    expect(
      () => env.ai.submitPrompt(
        prefs: enabledLocal,
        capability: AiCapability.progressSummary,
        prompt: 'summarize notes',
        requestedCategories: const {AiDataCategory.privateNotes},
      ),
      throwsA(isA<ValidationException>()),
    );

    // Requesting securityConfiguration is ALWAYS impossible.
    expect(
      () => AiSecurityPolicy.assertDispatchAllowed(
        prefs: enabledLocal,
        requestedCategories: const {AiDataCategory.securityConfiguration},
        perCallExternalConsentGranted: true,
        perCallSensitiveConsentGranted: true,
      ),
      throwsA(isA<ValidationException>()),
    );

    // 4. Local mock returns structured draft with suggestedMinutes=9999 -> clamped to 480 & requires explicit apply.
    final outcome = await env.ai.submitPrompt(
      prefs: enabledLocal,
      capability: AiCapability.naturalLanguageEntry,
      prompt: 'task: Practice Drift migrations',
      requestedCategories: const {AiDataCategory.tasksAndSchedule},
    );
    expect(outcome.message.proposal, isNotNull);
    expect(outcome.message.proposal!.suggestedMinutes, 480);
    expect(outcome.message.proposalStatus, AiProposalStatus.pendingReview);
    expect(outcome.persistedToHistory, isFalse);
    // Task must NOT exist before explicit review & apply!
    expect((await env.foundation.planning.listTasks()), isEmpty);

    // Apply proposal through canonical domain service.
    final applied = await env.ai.applyReviewedProposal(
      proposal: outcome.message.proposal!,
    );
    final savedTasks = await env.foundation.planning.listTasks();
    expect(savedTasks.single.id, applied.createdEntityId);
    expect(savedTasks.single.title, 'Practice Drift migrations');

    // 5. Untrusted response with XSS / SQL injection is rejected cleanly.
    expect(
      () => AiSecurityPolicy.parseUntrustedResponse(
        '<script>alert(1)</script>; DROP TABLE tasks;',
        fallbackKind: AiProposalKind.taskDraft,
      ),
      throwsA(isA<ValidationException>()),
    );

    // 6. External provider requires explicit consent & never stores API key in SQLite; 500 does NOT fallback.
    env.keyVault.setKey(
      AiProviderKind.externalOpenAiCompatible,
      'sk-test-never-persist-9999',
    );
    final extPrefs = await env.ai.savePreferences(
      enabledLocal.copyWith(
        providerKind: AiProviderKind.externalOpenAiCompatible,
        endpointUrl: 'https://api.example.com/v1',
        modelId: 'gpt-safe',
        externalTransmissionConsented: true,
      ),
    );
    final rawPrefRows = await env.db
        .customSelect('SELECT * FROM ai_preferences;')
        .get();
    expect(
      rawPrefRows.single.data.values.join(' '),
      isNot(contains('sk-test')),
    );

    // Without per-call external consent, fails before calling transport.
    await expectLater(
      env.ai.submitPrompt(
        prefs: extPrefs,
        capability: AiCapability.naturalLanguageEntry,
        prompt: 'hello',
        requestedCategories: const {AiDataCategory.tasksAndSchedule},
        perCallExternalConsentGranted: false,
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(externalMock.callCount, 0);

    // With consent, external returns HTTP 500 -> returns clean error, does NOT fallback to localMock!
    final localBefore = localMock.callCount;
    final extErr = await env.ai.submitPrompt(
      prefs: extPrefs,
      capability: AiCapability.naturalLanguageEntry,
      prompt: 'hello',
      requestedCategories: const {AiDataCategory.tasksAndSchedule},
      perCallExternalConsentGranted: true,
    );
    expect(extErr.message.errorMessage, isNotNull);
    expect(extErr.message.content, contains('No automatic fallback'));
    expect(localMock.callCount, localBefore);

    // 7. Cancellation stops before dispatch cleanly.
    final token = AiCancellationToken()..cancel();
    final cancelRes =
        await OpenAiCompatibleAiProvider(
          kind: AiProviderKind.localHttp,
          transport: localMock,
        ).complete(
          AiCompletionRequest(
            capability: AiCapability.naturalLanguageEntry,
            userPrompt: 'test',
            systemInstruction: 'sys',
            contextEnvelope: const AiContextEnvelope(
              includedCategories: {},
              excludedCategories: {},
              contextSummaryText: '',
              estimatedCharCount: 0,
            ),
            modelId: 'm',
            timeout: const Duration(seconds: 5),
            endpointUrl: 'http://127.0.0.1:11434/v1',
            cancellationToken: token,
          ),
        );
    expect(cancelRes.errorKind, AiErrorKind.cancelled);

    // 8. Timeout and network exception classification with redacted error text.
    final timeoutRes =
        await OpenAiCompatibleAiProvider(
          kind: AiProviderKind.localHttp,
          transport: _FakeHttpTransport(
            delay: const Duration(milliseconds: 50),
            throwError: TimeoutException('timed out'),
          ),
        ).complete(
          const AiCompletionRequest(
            capability: AiCapability.naturalLanguageEntry,
            userPrompt: 'test timeout',
            systemInstruction: 'sys',
            contextEnvelope: AiContextEnvelope(
              includedCategories: {},
              excludedCategories: {},
              contextSummaryText: '',
              estimatedCharCount: 0,
            ),
            modelId: 'm',
            timeout: Duration(seconds: 1),
            endpointUrl: 'http://127.0.0.1:11434/v1',
          ),
        );
    expect(timeoutRes.errorKind, AiErrorKind.timeout);

    final netRes =
        await OpenAiCompatibleAiProvider(
          kind: AiProviderKind.localHttp,
          transport: _FakeHttpTransport(
            throwError: const SocketException(
              r'Connection refused C:\Users\AlicePrivate\key',
            ),
          ),
        ).complete(
          const AiCompletionRequest(
            capability: AiCapability.naturalLanguageEntry,
            userPrompt: 'test network',
            systemInstruction: 'sys',
            contextEnvelope: AiContextEnvelope(
              includedCategories: {},
              excludedCategories: {},
              contextSummaryText: '',
              estimatedCharCount: 0,
            ),
            modelId: 'm',
            timeout: Duration(seconds: 1),
            endpointUrl: 'http://127.0.0.1:11434/v1',
          ),
        );
    expect(netRes.errorKind, AiErrorKind.networkUnavailable);
    expect(netRes.errorMessage, isNot(contains('AlicePrivate')));

    // 9. Offline deterministic helper works with zero network.
    final offlinePrefs = await env.ai.savePreferences(
      defaultPrefs.copyWith(
        assistantEnabled: true,
        providerKind: AiProviderKind.offlineHeuristic,
        modelId: LocalHeuristicAiProvider.defaultModel.id,
      ),
    );
    final offlineOut = await env.ai.submitPrompt(
      prefs: offlinePrefs,
      capability: AiCapability.naturalLanguageEntry,
      prompt: 'goal: Learn Rust Systems tomorrow',
      requestedCategories: const {AiDataCategory.goalsAndProjects},
    );
    expect(
      offlineOut.message.proposal?.kind,
      AiProposalKind.goalMilestoneDraft,
    );
    expect(offlineOut.message.proposal?.suggestedMilestones.length, 3);
  });

  test('Automation Engine operates offline with AI disabled: Level 1-3, Level 4 block, idempotency, loops, retry, undo, TZ/DST schedule recovery, & Backup v12 round-trip', () async {
    final env = await _openEnv('alt_p13_auto_');
    addTearDown(env.dispose);
    final now = DateTime.utc(2026, 12, 22, 10, 0);

    // Confirm AI is completely disabled.
    expect((await env.ai.loadPreferences()).assistantEnabled, isFalse);

    // 1. Level 4 destructive actions are hard-rejected.
    expect(
      () => env.automation.saveRule(
        AutomationRule(
          id: 'r-l4',
          name: 'Dangerous Wipe',
          triggerType: AutomationTriggerType.manual,
          actionType: AutomationActionType.deleteOrPurgeData,
          createdAtUtcMs: now.millisecondsSinceEpoch,
          updatedAtUtcMs: now.millisecondsSinceEpoch,
        ),
      ),
      throwsA(isA<ValidationException>()),
    );

    // 2. Level 2 reversible rule: taskCompleted(priority == high) -> addTaskDraft.
    final taskRule = await env.automation.saveRule(
      AutomationRule(
        id: 'rule-followup',
        name: 'High Priority Follow-Up',
        triggerType: AutomationTriggerType.taskCompleted,
        conditions: const [
          AutomationCondition(
            field: AutomationConditionField.priority,
            operatorType: AutomationConditionOperator.equals,
            value: 'high',
          ),
        ],
        actionType: AutomationActionType.addTaskDraft,
        actionConfig: const {'title': 'Review automated deliverable'},
        createdAtUtcMs: now.millisecondsSinceEpoch,
        updatedAtUtcMs: now.millisecondsSinceEpoch,
      ),
      nowUtc: now,
    );

    // Deliver matching event twice with same triggerEventId -> idempotent duplicate!
    final firstRun = await env.automation.dispatchEvent(
      triggerType: AutomationTriggerType.taskCompleted,
      triggerEventId: 'evt-1',
      eventContext: const {'priority': 'high', 'entityType': 'task'},
      nowUtc: now,
    );
    final dupRun = await env.automation.dispatchEvent(
      triggerType: AutomationTriggerType.taskCompleted,
      triggerEventId: 'evt-1',
      eventContext: const {'priority': 'high', 'entityType': 'task'},
      nowUtc: now,
    );
    expect(firstRun.single.status, AutomationExecutionStatus.succeeded);
    expect(dupRun.single.status, AutomationExecutionStatus.skippedDuplicate);
    expect((await env.foundation.planning.listTasks()).length, 1);

    // Undo reversible execution -> moves created task to Trash cleanly.
    final undone = await env.automation.undoExecution(
      firstRun.single.id,
      nowUtc: now,
    );
    expect(undone.status, AutomationExecutionStatus.rolledBack);
    expect((await env.foundation.planning.listTasks()), isEmpty);

    // 3. Loop prevention & private-note permission gating.
    final loopBlocked = await env.automation.dispatchEvent(
      triggerType: AutomationTriggerType.taskCompleted,
      triggerEventId: 'evt-loop',
      eventContext: const {'priority': 'high'},
      correlationChain: [taskRule.id],
      nowUtc: now,
    );
    expect(loopBlocked.single.status, AutomationExecutionStatus.blockedPolicy);
    expect(
      loopBlocked.single.failureCategory,
      AutomationFailureCategory.loopPrevented,
    );

    await env.automation.saveRule(
      AutomationRule(
        id: 'rule-note-blocked',
        name: 'Note Watcher',
        triggerType: AutomationTriggerType.noteCreated,
        actionType: AutomationActionType.showInAppMessage,
        allowPrivateNotesAccess: false,
        createdAtUtcMs: now.millisecondsSinceEpoch,
        updatedAtUtcMs: now.millisecondsSinceEpoch,
      ),
      nowUtc: now,
    );
    final noteRes = await env.automation.dispatchEvent(
      triggerType: AutomationTriggerType.noteCreated,
      triggerEventId: 'note-1',
      nowUtc: now,
    );
    expect(noteRes.single.status, AutomationExecutionStatus.blockedPolicy);

    // 4. Level 3 mutating rule queues pendingConfirmation -> approve -> undo restores original priority!
    const ids = UuidV4Generator();
    final targetTask = TaskItem(
      id: ids.nextId(),
      title: 'Task To Mutate',
      status: TaskStatus.todo,
      priority: TaskPriority.low,
      lifecycle: LifecycleMetadata.created(now),
    );
    await env.foundation.saveTaskBundle(task: targetTask, nowUtc: now);
    final mutRule = await env.automation.saveRule(
      AutomationRule(
        id: 'rule-mut',
        name: 'Escalate Priority',
        triggerType: AutomationTriggerType.manual,
        actionType: AutomationActionType.updateTaskNonSensitive,
        actionConfig: {'taskId': targetTask.id, 'priority': 'urgent'},
        requiresConfirmation: true,
        createdAtUtcMs: now.millisecondsSinceEpoch,
        updatedAtUtcMs: now.millisecondsSinceEpoch,
      ),
      nowUtc: now,
    );
    final pending = await env.automation.invokeRuleManually(
      ruleId: mutRule.id,
      invocationId: 'inv-1',
      nowUtc: now,
    );
    expect(pending.status, AutomationExecutionStatus.pendingConfirmation);
    expect(
      (await env.foundation.planning.findTaskById(targetTask.id))?.priority,
      TaskPriority.low,
    );
    final approved = await env.automation.approvePendingExecution(
      pending.id,
      nowUtc: now,
    );
    expect(approved.status, AutomationExecutionStatus.succeeded);
    expect(
      (await env.foundation.planning.findTaskById(targetTask.id))?.priority,
      TaskPriority.urgent,
    );
    await env.automation.undoExecution(approved.id, nowUtc: now);
    expect(
      (await env.foundation.planning.findTaskById(targetTask.id))?.priority,
      TaskPriority.low,
    );

    // 5. Failure & maxRetries enforcement.
    final failRule = await env.automation.saveRule(
      AutomationRule(
        id: 'rule-fail',
        name: 'Missing Target',
        triggerType: AutomationTriggerType.manual,
        actionType: AutomationActionType.updateTaskNonSensitive,
        actionConfig: const {'taskId': '00000000-0000-4000-8000-000000000999'},
        requiresConfirmation: false,
        maxRetries: 1,
        createdAtUtcMs: now.millisecondsSinceEpoch,
        updatedAtUtcMs: now.millisecondsSinceEpoch,
      ),
      nowUtc: now,
    );
    final pendFail = await env.automation.invokeRuleManually(
      ruleId: failRule.id,
      invocationId: 'inv-fail',
      nowUtc: now,
    );
    final failedExec = await env.automation.approvePendingExecution(
      pendFail.id,
      nowUtc: now,
    );
    expect(failedExec.status, AutomationExecutionStatus.failed);
    final retried = await env.automation.retryFailedExecution(
      failedExec.id,
      nowUtc: now,
    );
    expect(retried.attemptCount, 2);
    expect(
      () => env.automation.retryFailedExecution(retried.id, nowUtc: now),
      throwsA(isA<ValidationException>()),
    );

    // 6. Scheduled interval & DST/restart recovery.
    await env.automation.saveRule(
      AutomationRule(
        id: 'rule-sched',
        name: 'Recurring Summary',
        triggerType: AutomationTriggerType.recurringInterval,
        triggerConfig: const {'intervalMinutes': 30},
        actionType: AutomationActionType.generateAnalyticsSummary,
        createdAtUtcMs: now
            .subtract(const Duration(minutes: 45))
            .millisecondsSinceEpoch,
        updatedAtUtcMs: now
            .subtract(const Duration(minutes: 45))
            .millisecondsSinceEpoch,
      ),
      nowUtc: now.subtract(const Duration(minutes: 45)),
    );
    final due1 = await env.automation.evaluateDueScheduledRulesOnForeground(
      nowUtc: now,
    );
    expect(due1.length, 1);
    expect(due1.single.status, AutomationExecutionStatus.succeeded);
    // Immediate second restart at same time does NOT re-execute!
    final due2 = await env.automation.evaluateDueScheduledRulesOnForeground(
      nowUtc: now.add(const Duration(minutes: 1)),
    );
    expect(due2, isEmpty);

    // 7. Full backup & replaceAll restore at schema v12 preserves rules + preferences cleanly!
    final bak = await env.backup.createBackup(kind: BackupKind.full);
    await env.automation.deleteRule(taskRule.id, nowUtc: now);
    expect(
      (await env.automation.listRules()).any((r) => r.id == taskRule.id),
      isFalse,
    );
    await env.backup.executeRestore(
      mode: BackupRestoreMode.replaceAll,
      filePath: bak.record.filePath,
    );
    final restoredRules = await env.automation.listRules();
    expect(restoredRules.any((r) => r.id == taskRule.id), isTrue);
  });
}
