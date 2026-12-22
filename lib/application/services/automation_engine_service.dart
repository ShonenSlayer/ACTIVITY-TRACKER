import 'dart:async';
import 'dart:convert';

import 'package:activity_learning_tracker/application/services/analytics_service.dart';
import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/application/services/focus_routine_service.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_ai_automation_repository.dart';

/// Informational message emitted cleanly by Level 1/2 automation rules for UI visibility.
final class AutomationInAppNotice {
  const AutomationInAppNotice({
    required this.id,
    required this.ruleId,
    required this.ruleName,
    required this.message,
    required this.createdAtUtcMs,
  });

  final String id;
  final String ruleId;
  final String ruleName;
  final String message;
  final int createdAtUtcMs;
}

/// Deterministic, AI-independent local automation engine.
/// Supports typed triggers, condition checks, risk levels (1-3; Level 4 always blocked),
/// idempotent execution keys, loop prevention, restart recovery, and undo support.
final class AutomationEngineService {
  AutomationEngineService({
    required this.repo,
    required this.foundation,
    required this.calendarService,
    required this.focusService,
    required this.analyticsService,
    this.ids = const UuidV4Generator(),
  });

  final DriftAiAutomationRepository repo;
  final DomainFoundationService foundation;
  final CalendarReminderService calendarService;
  final FocusRoutineService focusService;
  final AnalyticsService analyticsService;
  final IdGenerator ids;

  final List<AutomationInAppNotice> _inAppNotices = <AutomationInAppNotice>[];

  List<AutomationInAppNotice> get inAppNotices =>
      List<AutomationInAppNotice>.unmodifiable(_inAppNotices);

  void dismissInAppNotice(String id) {
    _inAppNotices.removeWhere((n) => n.id == id);
  }

  Future<List<AutomationRule>> listRules() => repo.listRules();

  Future<List<AutomationExecutionRecord>> listExecutions({
    String? ruleId,
    int limit = 80,
  }) => repo.listExecutions(ruleId: ruleId, limit: limit);

  Future<AutomationRule> saveRule(
    AutomationRule draft, {
    DateTime? nowUtc,
  }) async {
    AutomationPolicy.validateRule(draft);
    final effectiveUtc = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    final nowMs = effectiveUtc.millisecondsSinceEpoch;
    final prefs = await calendarService.calendarRepo.loadPreferences();
    final existing = await repo.getRule(draft.id);
    final nextVersion = existing == null
        ? draft.ruleVersion
        : existing.ruleVersion + 1;
    final updated = draft.copyWith(
      ruleVersion: nextVersion,
      updatedAtUtcMs: nowMs,
      nextScheduledUtcMs: draft.triggerType.isScheduledTrigger
          ? AutomationPolicy.computeNextScheduledUtc(
              rule: draft,
              afterUtcMs: nowMs,
              timezoneId: prefs.preferredTimezone,
            )
          : null,
      clearNextScheduled: !draft.triggerType.isScheduledTrigger,
    );
    await repo.saveRule(updated);
    return updated;
  }

  Future<AutomationRule> duplicateRule(
    AutomationRule source, {
    DateTime? nowUtc,
  }) {
    final nowMs = (nowUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    final copy = AutomationRule(
      id: ids.nextId(),
      name: '${source.name} (Copy)',
      description: source.description,
      enabled: false,
      triggerType: source.triggerType,
      triggerConfig: Map<String, dynamic>.of(source.triggerConfig),
      conditions: List<AutomationCondition>.of(source.conditions),
      actionType: source.actionType,
      actionConfig: Map<String, dynamic>.of(source.actionConfig),
      requiresConfirmation: source.requiresConfirmation,
      allowPrivateNotesAccess: false,
      maxExecutionsPerHour: source.maxExecutionsPerHour,
      maxRetries: source.maxRetries,
      retryBackoffSeconds: source.retryBackoffSeconds,
      createdAtUtcMs: nowMs,
      updatedAtUtcMs: nowMs,
    );
    return saveRule(copy, nowUtc: nowUtc);
  }

  Future<void> setRuleEnabled(
    String ruleId,
    bool enabled, {
    DateTime? nowUtc,
  }) async {
    final rule = await repo.getRule(ruleId);
    if (rule == null) return;
    final nowMs = (nowUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    final prefs = await calendarService.calendarRepo.loadPreferences();
    final updated = rule.copyWith(
      enabled: enabled,
      clearPause: enabled,
      updatedAtUtcMs: nowMs,
      nextScheduledUtcMs: enabled && rule.triggerType.isScheduledTrigger
          ? AutomationPolicy.computeNextScheduledUtc(
              rule: rule.copyWith(enabled: enabled),
              afterUtcMs: nowMs,
              timezoneId: prefs.preferredTimezone,
            )
          : null,
      clearNextScheduled: !enabled || !rule.triggerType.isScheduledTrigger,
    );
    await repo.saveRule(updated);
  }

  Future<void> pauseRuleUntil(
    String ruleId,
    DateTime pausedUntilUtc, {
    DateTime? nowUtc,
  }) async {
    final rule = await repo.getRule(ruleId);
    if (rule == null) return;
    final nowMs = (nowUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    await repo.saveRule(
      rule.copyWith(
        pausedUntilUtcMs: pausedUntilUtc.toUtc().millisecondsSinceEpoch,
        updatedAtUtcMs: nowMs,
      ),
    );
  }

  Future<void> deleteRule(String ruleId, {DateTime? nowUtc}) async {
    final nowMs = (nowUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    await repo.softDeleteRule(ruleId, nowUtcMs: nowMs);
  }

  /// Non-mutating dry-run test preview evaluating rule policy and conditions.
  Future<({bool wouldMatch, String previewSummary})> dryRunRule(
    AutomationRule rule, {
    Map<String, dynamic> sampleContext = const {},
    DateTime? nowUtc,
  }) async {
    try {
      AutomationPolicy.validateRule(rule);
    } catch (e) {
      return (wouldMatch: false, previewSummary: 'Blocked: ${e.toString()}');
    }
    final now = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    final prefs = await calendarService.calendarRepo.loadPreferences();
    final matched = AutomationPolicy.evaluateConditions(
      rule,
      sampleContext,
      nowUtcMs: now.millisecondsSinceEpoch,
      timezoneId: prefs.preferredTimezone,
    );
    if (!matched) {
      return (
        wouldMatch: false,
        previewSummary:
            'Conditions did not match test context. No actions would execute.',
      );
    }
    final confirmNote =
        rule.requiresConfirmation ||
            rule.riskLevel == AutomationRiskLevel.level3Mutating
        ? 'Requires explicit confirmation before applying.'
        : 'Would run automatically (${rule.riskLevel.label}).';
    return (
      wouldMatch: true,
      previewSummary:
          'Conditions matched -> ${rule.actionType.label}. $confirmNote',
    );
  }

  /// Dispatches a domain event deterministically across matching enabled rules.
  /// Enforces idempotency, loop prevention, private-note gating, hourly limits, and risk tiers.
  Future<List<AutomationExecutionRecord>> dispatchEvent({
    required AutomationTriggerType triggerType,
    required String triggerEventId,
    Map<String, dynamic> eventContext = const {},
    List<String> correlationChain = const [],
    DateTime? nowUtc,
  }) async {
    final effectiveUtc = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    final nowMs = effectiveUtc.millisecondsSinceEpoch;
    final prefs = await calendarService.calendarRepo.loadPreferences();
    final rules = await repo.listRules();
    final outcomes = <AutomationExecutionRecord>[];

    for (final rule in rules) {
      if (!rule.enabled ||
          rule.triggerType != triggerType ||
          rule.isPausedAt(nowMs) ||
          rule.deletedAtUtcMs != null) {
        continue;
      }
      final record = await _executeRuleForEvent(
        rule: rule,
        triggerSource: triggerType.wireValue,
        triggerEventId: triggerEventId,
        eventContext: eventContext,
        correlationChain: correlationChain,
        nowUtc: effectiveUtc,
        timezoneId: prefs.preferredTimezone,
      );
      if (record != null) {
        outcomes.add(record);
      }
    }
    return outcomes;
  }

  /// Invokes a specific rule manually with an explicit invocation token.
  Future<AutomationExecutionRecord> invokeRuleManually({
    required String ruleId,
    Map<String, dynamic> eventContext = const {},
    String? invocationId,
    DateTime? nowUtc,
  }) async {
    final rule = await repo.getRule(ruleId);
    if (rule == null || rule.deletedAtUtcMs != null) {
      throw const NotFoundException('Automation rule not found.');
    }
    final effectiveUtc = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    final prefs = await calendarService.calendarRepo.loadPreferences();
    final rec = await _executeRuleForEvent(
      rule: rule,
      triggerSource: 'manual',
      triggerEventId: invocationId ?? ids.nextId(),
      eventContext: eventContext,
      correlationChain: const [],
      nowUtc: effectiveUtc,
      timezoneId: prefs.preferredTimezone,
    );
    if (rec == null) {
      throw const ValidationException(
        'Rule conditions were not satisfied for the provided context.',
      );
    }
    return rec;
  }

  /// Evaluates due scheduled/recurring rules on app startup or foreground resume.
  /// Never assumes missed schedules executed previously; computes exact next schedule cleanly.
  Future<List<AutomationExecutionRecord>>
  evaluateDueScheduledRulesOnForeground({DateTime? nowUtc}) async {
    final effectiveUtc = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    final nowMs = effectiveUtc.millisecondsSinceEpoch;
    final prefs = await calendarService.calendarRepo.loadPreferences();
    final dueRules = await repo.listDueScheduledRules(nowMs);
    final results = <AutomationExecutionRecord>[];

    for (final rule in dueRules) {
      if (rule.isPausedAt(nowMs)) continue;
      final dueKey = rule.nextScheduledUtcMs ?? nowMs;
      final rec = await _executeRuleForEvent(
        rule: rule,
        triggerSource: rule.triggerType.wireValue,
        triggerEventId: 'sched_$dueKey',
        eventContext: <String, dynamic>{
          'scheduledForUtcMs': dueKey,
          'triggeredAtUtcMs': nowMs,
        },
        correlationChain: const [],
        nowUtc: effectiveUtc,
        timezoneId: prefs.preferredTimezone,
      );
      if (rec != null) {
        results.add(rec);
      }
      // Advance nextScheduledUtcMs once for recurringInterval, clear for one-shot scheduledTime.
      final nextSched =
          rule.triggerType == AutomationTriggerType.recurringInterval
          ? AutomationPolicy.computeNextScheduledUtc(
              rule: rule.copyWith(lastExecutedUtcMs: dueKey),
              afterUtcMs: nowMs,
              timezoneId: prefs.preferredTimezone,
            )
          : null;
      await repo.saveRule(
        rule.copyWith(
          lastExecutedUtcMs: nowMs,
          nextScheduledUtcMs: nextSched,
          clearNextScheduled: nextSched == null,
          updatedAtUtcMs: nowMs,
        ),
      );
    }
    return results;
  }

  Future<AutomationExecutionRecord> approvePendingExecution(
    String executionId, {
    DateTime? nowUtc,
  }) async {
    final exec = await repo.getExecution(executionId);
    if (exec == null) {
      throw const NotFoundException('Execution record not found.');
    }
    if (exec.status != AutomationExecutionStatus.pendingConfirmation) {
      throw const ValidationException(
        'Only pendingConfirmation executions can be approved.',
      );
    }
    final rule = await repo.getRule(exec.ruleId);
    if (rule == null) {
      throw const NotFoundException('Associated automation rule not found.');
    }
    final effectiveUtc = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    return _performAction(
      rule: rule,
      existingRecord: exec,
      eventContext: exec.eventPayload,
      nowUtc: effectiveUtc,
    );
  }

  Future<AutomationExecutionRecord> rejectPendingExecution(
    String executionId, {
    DateTime? nowUtc,
  }) async {
    final exec = await repo.getExecution(executionId);
    if (exec == null) {
      throw const NotFoundException('Execution record not found.');
    }
    final updated = AutomationExecutionRecord(
      id: exec.id,
      ruleId: exec.ruleId,
      ruleVersionAtExecution: exec.ruleVersionAtExecution,
      idempotencyKey: exec.idempotencyKey,
      correlationChain: exec.correlationChain,
      triggerSource: exec.triggerSource,
      eventPayload: exec.eventPayload,
      status: AutomationExecutionStatus.cancelled,
      resultSummary: 'Action rejected by user.',
      executedAtUtcMs: exec.executedAtUtcMs,
      completedAtUtcMs:
          (nowUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch,
    );
    await repo.updateExecution(updated);
    return updated;
  }

  /// Compensates/undoes a Level 2/3 action using persisted compensating metadata.
  Future<AutomationExecutionRecord> undoExecution(
    String executionId, {
    DateTime? nowUtc,
  }) async {
    final exec = await repo.getExecution(executionId);
    if (exec == null) {
      throw const NotFoundException('Execution record not found.');
    }
    if (exec.status != AutomationExecutionStatus.succeeded) {
      throw const ValidationException(
        'Only succeeded executions can be undone.',
      );
    }
    final effectiveUtc = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    final kind = exec.createdTargetKind;
    final targetId = exec.createdTargetId;
    var undoNote = 'Undid execution cleanly.';

    if (kind == 'task' && targetId != null) {
      final task = await foundation.planning.findTaskById(targetId);
      if (task != null) {
        await foundation.setTaskLifecycle(
          taskId: task.id,
          trashed: true,
          nowUtc: effectiveUtc,
        );
        undoNote = 'Moved automated task draft "$targetId" to Trash.';
      }
    } else if (kind == 'reminder' && targetId != null) {
      await calendarService.cancelReminder(
        reminderId: targetId,
        nowUtc: effectiveUtc,
        reason: 'Undone from Automation Execution History',
      );
      undoNote = 'Cancelled automated reminder "$targetId".';
    } else if (kind == 'focus_preset' && targetId != null) {
      final presets = await focusService.focusRepo.listFocusPresets();
      final preset = presets.where((p) => p.id == targetId).firstOrNull;
      if (preset != null) {
        await focusService.focusRepo.saveFocusPreset(
          preset.copyWith(lifecycle: preset.lifecycle.softDelete(effectiveUtc)),
        );
        undoNote = 'Soft-deleted automated focus preset "${preset.name}".';
      }
    } else if (kind == 'task_update' && targetId != null) {
      final prevPriorityRaw =
          exec.compensatingUndo['previousPriority'] as String?;
      final task = await foundation.planning.findTaskById(targetId);
      if (task != null && prevPriorityRaw != null) {
        final prevPriority = TaskPriority.values
            .where((p) => p.name == prevPriorityRaw)
            .firstOrNull;
        if (prevPriority != null) {
          await foundation.planning.saveTask(
            task.copyWith(
              priority: prevPriority,
              lifecycle: task.lifecycle.touch(effectiveUtc),
            ),
          );
          undoNote =
              'Restored task "${task.title}" priority to ${prevPriority.name}.';
        }
      }
    }

    final updated = AutomationExecutionRecord(
      id: exec.id,
      ruleId: exec.ruleId,
      ruleVersionAtExecution: exec.ruleVersionAtExecution,
      idempotencyKey: exec.idempotencyKey,
      correlationChain: exec.correlationChain,
      triggerSource: exec.triggerSource,
      eventPayload: exec.eventPayload,
      status: AutomationExecutionStatus.rolledBack,
      attemptCount: exec.attemptCount,
      resultSummary: undoNote,
      createdTargetId: exec.createdTargetId,
      createdTargetKind: exec.createdTargetKind,
      compensatingUndo: exec.compensatingUndo,
      executedAtUtcMs: exec.executedAtUtcMs,
      completedAtUtcMs: effectiveUtc.millisecondsSinceEpoch,
    );
    await repo.updateExecution(updated);
    analyticsService.invalidateCache();
    return updated;
  }

  Future<AutomationExecutionRecord> retryFailedExecution(
    String executionId, {
    DateTime? nowUtc,
  }) async {
    final exec = await repo.getExecution(executionId);
    if (exec == null) {
      throw const NotFoundException('Execution record not found.');
    }
    if (exec.status != AutomationExecutionStatus.failed) {
      throw const ValidationException('Only failed executions can be retried.');
    }
    final rule = await repo.getRule(exec.ruleId);
    if (rule == null) {
      throw const NotFoundException('Rule not found.');
    }
    if (exec.attemptCount > rule.maxRetries) {
      throw ValidationException(
        'Retry limit (${rule.maxRetries}) reached for "${rule.name}".',
      );
    }
    final effectiveUtc = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    return _performAction(
      rule: rule,
      existingRecord: exec,
      eventContext: exec.eventPayload,
      nowUtc: effectiveUtc,
      attemptNumber: exec.attemptCount + 1,
    );
  }

  Future<AutomationExecutionRecord?> _executeRuleForEvent({
    required AutomationRule rule,
    required String triggerSource,
    required String triggerEventId,
    required Map<String, dynamic> eventContext,
    required List<String> correlationChain,
    required DateTime nowUtc,
    required String timezoneId,
  }) async {
    final nowMs = nowUtc.millisecondsSinceEpoch;
    final idempotencyKey = AutomationPolicy.buildIdempotencyKey(
      ruleId: rule.id,
      ruleVersion: rule.ruleVersion,
      triggerEventId: triggerEventId,
    );

    // Block note_created access if private notes permission is disabled on this rule.
    if (rule.triggerType == AutomationTriggerType.noteCreated &&
        !rule.allowPrivateNotesAccess) {
      final blocked = AutomationExecutionRecord(
        id: ids.nextId(),
        ruleId: rule.id,
        ruleVersionAtExecution: rule.ruleVersion,
        idempotencyKey: idempotencyKey,
        correlationChain: correlationChain,
        triggerSource: triggerSource,
        eventPayload: const {},
        status: AutomationExecutionStatus.blockedPolicy,
        failureCategory: AutomationFailureCategory.policyBlocked,
        resultSummary: 'Rule does not have permission to access private Notes/Journal triggers.',
        executedAtUtcMs: nowMs,
        completedAtUtcMs: nowMs,
      );
      final claimed = await repo.tryClaimExecution(blocked);
      return claimed ? blocked : null;
    }

    // Condition filter (non-matching events simply skip without writing noise).
    if (!AutomationPolicy.evaluateConditions(
      rule,
      eventContext,
      nowUtcMs: nowMs,
      timezoneId: timezoneId,
    )) {
      return null;
    }

    // Loop prevention guard.
    if (AutomationPolicy.detectsLoop(
      ruleId: rule.id,
      correlationChain: correlationChain,
    )) {
      final loopRec = AutomationExecutionRecord(
        id: ids.nextId(),
        ruleId: rule.id,
        ruleVersionAtExecution: rule.ruleVersion,
        idempotencyKey: idempotencyKey,
        correlationChain: correlationChain,
        triggerSource: triggerSource,
        eventPayload: _sanitizePayload(eventContext),
        status: AutomationExecutionStatus.blockedPolicy,
        failureCategory: AutomationFailureCategory.loopPrevented,
        resultSummary:
            'Loop prevention blocked recursive/cascading rule invocation (depth ${correlationChain.length}).',
        executedAtUtcMs: nowMs,
        completedAtUtcMs: nowMs,
      );
      await repo.tryClaimExecution(loopRec);
      return loopRec;
    }

    // Level 4 hard block (belt-and-suspenders beyond validateRule).
    if (rule.riskLevel == AutomationRiskLevel.level4Destructive) {
      final blocked = AutomationExecutionRecord(
        id: ids.nextId(),
        ruleId: rule.id,
        ruleVersionAtExecution: rule.ruleVersion,
        idempotencyKey: idempotencyKey,
        correlationChain: correlationChain,
        triggerSource: triggerSource,
        eventPayload: _sanitizePayload(eventContext),
        status: AutomationExecutionStatus.blockedPolicy,
        failureCategory: AutomationFailureCategory.policyBlocked,
        resultSummary:
            'Level 4 destructive actions are forbidden in automation.',
        executedAtUtcMs: nowMs,
        completedAtUtcMs: nowMs,
      );
      await repo.tryClaimExecution(blocked);
      return blocked;
    }

    // Hourly rate cap.
    final recentCount = await repo.countExecutionsInWindow(
      rule.id,
      sinceUtcMs: nowMs - const Duration(hours: 1).inMilliseconds,
    );
    if (recentCount >= rule.maxExecutionsPerHour) {
      final rateRec = AutomationExecutionRecord(
        id: ids.nextId(),
        ruleId: rule.id,
        ruleVersionAtExecution: rule.ruleVersion,
        idempotencyKey: idempotencyKey,
        correlationChain: correlationChain,
        triggerSource: triggerSource,
        eventPayload: _sanitizePayload(eventContext),
        status: AutomationExecutionStatus.blockedPolicy,
        failureCategory: AutomationFailureCategory.rateLimited,
        resultSummary:
            'Hourly execution limit (${rule.maxExecutionsPerHour}/hr) reached.',
        executedAtUtcMs: nowMs,
        completedAtUtcMs: nowMs,
      );
      await repo.tryClaimExecution(rateRec);
      return rateRec;
    }

    final claimedRec = AutomationExecutionRecord(
      id: ids.nextId(),
      ruleId: rule.id,
      ruleVersionAtExecution: rule.ruleVersion,
      idempotencyKey: idempotencyKey,
      correlationChain: [...correlationChain, rule.id],
      triggerSource: triggerSource,
      eventPayload: _sanitizePayload(eventContext),
      status:
          (rule.requiresConfirmation ||
              rule.riskLevel == AutomationRiskLevel.level3Mutating)
          ? AutomationExecutionStatus.pendingConfirmation
          : AutomationExecutionStatus.succeeded,
      resultSummary: 'Claimed execution.',
      executedAtUtcMs: nowMs,
    );
    final claimed = await repo.tryClaimExecution(claimedRec);
    if (!claimed) {
      // Idempotent duplicate delivery: never re-run.
      return AutomationExecutionRecord(
        id: ids.nextId(),
        ruleId: rule.id,
        ruleVersionAtExecution: rule.ruleVersion,
        idempotencyKey: idempotencyKey,
        correlationChain: correlationChain,
        triggerSource: triggerSource,
        status: AutomationExecutionStatus.skippedDuplicate,
        resultSummary: 'Duplicate event ignored via idempotency key.',
        executedAtUtcMs: nowMs,
        completedAtUtcMs: nowMs,
      );
    }

    if (claimedRec.status == AutomationExecutionStatus.pendingConfirmation) {
      final awaiting = AutomationExecutionRecord(
        id: claimedRec.id,
        ruleId: claimedRec.ruleId,
        ruleVersionAtExecution: claimedRec.ruleVersionAtExecution,
        idempotencyKey: claimedRec.idempotencyKey,
        correlationChain: claimedRec.correlationChain,
        triggerSource: claimedRec.triggerSource,
        eventPayload: claimedRec.eventPayload,
        status: AutomationExecutionStatus.pendingConfirmation,
        resultSummary:
            'Queued for user confirmation (${rule.riskLevel.label}): ${rule.actionType.label}.',
        executedAtUtcMs: nowMs,
      );
      await repo.updateExecution(awaiting);
      await repo.saveRule(
        rule.copyWith(
          lastExecutedUtcMs: nowMs,
          lastStatus: AutomationExecutionStatus.pendingConfirmation,
          clearFailure: true,
          updatedAtUtcMs: nowMs,
        ),
      );
      return awaiting;
    }

    return _performAction(
      rule: rule,
      existingRecord: claimedRec,
      eventContext: eventContext,
      nowUtc: nowUtc,
    );
  }

  Future<AutomationExecutionRecord> _performAction({
    required AutomationRule rule,
    required AutomationExecutionRecord existingRecord,
    required Map<String, dynamic> eventContext,
    required DateTime nowUtc,
    int attemptNumber = 1,
  }) async {
    final nowMs = nowUtc.millisecondsSinceEpoch;
    try {
      String summary = '';
      String? targetId;
      String? targetKind;
      Map<String, dynamic> undoData = const {};

      switch (rule.actionType) {
        case AutomationActionType.showInAppMessage:
          final text = _sanitizeText(
            (rule.actionConfig['message'] as String?) ??
                'Automation rule "${rule.name}" ran for trigger ${rule.triggerType.label}.',
          );
          _inAppNotices.insert(
            0,
            AutomationInAppNotice(
              id: existingRecord.id,
              ruleId: rule.id,
              ruleName: rule.name,
              message: text,
              createdAtUtcMs: nowMs,
            ),
          );
          if (_inAppNotices.length > 20) _inAppNotices.removeLast();
          summary = text;
        case AutomationActionType.generateAnalyticsSummary:
          final report = await analyticsService.computeReport(
            filter: const AnalyticsFilter(
              preset: AnalyticsDateRangePreset.today,
            ),
            today: LocalDate.fromDateTime(nowUtc),
            nowUtc: nowUtc,
          );
          summary =
              'Today facts — Activities: ${report.activities.completedOccurrences}, '
              'Tasks completed: ${report.planning.tasksCompletedInRange}, '
              'Verified focus: ${report.focusRoutines.totalVerifiedActiveDuration.inMinutes}m.';
          _inAppNotices.insert(
            0,
            AutomationInAppNotice(
              id: existingRecord.id,
              ruleId: rule.id,
              ruleName: rule.name,
              message: summary,
              createdAtUtcMs: nowMs,
            ),
          );
        case AutomationActionType.suggestLearningRevision:
          final itemTitle = _sanitizeText(
            (eventContext['title'] as String?) ??
                (rule.actionConfig['topic'] as String?) ??
                'recent study session',
          );
          summary =
              'Revision suggestion prepared for "$itemTitle" (no automatic mastery assumed).';
          _inAppNotices.insert(
            0,
            AutomationInAppNotice(
              id: existingRecord.id,
              ruleId: rule.id,
              ruleName: rule.name,
              message: summary,
              createdAtUtcMs: nowMs,
            ),
          );
        case AutomationActionType.createInAppReminder:
        case AutomationActionType.createNotificationRequest:
          final remTitle = _sanitizeText(
            (rule.actionConfig['title'] as String?) ??
                'Follow-up: ${rule.name}',
          );
          final delayMins =
              ((rule.actionConfig['delayMinutes'] as num?)?.toInt() ?? 30)
                  .clamp(1, 10080);
          final fireAt = nowUtc.add(Duration(minutes: delayMins));
          final targetRefId = (eventContext['entityId'] as String?) ?? rule.id;
          final tasks = await foundation.planning.listTasks();
          final linkedTaskId = tasks.any((t) => t.id == targetRefId)
              ? targetRefId
              : null;
          // Attach to calendarEvent or fallback task if present, else create standalone calendar reminder entry via Task draft/Calendar.
          if (linkedTaskId != null) {
            final res = await calendarService.scheduleReminder(
              title: remTitle,
              category: ReminderCategory.general,
              triggerType: ReminderTriggerType.exactDateTime,
              targetEventUtc: fireAt,
              exactScheduledUtc: fireAt,
              taskId: linkedTaskId,
              nowUtc: nowUtc,
            );
            targetId = res.reminder?.id;
            targetKind = 'reminder';
            summary = 'Scheduled reminder "$remTitle" (+${delayMins}m).';
          } else {
            final draftTask = TaskItem(
              id: ids.nextId(),
              title: remTitle,
              description: 'Created by automation "${rule.name}".',
              status: TaskStatus.todo,
              priority: TaskPriority.medium,
              lifecycle: LifecycleMetadata.created(nowUtc),
            );
            await foundation.saveTaskBundle(task: draftTask, nowUtc: nowUtc);
            final res = await calendarService.scheduleReminder(
              title: remTitle,
              category: ReminderCategory.general,
              triggerType: ReminderTriggerType.exactDateTime,
              targetEventUtc: fireAt,
              exactScheduledUtc: fireAt,
              taskId: draftTask.id,
              nowUtc: nowUtc,
            );
            targetId = res.reminder?.id ?? draftTask.id;
            targetKind = res.reminder != null ? 'reminder' : 'task';
            summary =
                'Created follow-up reminder & task "$remTitle" (+${delayMins}m).';
          }
        case AutomationActionType.addTaskDraft:
          final taskTitle = _sanitizeText(
            (rule.actionConfig['title'] as String?) ??
                'Follow-up from ${rule.name}',
          );
          final dueOffsetDays = (rule.actionConfig['dueInDays'] as num?)
              ?.toInt();
          final schedDate = dueOffsetDays != null
              ? LocalDate.fromDateTime(nowUtc)
                    .addDays(dueOffsetDays.clamp(0, 365))
              : null;
          final task = TaskItem(
            id: ids.nextId(),
            title: taskTitle,
            description: 'Automated draft from rule "${rule.name}".',
            status: TaskStatus.todo,
            priority: TaskPriority.medium,
            scheduledDate: schedDate,
            lifecycle: LifecycleMetadata.created(nowUtc),
          );
          await foundation.saveTaskBundle(task: task, nowUtc: nowUtc);
          targetId = task.id;
          targetKind = 'task';
          summary = 'Added task draft "${task.title}".';
        case AutomationActionType.createProposedFocusSession:
          final presetName = _sanitizeText(
            (rule.actionConfig['title'] as String?) ?? 'Focus: ${rule.name}',
          );
          final mins =
              ((rule.actionConfig['focusMinutes'] as num?)?.toInt() ?? 25)
                  .clamp(5, 180);
          final preset = FocusPreset(
            id: ids.nextId(),
            name: presetName,
            focusMinutes: mins,
            shortBreakMinutes: 5,
            longBreakMinutes: 15,
            sessionsBeforeLongBreak: 4,
            timerMode: FocusTimerMode.countdown,
            lifecycle: LifecycleMetadata.created(nowUtc),
          );
          await focusService.savePreset(preset);
          targetId = preset.id;
          targetKind = 'focus_preset';
          summary = 'Prepared Focus preset "$presetName" (${mins}m).';
        case AutomationActionType.logActivityEntry:
          final actId =
              (rule.actionConfig['activityId'] as String?) ??
              (eventContext['activityId'] as String?);
          if (actId == null || actId.isEmpty) {
            throw const NotFoundException(
              'logActivityEntry requires a valid target activityId.',
            );
          }
          await foundation.completeActivityForDate(
            activityId: actId,
            localDate: LocalDate.fromDateTime(nowUtc),
            nowUtc: nowUtc,
          );
          targetId = actId;
          targetKind = 'activity_occurrence';
          summary = 'Logged designated activity check-in ($actId).';
        case AutomationActionType.updateTaskNonSensitive:
          final taskId =
              (rule.actionConfig['taskId'] as String?) ??
              (eventContext['entityId'] as String?);
          final task = taskId == null
              ? null
              : await foundation.planning.findTaskById(taskId);
          if (task == null) {
            throw const NotFoundException(
              'Target task was not found for updateTaskNonSensitive.',
            );
          }
          final nextPriorityName =
              (rule.actionConfig['priority'] as String?) ?? 'high';
          final nextPriority =
              TaskPriority.values
                  .where((p) => p.name == nextPriorityName)
                  .firstOrNull ??
              TaskPriority.high;
          undoData = <String, dynamic>{'previousPriority': task.priority.name};
          await foundation.planning.saveTask(
            task.copyWith(
              priority: nextPriority,
              lifecycle: task.lifecycle.touch(nowUtc),
            ),
          );
          targetId = task.id;
          targetKind = 'task_update';
          summary =
              'Updated task "${task.title}" priority -> ${nextPriority.name}.';
        case AutomationActionType.deleteOrPurgeData:
        case AutomationActionType.exportOrSharePrivateData:
        case AutomationActionType.modifySecuritySettings:
          throw const ValidationException(
            'Level 4 destructive actions are blocked.',
          );
      }

      analyticsService.invalidateCache();
      final done = AutomationExecutionRecord(
        id: existingRecord.id,
        ruleId: existingRecord.ruleId,
        ruleVersionAtExecution: existingRecord.ruleVersionAtExecution,
        idempotencyKey: existingRecord.idempotencyKey,
        correlationChain: existingRecord.correlationChain,
        triggerSource: existingRecord.triggerSource,
        eventPayload: existingRecord.eventPayload,
        status: AutomationExecutionStatus.succeeded,
        attemptCount: attemptNumber,
        resultSummary: summary,
        createdTargetId: targetId,
        createdTargetKind: targetKind,
        compensatingUndo: undoData,
        executedAtUtcMs: existingRecord.executedAtUtcMs,
        completedAtUtcMs: nowMs,
      );
      await repo.updateExecution(done);
      await repo.saveRule(
        rule.copyWith(
          lastExecutedUtcMs: nowMs,
          lastStatus: AutomationExecutionStatus.succeeded,
          clearFailure: true,
          updatedAtUtcMs: nowMs,
        ),
      );
      return done;
    } catch (e) {
      final redacted = SensitiveDataRedactor.redactError(e);
      final category = e is NotFoundException
          ? AutomationFailureCategory.missingTarget
          : (e is ValidationException
                ? AutomationFailureCategory.validation
                : AutomationFailureCategory.internalError);
      final failed = AutomationExecutionRecord(
        id: existingRecord.id,
        ruleId: existingRecord.ruleId,
        ruleVersionAtExecution: existingRecord.ruleVersionAtExecution,
        idempotencyKey: existingRecord.idempotencyKey,
        correlationChain: existingRecord.correlationChain,
        triggerSource: existingRecord.triggerSource,
        eventPayload: existingRecord.eventPayload,
        status: AutomationExecutionStatus.failed,
        failureCategory: category,
        attemptCount: attemptNumber,
        resultSummary: redacted,
        executedAtUtcMs: existingRecord.executedAtUtcMs,
        completedAtUtcMs: nowMs,
      );
      await repo.updateExecution(failed);
      await repo.saveRule(
        rule.copyWith(
          lastExecutedUtcMs: nowMs,
          lastStatus: AutomationExecutionStatus.failed,
          lastFailureMessage: redacted,
          updatedAtUtcMs: nowMs,
        ),
      );
      return failed;
    }
  }

  static Map<String, dynamic> _sanitizePayload(Map<String, dynamic> raw) {
    final safe = <String, dynamic>{};
    raw.forEach((k, v) {
      if (v is String) {
        safe[k] = SensitiveDataRedactor.redactText(
          v.length > 200 ? v.substring(0, 200) : v,
        );
      } else if (v is num || v is bool || v == null) {
        safe[k] = v;
      } else {
        safe[k] = jsonEncode(v).length > 200 ? '[bounded]' : v;
      }
    });
    return safe;
  }

  static String _sanitizeText(String input) {
    return SensitiveDataRedactor.redactText(input)
        .replaceAll('\x00', '')
        .trim();
  }
}
