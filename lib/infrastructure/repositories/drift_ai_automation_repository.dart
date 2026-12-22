import 'dart:convert';

import 'package:activity_learning_tracker/domain/entities/ai_assistant.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:drift/drift.dart';

/// Transactional Drift persistence for optional AI preferences, opt-in
/// conversation metadata, and idempotent Automation rules & execution logs.
/// Note: Provider API keys/secrets are NEVER stored in SQLite tables.
final class DriftAiAutomationRepository {
  const DriftAiAutomationRepository(this.db);

  static const String defaultPrefsId = 'default';
  static const int maxPersistedConversations = 25;
  static const int maxPersistedExecutionsPerRule = 100;

  final db_schema.AppDatabase db;

  Future<AiPreferencesConfig> loadAiPreferences({int? nowUtcMs}) async {
    final row = await (db.select(
      db.aiPreferences,
    )..where((t) => t.id.equals(defaultPrefsId))).getSingleOrNull();
    if (row == null) {
      return AiPreferencesConfig(
        updatedAtUtcMs:
            nowUtcMs ?? DateTime.now().toUtc().millisecondsSinceEpoch,
      );
    }
    return AiPreferencesConfig(
      assistantEnabled: row.assistantEnabled,
      providerKind: AiProviderKind.tryParse(row.selectedProviderKind),
      endpointUrl: row.selectedEndpointUrl,
      modelId: row.selectedModelId,
      externalTransmissionConsented: row.externalTransmissionConsented,
      permittedCategories: _decodeCategories(row.permittedCategoriesJson),
      maxContextChars: row.maxContextChars,
      maxRequestsPerHour: row.maxRequestsPerHour,
      requestTimeoutSeconds: row.requestTimeoutSeconds,
      persistConversationHistory: row.persistConversationHistory,
      updatedAtUtcMs: row.updatedAtUtcMs,
    );
  }

  Future<void> saveAiPreferences(AiPreferencesConfig prefs) async {
    final filteredCategories = [
      for (final c in prefs.permittedCategories)
        if (!c.neverExportable) c.wireValue,
    ];
    await db
        .into(db.aiPreferences)
        .insertOnConflictUpdate(
          db_schema.AiPreferencesCompanion.insert(
            id: defaultPrefsId,
            assistantEnabled: Value(prefs.assistantEnabled),
            selectedProviderKind: Value(prefs.providerKind.wireValue),
            selectedEndpointUrl: Value(prefs.endpointUrl),
            selectedModelId: Value(prefs.modelId),
            externalTransmissionConsented: Value(
              prefs.externalTransmissionConsented,
            ),
            permittedCategoriesJson: Value(jsonEncode(filteredCategories)),
            maxContextChars: Value(prefs.maxContextChars),
            maxRequestsPerHour: Value(prefs.maxRequestsPerHour),
            requestTimeoutSeconds: Value(prefs.requestTimeoutSeconds),
            persistConversationHistory: Value(prefs.persistConversationHistory),
            updatedAtUtcMs: prefs.updatedAtUtcMs,
          ),
        );
  }

  Future<List<AiConversationRecord>> listConversations({int limit = 25}) async {
    final rows =
        await (db.select(db.aiConversations)
              ..where((t) => t.deletedAtUtcMs.isNull())
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.updatedAtUtcMs,
                  mode: OrderingMode.desc,
                ),
              ])
              ..limit(limit))
            .get();
    return [
      for (final r in rows)
        AiConversationRecord(
          id: r.id,
          title: r.title,
          providerKind: AiProviderKind.tryParse(r.providerKind),
          modelId: r.modelId,
          createdAtUtcMs: r.createdAtUtcMs,
          updatedAtUtcMs: r.updatedAtUtcMs,
        ),
    ];
  }

  Future<void> saveConversation(AiConversationRecord conv) async {
    await db.transaction(() async {
      await db
          .into(db.aiConversations)
          .insertOnConflictUpdate(
            db_schema.AiConversationsCompanion.insert(
              id: conv.id,
              title: conv.title,
              providerKind: conv.providerKind.wireValue,
              modelId: conv.modelId,
              createdAtUtcMs: conv.createdAtUtcMs,
              updatedAtUtcMs: conv.updatedAtUtcMs,
            ),
          );
      await _pruneExcessConversations(maxPersistedConversations);
    });
  }

  Future<List<AiMessageRecord>> listMessages(
    String conversationId, {
    int limit = 60,
  }) async {
    final rows =
        await (db.select(db.aiMessages)
              ..where((t) => t.conversationId.equals(conversationId))
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.createdAtUtcMs,
                  mode: OrderingMode.asc,
                ),
              ])
              ..limit(limit))
            .get();
    return [
      for (final r in rows)
        AiMessageRecord(
          id: r.id,
          conversationId: r.conversationId,
          role: r.role,
          content: r.content,
          proposal: r.structuredProposalJson == null
              ? null
              : AiProposalDraft.fromJson(
                  jsonDecode(r.structuredProposalJson!) as Map<String, dynamic>,
                ),
          proposalStatus: AiProposalStatus.tryParse(r.proposalStatus),
          isAiGenerated: r.isAiGenerated,
          latencyMs: r.latencyMs,
          promptTokens: r.promptTokens,
          completionTokens: r.completionTokens,
          errorMessage: r.errorMessage,
          createdAtUtcMs: r.createdAtUtcMs,
        ),
    ];
  }

  Future<void> appendMessage(AiMessageRecord msg) async {
    await db.transaction(() async {
      await db
          .into(db.aiMessages)
          .insertOnConflictUpdate(
            db_schema.AiMessagesCompanion.insert(
              id: msg.id,
              conversationId: msg.conversationId,
              role: msg.role,
              content: msg.content,
              structuredProposalJson: Value(
                msg.proposal == null
                    ? null
                    : jsonEncode(msg.proposal!.toJson()),
              ),
              proposalStatus: Value(msg.proposalStatus.wireValue),
              isAiGenerated: Value(msg.isAiGenerated),
              latencyMs: Value(msg.latencyMs),
              promptTokens: Value(msg.promptTokens),
              completionTokens: Value(msg.completionTokens),
              errorMessage: Value(msg.errorMessage),
              createdAtUtcMs: msg.createdAtUtcMs,
            ),
          );
      await (db.update(
        db.aiConversations,
      )..where((t) => t.id.equals(msg.conversationId))).write(
        db_schema.AiConversationsCompanion(
          updatedAtUtcMs: Value(msg.createdAtUtcMs),
        ),
      );
    });
  }

  Future<void> updateProposalStatus(
    String messageId,
    AiProposalStatus status,
  ) async {
    await (db.update(
      db.aiMessages,
    )..where((t) => t.id.equals(messageId))).write(
      db_schema.AiMessagesCompanion(proposalStatus: Value(status.wireValue)),
    );
  }

  Future<void> deleteConversation(String conversationId) async {
    await (db.delete(
      db.aiConversations,
    )..where((t) => t.id.equals(conversationId))).go();
  }

  Future<void> clearAllConversations() async {
    await db.transaction(() async {
      await db.delete(db.aiMessages).go();
      await db.delete(db.aiConversations).go();
    });
  }

  Future<List<AutomationRule>> listRules({bool includeDeleted = false}) async {
    final q = db.select(db.automationRules);
    if (!includeDeleted) {
      q.where((t) => t.deletedAtUtcMs.isNull());
    }
    q.orderBy([
      (t) =>
          OrderingTerm(expression: t.updatedAtUtcMs, mode: OrderingMode.desc),
    ]);
    final rows = await q.get();
    return [for (final r in rows) _mapRule(r)];
  }

  Future<AutomationRule?> getRule(String id) async {
    final row = await (db.select(
      db.automationRules,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapRule(row);
  }

  Future<void> saveRule(AutomationRule rule) async {
    AutomationPolicy.validateRule(rule);
    await db
        .into(db.automationRules)
        .insertOnConflictUpdate(
          db_schema.AutomationRulesCompanion.insert(
            id: rule.id,
            ruleVersion: Value(rule.ruleVersion),
            name: rule.name.trim(),
            description: Value(rule.description.trim()),
            enabled: Value(rule.enabled),
            pausedUntilUtcMs: Value(rule.pausedUntilUtcMs),
            triggerType: rule.triggerType.wireValue,
            triggerConfigJson: Value(jsonEncode(rule.triggerConfig)),
            conditionsJson: Value(
              jsonEncode([for (final c in rule.conditions) c.toJson()]),
            ),
            actionType: rule.actionType.wireValue,
            actionConfigJson: Value(jsonEncode(rule.actionConfig)),
            riskLevel: Value(rule.riskLevel.levelNumber),
            requiresConfirmation: Value(rule.requiresConfirmation),
            allowPrivateNotesAccess: Value(rule.allowPrivateNotesAccess),
            maxExecutionsPerHour: Value(rule.maxExecutionsPerHour),
            maxRetries: Value(rule.maxRetries),
            retryBackoffSeconds: Value(rule.retryBackoffSeconds),
            nextScheduledUtcMs: Value(rule.nextScheduledUtcMs),
            lastExecutedUtcMs: Value(rule.lastExecutedUtcMs),
            lastStatus: Value(rule.lastStatus?.wireValue),
            lastFailureMessage: Value(rule.lastFailureMessage),
            createdAtUtcMs: rule.createdAtUtcMs,
            updatedAtUtcMs: rule.updatedAtUtcMs,
            deletedAtUtcMs: Value(rule.deletedAtUtcMs),
          ),
        );
  }

  Future<void> deleteRulePermanently(String ruleId) async {
    await (db.delete(
      db.automationRules,
    )..where((t) => t.id.equals(ruleId))).go();
  }

  Future<void> softDeleteRule(String ruleId, {required int nowUtcMs}) async {
    await (db.update(
      db.automationRules,
    )..where((t) => t.id.equals(ruleId))).write(
      db_schema.AutomationRulesCompanion(
        enabled: const Value(false),
        deletedAtUtcMs: Value(nowUtcMs),
        updatedAtUtcMs: Value(nowUtcMs),
        nextScheduledUtcMs: const Value(null),
      ),
    );
  }

  /// Atomically claims an idempotent execution slot using SQLite UNIQUE constraint.
  /// Returns `false` cleanly if [record.idempotencyKey] was already processed.
  Future<bool> tryClaimExecution(AutomationExecutionRecord record) async {
    return db.transaction(() async {
      final existing =
          await (db.select(db.automationExecutions)
                ..where((t) => t.idempotencyKey.equals(record.idempotencyKey)))
              .getSingleOrNull();
      if (existing != null) {
        return false;
      }
      await db
          .into(db.automationExecutions)
          .insert(
            db_schema.AutomationExecutionsCompanion.insert(
              id: record.id,
              ruleId: record.ruleId,
              ruleVersionAtExecution: record.ruleVersionAtExecution,
              idempotencyKey: record.idempotencyKey,
              correlationChainJson: Value(jsonEncode(record.correlationChain)),
              triggerSource: record.triggerSource,
              eventPayloadJson: Value(jsonEncode(record.eventPayload)),
              status: record.status.wireValue,
              failureCategory: Value(record.failureCategory.wireValue),
              attemptCount: Value(record.attemptCount),
              resultSummary: Value(record.resultSummary),
              createdTargetId: Value(record.createdTargetId),
              createdTargetKind: Value(record.createdTargetKind),
              compensatingUndoJson: Value(jsonEncode(record.compensatingUndo)),
              executedAtUtcMs: record.executedAtUtcMs,
              completedAtUtcMs: Value(record.completedAtUtcMs),
            ),
          );
      await _pruneExcessExecutionsForRule(
        record.ruleId,
        maxPersistedExecutionsPerRule,
      );
      return true;
    });
  }

  /// Enforces bounded retention on persisted AI conversations and per-rule
  /// automation execution logs so unbounded growth cannot degrade SQLite size.
  Future<({int conversationsPruned, int executionsPruned})>
  pruneRetentionLimits({
    int maxConversations = maxPersistedConversations,
    int maxExecutionsPerRule = maxPersistedExecutionsPerRule,
  }) {
    return db.transaction(() async {
      final convCount = await _pruneExcessConversations(maxConversations);
      final rules = await db.select(db.automationRules).get();
      var execCount = 0;
      for (final rule in rules) {
        execCount += await _pruneExcessExecutionsForRule(
          rule.id,
          maxExecutionsPerRule,
        );
      }
      return (conversationsPruned: convCount, executionsPruned: execCount);
    });
  }

  Future<int> _pruneExcessConversations(int maxCount) async {
    if (maxCount < 1) return 0;
    final rows =
        await (db.select(db.aiConversations)
              ..where((t) => t.deletedAtUtcMs.isNull())
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.updatedAtUtcMs,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    if (rows.length <= maxCount) return 0;
    final dropIds = [for (final r in rows.skip(maxCount)) r.id];
    await (db.delete(
      db.aiConversations,
    )..where((t) => t.id.isIn(dropIds))).go();
    return dropIds.length;
  }

  Future<int> _pruneExcessExecutionsForRule(String ruleId, int maxCount) async {
    if (maxCount < 1) return 0;
    final rows =
        await (db.select(db.automationExecutions)
              ..where((t) => t.ruleId.equals(ruleId))
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.executedAtUtcMs,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    if (rows.length <= maxCount) return 0;
    final dropIds = [for (final r in rows.skip(maxCount)) r.id];
    await (db.delete(
      db.automationExecutions,
    )..where((t) => t.id.isIn(dropIds))).go();
    return dropIds.length;
  }

  Future<void> updateExecution(AutomationExecutionRecord record) async {
    await (db.update(
      db.automationExecutions,
    )..where((t) => t.id.equals(record.id))).write(
      db_schema.AutomationExecutionsCompanion(
        status: Value(record.status.wireValue),
        failureCategory: Value(record.failureCategory.wireValue),
        attemptCount: Value(record.attemptCount),
        resultSummary: Value(record.resultSummary),
        createdTargetId: Value(record.createdTargetId),
        createdTargetKind: Value(record.createdTargetKind),
        compensatingUndoJson: Value(jsonEncode(record.compensatingUndo)),
        completedAtUtcMs: Value(record.completedAtUtcMs),
      ),
    );
  }

  Future<AutomationExecutionRecord?> getExecution(String id) async {
    final row = await (db.select(
      db.automationExecutions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapExecution(row);
  }

  Future<List<AutomationExecutionRecord>> listExecutions({
    String? ruleId,
    int limit = 80,
  }) async {
    final q = db.select(db.automationExecutions);
    if (ruleId != null) {
      q.where((t) => t.ruleId.equals(ruleId));
    }
    q.orderBy([
      (t) =>
          OrderingTerm(expression: t.executedAtUtcMs, mode: OrderingMode.desc),
    ]);
    q.limit(limit);
    final rows = await q.get();
    return [for (final r in rows) _mapExecution(r)];
  }

  Future<int> countExecutionsInWindow(
    String ruleId, {
    required int sinceUtcMs,
  }) async {
    final rows =
        await (db.select(db.automationExecutions)..where(
              (t) =>
                  t.ruleId.equals(ruleId) &
                  t.executedAtUtcMs.isBiggerOrEqualValue(sinceUtcMs),
            ))
            .get();
    return rows
        .where(
          (r) =>
              r.status != AutomationExecutionStatus.skippedDuplicate.wireValue,
        )
        .length;
  }

  Future<List<AutomationRule>> listDueScheduledRules(int nowUtcMs) async {
    final rows =
        await (db.select(db.automationRules)..where(
              (t) =>
                  t.deletedAtUtcMs.isNull() &
                  t.enabled.equals(true) &
                  t.nextScheduledUtcMs.isNotNull() &
                  t.nextScheduledUtcMs.isSmallerOrEqualValue(nowUtcMs),
            ))
            .get();
    return [for (final r in rows) _mapRule(r)];
  }

  static Set<AiDataCategory> _decodeCategories(String jsonStr) {
    try {
      final raw = jsonDecode(jsonStr);
      if (raw is! List) return AiDataCategory.defaultPermittedSet();
      final out = <AiDataCategory>{};
      for (final item in raw) {
        final parsed = AiDataCategory.tryParse(item?.toString());
        if (parsed != null && !parsed.neverExportable) {
          out.add(parsed);
        }
      }
      return out;
    } catch (_) {
      return AiDataCategory.defaultPermittedSet();
    }
  }

  static AutomationRule _mapRule(db_schema.AutomationRule r) {
    final condRaw = _decodeList(r.conditionsJson);
    return AutomationRule(
      id: r.id,
      ruleVersion: r.ruleVersion,
      name: r.name,
      description: r.description,
      enabled: r.enabled,
      pausedUntilUtcMs: r.pausedUntilUtcMs,
      triggerType: AutomationTriggerType.tryParse(r.triggerType),
      triggerConfig: _decodeMap(r.triggerConfigJson),
      conditions: [
        for (final c in condRaw)
          if (c is Map<String, dynamic>) AutomationCondition.fromJson(c),
      ],
      actionType: AutomationActionType.tryParse(r.actionType),
      actionConfig: _decodeMap(r.actionConfigJson),
      requiresConfirmation: r.requiresConfirmation,
      allowPrivateNotesAccess: r.allowPrivateNotesAccess,
      maxExecutionsPerHour: r.maxExecutionsPerHour,
      maxRetries: r.maxRetries,
      retryBackoffSeconds: r.retryBackoffSeconds,
      nextScheduledUtcMs: r.nextScheduledUtcMs,
      lastExecutedUtcMs: r.lastExecutedUtcMs,
      lastStatus: r.lastStatus == null
          ? null
          : AutomationExecutionStatus.tryParse(r.lastStatus),
      lastFailureMessage: r.lastFailureMessage,
      createdAtUtcMs: r.createdAtUtcMs,
      updatedAtUtcMs: r.updatedAtUtcMs,
      deletedAtUtcMs: r.deletedAtUtcMs,
    );
  }

  static AutomationExecutionRecord _mapExecution(
    db_schema.AutomationExecution r,
  ) {
    return AutomationExecutionRecord(
      id: r.id,
      ruleId: r.ruleId,
      ruleVersionAtExecution: r.ruleVersionAtExecution,
      idempotencyKey: r.idempotencyKey,
      correlationChain: [
        for (final x in _decodeList(r.correlationChainJson)) x.toString(),
      ],
      triggerSource: r.triggerSource,
      eventPayload: _decodeMap(r.eventPayloadJson),
      status: AutomationExecutionStatus.tryParse(r.status),
      failureCategory: AutomationFailureCategory.tryParse(r.failureCategory),
      attemptCount: r.attemptCount,
      resultSummary: r.resultSummary,
      createdTargetId: r.createdTargetId,
      createdTargetKind: r.createdTargetKind,
      compensatingUndo: _decodeMap(r.compensatingUndoJson),
      executedAtUtcMs: r.executedAtUtcMs,
      completedAtUtcMs: r.completedAtUtcMs,
    );
  }

  static Map<String, dynamic> _decodeMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (_) {
      return const {};
    }
  }

  static List<dynamic> _decodeList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded : const [];
    } catch (_) {
      return const [];
    }
  }
}
