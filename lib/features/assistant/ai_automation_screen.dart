import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/bootstrap/app_state_providers.dart';
import '../../app/design_system/app_components.dart';
import '../../app/design_system/design_tokens.dart';
import '../../app/routing/app_destinations.dart';
import '../../app/states/universal_state_widgets.dart';
import '../../domain/entities/ai_assistant.dart';
import '../../domain/entities/automation.dart';
import 'ai_automation_controller.dart';
import 'automation_rule_dialog.dart';

/// Optional Intelligent Assistant, Deterministic Automation Center, and AI Privacy Settings.
class AiAutomationScreen extends ConsumerStatefulWidget {
  const AiAutomationScreen({super.key});

  @override
  ConsumerState<AiAutomationScreen> createState() => _AiAutomationScreenState();
}

class _AiAutomationScreenState extends ConsumerState<AiAutomationScreen> {
  final TextEditingController _promptCtrl = TextEditingController();
  final TextEditingController _endpointCtrl = TextEditingController();
  final TextEditingController _modelCtrl = TextEditingController();
  final TextEditingController _apiKeyCtrl = TextEditingController();
  String? _endpointInlineError;
  bool _syncedControllers = false;

  @override
  void dispose() {
    _promptCtrl.dispose();
    _endpointCtrl.dispose();
    _modelCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  void _syncPrefsToInputs(AiPreferencesConfig? prefs) {
    if (prefs == null || _syncedControllers) return;
    _syncedControllers = true;
    _endpointCtrl.text = prefs.endpointUrl;
    _modelCtrl.text = prefs.modelId;
  }

  Future<void> _handleSend(
    AiAutomationState state,
    AiAutomationController ctrl,
  ) async {
    final text = _promptCtrl.text.trim();
    if (text.isEmpty) return;
    final prefs = state.preferences;
    if (prefs == null) return;

    var extConsent = false;
    var sensConsent = false;
    final preview = await ctrl.buildPreviewNow();
    if (!mounted) return;

    final needsSensitive = state.requestedCategories.any(
      (c) => c.isSensitivePrivate && prefs.permittedCategories.contains(c),
    );
    if (prefs.providerKind.isExternal || needsSensitive) {
      final cats = (preview?.includedCategories ?? state.requestedCategories)
          .map((c) => c.label)
          .join(', ');
      final ok = await showAppConfirmDialog(
        context: context,
        title: prefs.providerKind.isExternal
            ? 'Confirm External AI Transmission'
            : 'Confirm Sensitive Context Access',
        message:
            'Provider: ${prefs.providerKind.label} (${prefs.modelId})\n'
            '${prefs.providerKind.isExternal ? 'Endpoint: ${prefs.endpointUrl}\nData will leave this device.\n' : ''}'
            'Authorized categories: ${cats.isEmpty ? 'None' : cats}\n'
            'Characters in payload: ${preview?.estimatedCharCount ?? 0}.\n\n'
            'Note: Clearing local history later does not delete data sent externally.',
        confirmLabel: 'Authorize This Request',
      );
      if (!ok || !mounted) return;
      extConsent = prefs.providerKind.isExternal;
      sensConsent = needsSensitive;
    }

    _promptCtrl.clear();
    await ctrl.sendPrompt(
      text,
      perCallExternalConsentGranted: extConsent,
      perCallSensitiveConsentGranted: sensConsent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiAutomationControllerProvider);
    final ctrl = ref.read(aiAutomationControllerProvider.notifier);
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final pad = AppSpacing.scaled(AppSpacing.md, density);
    _syncPrefsToInputs(state.preferences);

    if (state.loading || storage.phase == StorageInitPhase.loading) {
      return const AppLoadingView(
        message: 'Loading AI & Automation controls...',
      );
    }
    if (state.preferences == null) {
      return const AppEmptyStateView(
        title: 'Local database unavailable',
        description: 'Initialize local storage first to manage AI privacy permissions and automation rules.',
      );
    }

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.maxContentWidth,
        ),
        child: ListView(
          padding: EdgeInsets.all(pad),
          children: [
            AppSectionHeader(
              title: 'Optional AI & Automation',
              subtitle: 'Off-by-default intelligent drafts & deterministic local automation rules.',
              trailing: AppSecondaryButton(
                label: 'Back to Settings',
                icon: Icons.arrow_back,
                onPressed: () => context.go(AppDestination.settings.path),
              ),
            ),
            SizedBox(height: pad),
            if (state.statusMessage != null) ...[
              Semantics(
                liveRegion: true,
                child: AppCard(
                  density: density,
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline, size: 18),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(child: Text(state.statusMessage!)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (state.errorMessage != null) ...[
              Semantics(
                liveRegion: true,
                child: AppCard(
                  density: density,
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        color: Theme.of(context).colorScheme.error,
                        size: 18,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          state.errorMessage!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                ChoiceChip(
                  label: const Text('Intelligent Assistant'),
                  selected: state.activeTab == AiAutomationTab.assistant,
                  onSelected: (_) => ctrl.setTab(AiAutomationTab.assistant),
                ),
                ChoiceChip(
                  label: const Text('Automation Center (Offline)'),
                  selected: state.activeTab == AiAutomationTab.automation,
                  onSelected: (_) => ctrl.setTab(AiAutomationTab.automation),
                ),
                ChoiceChip(
                  label: const Text('AI & Privacy Settings'),
                  selected: state.activeTab == AiAutomationTab.settings,
                  onSelected: (_) => ctrl.setTab(AiAutomationTab.settings),
                ),
              ],
            ),
            SizedBox(height: pad),
            switch (state.activeTab) {
              AiAutomationTab.assistant => _buildAssistantTab(
                context,
                state,
                ctrl,
                density,
              ),
              AiAutomationTab.automation => _buildAutomationTab(
                context,
                state,
                ctrl,
                density,
              ),
              AiAutomationTab.settings => _buildSettingsTab(
                context,
                state,
                ctrl,
                density,
              ),
            },
          ],
        ),
      ),
    );
  }

  Widget _buildAssistantTab(
    BuildContext context,
    AiAutomationState state,
    AiAutomationController ctrl,
    AppDensityMode density,
  ) {
    final prefs = state.preferences!;
    final disabled =
        !prefs.assistantEnabled ||
        prefs.providerKind == AiProviderKind.disabled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          density: density,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppStatusBadge(
                    label: disabled
                        ? 'AI Disabled — Full App Functional Offline'
                        : prefs.providerKind.label,
                    tone: disabled
                        ? AppSemanticTone.neutral
                        : (prefs.providerKind.isExternal
                              ? AppSemanticTone.warning
                              : AppSemanticTone.info),
                    icon: disabled
                        ? Icons.shield_outlined
                        : (prefs.providerKind.isExternal
                              ? Icons.cloud_upload_outlined
                              : Icons.memory_outlined),
                  ),
                  if (!disabled)
                    AppStatusBadge(
                      label: 'Model: ${prefs.modelId}',
                      tone: AppSemanticTone.neutral,
                      icon: Icons.smart_toy_outlined,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                disabled
                    ? 'The Intelligent Assistant is off by default. Enable a local deterministic helper, loopback server, or opt-in external HTTPS endpoint in AI & Privacy Settings.'
                    : 'AI suggestions are untrusted drafts until you review and apply them. Never treated as verified facts or study mastery.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (disabled) ...[
                const SizedBox(height: AppSpacing.sm),
                AppPrimaryButton(
                  label: 'Configure Optional AI',
                  icon: Icons.tune,
                  onPressed: () => ctrl.setTab(AiAutomationTab.settings),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          density: density,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Assistant Request & Context Scope',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<AiCapability>(
                initialValue: state.selectedCapability,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Capability'),
                items: [
                  for (final c in AiCapability.values)
                    DropdownMenuItem(value: c, child: Text(c.label)),
                ],
                onChanged: (v) {
                  if (v != null) ctrl.setCapability(v);
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Context categories requested (further filtered by privacy settings; security/keys never included):',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final cat in AiDataCategory.values)
                    if (!cat.neverExportable)
                      FilterChip(
                        label: Text(cat.label),
                        selected:
                            state.requestedCategories.contains(cat) &&
                            prefs.permittedCategories.contains(cat),
                        onSelected: prefs.permittedCategories.contains(cat)
                            ? (v) => ctrl.toggleRequestedCategory(cat, v)
                            : null,
                      ),
                ],
              ),
              if (state.contextPreview != null) ...[
                const SizedBox(height: AppSpacing.sm),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Preview Authorized Payload (${state.contextPreview!.estimatedCharCount} chars)',
                  ),
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                      ),
                      child: SelectableText(
                        state.contextPreview!.contextSummaryText.isEmpty
                            ? 'No context data will be sent for the current selection.'
                            : state.contextPreview!.contextSummaryText,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              AppTextInput(
                controller: _promptCtrl,
                label: 'Ask Assistant or Draft Entry',
                hintText: 'e.g. "task: Review Flutter routing tomorrow 30m" or "summarize progress"',
                maxLines: 3,
                enabled: !disabled && !state.isGenerating,
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppPrimaryButton(
                    label: state.isGenerating
                        ? 'Generating...'
                        : 'Send Request',
                    icon: Icons.send_outlined,
                    onPressed: disabled || state.isGenerating
                        ? null
                        : () => _handleSend(state, ctrl),
                  ),
                  if (state.isGenerating)
                    AppSecondaryButton(
                      label: 'Stop Generation',
                      icon: Icons.stop_circle_outlined,
                      onPressed: ctrl.stopGeneration,
                    ),
                  if (!state.isGenerating && state.lastPromptText.isNotEmpty)
                    AppSecondaryButton(
                      label: 'Retry Last',
                      icon: Icons.refresh,
                      onPressed: disabled
                          ? null
                          : () {
                              _promptCtrl.text = state.lastPromptText;
                            },
                    ),
                  AppSecondaryButton(
                    label: 'New Session',
                    icon: Icons.add_comment_outlined,
                    onPressed: ctrl.startNewConversation,
                  ),
                  if (prefs.persistConversationHistory &&
                      state.conversations.isNotEmpty)
                    AppSecondaryButton(
                      label: 'Clear History',
                      icon: Icons.delete_sweep_outlined,
                      onPressed: () async {
                        final ok = await showAppConfirmDialog(
                          context: context,
                          title: 'Clear local assistant history?',
                          message: 'Deletes locally stored assistant messages. Data previously sent to any external API is not recalled.',
                          confirmLabel: 'Clear Local History',
                        );
                        if (ok) await ctrl.clearAllHistory();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        if (state.messages.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          for (final msg in state.messages) ...[
            _buildMessageCard(context, msg, ctrl, density),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ],
    );
  }

  Widget _buildMessageCard(
    BuildContext context,
    AiMessageRecord msg,
    AiAutomationController ctrl,
    AppDensityMode density,
  ) {
    final proposal = msg.proposal;
    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppStatusBadge(
                label: msg.isAiGenerated
                    ? 'AI-Assisted Draft / Output'
                    : 'Your Request',
                tone: msg.isAiGenerated
                    ? AppSemanticTone.info
                    : AppSemanticTone.neutral,
                icon: msg.isAiGenerated
                    ? Icons.auto_awesome_outlined
                    : Icons.person_outline,
              ),
              if (msg.latencyMs != null)
                Text(
                  '${msg.latencyMs} ms',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          SelectableText(msg.content),
          if (msg.isAiGenerated) ...[
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              children: [
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: msg.content));
                  },
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('Copy Response'),
                ),
              ],
            ),
          ],
          if (proposal != null && proposal.kind != AiProposalKind.none) ...[
            const Divider(),
            Text(
              '${proposal.kind.label}: ${proposal.title}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (proposal.description.isNotEmpty) Text(proposal.description),
            if (proposal.suggestedMinutes != null)
              Text('Suggested duration: ${proposal.suggestedMinutes} min'),
            if (proposal.suggestedLocalDate != null)
              Text('Suggested date: ${proposal.suggestedLocalDate}'),
            if (proposal.suggestedMilestones.isNotEmpty) ...[
              const SizedBox(height: 4),
              for (final m in proposal.suggestedMilestones) Text('• $m'),
            ],
            const SizedBox(height: 4),
            Text(
              proposal.disclaimer,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            if (proposal.kind == AiProposalKind.searchQueryAssist)
              AppPrimaryButton(
                label: 'Open in Global Search',
                icon: Icons.search,
                onPressed: () => context.go(AppDestination.search.path),
              )
            else if (msg.proposalStatus == AiProposalStatus.pendingReview)
              Wrap(
                spacing: AppSpacing.xs,
                children: [
                  AppPrimaryButton(
                    label: 'Review & Apply Draft',
                    icon: Icons.check,
                    onPressed: () => ctrl.applyMessageProposal(msg),
                  ),
                  AppSecondaryButton(
                    label: 'Dismiss',
                    icon: Icons.close,
                    onPressed: () => ctrl.rejectMessageProposal(msg),
                  ),
                ],
              )
            else if (msg.proposalStatus == AiProposalStatus.applied)
              const AppStatusBadge(
                label: 'Applied to Tracker',
                tone: AppSemanticTone.success,
                icon: Icons.check_circle_outline,
              )
            else if (msg.proposalStatus == AiProposalStatus.rejected)
              const AppStatusBadge(
                label: 'Dismissed',
                tone: AppSemanticTone.neutral,
                icon: Icons.cancel_outlined,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildAutomationTab(
    BuildContext context,
    AiAutomationState state,
    AiAutomationController ctrl,
    AppDensityMode density,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          density: density,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Deterministic Local Automation Engine',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'Runs 100% locally offline with zero AI or network dependency. '
                'Scheduled triggers evaluate on app startup and manual check cleanly; '
                'background daemon wakeups are not claimed on unsupported targets.',
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppPrimaryButton(
                    label: 'New Automation Rule',
                    icon: Icons.add_task,
                    onPressed: () async {
                      final created = await showDialog<AutomationRule>(
                        context: context,
                        builder: (_) => const AutomationRuleEditorDialog(),
                      );
                      if (created != null) {
                        await ctrl.saveRule(created);
                      }
                    },
                  ),
                  AppSecondaryButton(
                    label: 'Evaluate Due Schedules Now',
                    icon: Icons.schedule,
                    onPressed: ctrl.evaluateDueRulesNow,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (state.inAppNotices.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Semantics(
            header: true,
            child: Text(
              'In-App Automation Notices',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final n in state.inAppNotices) ...[
            AppCard(
              density: density,
              child: Row(
                children: [
                  const Icon(Icons.notifications_active_outlined, size: 18),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(child: Text('${n.ruleName}: ${n.message}')),
                  IconButton(
                    tooltip: 'Dismiss notice ${n.ruleName}',
                    onPressed: () => ctrl.dismissNotice(n.id),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
        ],
        const SizedBox(height: AppSpacing.md),
        Semantics(
          header: true,
          child: Text(
            'Configured Rules (${state.rules.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (state.rules.isEmpty)
          const AppEmptyStateView(
            title: 'No automation rules yet',
            description: 'Create a deterministic trigger-condition-action rule to automate follow-ups, summaries, or reminders locally.',
          )
        else
          for (final rule in state.rules) ...[
            AppCard(
              density: density,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          rule.name,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      Semantics(
                        container: true,
                        label: 'Enable rule ${rule.name}',
                        child: Switch(
                          value: rule.enabled,
                          onChanged: (v) => ctrl.toggleRule(rule.id, v),
                        ),
                      ),
                    ],
                  ),
                  if (rule.description.isNotEmpty) Text(rule.description),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      AppStatusBadge(
                        label: rule.triggerType.label,
                        tone: AppSemanticTone.info,
                        icon: Icons.bolt_outlined,
                      ),
                      AppStatusBadge(
                        label: rule.riskLevel.label,
                        tone:
                            rule.riskLevel == AutomationRiskLevel.level3Mutating
                            ? AppSemanticTone.warning
                            : AppSemanticTone.neutral,
                        icon: Icons.shield_outlined,
                      ),
                      if (rule.lastStatus != null)
                        AppStatusBadge(
                          label: 'Last: ${rule.lastStatus!.label}',
                          tone:
                              rule.lastStatus ==
                                  AutomationExecutionStatus.failed
                              ? AppSemanticTone.error
                              : AppSemanticTone.success,
                          icon: Icons.history,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text('Action: ${rule.actionType.label}'),
                  if (rule.conditions.isNotEmpty)
                    Text(
                      'Conditions: ${rule.conditions.map((c) => '${c.field.label} ${c.operatorType.label} ${c.value}').join(' & ')}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      AppSecondaryButton(
                        label: 'Run Now',
                        semanticLabel: 'Run rule ${rule.name} now',
                        icon: Icons.play_arrow,
                        onPressed: () => ctrl.runRuleManually(rule),
                      ),
                      AppSecondaryButton(
                        label: 'Test Dry-Run',
                        semanticLabel: 'Test dry-run for ${rule.name}',
                        icon: Icons.science_outlined,
                        onPressed: () => ctrl.dryRunRule(rule),
                      ),
                      AppSecondaryButton(
                        label: 'Pause 24h',
                        semanticLabel: 'Pause rule ${rule.name} for 24 hours',
                        icon: Icons.pause_circle_outline,
                        onPressed: () => ctrl.pauseRule24h(rule.id),
                      ),
                      AppSecondaryButton(
                        label: 'Edit',
                        semanticLabel: 'Edit rule ${rule.name}',
                        icon: Icons.edit_outlined,
                        onPressed: () async {
                          final edited = await showDialog<AutomationRule>(
                            context: context,
                            builder: (_) =>
                                AutomationRuleEditorDialog(existing: rule),
                          );
                          if (edited != null) await ctrl.saveRule(edited);
                        },
                      ),
                      AppSecondaryButton(
                        label: 'Duplicate',
                        semanticLabel: 'Duplicate rule ${rule.name}',
                        icon: Icons.copy_outlined,
                        onPressed: () => ctrl.duplicateRule(rule),
                      ),
                      AppSecondaryButton(
                        label: 'Delete',
                        semanticLabel: 'Delete rule ${rule.name}',
                        icon: Icons.delete_outline,
                        onPressed: () async {
                          final ok = await showAppConfirmDialog(
                            context: context,
                            title: 'Delete rule "${rule.name}"?',
                            message:
                                'Disables and removes this automation rule.',
                            confirmLabel: 'Delete',
                          );
                          if (ok) await ctrl.deleteRule(rule.id);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        const SizedBox(height: AppSpacing.md),
        Semantics(
          header: true,
          child: Text(
            'Execution History (${state.executions.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (state.executions.isEmpty)
          const Text('No automation executions recorded yet.')
        else
          for (final ex in state.executions.take(15)) ...[
            AppCard(
              density: density,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      AppStatusBadge(
                        label: ex.status.label,
                        tone: switch (ex.status) {
                          AutomationExecutionStatus.succeeded =>
                            AppSemanticTone.success,
                          AutomationExecutionStatus.failed =>
                            AppSemanticTone.error,
                          AutomationExecutionStatus.pendingConfirmation ||
                          AutomationExecutionStatus.blockedPolicy =>
                            AppSemanticTone.warning,
                          _ => AppSemanticTone.neutral,
                        },
                        icon: Icons.receipt_long_outlined,
                      ),
                      Text(
                        'Trigger: ${ex.triggerSource} (v${ex.ruleVersionAtExecution})',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(ex.resultSummary),
                  if (ex.status ==
                      AutomationExecutionStatus.pendingConfirmation) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      children: [
                        AppPrimaryButton(
                          label: 'Approve Execution',
                          icon: Icons.check,
                          onPressed: () => ctrl.approveExecution(ex.id),
                        ),
                        AppSecondaryButton(
                          label: 'Reject',
                          icon: Icons.close,
                          onPressed: () => ctrl.rejectExecution(ex.id),
                        ),
                      ],
                    ),
                  ] else if (ex.status == AutomationExecutionStatus.succeeded &&
                      ex.createdTargetId != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    AppSecondaryButton(
                      label: 'Undo / Rollback',
                      icon: Icons.undo,
                      onPressed: () => ctrl.undoExecution(ex.id),
                    ),
                  ] else if (ex.status == AutomationExecutionStatus.failed) ...[
                    const SizedBox(height: AppSpacing.xs),
                    AppSecondaryButton(
                      label: 'Retry Failed',
                      icon: Icons.refresh,
                      onPressed: () => ctrl.retryExecution(ex.id),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
      ],
    );
  }

  Widget _buildSettingsTab(
    BuildContext context,
    AiAutomationState state,
    AiAutomationController ctrl,
    AppDensityMode density,
  ) {
    final prefs = state.preferences!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          density: density,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'AI Provider & Transport Settings',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enable Optional Intelligent Assistant'),
                subtitle: const Text(
                  'Defaults to OFF. Core tracking and automation remain 100% available when disabled.',
                ),
                value: prefs.assistantEnabled,
                onChanged: (v) => ctrl.updatePreferences(
                  prefs.copyWith(
                    assistantEnabled: v,
                    providerKind:
                        v && prefs.providerKind == AiProviderKind.disabled
                        ? AiProviderKind.offlineHeuristic
                        : prefs.providerKind,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              DropdownButtonFormField<AiProviderKind>(
                initialValue: prefs.providerKind,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Provider Mode'),
                items: [
                  for (final k in AiProviderKind.values)
                    DropdownMenuItem(value: k, child: Text(k.label)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  final defaultEndpoint = v == AiProviderKind.localHttp
                      ? 'http://127.0.0.1:11434/v1'
                      : prefs.endpointUrl;
                  _endpointCtrl.text = defaultEndpoint;
                  ctrl.updatePreferences(
                    prefs.copyWith(
                      providerKind: v,
                      assistantEnabled: v != AiProviderKind.disabled,
                      endpointUrl: defaultEndpoint,
                    ),
                  );
                },
              ),
              if (prefs.providerKind.usesNetworkTransport) ...[
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  controller: _endpointCtrl,
                  label: prefs.providerKind == AiProviderKind.localHttp
                      ? 'Local Loopback Base URL (e.g. http://127.0.0.1:11434/v1)'
                      : 'External HTTPS OpenAI-Compatible Base URL',
                  errorText: _endpointInlineError,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  controller: _modelCtrl,
                  label: 'Model Identifier',
                  hintText: 'llama3.2 / gpt-4o-mini / custom-model',
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  controller: _apiKeyCtrl,
                  label: 'Session API Key (RAM Only — Never Stored in SQLite)',
                  obscureText: true,
                  hintText: state.hasEphemeralKey
                      ? 'Session key active in RAM'
                      : 'Optional for local servers; required by external APIs',
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    AppSecondaryButton(
                      label: 'Set Session Key',
                      icon: Icons.key,
                      onPressed: () {
                        ctrl.setEphemeralApiKey(
                          prefs.providerKind,
                          _apiKeyCtrl.text,
                        );
                        _apiKeyCtrl.clear();
                      },
                    ),
                    AppSecondaryButton(
                      label: 'Clear Keys',
                      icon: Icons.key_off_outlined,
                      onPressed: ctrl.clearAllEphemeralKeys,
                    ),
                    AppPrimaryButton(
                      label: 'Save Endpoint & Model',
                      icon: Icons.save_outlined,
                      onPressed: () {
                        try {
                          AiSecurityPolicy.validateEndpoint(
                            prefs.providerKind,
                            _endpointCtrl.text,
                          );
                          setState(() => _endpointInlineError = null);
                          ctrl.updatePreferences(
                            prefs.copyWith(
                              endpointUrl: _endpointCtrl.text.trim(),
                              modelId: _modelCtrl.text.trim(),
                            ),
                          );
                        } catch (e) {
                          setState(() => _endpointInlineError = e.toString());
                        }
                      },
                    ),
                    AppSecondaryButton(
                      label: 'Test Connection',
                      icon: Icons.wifi_tethering,
                      onPressed: ctrl.checkAvailability,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  prefs.providerKind == AiProviderKind.localHttp
                      ? 'Local LLM notice: this app never downloads multi-GB model weights automatically. Install and run Ollama / llama.cpp locally on loopback at your hardware capacity. Web builds enforce strict Content-Security-Policy blocking cross-origin requests.'
                      : 'External API notice: external requests leave this device and require explicit opt-in below plus per-request confirmation. Costs & provider terms are external to this free app.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (prefs.providerKind == AiProviderKind.externalOpenAiCompatible)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Opt-in to External Provider Transmission'),
                  subtitle: const Text(
                    'No automatic fallback between providers ever occurs.',
                  ),
                  value: prefs.externalTransmissionConsented,
                  onChanged: (v) => ctrl.updatePreferences(
                    prefs.copyWith(externalTransmissionConsented: v),
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Save Local Assistant Conversation History'),
                subtitle: const Text(
                  'Off by default so prompts stay ephemeral in RAM. Never stores raw context payloads.',
                ),
                value: prefs.persistConversationHistory,
                onChanged: (v) => ctrl.updatePreferences(
                  prefs.copyWith(persistConversationHistory: v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          density: density,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Granular Context Permissions',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'Private notes, daily journals, and attachments stay excluded by default. '
                'Credentials, encryption keys, and security settings are permanently locked out.',
              ),
              const SizedBox(height: AppSpacing.xs),
              for (final cat in AiDataCategory.values)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(cat.label),
                  subtitle: Text(
                    cat.neverExportable
                        ? 'Permanently excluded (Hard Security Boundary)'
                        : (cat.isSensitivePrivate
                              ? 'Sensitive private data — also asks per-request confirmation'
                              : 'Allowed category when assistant is active'),
                  ),
                  value:
                      !cat.neverExportable &&
                      prefs.permittedCategories.contains(cat),
                  onChanged: cat.neverExportable
                      ? null
                      : (v) {
                          final next = Set<AiDataCategory>.of(
                            prefs.permittedCategories,
                          );
                          if (v) {
                            next.add(cat);
                          } else {
                            next.remove(cat);
                          }
                          ctrl.updatePreferences(
                            prefs.copyWith(permittedCategories: next),
                          );
                        },
                ),
            ],
          ),
        ),
      ],
    );
  }
}
