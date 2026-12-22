import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:timezone/timezone.dart' as tz;

/// Deterministic event and schedule triggers supported by the Automation Engine.
enum AutomationTriggerType {
  manual('manual', 'Manual Invoke', false),
  activityCompleted('activity_completed', 'Activity Completed', false),
  activitySkipped('activity_skipped', 'Activity Skipped', false),
  activityMissed('activity_missed', 'Activity Occurrence Missed', false),
  learningSessionCompleted(
    'learning_session_completed',
    'Learning Session Completed',
    false,
  ),
  goalMilestoneReached(
    'goal_milestone_reached',
    'Goal Milestone Reached',
    false,
  ),
  taskCompleted('task_completed', 'Task Completed', false),
  taskDeadlineApproaching(
    'task_deadline_approaching',
    'Task Deadline Approaching',
    false,
  ),
  projectStatusChanged(
    'project_status_changed',
    'Project Status Changed',
    false,
  ),
  focusSessionCompleted(
    'focus_session_completed',
    'Focus Session Completed',
    false,
  ),
  routineRunCompleted('routine_run_completed', 'Routine Run Completed', false),
  noteCreated('note_created', 'Note or Journal Entry Created', false),
  scheduledTime('scheduled_time', 'Scheduled Date & Time Reached', true),
  recurringInterval('recurring_interval', 'Recurring Schedule Interval', true);

  const AutomationTriggerType(
    this.wireValue,
    this.label,
    this.isScheduledTrigger,
  );

  final String wireValue;
  final String label;
  final bool isScheduledTrigger;

  static AutomationTriggerType tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return AutomationTriggerType.manual;
  }
}

enum AutomationConditionField {
  entityType('entity_type', 'Entity Type'),
  status('status', 'Status'),
  category('category', 'Category'),
  priority('priority', 'Priority'),
  hasDueDate('has_due_date', 'Has Due Date / Deadline'),
  isCompleted('is_completed', 'Is Completed'),
  minThreshold('min_threshold', 'Numeric / Minutes Threshold'),
  withinTimeWindow('within_time_window', 'Local Hour Window (HH-HH)');

  const AutomationConditionField(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static AutomationConditionField? tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return null;
  }
}

enum AutomationConditionOperator {
  equals('equals', 'Equals'),
  notEquals('not_equals', 'Not Equals'),
  contains('contains', 'Contains'),
  greaterThanOrEqual('gte', '>='),
  lessThanOrEqual('lte', '<=');

  const AutomationConditionOperator(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static AutomationConditionOperator tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return AutomationConditionOperator.equals;
  }
}

final class AutomationCondition {
  const AutomationCondition({
    required this.field,
    required this.operatorType,
    required this.value,
  });

  final AutomationConditionField field;
  final AutomationConditionOperator operatorType;
  final String value;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'field': field.wireValue,
    'operator': operatorType.wireValue,
    'value': value,
  };

  factory AutomationCondition.fromJson(Map<String, dynamic> json) {
    return AutomationCondition(
      field:
          AutomationConditionField.tryParse(json['field'] as String?) ??
          AutomationConditionField.entityType,
      operatorType: AutomationConditionOperator.tryParse(
        json['operator'] as String?,
      ),
      value: (json['value'] as String? ?? '').trim(),
    );
  }
}

/// Risk classification enforced by the Automation Engine at domain/service boundaries.
enum AutomationRiskLevel {
  level1Informational(1, 'Level 1 — Informational'),
  level2Reversible(2, 'Level 2 — Reversible'),
  level3Mutating(3, 'Level 3 — Mutating (Audit + Recovery)'),
  level4Destructive(4, 'Level 4 — Destructive / Sensitive (Blocked)');

  const AutomationRiskLevel(this.levelNumber, this.label);
  final int levelNumber;
  final String label;

  static AutomationRiskLevel tryParse(int? level) {
    for (final v in values) {
      if (v.levelNumber == level) return v;
    }
    return AutomationRiskLevel.level1Informational;
  }
}

/// Deterministic actions mapped strictly to canonical risk levels.
enum AutomationActionType {
  showInAppMessage(
    'show_in_app_message',
    'Display In-App Message',
    AutomationRiskLevel.level1Informational,
  ),
  generateAnalyticsSummary(
    'generate_analytics_summary',
    'Generate Analytics Snapshot Message',
    AutomationRiskLevel.level1Informational,
  ),
  suggestLearningRevision(
    'suggest_learning_revision',
    'Suggest Learning Revision Notice',
    AutomationRiskLevel.level1Informational,
  ),
  createInAppReminder(
    'create_in_app_reminder',
    'Create In-App Reminder',
    AutomationRiskLevel.level2Reversible,
  ),
  createNotificationRequest(
    'create_notification_request',
    'Schedule Notification Request',
    AutomationRiskLevel.level2Reversible,
  ),
  addTaskDraft(
    'add_task_draft',
    'Add Task Draft',
    AutomationRiskLevel.level2Reversible,
  ),
  createProposedFocusSession(
    'create_proposed_focus_session',
    'Create Proposed Focus Session Preset',
    AutomationRiskLevel.level2Reversible,
  ),
  logActivityEntry(
    'log_activity_entry',
    'Add Designated Activity Check-In Entry',
    AutomationRiskLevel.level3Mutating,
  ),
  updateTaskNonSensitive(
    'update_task_non_sensitive',
    'Update Non-Sensitive Task Field (Priority/Category)',
    AutomationRiskLevel.level3Mutating,
  ),
  deleteOrPurgeData(
    'delete_or_purge_data',
    'Delete or Purge User Records (Blocked in Automation)',
    AutomationRiskLevel.level4Destructive,
  ),
  exportOrSharePrivateData(
    'export_or_share_private_data',
    'Export or Transmit Private Data (Blocked in Automation)',
    AutomationRiskLevel.level4Destructive,
  ),
  modifySecuritySettings(
    'modify_security_settings',
    'Modify Encryption or Security Settings (Blocked in Automation)',
    AutomationRiskLevel.level4Destructive,
  );

  const AutomationActionType(this.wireValue, this.label, this.riskLevel);
  final String wireValue;
  final String label;
  final AutomationRiskLevel riskLevel;

  static AutomationActionType tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return AutomationActionType.showInAppMessage;
  }
}

enum AutomationExecutionStatus {
  pendingConfirmation('pending_confirmation', 'Awaiting Confirmation'),
  succeeded('succeeded', 'Succeeded'),
  failed('failed', 'Failed'),
  skippedDuplicate('skipped_duplicate', 'Skipped (Idempotent Duplicate)'),
  blockedPolicy('blocked_policy', 'Blocked by Policy / Loop Guard'),
  cancelled('cancelled', 'Cancelled'),
  rolledBack('rolled_back', 'Undone / Rolled Back');

  const AutomationExecutionStatus(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static AutomationExecutionStatus tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return AutomationExecutionStatus.failed;
  }
}

enum AutomationFailureCategory {
  none('none'),
  validation('validation'),
  policyBlocked('policy_blocked'),
  loopPrevented('loop_prevented'),
  rateLimited('rate_limited'),
  missingTarget('missing_target'),
  internalError('internal_error');

  const AutomationFailureCategory(this.wireValue);
  final String wireValue;

  static AutomationFailureCategory tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return AutomationFailureCategory.none;
  }
}

/// Validated, declarative automation rule persisted independently of AI.
final class AutomationRule {
  const AutomationRule({
    required this.id,
    required this.name,
    required this.triggerType,
    required this.actionType,
    required this.createdAtUtcMs,
    required this.updatedAtUtcMs,
    this.ruleVersion = 1,
    this.description = '',
    this.enabled = true,
    this.pausedUntilUtcMs,
    this.triggerConfig = const {},
    this.conditions = const [],
    this.actionConfig = const {},
    this.requiresConfirmation = false,
    this.allowPrivateNotesAccess = false,
    this.maxExecutionsPerHour = 10,
    this.maxRetries = 2,
    this.retryBackoffSeconds = 60,
    this.nextScheduledUtcMs,
    this.lastExecutedUtcMs,
    this.lastStatus,
    this.lastFailureMessage,
    this.deletedAtUtcMs,
  });

  final String id;
  final int ruleVersion;
  final String name;
  final String description;
  final bool enabled;
  final int? pausedUntilUtcMs;
  final AutomationTriggerType triggerType;
  final Map<String, dynamic> triggerConfig;
  final List<AutomationCondition> conditions;
  final AutomationActionType actionType;
  final Map<String, dynamic> actionConfig;
  final bool requiresConfirmation;
  final bool allowPrivateNotesAccess;
  final int maxExecutionsPerHour;
  final int maxRetries;
  final int retryBackoffSeconds;
  final int? nextScheduledUtcMs;
  final int? lastExecutedUtcMs;
  final AutomationExecutionStatus? lastStatus;
  final String? lastFailureMessage;
  final int createdAtUtcMs;
  final int updatedAtUtcMs;
  final int? deletedAtUtcMs;

  AutomationRiskLevel get riskLevel => actionType.riskLevel;

  bool isPausedAt(int nowUtcMs) =>
      pausedUntilUtcMs != null && pausedUntilUtcMs! > nowUtcMs;

  AutomationRule copyWith({
    int? ruleVersion,
    String? name,
    String? description,
    bool? enabled,
    int? pausedUntilUtcMs,
    bool clearPause = false,
    AutomationTriggerType? triggerType,
    Map<String, dynamic>? triggerConfig,
    List<AutomationCondition>? conditions,
    AutomationActionType? actionType,
    Map<String, dynamic>? actionConfig,
    bool? requiresConfirmation,
    bool? allowPrivateNotesAccess,
    int? maxExecutionsPerHour,
    int? maxRetries,
    int? retryBackoffSeconds,
    int? nextScheduledUtcMs,
    bool clearNextScheduled = false,
    int? lastExecutedUtcMs,
    AutomationExecutionStatus? lastStatus,
    String? lastFailureMessage,
    bool clearFailure = false,
    int? updatedAtUtcMs,
    int? deletedAtUtcMs,
  }) {
    return AutomationRule(
      id: id,
      ruleVersion: ruleVersion ?? this.ruleVersion,
      name: name ?? this.name,
      description: description ?? this.description,
      enabled: enabled ?? this.enabled,
      pausedUntilUtcMs: clearPause
          ? null
          : (pausedUntilUtcMs ?? this.pausedUntilUtcMs),
      triggerType: triggerType ?? this.triggerType,
      triggerConfig: triggerConfig ?? this.triggerConfig,
      conditions: conditions ?? this.conditions,
      actionType: actionType ?? this.actionType,
      actionConfig: actionConfig ?? this.actionConfig,
      requiresConfirmation: requiresConfirmation ?? this.requiresConfirmation,
      allowPrivateNotesAccess:
          allowPrivateNotesAccess ?? this.allowPrivateNotesAccess,
      maxExecutionsPerHour: maxExecutionsPerHour ?? this.maxExecutionsPerHour,
      maxRetries: maxRetries ?? this.maxRetries,
      retryBackoffSeconds: retryBackoffSeconds ?? this.retryBackoffSeconds,
      nextScheduledUtcMs: clearNextScheduled
          ? null
          : (nextScheduledUtcMs ?? this.nextScheduledUtcMs),
      lastExecutedUtcMs: lastExecutedUtcMs ?? this.lastExecutedUtcMs,
      lastStatus: lastStatus ?? this.lastStatus,
      lastFailureMessage: clearFailure
          ? null
          : (lastFailureMessage ?? this.lastFailureMessage),
      createdAtUtcMs: createdAtUtcMs,
      updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
      deletedAtUtcMs: deletedAtUtcMs ?? this.deletedAtUtcMs,
    );
  }
}

final class AutomationExecutionRecord {
  const AutomationExecutionRecord({
    required this.id,
    required this.ruleId,
    required this.ruleVersionAtExecution,
    required this.idempotencyKey,
    required this.triggerSource,
    required this.status,
    required this.executedAtUtcMs,
    this.correlationChain = const [],
    this.eventPayload = const {},
    this.failureCategory = AutomationFailureCategory.none,
    this.attemptCount = 1,
    this.resultSummary = '',
    this.createdTargetId,
    this.createdTargetKind,
    this.compensatingUndo = const {},
    this.completedAtUtcMs,
  });

  final String id;
  final String ruleId;
  final int ruleVersionAtExecution;
  final String idempotencyKey;
  final List<String> correlationChain;
  final String triggerSource;
  final Map<String, dynamic> eventPayload;
  final AutomationExecutionStatus status;
  final AutomationFailureCategory failureCategory;
  final int attemptCount;
  final String resultSummary;
  final String? createdTargetId;
  final String? createdTargetKind;
  final Map<String, dynamic> compensatingUndo;
  final int executedAtUtcMs;
  final int? completedAtUtcMs;
}

/// Deterministic validation, condition evaluation, loop guard, and schedule calculation.
final class AutomationPolicy {
  const AutomationPolicy._();

  static const int maxCorrelationDepth = 3;

  static void validateRule(AutomationRule rule) {
    if (rule.name.trim().isEmpty) {
      throw const ValidationException('Automation rule name cannot be empty.');
    }
    if (rule.name.length > 140) {
      throw const ValidationException(
        'Automation rule name exceeds 140 characters.',
      );
    }
    if (rule.riskLevel == AutomationRiskLevel.level4Destructive) {
      throw const ValidationException(
        'Level 4 destructive/sensitive actions cannot be configured or executed by automation rules. Use direct user action instead.',
      );
    }
    if (rule.maxExecutionsPerHour < 1 || rule.maxExecutionsPerHour > 120) {
      throw const ValidationException(
        'Hourly execution limit must be between 1 and 120.',
      );
    }
    if (rule.maxRetries < 0 || rule.maxRetries > 5) {
      throw const ValidationException('Max retries must be between 0 and 5.');
    }
    if (rule.triggerType == AutomationTriggerType.recurringInterval) {
      final intervalMinutes =
          (rule.triggerConfig['intervalMinutes'] as num?)?.toInt() ??
          ((rule.triggerConfig['intervalHours'] as num?)?.toInt() ?? 0) * 60;
      if (intervalMinutes < 15) {
        throw const ValidationException(
          'Recurring automation interval must be at least 15 minutes to prevent runaway loops.',
        );
      }
    }
    if (rule.triggerType == AutomationTriggerType.scheduledTime) {
      final isoDate = (rule.triggerConfig['localDate'] as String?) ?? '';
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(isoDate)) {
        throw const ValidationException(
          'Scheduled trigger requires a valid localDate (YYYY-MM-DD).',
        );
      }
    }
  }

  /// Evaluates all conditions deterministically against trigger event context.
  static bool evaluateConditions(
    AutomationRule rule,
    Map<String, dynamic> eventContext, {
    required int nowUtcMs,
    required String timezoneId,
  }) {
    for (final cond in rule.conditions) {
      if (!_evaluateSingle(
        cond,
        eventContext,
        nowUtcMs: nowUtcMs,
        timezoneId: timezoneId,
      )) {
        return false;
      }
    }
    return true;
  }

  static bool _evaluateSingle(
    AutomationCondition cond,
    Map<String, dynamic> ctx, {
    required int nowUtcMs,
    required String timezoneId,
  }) {
    if (cond.field == AutomationConditionField.withinTimeWindow) {
      final parts = cond.value.split('-');
      if (parts.length != 2) return false;
      final startHour = int.tryParse(parts[0].trim());
      final endHour = int.tryParse(parts[1].trim());
      if (startHour == null || endHour == null) return false;
      final loc = resolveIanaLocation(timezoneId);
      final local = tz.TZDateTime.fromMillisecondsSinceEpoch(loc, nowUtcMs);
      final h = local.hour;
      if (startHour <= endHour) {
        return h >= startHour && h <= endHour;
      }
      return h >= startHour || h <= endHour;
    }

    final actualRaw = switch (cond.field) {
      AutomationConditionField.entityType => ctx['entityType'],
      AutomationConditionField.status => ctx['status'],
      AutomationConditionField.category => ctx['category'],
      AutomationConditionField.priority => ctx['priority'],
      AutomationConditionField.hasDueDate =>
        ctx['hasDueDate'] ?? (ctx['dueDate'] != null),
      AutomationConditionField.isCompleted => ctx['isCompleted'],
      AutomationConditionField.minThreshold =>
        ctx['numericValue'] ?? ctx['minutes'],
      AutomationConditionField.withinTimeWindow => null,
    };

    if (actualRaw == null) return false;
    final target = cond.value.trim();

    switch (cond.operatorType) {
      case AutomationConditionOperator.equals:
        return actualRaw.toString().toLowerCase() == target.toLowerCase();
      case AutomationConditionOperator.notEquals:
        return actualRaw.toString().toLowerCase() != target.toLowerCase();
      case AutomationConditionOperator.contains:
        return actualRaw.toString().toLowerCase().contains(
          target.toLowerCase(),
        );
      case AutomationConditionOperator.greaterThanOrEqual:
        final aNum = double.tryParse(actualRaw.toString());
        final bNum = double.tryParse(target);
        return aNum != null && bNum != null && aNum >= bNum;
      case AutomationConditionOperator.lessThanOrEqual:
        final aNum = double.tryParse(actualRaw.toString());
        final bNum = double.tryParse(target);
        return aNum != null && bNum != null && aNum <= bNum;
    }
  }

  /// Stable idempotency key preventing duplicate execution across restarts/re-deliveries.
  static String buildIdempotencyKey({
    required String ruleId,
    required int ruleVersion,
    required String triggerEventId,
  }) {
    return '$ruleId:v$ruleVersion:$triggerEventId';
  }

  /// Detects self-trigger loops or deep rule cascades.
  static bool detectsLoop({
    required String ruleId,
    required List<String> correlationChain,
  }) {
    if (correlationChain.length >= maxCorrelationDepth) return true;
    return correlationChain.contains(ruleId);
  }

  /// Calculates the next deterministic UTC execution instant using local TZ / DST rules.
  static int? computeNextScheduledUtc({
    required AutomationRule rule,
    required int afterUtcMs,
    required String timezoneId,
  }) {
    if (!rule.triggerType.isScheduledTrigger ||
        !rule.enabled ||
        rule.deletedAtUtcMs != null) {
      return null;
    }
    final loc = resolveIanaLocation(timezoneId);
    if (rule.triggerType == AutomationTriggerType.recurringInterval) {
      final intervalMinutes =
          ((rule.triggerConfig['intervalMinutes'] as num?)?.toInt() ??
                  ((rule.triggerConfig['intervalHours'] as num?)?.toInt() ??
                          24) *
                      60)
              .clamp(15, 525600);
      final intervalMs = intervalMinutes * 60 * 1000;
      final baseMs = rule.lastExecutedUtcMs ?? rule.createdAtUtcMs;
      var candidate = baseMs + intervalMs;
      if (candidate <= afterUtcMs) {
        final missedSteps = ((afterUtcMs - candidate) ~/ intervalMs) + 1;
        candidate += missedSteps * intervalMs;
      }
      return candidate;
    }

    // scheduledTime using localDate + optional localHour/localMinute
    final isoDate = rule.triggerConfig['localDate'] as String? ?? '';
    final dateMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(isoDate);
    if (dateMatch == null) return null;
    final y = int.parse(dateMatch.group(1)!);
    final m = int.parse(dateMatch.group(2)!);
    final d = int.parse(dateMatch.group(3)!);
    final hour = ((rule.triggerConfig['localHour'] as num?)?.toInt() ?? 9)
        .clamp(0, 23);
    final minute = ((rule.triggerConfig['localMinute'] as num?)?.toInt() ?? 0)
        .clamp(0, 59);
    final resolved = resolveLocalDateTimeInZone(
      date: LocalDate(y, m, d),
      wallTime: LocalWallTime(hour, minute),
      location: loc,
    );
    return resolved.utcInstant.millisecondsSinceEpoch;
  }
}
