import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/features/focus/focus_routine_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Dialog for creating or editing a reusable [FocusPreset].
Future<void> showFocusPresetDialog({
  required BuildContext context,
  FocusPreset? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _FocusPresetDialog(existing: existing),
  );
}

class _FocusPresetDialog extends ConsumerStatefulWidget {
  const _FocusPresetDialog({this.existing});
  final FocusPreset? existing;

  @override
  ConsumerState<_FocusPresetDialog> createState() => _FocusPresetDialogState();
}

class _FocusPresetDialogState extends ConsumerState<_FocusPresetDialog> {
  static const UuidV4Generator _ids = UuidV4Generator();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _focusMinCtrl;
  late final TextEditingController _shortBreakCtrl;
  late final TextEditingController _longBreakCtrl;
  late final TextEditingController _cycleCtrl;
  late FocusTimerMode _timerMode;
  late bool _autoStartBreak;
  late bool _soundEnabled;
  late bool _notificationsEnabled;
  late bool _isDefault;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _focusMinCtrl = TextEditingController(
      text: (p?.focusMinutes ?? 25).toString(),
    );
    _shortBreakCtrl = TextEditingController(
      text: (p?.shortBreakMinutes ?? 5).toString(),
    );
    _longBreakCtrl = TextEditingController(
      text: (p?.longBreakMinutes ?? 15).toString(),
    );
    _cycleCtrl = TextEditingController(
      text: (p?.sessionsBeforeLongBreak ?? 4).toString(),
    );
    _timerMode = p?.timerMode ?? FocusTimerMode.countdown;
    _autoStartBreak = p?.autoStartBreak ?? false;
    _soundEnabled = p?.soundEnabled ?? false;
    _notificationsEnabled = p?.notificationsEnabled ?? false;
    _isDefault = p?.isDefault ?? false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _focusMinCtrl.dispose();
    _shortBreakCtrl.dispose();
    _longBreakCtrl.dispose();
    _cycleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'New Focus Preset' : 'Edit Focus Preset',
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_error != null) ...[
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                ],
                AppTextInput(label: 'Preset Name *', controller: _nameCtrl),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<FocusTimerMode>(
                  isExpanded: true,
                  initialValue: _timerMode,
                  decoration: const InputDecoration(labelText: 'Timer Mode'),
                  items: [
                    for (final m in FocusTimerMode.values)
                      DropdownMenuItem(
                        value: m,
                        child: Text(
                          m == FocusTimerMode.countdown
                              ? 'Countdown'
                              : 'Count-Up',
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _timerMode = v);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Focus Duration (minutes) *',
                  controller: _focusMinCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Short Break (minutes)',
                  controller: _shortBreakCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Long Break (minutes)',
                  controller: _longBreakCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Sessions Before Long Break',
                  controller: _cycleCtrl,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Prompt / auto-start break'),
                  value: _autoStartBreak,
                  onChanged: (v) => setState(() => _autoStartBreak = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Optional cue sound preference'),
                  value: _soundEnabled,
                  onChanged: (v) => setState(() => _soundEnabled = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Optional reminder alert (subject to permission)',
                  ),
                  value: _notificationsEnabled,
                  onChanged: (v) => setState(() => _notificationsEnabled = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Set as default preset'),
                  value: _isDefault,
                  onChanged: (v) => setState(() => _isDefault = v),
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
          child: Text(_saving ? 'Saving...' : 'Save Preset'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final fm = int.tryParse(_focusMinCtrl.text.trim());
    final sb = int.tryParse(_shortBreakCtrl.text.trim());
    final lb = int.tryParse(_longBreakCtrl.text.trim());
    final cy = int.tryParse(_cycleCtrl.text.trim());
    if (name.isEmpty ||
        fm == null ||
        fm < 1 ||
        fm > 480 ||
        sb == null ||
        sb < 0 ||
        lb == null ||
        lb < 0 ||
        cy == null ||
        cy < 1) {
      setState(() => _error = 'Enter a name and valid positive durations.');
      return;
    }
    setState(() => _saving = true);
    final nowUtc = DateTime.now().toUtc();
    final ex = widget.existing;
    final preset = ex == null
        ? FocusPreset(
            id: _ids.nextId(),
            name: name,
            focusMinutes: fm,
            shortBreakMinutes: sb,
            longBreakMinutes: lb,
            sessionsBeforeLongBreak: cy,
            timerMode: _timerMode,
            autoStartBreak: _autoStartBreak,
            soundEnabled: _soundEnabled,
            notificationsEnabled: _notificationsEnabled,
            isDefault: _isDefault,
            lifecycle: LifecycleMetadata.created(nowUtc),
          )
        : ex.copyWith(
            name: name,
            focusMinutes: fm,
            shortBreakMinutes: sb,
            longBreakMinutes: lb,
            sessionsBeforeLongBreak: cy,
            timerMode: _timerMode,
            autoStartBreak: _autoStartBreak,
            soundEnabled: _soundEnabled,
            notificationsEnabled: _notificationsEnabled,
            isDefault: _isDefault,
            lifecycle: ex.lifecycle.touch(nowUtc),
          );
    await ref.read(focusRoutineControllerProvider.notifier).savePreset(preset);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }
}

/// Dialog for audited manual duration correction on a [FocusSession].
Future<void> showFocusManualCorrectionDialog({
  required BuildContext context,
  required FocusSession session,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _FocusManualCorrectionDialog(session: session),
  );
}

class _FocusManualCorrectionDialog extends ConsumerStatefulWidget {
  const _FocusManualCorrectionDialog({required this.session});
  final FocusSession session;

  @override
  ConsumerState<_FocusManualCorrectionDialog> createState() =>
      _FocusManualCorrectionDialogState();
}

class _FocusManualCorrectionDialogState
    extends ConsumerState<_FocusManualCorrectionDialog> {
  late final TextEditingController _minutesCtrl;
  final _reasonCtrl = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _minutesCtrl = TextEditingController(
      text: widget.session.verifiedActiveDuration.inMinutes.toString(),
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
      title: Text('Correct Focus Duration: ${widget.session.title}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          Text(
            'Current verified active: ${widget.session.verifiedActiveDuration.inMinutes}m '
            '(Break time ${widget.session.breakDuration.inMinutes}m preserved separately).',
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextInput(
            label: 'Corrected Active Duration (minutes) *',
            controller: _minutesCtrl,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextInput(
            label: 'Correction Reason *',
            controller: _reasonCtrl,
            hintText: 'e.g. Forgot to pause during phone call',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Apply Correction'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    final mins = int.tryParse(_minutesCtrl.text.trim());
    final reason = _reasonCtrl.text.trim();
    if (mins == null || mins < 0 || reason.isEmpty) {
      setState(
        () => _error = 'Enter non-negative minutes and a correction reason.',
      );
      return;
    }
    setState(() => _saving = true);
    await ref
        .read(focusRoutineControllerProvider.notifier)
        .applyManualCorrection(
          sessionId: widget.session.id,
          newVerifiedSeconds: mins * 60,
          reason: reason,
        );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }
}

/// Dialog for creating or editing a [RoutineTemplate] with ordered steps & optional schedule.
Future<void> showRoutineTemplateDialog({
  required BuildContext context,
  RoutineTemplate? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _RoutineTemplateDialog(existing: existing),
  );
}

class _DraftStep {
  _DraftStep({
    required this.id,
    required this.title,
    required this.kind,
    required this.estimatedMinutes,
    required this.isOptional,
    this.activityId,
    this.learningItemId,
    this.taskId,
  });

  final String id;
  final String title;
  final RoutineStepKind kind;
  final int estimatedMinutes;
  final bool isOptional;
  final String? activityId;
  final String? learningItemId;
  final String? taskId;
}

class _RoutineTemplateDialog extends ConsumerStatefulWidget {
  const _RoutineTemplateDialog({this.existing});
  final RoutineTemplate? existing;

  @override
  ConsumerState<_RoutineTemplateDialog> createState() =>
      _RoutineTemplateDialogState();
}

class _RoutineTemplateDialogState
    extends ConsumerState<_RoutineTemplateDialog> {
  static const UuidV4Generator _ids = UuidV4Generator();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _stepTitleCtrl;
  late final TextEditingController _stepMinCtrl;
  late final TextEditingController _wallTimeCtrl;
  late bool _isTemplate;
  late bool _enableSchedule;
  late RecurrenceFrequency _scheduleFreq;
  RoutineStepKind _draftKind = RoutineStepKind.preparation;
  bool _draftOptional = false;
  String? _draftActivityId;
  String? _draftLearningId;
  String? _draftTaskId;
  String? _categoryId;
  late List<_DraftStep> _steps;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    _titleCtrl = TextEditingController(text: r?.title ?? '');
    _descCtrl = TextEditingController(text: r?.description ?? '');
    _stepTitleCtrl = TextEditingController();
    _stepMinCtrl = TextEditingController(text: '10');
    _wallTimeCtrl = TextEditingController(text: '08:00');
    _isTemplate = r?.isTemplate ?? false;
    _enableSchedule = r?.recurrenceRuleId != null;
    _scheduleFreq = RecurrenceFrequency.daily;
    _categoryId = r?.categoryId;
    _steps = [
      if (r != null)
        for (final s in r.steps)
          _DraftStep(
            id: s.id,
            title: s.title,
            kind: s.stepKind,
            estimatedMinutes: s.estimatedMinutes,
            isOptional: s.isOptional,
            activityId: s.activityId,
            learningItemId: s.learningItemId,
            taskId: s.taskId,
          ),
    ];
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _stepTitleCtrl.dispose();
    _stepMinCtrl.dispose();
    _wallTimeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(focusRoutineControllerProvider);
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'New Routine' : 'Edit Routine Definition',
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 620,
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_error != null) ...[
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                ],
                AppTextInput(
                  label: 'Routine Title *',
                  controller: _titleCtrl,
                  hintText: 'e.g. Morning Deep Study Ramp',
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(label: 'Description', controller: _descCtrl),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _categoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('None'),
                    ),
                    for (final c in state.categories)
                      DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mark as reusable routine template'),
                  value: _isTemplate,
                  onChanged: (v) => setState(() => _isTemplate = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Project on Calendar schedule'),
                  value: _enableSchedule,
                  onChanged: (v) => setState(() => _enableSchedule = v),
                ),
                if (_enableSchedule) ...[
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      SizedBox(
                        width: 210,
                        child: DropdownButtonFormField<RecurrenceFrequency>(
                          isExpanded: true,
                          initialValue: _scheduleFreq,
                          decoration: const InputDecoration(
                            labelText: 'Schedule Cadence',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: RecurrenceFrequency.daily,
                              child: Text('Daily'),
                            ),
                            DropdownMenuItem(
                              value: RecurrenceFrequency.weekdays,
                              child: Text('Weekdays'),
                            ),
                            DropdownMenuItem(
                              value: RecurrenceFrequency.weekly,
                              child: Text('Weekly'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _scheduleFreq = v);
                            }
                          },
                        ),
                      ),
                      SizedBox(
                        width: 170,
                        child: AppTextInput(
                          label: 'Start Time (HH:mm)',
                          controller: _wallTimeCtrl,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                const Divider(),
                Text(
                  'Ordered Steps (${_steps.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                for (var i = 0; i < _steps.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: AppCard(
                      child: Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${i + 1}. ${_steps[i].title} (${_steps[i].kind.name}, ${_steps[i].estimatedMinutes}m${_steps[i].isOptional ? ', Optional' : ''})',
                          ),
                          if (i > 0)
                            Semantics(
                              label:
                                  'Move step ${i + 1} (${_steps[i].title}) up',
                              child: AppSecondaryButton(
                                label: 'Up',
                                onPressed: () {
                                  setState(() {
                                    final item = _steps.removeAt(i);
                                    _steps.insert(i - 1, item);
                                  });
                                },
                              ),
                            ),
                          if (i < _steps.length - 1)
                            Semantics(
                              label:
                                  'Move step ${i + 1} (${_steps[i].title}) down',
                              child: AppSecondaryButton(
                                label: 'Down',
                                onPressed: () {
                                  setState(() {
                                    final item = _steps.removeAt(i);
                                    _steps.insert(i + 1, item);
                                  });
                                },
                              ),
                            ),
                          Semantics(
                            label: 'Remove step ${i + 1} (${_steps[i].title})',
                            child: AppSecondaryButton(
                              label: 'Remove',
                              onPressed: () =>
                                  setState(() => _steps.removeAt(i)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
                Text('Add Step', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                AppTextInput(
                  label: 'Step Title *',
                  controller: _stepTitleCtrl,
                  hintText: 'e.g. Clear desk & open notes',
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    SizedBox(
                      width: 190,
                      child: DropdownButtonFormField<RoutineStepKind>(
                        isExpanded: true,
                        initialValue: _draftKind,
                        decoration: const InputDecoration(
                          labelText: 'Step Kind',
                        ),
                        items: [
                          for (final k in RoutineStepKind.values)
                            DropdownMenuItem(value: k, child: Text(k.name)),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _draftKind = v);
                          }
                        },
                      ),
                    ),
                    SizedBox(
                      width: 150,
                      child: AppTextInput(
                        label: 'Minutes',
                        controller: _stepMinCtrl,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                if (_draftKind == RoutineStepKind.activity &&
                    state.activities.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _draftActivityId,
                    decoration: const InputDecoration(
                      labelText: 'Link Existing Activity',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final a in state.activities)
                        DropdownMenuItem<String?>(
                          value: a.id,
                          child: Text(a.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _draftActivityId = v),
                  ),
                if (_draftKind == RoutineStepKind.learning &&
                    state.learningItems.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _draftLearningId,
                    decoration: const InputDecoration(
                      labelText: 'Link Existing Learning Item',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final l in state.learningItems)
                        DropdownMenuItem<String?>(
                          value: l.id,
                          child: Text(l.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _draftLearningId = v),
                  ),
                if (_draftKind == RoutineStepKind.task &&
                    state.tasks.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _draftTaskId,
                    decoration: const InputDecoration(
                      labelText: 'Link Existing Task',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final t in state.tasks)
                        DropdownMenuItem<String?>(
                          value: t.id,
                          child: Text(t.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _draftTaskId = v),
                  ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Optional step (skippable)'),
                  value: _draftOptional,
                  onChanged: (v) => setState(() => _draftOptional = v ?? false),
                ),
                AppSecondaryButton(
                  label: 'Add Step',
                  icon: Icons.add,
                  onPressed: _addDraftStep,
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
          child: Text(_saving ? 'Saving...' : 'Save Routine'),
        ),
      ],
    );
  }

  void _addDraftStep() {
    final title = _stepTitleCtrl.text.trim();
    final mins = int.tryParse(_stepMinCtrl.text.trim());
    if (title.isEmpty || mins == null || mins < 0) {
      setState(() => _error = 'Enter a step title and non-negative minutes.');
      return;
    }
    setState(() {
      _error = null;
      _steps.add(
        _DraftStep(
          id: _ids.nextId(),
          title: title,
          kind: _draftKind,
          estimatedMinutes: mins,
          isOptional: _draftOptional,
          activityId: _draftKind == RoutineStepKind.activity
              ? _draftActivityId
              : null,
          learningItemId: _draftKind == RoutineStepKind.learning
              ? _draftLearningId
              : null,
          taskId: _draftKind == RoutineStepKind.task ? _draftTaskId : null,
        ),
      );
      _stepTitleCtrl.clear();
      _draftOptional = false;
    });
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Routine title is required.');
      return;
    }
    if (_steps.isEmpty) {
      setState(() => _error = 'Add at least one routine step.');
      return;
    }

    RecurrenceRule? scheduleRule;
    if (_enableSchedule) {
      final parts = _wallTimeCtrl.text.trim().split(':');
      final hh = parts.length == 2 ? int.tryParse(parts[0]) : null;
      final mm = parts.length == 2 ? int.tryParse(parts[1]) : null;
      if (hh == null || mm == null || hh < 0 || hh > 23 || mm < 0 || mm > 59) {
        setState(() => _error = 'Schedule time must use HH:mm.');
        return;
      }
      final nowLocal = DateTime.now();
      scheduleRule = RecurrenceRule(
        id: widget.existing?.recurrenceRuleId ?? _ids.nextId(),
        frequency: _scheduleFreq,
        interval: 1,
        startLocalDate: LocalDate(nowLocal.year, nowLocal.month, nowLocal.day),
        wallTime: LocalWallTime(hh, mm),
        ianaTimezone: widget.existing?.ianaTimezone ?? 'UTC',
      );
    }

    setState(() => _saving = true);
    final nowUtc = DateTime.now().toUtc();
    final ex = widget.existing;
    final routineId = ex?.id ?? _ids.nextId();
    final builtSteps = [
      for (var i = 0; i < _steps.length; i++)
        RoutineStep(
          id: _steps[i].id,
          routineTemplateId: routineId,
          sortOrder: i,
          title: _steps[i].title,
          stepKind: _steps[i].kind,
          estimatedMinutes: _steps[i].estimatedMinutes,
          isOptional: _steps[i].isOptional,
          activityId: _steps[i].activityId,
          learningItemId: _steps[i].learningItemId,
          taskId: _steps[i].taskId,
        ),
    ];

    final routine = ex == null
        ? RoutineTemplate(
            id: routineId,
            title: title,
            description: _descCtrl.text.trim(),
            categoryId: _categoryId,
            isTemplate: _isTemplate,
            steps: builtSteps,
            lifecycle: LifecycleMetadata.created(nowUtc),
          )
        : ex.copyWith(
            title: title,
            description: _descCtrl.text.trim(),
            categoryId: _categoryId,
            clearCategory: _categoryId == null,
            clearRecurrence: !_enableSchedule,
            isTemplate: _isTemplate,
            steps: builtSteps,
            lifecycle: ex.lifecycle.touch(nowUtc),
          );

    await ref
        .read(focusRoutineControllerProvider.notifier)
        .saveRoutineTemplate(template: routine, recurrenceRule: scheduleRule);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }
}
