import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/bootstrap/app_state_providers.dart';
import '../../application/services/ai_assistant_service.dart';
import '../../application/services/automation_engine_service.dart';
import '../../core/identifiers/id_generator.dart';
import '../../core/security/sensitive_data_redactor.dart';
import '../../domain/entities/ai_assistant.dart';
import '../../domain/entities/automation.dart';
import '../../domain/services/ai_provider_contract.dart';
import '../../infrastructure/repositories/drift_ai_automation_repository.dart';

enum AiAutomationTab { assistant, automation, settings }

final class AiAutomationState {
  const AiAutomationState({
    this.loading = true,
    this.isGenerating = false,
    this.activeTab = AiAutomationTab.assistant,
    this.preferences,
    this.hasEphemeralKey = false,
    this.availability,
    this.selectedCapability = AiCapability.naturalLanguageEntry,
    this.requestedCategories = const {
      AiDataCategory.tasksAndSchedule,
      AiDataCategory.goalsAndProjects,
      AiDataCategory.analyticsSummaries,
    },
    this.contextPreview,
    this.conversations = const [],
    this.activeConversationId,
    this.messages = const [],
    this.lastPromptText = '',
    this.rules = const [],
    this.executions = const [],
    this.inAppNotices = const [],
    this.statusMessage,
    this.errorMessage,
  });

  final bool loading;
  final bool isGenerating;
  final AiAutomationTab activeTab;
  final AiPreferencesConfig? preferences;
  final bool hasEphemeralKey;
  final AiProviderAvailability? availability;
  final AiCapability selectedCapability;
  final Set<AiDataCategory> requestedCategories;
  final AiContextEnvelope? contextPreview;
  final List<AiConversationRecord> conversations;
  final String? activeConversationId;
  final List<AiMessageRecord> messages;
  final String lastPromptText;
  final List<AutomationRule> rules;
  final List<AutomationExecutionRecord> executions;
  final List<AutomationInAppNotice> inAppNotices;
  final String? statusMessage;
  final String? errorMessage;

  AiAutomationState copyWith({
    bool? loading,
    bool? isGenerating,
    AiAutomationTab? activeTab,
    AiPreferencesConfig? preferences,
    bool? hasEphemeralKey,
    AiProviderAvailability? availability,
    bool clearAvailability = false,
    AiCapability? selectedCapability,
    Set<AiDataCategory>? requestedCategories,
    AiContextEnvelope? contextPreview,
    bool clearContextPreview = false,
    List<AiConversationRecord>? conversations,
    String? activeConversationId,
    bool clearActiveConversation = false,
    List<AiMessageRecord>? messages,
    String? lastPromptText,
    List<AutomationRule>? rules,
    List<AutomationExecutionRecord>? executions,
    List<AutomationInAppNotice>? inAppNotices,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AiAutomationState(
      loading: loading ?? this.loading,
      isGenerating: isGenerating ?? this.isGenerating,
      activeTab: activeTab ?? this.activeTab,
      preferences: preferences ?? this.preferences,
      hasEphemeralKey: hasEphemeralKey ?? this.hasEphemeralKey,
      availability: clearAvailability
          ? null
          : (availability ?? this.availability),
      selectedCapability: selectedCapability ?? this.selectedCapability,
      requestedCategories: requestedCategories ?? this.requestedCategories,
      contextPreview: clearContextPreview
          ? null
          : (contextPreview ?? this.contextPreview),
      conversations: conversations ?? this.conversations,
      activeConversationId: clearActiveConversation
          ? null
          : (activeConversationId ?? this.activeConversationId),
      messages: messages ?? this.messages,
      lastPromptText: lastPromptText ?? this.lastPromptText,
      rules: rules ?? this.rules,
      executions: executions ?? this.executions,
      inAppNotices: inAppNotices ?? this.inAppNotices,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final class AiAutomationController extends Notifier<AiAutomationState> {
  static const UuidV4Generator _ids = UuidV4Generator();
  AiCancellationToken? _activeCancellation;

  @override
  AiAutomationState build() {
    ref.watch(storageBootstrapProvider.select((s) => s.phase));
    ref.onDispose(() {
      _activeCancellation?.cancel();
      _activeCancellation = null;
    });
    Future.microtask(reload);
    return const AiAutomationState();
  }

  ({
    AiAssistantService ai,
    AutomationEngineService automation,
    DriftAiAutomationRepository repo,
    AiSessionKeyVault vault,
  })?
  _wired() {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return null;
    final analytics = ref
        .read(storageBootstrapProvider.notifier)
        .activeAnalyticsService;
    final vault = ref.read(aiSessionKeyVaultProvider);
    final overrides = ref.read(aiProviderOverridesProvider);
    return (
      ai: createAiAssistantService(
        db,
        keyVault: vault,
        analyticsService: analytics,
        providerOverrides: overrides,
      ),
      automation: createAutomationEngineService(
        db,
        analyticsService: analytics,
        notificationAdapter: ref.read(notificationAdapterProvider),
      ),
      repo: DriftAiAutomationRepository(db),
      vault: vault,
    );
  }

  void setTab(AiAutomationTab tab) =>
      state = state.copyWith(activeTab: tab, clearError: true);

  void setCapability(AiCapability cap) =>
      state = state.copyWith(selectedCapability: cap);

  Future<void> reload() async {
    final wired = _wired();
    if (wired == null) {
      state = state.copyWith(loading: false);
      return;
    }
    try {
      final prefs = await wired.ai.loadPreferences();
      final rules = await wired.automation.listRules();
      final executions = await wired.automation.listExecutions(limit: 80);
      final convs = prefs.persistConversationHistory
          ? await wired.repo.listConversations()
          : const <AiConversationRecord>[];
      final activeConvId = state.activeConversationId ?? convs.firstOrNull?.id;
      final msgs = (prefs.persistConversationHistory && activeConvId != null)
          ? await wired.repo.listMessages(activeConvId)
          : state.messages;
      final preview = prefs.assistantEnabled
          ? await wired.ai.buildContextPreview(
              prefs: prefs,
              requestedCategories: state.requestedCategories,
            )
          : null;
      if (!ref.mounted) return;
      state = state.copyWith(
        loading: false,
        preferences: prefs,
        hasEphemeralKey: wired.vault.hasKey(prefs.providerKind),
        conversations: convs,
        activeConversationId: activeConvId,
        messages: msgs,
        rules: rules,
        executions: executions,
        contextPreview: preview,
        clearContextPreview: !prefs.assistantEnabled,
        clearError: true,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        loading: false,
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<void> updatePreferences(
    AiPreferencesConfig next, {
    String? statusNote,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      final saved = await wired.ai.savePreferences(next);
      final preview = saved.assistantEnabled
          ? await wired.ai.buildContextPreview(
              prefs: saved,
              requestedCategories: state.requestedCategories,
            )
          : null;
      if (!ref.mounted) return;
      state = state.copyWith(
        preferences: saved,
        hasEphemeralKey: wired.vault.hasKey(saved.providerKind),
        contextPreview: preview,
        clearContextPreview: !saved.assistantEnabled,
        clearAvailability: true,
        statusMessage: statusNote ?? 'Saved AI & privacy settings.',
        clearError: true,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  void setEphemeralApiKey(AiProviderKind kind, String key) {
    final wired = _wired();
    if (wired == null) return;
    try {
      wired.vault.setKey(kind, key);
      state = state.copyWith(
        hasEphemeralKey: wired.vault.hasKey(kind),
        statusMessage: key.trim().isEmpty
            ? 'Cleared in-memory session key.'
            : 'Stored session API key in RAM only (never written to disk).',
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  void clearAllEphemeralKeys() {
    final wired = _wired();
    if (wired == null) return;
    wired.vault.clearAll();
    state = state.copyWith(
      hasEphemeralKey: false,
      statusMessage: 'All in-memory AI API keys cleared.',
      clearError: true,
    );
  }

  Future<void> checkAvailability() async {
    final wired = _wired();
    final prefs = state.preferences;
    if (wired == null || prefs == null) return;
    try {
      final avail = await wired.ai.checkProviderAvailability(prefs);
      if (!ref.mounted) return;
      state = state.copyWith(
        availability: avail,
        statusMessage: avail.summary,
        clearError: true,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<void> toggleRequestedCategory(
    AiDataCategory cat,
    bool selected,
  ) async {
    if (cat.neverExportable) return;
    final next = Set<AiDataCategory>.of(state.requestedCategories);
    if (selected) {
      next.add(cat);
    } else {
      next.remove(cat);
    }
    state = state.copyWith(requestedCategories: next);
    final wired = _wired();
    final prefs = state.preferences;
    if (wired == null || prefs == null || !prefs.assistantEnabled) return;
    final preview = await wired.ai.buildContextPreview(
      prefs: prefs,
      requestedCategories: next,
    );
    if (!ref.mounted) return;
    state = state.copyWith(contextPreview: preview);
  }

  Future<AiContextEnvelope?> buildPreviewNow() async {
    final wired = _wired();
    final prefs = state.preferences;
    if (wired == null || prefs == null) return null;
    final preview = await wired.ai.buildContextPreview(
      prefs: prefs,
      requestedCategories: state.requestedCategories,
    );
    if (ref.mounted) {
      state = state.copyWith(contextPreview: preview);
    }
    return preview;
  }

  Future<void> sendPrompt(
    String rawPrompt, {
    bool perCallExternalConsentGranted = false,
    bool perCallSensitiveConsentGranted = false,
  }) async {
    final wired = _wired();
    final prefs = state.preferences;
    if (wired == null || prefs == null) return;
    _activeCancellation?.cancel();
    final token = AiCancellationToken();
    _activeCancellation = token;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final convId = state.activeConversationId ?? _ids.nextId();
    final userMsg = AiMessageRecord(
      id: _ids.nextId(),
      conversationId: convId,
      role: 'user',
      content: SensitiveDataRedactor.redactText(
        rawPrompt.trim(),
        maxLength: 2000,
      ),
      isAiGenerated: false,
      createdAtUtcMs: nowMs,
    );
    state = state.copyWith(
      isGenerating: true,
      lastPromptText: rawPrompt.trim(),
      activeConversationId: convId,
      messages: [...state.messages, userMsg],
      clearError: true,
      clearStatus: true,
    );

    try {
      final outcome = await wired.ai.submitPrompt(
        prefs: prefs,
        capability: state.selectedCapability,
        prompt: rawPrompt,
        requestedCategories: state.requestedCategories,
        perCallExternalConsentGranted: perCallExternalConsentGranted,
        perCallSensitiveConsentGranted: perCallSensitiveConsentGranted,
        conversationId: convId,
        cancellationToken: token,
      );
      if (!ref.mounted) return;
      final convs = prefs.persistConversationHistory
          ? await wired.repo.listConversations()
          : state.conversations;
      state = state.copyWith(
        isGenerating: false,
        conversations: convs,
        contextPreview: outcome.contextPreview,
        messages: [...state.messages, outcome.message],
        statusMessage: outcome.message.errorMessage == null
            ? 'Suggestion ready for your review.'
            : null,
        errorMessage: outcome.message.errorMessage != null
            ? outcome.message.content
            : null,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isGenerating: false,
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  void stopGeneration() {
    _activeCancellation?.cancel();
    state = state.copyWith(
      isGenerating: false,
      statusMessage: 'Stopped assistant request.',
    );
  }

  Future<String?> applyMessageProposal(AiMessageRecord msg) async {
    final wired = _wired();
    final proposal = msg.proposal;
    final prefs = state.preferences;
    if (wired == null || proposal == null || prefs == null) return null;
    try {
      final res = await wired.ai.applyReviewedProposal(
        proposal: proposal,
        messageId: msg.id,
        updatePersistedStatus: prefs.persistConversationHistory,
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      if (!ref.mounted) return res.createdEntityId;
      state = state.copyWith(
        messages: [
          for (final m in state.messages)
            if (m.id == msg.id)
              AiMessageRecord(
                id: m.id,
                conversationId: m.conversationId,
                role: m.role,
                content: m.content,
                proposal: m.proposal,
                proposalStatus: AiProposalStatus.applied,
                isAiGenerated: m.isAiGenerated,
                latencyMs: m.latencyMs,
                promptTokens: m.promptTokens,
                completionTokens: m.completionTokens,
                errorMessage: m.errorMessage,
                createdAtUtcMs: m.createdAtUtcMs,
              )
            else
              m,
        ],
        statusMessage: res.summary,
        clearError: true,
      );
      return res.createdEntityId;
    } catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return null;
    }
  }

  Future<void> rejectMessageProposal(AiMessageRecord msg) async {
    final wired = _wired();
    final prefs = state.preferences;
    if (wired == null || prefs == null) return;
    await wired.ai.rejectProposal(
      msg.id,
      persisted: prefs.persistConversationHistory,
    );
    if (!ref.mounted) return;
    state = state.copyWith(
      messages: [
        for (final m in state.messages)
          if (m.id == msg.id)
            AiMessageRecord(
              id: m.id,
              conversationId: m.conversationId,
              role: m.role,
              content: m.content,
              proposal: m.proposal,
              proposalStatus: AiProposalStatus.rejected,
              isAiGenerated: m.isAiGenerated,
              latencyMs: m.latencyMs,
              promptTokens: m.promptTokens,
              completionTokens: m.completionTokens,
              errorMessage: m.errorMessage,
              createdAtUtcMs: m.createdAtUtcMs,
            )
          else
            m,
      ],
      statusMessage: 'Draft dismissed without changes.',
    );
  }

  void startNewConversation() {
    state = state.copyWith(
      clearActiveConversation: true,
      messages: const [],
      statusMessage: 'Started new conversation.',
      clearError: true,
    );
  }

  Future<void> selectConversation(String convId) async {
    final wired = _wired();
    if (wired == null) return;
    final msgs = await wired.repo.listMessages(convId);
    if (!ref.mounted) return;
    state = state.copyWith(activeConversationId: convId, messages: msgs);
  }

  Future<void> deleteConversation(String convId) async {
    final wired = _wired();
    if (wired == null) return;
    await wired.repo.deleteConversation(convId);
    final convs = await wired.repo.listConversations();
    if (!ref.mounted) return;
    state = state.copyWith(
      conversations: convs,
      clearActiveConversation: state.activeConversationId == convId,
      messages: state.activeConversationId == convId
          ? const []
          : state.messages,
      statusMessage: 'Deleted local conversation (external providers retain nothing locally deleted).',
    );
  }

  Future<void> clearAllHistory() async {
    final wired = _wired();
    if (wired == null) return;
    await wired.repo.clearAllConversations();
    if (!ref.mounted) return;
    state = state.copyWith(
      conversations: const [],
      clearActiveConversation: true,
      messages: const [],
      statusMessage: 'Cleared all local assistant conversations.',
    );
  }

  // ---- Subsystem B: Deterministic Automation Engine (AI-independent) ----

  Future<bool> saveRule(AutomationRule draft) async {
    final wired = _wired();
    if (wired == null) return false;
    try {
      await wired.automation.saveRule(draft);
      await reload();
      if (ref.mounted) {
        state = state.copyWith(
          statusMessage: 'Saved automation rule "${draft.name}".',
        );
      }
      return true;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          errorMessage: SensitiveDataRedactor.redactError(e),
        );
      }
      return false;
    }
  }

  Future<void> toggleRule(String ruleId, bool enabled) async {
    final wired = _wired();
    if (wired == null) return;
    await wired.automation.setRuleEnabled(ruleId, enabled);
    await reload();
  }

  Future<void> pauseRule24h(String ruleId) async {
    final wired = _wired();
    if (wired == null) return;
    await wired.automation.pauseRuleUntil(
      ruleId,
      DateTime.now().toUtc().add(const Duration(hours: 24)),
    );
    await reload();
    if (ref.mounted) {
      state = state.copyWith(statusMessage: 'Paused rule for 24 hours.');
    }
  }

  Future<void> duplicateRule(AutomationRule rule) async {
    final wired = _wired();
    if (wired == null) return;
    await wired.automation.duplicateRule(rule);
    await reload();
  }

  Future<void> deleteRule(String ruleId) async {
    final wired = _wired();
    if (wired == null) return;
    await wired.automation.deleteRule(ruleId);
    await reload();
    if (ref.mounted) {
      state = state.copyWith(statusMessage: 'Deleted automation rule.');
    }
  }

  Future<void> runRuleManually(AutomationRule rule) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      final exec = await wired.automation.invokeRuleManually(
        ruleId: rule.id,
        eventContext: <String, dynamic>{
          'entityType': 'manual',
          'entityId': rule.id,
          'status': 'manual',
        },
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      await reload();
      if (ref.mounted) {
        state = state.copyWith(
          inAppNotices: [
            ...wired.automation.inAppNotices,
            ...state.inAppNotices,
          ].take(15).toList(),
          statusMessage: exec.resultSummary,
          clearError: true,
        );
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          errorMessage: SensitiveDataRedactor.redactError(e),
        );
      }
    }
  }

  Future<String> dryRunRule(AutomationRule rule) async {
    final wired = _wired();
    if (wired == null) return 'Database not ready.';
    final res = await wired.automation.dryRunRule(
      rule,
      sampleContext: const <String, dynamic>{
        'entityType': 'task',
        'status': 'completed',
        'priority': 'high',
        'isCompleted': true,
        'hasDueDate': true,
        'numericValue': 30,
      },
    );
    if (ref.mounted) {
      state = state.copyWith(
        statusMessage: 'Dry-run test: ${res.previewSummary}',
      );
    }
    return res.previewSummary;
  }

  Future<void> evaluateDueRulesNow() async {
    final wired = _wired();
    if (wired == null) return;
    final ran = await wired.automation.evaluateDueScheduledRulesOnForeground();
    await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
    await reload();
    if (ref.mounted) {
      state = state.copyWith(
        inAppNotices: [
          ...wired.automation.inAppNotices,
          ...state.inAppNotices,
        ].take(15).toList(),
        statusMessage:
            'Evaluated due scheduled rules (${ran.length} processed).',
      );
    }
  }

  Future<void> approveExecution(String execId) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      final exec = await wired.automation.approvePendingExecution(execId);
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      await reload();
      if (ref.mounted) {
        state = state.copyWith(statusMessage: exec.resultSummary);
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          errorMessage: SensitiveDataRedactor.redactError(e),
        );
      }
    }
  }

  Future<void> rejectExecution(String execId) async {
    final wired = _wired();
    if (wired == null) return;
    await wired.automation.rejectPendingExecution(execId);
    await reload();
  }

  Future<void> undoExecution(String execId) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      final exec = await wired.automation.undoExecution(execId);
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      await reload();
      if (ref.mounted) {
        state = state.copyWith(statusMessage: exec.resultSummary);
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          errorMessage: SensitiveDataRedactor.redactError(e),
        );
      }
    }
  }

  Future<void> retryExecution(String execId) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      final exec = await wired.automation.retryFailedExecution(execId);
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      await reload();
      if (ref.mounted) {
        state = state.copyWith(statusMessage: exec.resultSummary);
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          errorMessage: SensitiveDataRedactor.redactError(e),
        );
      }
    }
  }

  void dismissNotice(String id) {
    state = state.copyWith(
      inAppNotices: state.inAppNotices.where((n) => n.id != id).toList(),
    );
  }
}

final aiAutomationControllerProvider =
    NotifierProvider.autoDispose<AiAutomationController, AiAutomationState>(
      AiAutomationController.new,
    );
