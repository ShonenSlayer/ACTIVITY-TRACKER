import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/features/planning/planning_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Dialog for creating or editing a [Goal] (measurable, numeric, milestone, linkedTasks, manual, or qualitative).
Future<void> showGoalDialog({required BuildContext context, Goal? existing}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _GoalDialog(existing: existing),
  );
}

class _GoalDialog extends ConsumerStatefulWidget {
  const _GoalDialog({this.existing});
  final Goal? existing;

  @override
  ConsumerState<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends ConsumerState<_GoalDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _targetNumCtrl;
  late final TextEditingController _unitCtrl;
  late final TextEditingController _manualPctCtrl;
  late final TextEditingController _startDateCtrl;
  late final TextEditingController _targetDateCtrl;

  late GoalHorizon _horizon;
  late GoalPriority _priority;
  late GoalProgressBasis _basis;
  String? _categoryId;
  late bool _isTemplate;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final g = widget.existing;
    _titleCtrl = TextEditingController(text: g?.title ?? '');
    _descCtrl = TextEditingController(text: g?.description ?? '');
    _notesCtrl = TextEditingController(text: g?.notes ?? '');
    _targetNumCtrl = TextEditingController(
      text: g?.targetNumericValue?.toString() ?? '',
    );
    _unitCtrl = TextEditingController(text: g?.measurementUnit ?? '');
    _manualPctCtrl = TextEditingController(
      text: g?.manualProgressPercent?.toString() ?? '',
    );
    _startDateCtrl = TextEditingController(
      text: g?.startDate?.toIsoDate() ?? '',
    );
    _targetDateCtrl = TextEditingController(
      text: g?.targetDate?.toIsoDate() ?? '',
    );
    _horizon = g?.horizon ?? GoalHorizon.longTerm;
    _priority = g?.priority ?? GoalPriority.medium;
    _basis = g?.progressBasis ?? GoalProgressBasis.milestones;
    _categoryId = g?.categoryId;
    _isTemplate = g?.isTemplate ?? false;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _notesCtrl.dispose();
    _targetNumCtrl.dispose();
    _unitCtrl.dispose();
    _manualPctCtrl.dispose();
    _startDateCtrl.dispose();
    _targetDateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cats = ref.watch(planningControllerProvider).categories;
    final isEditing = widget.existing != null;
    return AlertDialog(
      title: Text(isEditing ? 'Edit Goal' : 'New Goal'),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 540,
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                AppTextInput(
                  label: 'Goal Title *',
                  controller: _titleCtrl,
                  hintText: 'e.g. Complete Systems Architecture Curriculum',
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<GoalHorizon>(
                  isExpanded: true,
                  initialValue: _horizon,
                  decoration: const InputDecoration(labelText: 'Horizon'),
                  items: [
                    for (final h in GoalHorizon.values)
                      DropdownMenuItem(value: h, child: Text(h.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _horizon = v);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<GoalPriority>(
                  isExpanded: true,
                  initialValue: _priority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: [
                    for (final p in GoalPriority.values)
                      DropdownMenuItem(value: p, child: Text(p.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _priority = v);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<GoalProgressBasis>(
                  isExpanded: true,
                  initialValue: _basis,
                  decoration: const InputDecoration(
                    labelText: 'Progress Calculation Basis',
                  ),
                  items: [
                    for (final b in GoalProgressBasis.values)
                      DropdownMenuItem(value: b, child: Text(b.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _basis = v);
                  },
                ),
                if (_basis == GoalProgressBasis.numericTarget) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Numeric Target *',
                    controller: _targetNumCtrl,
                    hintText: 'e.g. 12',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Custom Unit (optional)',
                    controller: _unitCtrl,
                    hintText: 'e.g. books, hours, projects',
                  ),
                ],
                if (_basis == GoalProgressBasis.manualValue) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Initial Manual Progress % (0..100)',
                    controller: _manualPctCtrl,
                    hintText: 'e.g. 25',
                  ),
                ],
                if (cats.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _categoryId,
                    decoration: const InputDecoration(
                      labelText: 'Category (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('No category'),
                      ),
                      for (final c in cats)
                        DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(c.name),
                        ),
                    ],
                    onChanged: (v) => setState(() => _categoryId = v),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Start Date (YYYY-MM-DD, optional)',
                  controller: _startDateCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Target Date (YYYY-MM-DD, optional)',
                  controller: _targetDateCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(label: 'Description', controller: _descCtrl),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(label: 'Notes', controller: _notesCtrl),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Save as reusable goal template'),
                  value: _isTemplate,
                  onChanged: (v) => setState(() => _isTemplate = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Save Goal'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Goal title is required.');
      return;
    }
    double? targetNum;
    if (_basis == GoalProgressBasis.numericTarget) {
      targetNum = double.tryParse(_targetNumCtrl.text.trim());
      if (targetNum == null || targetNum <= 0) {
        setState(() => _error = 'Numeric target must be greater than 0.');
        return;
      }
    }
    double? manualPct;
    if (_basis == GoalProgressBasis.manualValue &&
        _manualPctCtrl.text.trim().isNotEmpty) {
      manualPct = double.tryParse(_manualPctCtrl.text.trim());
      if (manualPct == null || manualPct < 0 || manualPct > 100) {
        setState(() => _error = 'Manual progress % must be 0..100.');
        return;
      }
    }
    LocalDate? startDate;
    LocalDate? targetDate;
    try {
      if (_startDateCtrl.text.trim().isNotEmpty) {
        startDate = LocalDate.parse(_startDateCtrl.text.trim());
      }
      if (_targetDateCtrl.text.trim().isNotEmpty) {
        targetDate = LocalDate.parse(_targetDateCtrl.text.trim());
      }
    } catch (_) {
      setState(() => _error = 'Dates must use YYYY-MM-DD format.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final saved = await ref
        .read(planningControllerProvider.notifier)
        .saveGoal(
          existing: widget.existing,
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          notes: _notesCtrl.text.trim(),
          categoryId: _categoryId,
          horizon: _horizon,
          priority: _priority,
          progressBasis: _basis,
          startDate: startDate,
          targetDate: targetDate,
          manualProgressPercent: manualPct,
          targetNumericValue: targetNum,
          currentNumericValue: widget.existing?.currentNumericValue,
          measurementUnit: _unitCtrl.text.trim().isEmpty
              ? null
              : _unitCtrl.text.trim(),
          isTemplate: _isTemplate,
        );
    if (!mounted) return;
    if (saved == null) {
      setState(() {
        _saving = false;
        _error =
            ref.read(planningControllerProvider).errorMessage ??
            'Failed to save goal.';
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

/// Dialog to add a milestone to a Goal or standalone Project.
Future<void> showMilestoneDialog({
  required BuildContext context,
  String? goalId,
  String? projectId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _MilestoneDialog(goalId: goalId, projectId: projectId),
  );
}

class _MilestoneDialog extends ConsumerStatefulWidget {
  const _MilestoneDialog({this.goalId, this.projectId});
  final String? goalId;
  final String? projectId;

  @override
  ConsumerState<_MilestoneDialog> createState() => _MilestoneDialogState();
}

class _MilestoneDialogState extends ConsumerState<_MilestoneDialog> {
  final _titleCtrl = TextEditingController();
  final _targetDateCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _targetDateCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Add Milestone'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            AppTextInput(
              label: 'Milestone Title *',
              controller: _titleCtrl,
              hintText: 'e.g. Ship beta database migration',
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Target Date (YYYY-MM-DD, optional)',
              controller: _targetDateCtrl,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(label: 'Description', controller: _descCtrl),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Save Milestone'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Milestone title is required.');
      return;
    }
    LocalDate? targetDate;
    try {
      if (_targetDateCtrl.text.trim().isNotEmpty) {
        targetDate = LocalDate.parse(_targetDateCtrl.text.trim());
      }
    } catch (_) {
      setState(() => _error = 'Target date must use YYYY-MM-DD.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final saved = await ref
        .read(planningControllerProvider.notifier)
        .saveMilestone(
          goalId: widget.goalId,
          projectId: widget.projectId,
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          targetDate: targetDate,
        );
    if (!mounted) return;
    if (saved == null) {
      setState(() {
        _saving = false;
        _error =
            ref.read(planningControllerProvider).errorMessage ??
            'Failed to save milestone.';
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

/// Dialog recording measurable numeric progress or manual percentage with an immutable history entry.
Future<void> showGoalProgressDialog({
  required BuildContext context,
  required Goal goal,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _GoalProgressDialog(goal: goal),
  );
}

class _GoalProgressDialog extends ConsumerStatefulWidget {
  const _GoalProgressDialog({required this.goal});
  final Goal goal;

  @override
  ConsumerState<_GoalProgressDialog> createState() =>
      _GoalProgressDialogState();
}

class _GoalProgressDialogState extends ConsumerState<_GoalProgressDialog> {
  late final TextEditingController _valCtrl;
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final isNumeric =
        widget.goal.progressBasis == GoalProgressBasis.numericTarget;
    _valCtrl = TextEditingController(
      text: isNumeric
          ? (widget.goal.currentNumericValue?.toString() ?? '0')
          : (widget.goal.manualProgressPercent?.toString() ?? '0'),
    );
  }

  @override
  void dispose() {
    _valCtrl.dispose();
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isNumeric =
        widget.goal.progressBasis == GoalProgressBasis.numericTarget;
    return AlertDialog(
      scrollable: true,
      title: Text('Log Goal Progress — ${widget.goal.title}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            AppTextInput(
              label: 'Progress Note / Evidence Title *',
              controller: _titleCtrl,
              hintText: 'e.g. Finished chapters 1–6',
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: isNumeric
                  ? 'New Current Value (${widget.goal.measurementUnit ?? 'units'}) *'
                  : 'Manual Progress % (0..100) *',
              controller: _valCtrl,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Details / Evidence Notes',
              controller: _notesCtrl,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Record Progress'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Evidence title is required.');
      return;
    }
    final numVal = double.tryParse(_valCtrl.text.trim());
    if (numVal == null || numVal < 0) {
      setState(() => _error = 'Value must be a non-negative number.');
      return;
    }
    final isNumeric =
        widget.goal.progressBasis == GoalProgressBasis.numericTarget;
    if (!isNumeric && numVal > 100) {
      setState(() => _error = 'Manual percentage cannot exceed 100.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await ref
        .read(planningControllerProvider.notifier)
        .logGoalProgress(
          goalId: widget.goal.id,
          evidenceTitle: _titleCtrl.text.trim(),
          newCurrentNumericValue: isNumeric ? numVal : null,
          newManualPercent: isNumeric ? null : numVal,
          notes: _notesCtrl.text.trim(),
        );
    if (!mounted) return;
    if (res == null) {
      setState(() {
        _saving = false;
        _error =
            ref.read(planningControllerProvider).errorMessage ??
            'Failed to record progress.';
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

/// Dialog creating or editing a standalone or Goal-linked [Project].
Future<void> showProjectDialog({
  required BuildContext context,
  Project? existing,
  String? defaultGoalId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) =>
        _ProjectDialog(existing: existing, defaultGoalId: defaultGoalId),
  );
}

class _ProjectDialog extends ConsumerStatefulWidget {
  const _ProjectDialog({this.existing, this.defaultGoalId});
  final Project? existing;
  final String? defaultGoalId;

  @override
  ConsumerState<_ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends ConsumerState<_ProjectDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _deadlineCtrl;
  late final TextEditingController _plannedMinCtrl;
  late TaskPriority _priority;
  late ProjectStatus _status;
  String? _goalId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _titleCtrl = TextEditingController(text: p?.title ?? '');
    _descCtrl = TextEditingController(text: p?.description ?? '');
    _notesCtrl = TextEditingController(text: p?.notes ?? '');
    _deadlineCtrl = TextEditingController(
      text: p?.deadlineDate?.toIsoDate() ?? '',
    );
    _plannedMinCtrl = TextEditingController(
      text: p?.plannedEffortMinutes?.toString() ?? '',
    );
    _priority = p?.priority ?? TaskPriority.medium;
    _status = p?.status ?? ProjectStatus.active;
    _goalId = p?.goalId ?? widget.defaultGoalId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _notesCtrl.dispose();
    _deadlineCtrl.dispose();
    _plannedMinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref
        .watch(planningControllerProvider)
        .goals
        .where((g) => !g.isTemplate && g.lifecycle.deletedAtUtc == null)
        .toList();
    return AlertDialog(
      scrollable: true,
      title: Text(widget.existing == null ? 'New Project' : 'Edit Project'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            AppTextInput(
              label: 'Project Title *',
              controller: _titleCtrl,
              hintText: 'e.g. Build Offline Sync Engine',
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<TaskPriority>(
              isExpanded: true,
              initialValue: _priority,
              decoration: const InputDecoration(labelText: 'Priority'),
              items: [
                for (final p in TaskPriority.values)
                  DropdownMenuItem(value: p, child: Text(p.name)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _priority = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<ProjectStatus>(
              isExpanded: true,
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Project Status'),
              items: [
                for (final s in ProjectStatus.values)
                  DropdownMenuItem(value: s, child: Text(s.name)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _status = v);
              },
            ),
            if (goals.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _goalId,
                decoration: const InputDecoration(
                  labelText: 'Linked Goal (optional)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Standalone Project (No Goal)'),
                  ),
                  for (final g in goals)
                    DropdownMenuItem<String?>(
                      value: g.id,
                      child: Text(g.title),
                    ),
                ],
                onChanged: (v) => setState(() => _goalId = v),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Deadline (YYYY-MM-DD, optional)',
              controller: _deadlineCtrl,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Planned Effort (minutes, optional)',
              controller: _plannedMinCtrl,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(label: 'Description', controller: _descCtrl),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(label: 'Notes', controller: _notesCtrl),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Save Project'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Project title is required.');
      return;
    }
    LocalDate? deadline;
    try {
      if (_deadlineCtrl.text.trim().isNotEmpty) {
        deadline = LocalDate.parse(_deadlineCtrl.text.trim());
      }
    } catch (_) {
      setState(() => _error = 'Deadline must use YYYY-MM-DD.');
      return;
    }
    int? planned;
    if (_plannedMinCtrl.text.trim().isNotEmpty) {
      planned = int.tryParse(_plannedMinCtrl.text.trim());
      if (planned == null || planned < 0) {
        setState(() => _error = 'Planned effort must be >= 0.');
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await ref
        .read(planningControllerProvider.notifier)
        .saveProject(
          existing: widget.existing,
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          notes: _notesCtrl.text.trim(),
          goalId: _goalId,
          priority: _priority,
          status: _status,
          deadlineDate: deadline,
          plannedEffortMinutes: planned,
        );
    if (!mounted) return;
    if (res == null) {
      setState(() {
        _saving = false;
        _error =
            ref.read(planningControllerProvider).errorMessage ??
            'Failed to save project.';
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

/// Dialog creating or editing a Task / Subtask with cross-module links & optional recurrence.
Future<void> showTaskDialog({
  required BuildContext context,
  TaskItem? existing,
  String? defaultProjectId,
  String? defaultParentTaskId,
  String? defaultGoalId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _TaskDialog(
      existing: existing,
      defaultProjectId: defaultProjectId,
      defaultParentTaskId: defaultParentTaskId,
      defaultGoalId: defaultGoalId,
    ),
  );
}

class _TaskDialog extends ConsumerStatefulWidget {
  const _TaskDialog({
    this.existing,
    this.defaultProjectId,
    this.defaultParentTaskId,
    this.defaultGoalId,
  });

  final TaskItem? existing;
  final String? defaultProjectId;
  final String? defaultParentTaskId;
  final String? defaultGoalId;

  @override
  ConsumerState<_TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends ConsumerState<_TaskDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _schedDateCtrl;
  late final TextEditingController _deadlineCtrl;
  late final TextEditingController _plannedCtrl;
  late final TextEditingController _actualCtrl;

  late TaskPriority _priority;
  late TaskStatus _status;
  String? _projectId;
  String? _parentTaskId;
  String? _goalId;
  String? _activityId;
  String? _learningItemId;
  RecurrenceFrequency? _recurrenceFrequency;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    _titleCtrl = TextEditingController(text: t?.title ?? '');
    _descCtrl = TextEditingController(text: t?.description ?? '');
    _notesCtrl = TextEditingController(text: t?.notes ?? '');
    _schedDateCtrl = TextEditingController(
      text: t?.scheduledDate?.toIsoDate() ?? '',
    );
    _deadlineCtrl = TextEditingController(
      text: t?.deadlineUtc == null
          ? ''
          : t!.deadlineUtc!.toLocal().toIso8601String().substring(0, 10),
    );
    _plannedCtrl = TextEditingController(
      text: t?.plannedEffortMinutes?.toString() ?? '',
    );
    _actualCtrl = TextEditingController(
      text: t?.actualEffortMinutes?.toString() ?? '',
    );
    _priority = t?.priority ?? TaskPriority.medium;
    _status = t?.status ?? TaskStatus.todo;
    _projectId = t?.projectId ?? widget.defaultProjectId;
    _parentTaskId = t?.parentTaskId ?? widget.defaultParentTaskId;
    _goalId = t?.linkedGoalId ?? widget.defaultGoalId;
    _activityId = t?.linkedActivityId;
    _learningItemId = t?.linkedLearningItemId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _notesCtrl.dispose();
    _schedDateCtrl.dispose();
    _deadlineCtrl.dispose();
    _plannedCtrl.dispose();
    _actualCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(planningControllerProvider);
    final projects = s.projects
        .where((p) => p.lifecycle.deletedAtUtc == null)
        .toList();
    final goals = s.goals
        .where((g) => !g.isTemplate && g.lifecycle.deletedAtUtc == null)
        .toList();
    final parentTasks = s.tasks
        .where(
          (t) =>
              t.lifecycle.deletedAtUtc == null && t.id != widget.existing?.id,
        )
        .toList();

    return AlertDialog(
      title: Text(widget.existing == null ? 'New Task' : 'Edit Task'),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 540,
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                AppTextInput(
                  label: 'Title *',
                  controller: _titleCtrl,
                  hintText: 'e.g. Write schema v6 migration tests',
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<TaskPriority>(
                  isExpanded: true,
                  initialValue: _priority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: [
                    for (final p in TaskPriority.values)
                      DropdownMenuItem(value: p, child: Text(p.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _priority = v);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<TaskStatus>(
                  isExpanded: true,
                  initialValue: _status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: [
                    for (final st in TaskStatus.values)
                      DropdownMenuItem(value: st, child: Text(st.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _status = v);
                  },
                ),
                if (projects.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _projectId,
                    decoration: const InputDecoration(
                      labelText: 'Project (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Standalone Task'),
                      ),
                      for (final p in projects)
                        DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text(p.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _projectId = v),
                  ),
                ],
                if (parentTasks.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _parentTaskId,
                    decoration: const InputDecoration(
                      labelText: 'Parent Task / Subtask Of (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Top-level Task'),
                      ),
                      for (final t in parentTasks)
                        DropdownMenuItem<String?>(
                          value: t.id,
                          child: Text(t.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _parentTaskId = v),
                  ),
                ],
                if (goals.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _goalId,
                    decoration: const InputDecoration(
                      labelText: 'Linked Goal (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final g in goals)
                        DropdownMenuItem<String?>(
                          value: g.id,
                          child: Text(g.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _goalId = v),
                  ),
                ],
                if (s.activities.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _activityId,
                    decoration: const InputDecoration(
                      labelText: 'Linked Activity (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final a in s.activities)
                        DropdownMenuItem<String?>(
                          value: a.id,
                          child: Text(a.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _activityId = v),
                  ),
                ],
                if (s.learningItems.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _learningItemId,
                    decoration: const InputDecoration(
                      labelText: 'Linked Learning Item (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final l in s.learningItems)
                        DropdownMenuItem<String?>(
                          value: l.id,
                          child: Text(l.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _learningItemId = v),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<RecurrenceFrequency?>(
                  isExpanded: true,
                  initialValue: _recurrenceFrequency,
                  decoration: const InputDecoration(
                    labelText: 'Recurrence (optional)',
                  ),
                  items: [
                    const DropdownMenuItem<RecurrenceFrequency?>(
                      value: null,
                      child: Text('One-time / Non-recurring'),
                    ),
                    for (final f in [
                      RecurrenceFrequency.daily,
                      RecurrenceFrequency.weekly,
                      RecurrenceFrequency.monthly,
                    ])
                      DropdownMenuItem<RecurrenceFrequency?>(
                        value: f,
                        child: Text(f.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _recurrenceFrequency = v),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Scheduled Date (YYYY-MM-DD, optional)',
                  controller: _schedDateCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Due / Deadline Date (YYYY-MM-DD, optional)',
                  controller: _deadlineCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Planned Effort (minutes, optional)',
                  controller: _plannedCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Actual Effort (minutes, optional)',
                  controller: _actualCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(label: 'Description', controller: _descCtrl),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(label: 'Notes', controller: _notesCtrl),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Save Task'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Task title is required.');
      return;
    }
    LocalDate? sched;
    DateTime? deadline;
    try {
      if (_schedDateCtrl.text.trim().isNotEmpty) {
        sched = LocalDate.parse(_schedDateCtrl.text.trim());
      }
      if (_deadlineCtrl.text.trim().isNotEmpty) {
        final d = LocalDate.parse(_deadlineCtrl.text.trim());
        deadline = DateTime(d.year, d.month, d.day, 23, 59).toUtc();
      }
    } catch (_) {
      setState(() => _error = 'Dates must use YYYY-MM-DD.');
      return;
    }
    int? planned;
    if (_plannedCtrl.text.trim().isNotEmpty) {
      planned = int.tryParse(_plannedCtrl.text.trim());
      if (planned == null || planned < 0) {
        setState(() => _error = 'Planned minutes must be >= 0.');
        return;
      }
    }
    int? actual;
    if (_actualCtrl.text.trim().isNotEmpty) {
      actual = int.tryParse(_actualCtrl.text.trim());
      if (actual == null || actual < 0) {
        setState(() => _error = 'Actual minutes must be >= 0.');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final saved = await ref
        .read(planningControllerProvider.notifier)
        .saveTask(
          existing: widget.existing,
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          notes: _notesCtrl.text.trim(),
          priority: _priority,
          status: _status,
          projectId: _projectId,
          parentTaskId: _parentTaskId,
          scheduledDate: sched,
          deadlineUtc: deadline,
          linkedGoalId: _goalId,
          linkedActivityId: _activityId,
          linkedLearningItemId: _learningItemId,
          plannedEffortMinutes: planned,
          actualEffortMinutes: actual,
          recurrenceFrequency: _recurrenceFrequency,
        );
    if (!mounted) return;
    if (saved == null) {
      setState(() {
        _saving = false;
        _error =
            ref.read(planningControllerProvider).errorMessage ??
            'Failed to save task.';
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

/// Dialog adding a cycle-safe upstream dependency ("blocked by") on a [TaskItem].
Future<void> showTaskDependencyDialog({
  required BuildContext context,
  required TaskItem task,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _TaskDependencyDialog(task: task),
  );
}

class _TaskDependencyDialog extends ConsumerStatefulWidget {
  const _TaskDependencyDialog({required this.task});
  final TaskItem task;

  @override
  ConsumerState<_TaskDependencyDialog> createState() =>
      _TaskDependencyDialogState();
}

class _TaskDependencyDialogState extends ConsumerState<_TaskDependencyDialog> {
  String? _dependsOnId;
  String? _error;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final candidates = ref
        .watch(planningControllerProvider)
        .tasks
        .where(
          (t) => t.id != widget.task.id && t.lifecycle.deletedAtUtc == null,
        )
        .toList();
    return AlertDialog(
      scrollable: true,
      title: Text('Add Blocker — ${widget.task.title}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            if (candidates.isEmpty)
              const Text('Create another task first to define dependencies.')
            else
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _dependsOnId ?? candidates.first.id,
                decoration: const InputDecoration(
                  labelText: 'Depends On / Blocked By',
                ),
                items: [
                  for (final c in candidates)
                    DropdownMenuItem<String?>(
                      value: c.id,
                      child: Text(c.title),
                    ),
                ],
                onChanged: (v) => setState(() => _dependsOnId = v),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving || candidates.isEmpty
              ? null
              : () async {
                  final target = _dependsOnId ?? candidates.first.id;
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  final dep = await ref
                      .read(planningControllerProvider.notifier)
                      .addDependency(
                        taskId: widget.task.id,
                        dependsOnTaskId: target,
                      );
                  if (!context.mounted) return;
                  if (dep == null) {
                    setState(() {
                      _saving = false;
                      _error =
                          ref.read(planningControllerProvider).errorMessage ??
                          'Could not add dependency.';
                    });
                    return;
                  }
                  Navigator.of(context).pop();
                },
          child: const Text('Add Dependency'),
        ),
      ],
    );
  }
}

/// Dialog applying an audited correction to a [TaskItem]'s status or actual effort.
Future<void> showTaskCorrectionDialog({
  required BuildContext context,
  required TaskItem task,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _TaskCorrectionDialog(task: task),
  );
}

class _TaskCorrectionDialog extends ConsumerStatefulWidget {
  const _TaskCorrectionDialog({required this.task});
  final TaskItem task;

  @override
  ConsumerState<_TaskCorrectionDialog> createState() =>
      _TaskCorrectionDialogState();
}

class _TaskCorrectionDialogState extends ConsumerState<_TaskCorrectionDialog> {
  late TaskStatus _status;
  late final TextEditingController _minutesCtrl;
  final _reasonCtrl = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.task.status;
    _minutesCtrl = TextEditingController(
      text: widget.task.actualEffortMinutes?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _minutesCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('Correct Task — ${widget.task.title}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            DropdownButtonFormField<TaskStatus>(
              isExpanded: true,
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Corrected Status'),
              items: [
                for (final s in TaskStatus.values)
                  DropdownMenuItem(value: s, child: Text(s.name)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _status = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Actual Effort (minutes, optional)',
              controller: _minutesCtrl,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Correction Reason (required for audit) *',
              controller: _reasonCtrl,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Save Correction'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_reasonCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Correction reason is required.');
      return;
    }
    int? mins;
    if (_minutesCtrl.text.trim().isNotEmpty) {
      mins = int.tryParse(_minutesCtrl.text.trim());
      if (mins == null || mins < 0) {
        setState(() => _error = 'Actual effort must be >= 0.');
        return;
      }
    }
    setState(() => _saving = true);
    await ref
        .read(planningControllerProvider.notifier)
        .correctTask(
          taskId: widget.task.id,
          correctedStatus: _status,
          correctedActualMinutes: mins,
          reason: _reasonCtrl.text.trim(),
        );
    if (mounted) Navigator.of(context).pop();
  }
}

/// Dialog linking a validated resource to a Goal, Project, or Task.
Future<void> showPlanningResourceDialog({
  required BuildContext context,
  required String targetTitle,
  String? goalId,
  String? projectId,
  String? taskId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _PlanningResourceDialog(
      goalId: goalId,
      projectId: projectId,
      taskId: taskId,
      targetTitle: targetTitle,
    ),
  );
}

class _PlanningResourceDialog extends ConsumerStatefulWidget {
  const _PlanningResourceDialog({
    required this.targetTitle,
    this.goalId,
    this.projectId,
    this.taskId,
  });

  final String? goalId;
  final String? projectId;
  final String? taskId;
  final String targetTitle;

  @override
  ConsumerState<_PlanningResourceDialog> createState() =>
      _PlanningResourceDialogState();
}

class _PlanningResourceDialogState
    extends ConsumerState<_PlanningResourceDialog> {
  final _titleCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  PlanningResourceType _type = PlanningResourceType.link;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('Add Resource — ${widget.targetTitle}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            AppTextInput(label: 'Resource Title *', controller: _titleCtrl),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<PlanningResourceType>(
              isExpanded: true,
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Resource Type'),
              items: [
                for (final t in PlanningResourceType.values)
                  DropdownMenuItem(value: t, child: Text(t.name)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _type = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'URL or Local Reference *',
              controller: _locationCtrl,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(label: 'Notes', controller: _notesCtrl),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Add Resource'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      // Validate cleanly before closing so user input is preserved on error.
      PlanningResource(
        id: '00000000-0000-4000-8000-000000000001',
        goalId: widget.goalId,
        projectId: widget.projectId,
        taskId: widget.taskId,
        title: _titleCtrl.text,
        resourceType: _type,
        urlOrPath: _locationCtrl.text,
        createdAtUtc: DateTime.now().toUtc(),
      );
      await ref
          .read(planningControllerProvider.notifier)
          .addResource(
            goalId: widget.goalId,
            projectId: widget.projectId,
            taskId: widget.taskId,
            title: _titleCtrl.text.trim(),
            resourceType: _type,
            urlOrPath: _locationCtrl.text.trim(),
            notes: _notesCtrl.text.trim(),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }
}
