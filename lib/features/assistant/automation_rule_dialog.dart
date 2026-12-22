import 'package:material_ui/material_ui.dart';

import '../../app/design_system/app_components.dart';
import '../../app/design_system/design_tokens.dart';
import '../../core/identifiers/id_generator.dart';
import '../../core/time/local_date.dart';
import '../../domain/entities/automation.dart';

/// Accessible progressive-disclosure dialog for creating or editing a deterministic [AutomationRule].
class AutomationRuleEditorDialog extends StatefulWidget {
  const AutomationRuleEditorDialog({super.key, this.existing});

  final AutomationRule? existing;

  @override
  State<AutomationRuleEditorDialog> createState() =>
      _AutomationRuleEditorDialogState();
}

class _AutomationRuleEditorDialogState
    extends State<AutomationRuleEditorDialog> {
  static const UuidV4Generator _ids = UuidV4Generator();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _actionTitleCtrl;
  late final TextEditingController _condValueCtrl;
  late final TextEditingController _intervalCtrl;
  late final TextEditingController _schedDateCtrl;

  late AutomationTriggerType _triggerType;
  late AutomationActionType _actionType;
  late bool _requiresConfirmation;
  late bool _allowPrivateNotes;
  late bool _useCondition;
  late AutomationConditionField _condField;
  late AutomationConditionOperator _condOp;
  late int _maxPerHour;

  String? _nameError;
  String? _actionPolicyError;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _actionTitleCtrl = TextEditingController(
      text:
          (e?.actionConfig['title'] as String?) ??
          (e?.actionConfig['message'] as String?) ??
          '',
    );
    final firstCond = e?.conditions.firstOrNull;
    _useCondition = firstCond != null;
    _condField = firstCond?.field ?? AutomationConditionField.priority;
    _condOp = firstCond?.operatorType ?? AutomationConditionOperator.equals;
    _condValueCtrl = TextEditingController(text: firstCond?.value ?? 'high');
    _triggerType = e?.triggerType ?? AutomationTriggerType.taskCompleted;
    _actionType = e?.actionType ?? AutomationActionType.addTaskDraft;
    _requiresConfirmation =
        e?.requiresConfirmation ??
        (_actionType.riskLevel == AutomationRiskLevel.level3Mutating);
    _allowPrivateNotes = e?.allowPrivateNotesAccess ?? false;
    _maxPerHour = e?.maxExecutionsPerHour ?? 10;
    _intervalCtrl = TextEditingController(
      text: ((e?.triggerConfig['intervalMinutes'] as num?)?.toInt() ?? 60)
          .toString(),
    );
    _schedDateCtrl = TextEditingController(
      text:
          (e?.triggerConfig['localDate'] as String?) ??
          LocalDate.fromDateTime(DateTime.now()).toIsoDate(),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _actionTitleCtrl.dispose();
    _condValueCtrl.dispose();
    _intervalCtrl.dispose();
    _schedDateCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Enter a descriptive rule name.');
      return;
    }
    if (_actionType.riskLevel == AutomationRiskLevel.level4Destructive) {
      setState(
        () => _actionPolicyError =
            'Level 4 destructive actions cannot be automated.',
      );
      return;
    }

    final triggerConfig = <String, dynamic>{};
    if (_triggerType == AutomationTriggerType.recurringInterval) {
      triggerConfig['intervalMinutes'] =
          int.tryParse(_intervalCtrl.text.trim()) ?? 60;
    } else if (_triggerType == AutomationTriggerType.scheduledTime) {
      triggerConfig['localDate'] = _schedDateCtrl.text.trim();
      triggerConfig['localHour'] = 9;
      triggerConfig['localMinute'] = 0;
    }

    final actionText = _actionTitleCtrl.text.trim();
    final actionConfig = <String, dynamic>{
      if (actionText.isNotEmpty) 'title': actionText,
      if (actionText.isNotEmpty) 'message': actionText,
    };

    final conditions = <AutomationCondition>[
      if (_useCondition && _condValueCtrl.text.trim().isNotEmpty)
        AutomationCondition(
          field: _condField,
          operatorType: _condOp,
          value: _condValueCtrl.text.trim(),
        ),
    ];

    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final existing = widget.existing;
    final rule = AutomationRule(
      id: existing?.id ?? _ids.nextId(),
      ruleVersion: existing?.ruleVersion ?? 1,
      name: name,
      description: _descCtrl.text.trim(),
      enabled: existing?.enabled ?? true,
      triggerType: _triggerType,
      triggerConfig: triggerConfig,
      conditions: conditions,
      actionType: _actionType,
      actionConfig: actionConfig,
      requiresConfirmation:
          _requiresConfirmation ||
          _actionType.riskLevel == AutomationRiskLevel.level3Mutating,
      allowPrivateNotesAccess: _allowPrivateNotes,
      maxExecutionsPerHour: _maxPerHour,
      createdAtUtcMs: existing?.createdAtUtcMs ?? nowMs,
      updatedAtUtcMs: nowMs,
    );

    try {
      AutomationPolicy.validateRule(rule);
      Navigator.of(context).pop(rule);
    } catch (e) {
      setState(() => _actionPolicyError = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final creatableActions = AutomationActionType.values
        .where((a) => a.riskLevel != AutomationRiskLevel.level4Destructive)
        .toList();

    return AlertDialog(
      scrollable: true,
      title: Text(
        widget.existing == null
            ? 'New Deterministic Automation Rule'
            : 'Edit Automation Rule',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppTextInput(
              controller: _nameCtrl,
              label: 'Rule Name',
              hintText: 'e.g. Create follow-up task after study session',
              errorText: _nameError,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              controller: _descCtrl,
              label: 'Description (optional)',
              hintText: 'Explain what this rule automates and why',
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<AutomationTriggerType>(
              initialValue: _triggerType,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Trigger'),
              items: [
                for (final t in AutomationTriggerType.values)
                  DropdownMenuItem(value: t, child: Text(t.label)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _triggerType = v);
              },
            ),
            if (_triggerType == AutomationTriggerType.recurringInterval) ...[
              const SizedBox(height: AppSpacing.sm),
              AppTextInput(
                controller: _intervalCtrl,
                label: 'Interval (minutes, >= 15)',
                keyboardType: TextInputType.number,
              ),
            ],
            if (_triggerType == AutomationTriggerType.scheduledTime) ...[
              const SizedBox(height: AppSpacing.sm),
              AppTextInput(
                controller: _schedDateCtrl,
                label: 'Scheduled Local Date (YYYY-MM-DD)',
                hintText: '2026-12-23',
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Add Condition Filter'),
              value: _useCondition,
              onChanged: (v) => setState(() => _useCondition = v),
            ),
            if (_useCondition) ...[
              DropdownButtonFormField<AutomationConditionField>(
                initialValue: _condField,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Condition Field'),
                items: [
                  for (final f in AutomationConditionField.values)
                    DropdownMenuItem(value: f, child: Text(f.label)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _condField = v);
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<AutomationConditionOperator>(
                      initialValue: _condOp,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Operator'),
                      items: [
                        for (final op in AutomationConditionOperator.values)
                          DropdownMenuItem(value: op, child: Text(op.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _condOp = v);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: AppTextInput(
                      controller: _condValueCtrl,
                      label: 'Match Value',
                      hintText: 'high / completed / 25',
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<AutomationActionType>(
              initialValue: creatableActions.contains(_actionType)
                  ? _actionType
                  : creatableActions.first,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Action (Levels 1–3)',
              ),
              items: [
                for (final a in creatableActions)
                  DropdownMenuItem(
                    value: a,
                    child: Text('${a.label} (${a.riskLevel.label})'),
                  ),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _actionType = v;
                  _actionPolicyError = null;
                  if (v.riskLevel == AutomationRiskLevel.level3Mutating) {
                    _requiresConfirmation = true;
                  }
                });
              },
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Risk Level: ${_actionType.riskLevel.label}. '
              'Level 4 destructive/export actions are never allowed.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              controller: _actionTitleCtrl,
              label: 'Action Message / Draft Title',
              hintText: 'Review study notes / Take short break',
            ),
            const SizedBox(height: AppSpacing.xs),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Require confirmation before executing'),
              subtitle: const Text(
                'Mandatory for Level 3 mutating actions; recommended for Level 2.',
              ),
              value:
                  _requiresConfirmation ||
                  _actionType.riskLevel == AutomationRiskLevel.level3Mutating,
              onChanged:
                  _actionType.riskLevel == AutomationRiskLevel.level3Mutating
                  ? null
                  : (v) => setState(() => _requiresConfirmation = v),
            ),
            if (_triggerType == AutomationTriggerType.noteCreated)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Allow Note-Created Trigger'),
                subtitle: const Text(
                  'Private note & journal triggers stay blocked unless explicitly allowed here.',
                ),
                value: _allowPrivateNotes,
                onChanged: (v) => setState(() => _allowPrivateNotes = v),
              ),
            DropdownButtonFormField<int>(
              initialValue: _maxPerHour,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Max Executions Per Hour (Loop Guard)',
              ),
              items: const [
                DropdownMenuItem(value: 3, child: Text('3 / hour')),
                DropdownMenuItem(value: 10, child: Text('10 / hour (Default)')),
                DropdownMenuItem(value: 30, child: Text('30 / hour')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _maxPerHour = v);
              },
            ),
            if (_actionPolicyError != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                liveRegion: true,
                child: Text(
                  _actionPolicyError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save Rule')),
      ],
    );
  }
}
