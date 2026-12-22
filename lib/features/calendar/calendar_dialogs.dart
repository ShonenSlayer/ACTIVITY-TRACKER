import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/services/ics_codec.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

const List<String> _commonTimezones = [
  'UTC',
  'America/New_York',
  'America/Los_Angeles',
  'Europe/London',
  'Europe/Berlin',
  'Asia/Kolkata',
  'Asia/Tokyo',
  'Australia/Sydney',
];

LocalWallTime? _parseWallTime(String raw) {
  final parts = raw.trim().split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  final wt = LocalWallTime(h, m);
  wt.validate();
  return wt;
}

/// Dialog creating or editing a standalone [CalendarEventEntry].
Future<void> showCalendarEventDialog({
  required BuildContext context,
  LocalDate? defaultDate,
  CalendarEventEntry? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) =>
        _CalendarEventDialog(defaultDate: defaultDate, existing: existing),
  );
}

class _CalendarEventDialog extends ConsumerStatefulWidget {
  const _CalendarEventDialog({this.defaultDate, this.existing});

  final LocalDate? defaultDate;
  final CalendarEventEntry? existing;

  @override
  ConsumerState<_CalendarEventDialog> createState() =>
      _CalendarEventDialogState();
}

class _CalendarEventDialogState extends ConsumerState<_CalendarEventDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _startDateCtrl;
  late final TextEditingController _endDateCtrl;
  late final TextEditingController _startTimeCtrl;
  late final TextEditingController _endTimeCtrl;
  late final TextEditingController _intervalCtrl;
  late final TextEditingController _untilCtrl;
  late final TextEditingController _maxOccCtrl;

  late bool _isAllDay;
  late String _timezone;
  String? _categoryId;
  RecurrenceFrequency? _recurrence;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final state = ref.read(calendarControllerProvider);
    final e = widget.existing;
    final anchor = e?.startDate ?? widget.defaultDate ?? state.focusDate;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _startDateCtrl = TextEditingController(text: anchor.toIsoDate());
    _endDateCtrl = TextEditingController(
      text: (e?.endDate ?? anchor).toIsoDate(),
    );
    _startTimeCtrl = TextEditingController(
      text: e?.startWallTime?.toIsoTime() ?? '09:00',
    );
    _endTimeCtrl = TextEditingController(
      text: e?.endWallTime?.toIsoTime() ?? '10:00',
    );
    _intervalCtrl = TextEditingController(text: '1');
    _untilCtrl = TextEditingController();
    _maxOccCtrl = TextEditingController();
    _isAllDay = e?.isAllDay ?? false;
    _timezone = e?.ianaTimezone ?? state.preferences.preferredTimezone;
    if (!_commonTimezones.contains(_timezone)) {
      _timezone = 'UTC';
    }
    _categoryId = e?.categoryId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _startDateCtrl.dispose();
    _endDateCtrl.dispose();
    _startTimeCtrl.dispose();
    _endTimeCtrl.dispose();
    _intervalCtrl.dispose();
    _untilCtrl.dispose();
    _maxOccCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(calendarControllerProvider);
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'New Calendar Event' : 'Edit Calendar Event',
      ),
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
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                AppTextInput(
                  label: 'Event Title *',
                  controller: _titleCtrl,
                  hintText: 'e.g. Algorithms Study Block',
                ),
                const SizedBox(height: AppSpacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('All-day event'),
                  value: _isAllDay,
                  onChanged: (v) => setState(() => _isAllDay = v),
                ),
                AppTextInput(
                  label: 'Start Date (YYYY-MM-DD) *',
                  controller: _startDateCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'End Date (YYYY-MM-DD) *',
                  controller: _endDateCtrl,
                ),
                if (!_isAllDay) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Start Time (HH:mm) *',
                    controller: _startTimeCtrl,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'End Time (HH:mm) *',
                    controller: _endTimeCtrl,
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _timezone,
                  decoration: const InputDecoration(labelText: 'IANA Timezone'),
                  items: [
                    for (final z in _commonTimezones)
                      DropdownMenuItem(value: z, child: Text(z)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _timezone = v);
                  },
                ),
                if (state.categories.isNotEmpty) ...[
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
                ],
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<RecurrenceFrequency?>(
                  isExpanded: true,
                  initialValue: _recurrence,
                  decoration: const InputDecoration(
                    labelText: 'Recurrence Pattern (optional)',
                  ),
                  items: [
                    const DropdownMenuItem<RecurrenceFrequency?>(
                      value: null,
                      child: Text('Does not repeat'),
                    ),
                    for (final f in RecurrenceFrequency.values)
                      DropdownMenuItem<RecurrenceFrequency?>(
                        value: f,
                        child: Text(f.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _recurrence = v),
                ),
                if (_recurrence != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Repeat Interval (every N periods)',
                    controller: _intervalCtrl,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Until Date (YYYY-MM-DD, optional)',
                    controller: _untilCtrl,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Max Occurrences (optional)',
                    controller: _maxOccCtrl,
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(label: 'Description', controller: _descCtrl),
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
          child: Text(_saving ? 'Saving...' : 'Save Event'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Event title is required.');
      return;
    }
    LocalDate startD;
    LocalDate endD;
    try {
      startD = LocalDate.parse(_startDateCtrl.text.trim());
      endD = LocalDate.parse(_endDateCtrl.text.trim());
    } catch (_) {
      setState(() => _error = 'Start and end dates must use YYYY-MM-DD.');
      return;
    }

    LocalWallTime? startT;
    LocalWallTime? endT;
    if (!_isAllDay) {
      try {
        startT = _parseWallTime(_startTimeCtrl.text);
        endT = _parseWallTime(_endTimeCtrl.text);
        if (startT == null || endT == null) {
          setState(() => _error = 'Times must use HH:mm format.');
          return;
        }
      } catch (e) {
        setState(() => _error = e.toString());
        return;
      }
    }

    var interval = 1;
    LocalDate? untilD;
    int? maxOcc;
    if (_recurrence != null) {
      final parsedInt = int.tryParse(_intervalCtrl.text.trim());
      if (parsedInt == null || parsedInt < 1) {
        setState(() => _error = 'Repeat interval must be >= 1.');
        return;
      }
      interval = parsedInt;
      if (_untilCtrl.text.trim().isNotEmpty) {
        try {
          untilD = LocalDate.parse(_untilCtrl.text.trim());
        } catch (_) {
          setState(() => _error = 'Until date must use YYYY-MM-DD.');
          return;
        }
      }
      if (_maxOccCtrl.text.trim().isNotEmpty) {
        maxOcc = int.tryParse(_maxOccCtrl.text.trim());
        if (maxOcc == null || maxOcc < 1) {
          setState(() => _error = 'Max occurrences must be >= 1.');
          return;
        }
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final saved = await ref
        .read(calendarControllerProvider.notifier)
        .saveStandaloneEvent(
          existing: widget.existing,
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          categoryId: _categoryId,
          startDate: startD,
          endDate: endD,
          isAllDay: _isAllDay,
          startWallTime: startT,
          endWallTime: endT,
          ianaTimezone: _timezone,
          recurrenceFrequency: _recurrence,
          recurrenceInterval: interval,
          untilDate: untilD,
          maxOccurrences: maxOcc,
        );
    if (!mounted) return;
    if (saved == null) {
      setState(() {
        _saving = false;
        _error =
            ref.read(calendarControllerProvider).errorMessage ??
            'Failed to save event.';
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

/// Dialog editing or skipping ONE recurring occurrence vs splitting This & Future occurrences.
Future<void> showRecurringEditScopeDialog({
  required BuildContext context,
  required CalendarProjectedItem item,
  required CalendarEventEntry? rawEvent,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _RecurringEditScopeDialog(item: item, rawEvent: rawEvent),
  );
}

class _RecurringEditScopeDialog extends ConsumerStatefulWidget {
  const _RecurringEditScopeDialog({required this.item, this.rawEvent});
  final CalendarProjectedItem item;
  final CalendarEventEntry? rawEvent;

  @override
  ConsumerState<_RecurringEditScopeDialog> createState() =>
      _RecurringEditScopeDialogState();
}

enum _RecurrenceEditChoice { thisOccurrenceOnly, skipOccurrence, thisAndFuture }

class _RecurringEditScopeDialogState
    extends ConsumerState<_RecurringEditScopeDialog> {
  _RecurrenceEditChoice _choice = _RecurrenceEditChoice.thisOccurrenceOnly;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _timeCtrl;
  final _intervalCtrl = TextEditingController(text: '1');
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _dateCtrl = TextEditingController(text: widget.item.localDate.toIsoDate());
    _timeCtrl = TextEditingController(
      text: widget.item.startWallTime?.toIsoTime() ?? '09:00',
    );
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    _timeCtrl.dispose();
    _intervalCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('Edit Recurring Item — ${widget.item.title}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            DropdownButtonFormField<_RecurrenceEditChoice>(
              isExpanded: true,
              initialValue: _choice,
              decoration: const InputDecoration(labelText: 'Edit Scope'),
              items: [
                const DropdownMenuItem(
                  value: _RecurrenceEditChoice.thisOccurrenceOnly,
                  child: Text('This occurrence only (reschedule / time)'),
                ),
                const DropdownMenuItem(
                  value: _RecurrenceEditChoice.skipOccurrence,
                  child: Text('Skip / cancel this occurrence only'),
                ),
                if (widget.rawEvent != null)
                  const DropdownMenuItem(
                    value: _RecurrenceEditChoice.thisAndFuture,
                    child: Text('This & future occurrences (split series)'),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _choice = v);
              },
            ),
            if (_choice != _RecurrenceEditChoice.skipOccurrence) ...[
              const SizedBox(height: AppSpacing.sm),
              if (_choice == _RecurrenceEditChoice.thisOccurrenceOnly)
                AppTextInput(
                  label: 'Rescheduled Date (YYYY-MM-DD)',
                  controller: _dateCtrl,
                ),
              const SizedBox(height: AppSpacing.sm),
              AppTextInput(label: 'New Time (HH:mm)', controller: _timeCtrl),
              if (_choice == _RecurrenceEditChoice.thisAndFuture) ...[
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'New Interval (periods)',
                  controller: _intervalCtrl,
                ),
              ],
            ],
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
          child: const Text('Apply Change'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    final notifier = ref.read(calendarControllerProvider.notifier);
    final ruleId = widget.item.recurrenceRuleId;
    final origin = widget.item.originalRecurrenceDate ?? widget.item.localDate;
    if (ruleId == null) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      switch (_choice) {
        case _RecurrenceEditChoice.skipOccurrence:
          await notifier.overrideSingleOccurrence(
            ruleId: ruleId,
            originalDate: origin,
            cancelled: true,
          );
        case _RecurrenceEditChoice.thisOccurrenceOnly:
          final newD = LocalDate.parse(_dateCtrl.text.trim());
          final newT = _parseWallTime(_timeCtrl.text);
          if (newT == null) {
            throw const FormatException('Invalid HH:mm time');
          }
          await notifier.overrideSingleOccurrence(
            ruleId: ruleId,
            originalDate: origin,
            rescheduledDate: newD,
            overrideWallTime: newT,
          );
        case _RecurrenceEditChoice.thisAndFuture:
          final newT = _parseWallTime(_timeCtrl.text);
          final iv = int.tryParse(_intervalCtrl.text.trim()) ?? 1;
          if (newT == null || iv < 1) {
            throw const FormatException('Invalid time or interval');
          }
          await notifier.editRecurringSeriesThisAndFuture(
            event: widget.rawEvent!,
            splitFromDate: widget.item.localDate,
            newWallTime: newT,
            newInterval: iv,
          );
      }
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

/// Dialog creating a reminder (relative lead time or exact date/time) attached to a canonical entity.
Future<void> showQuickReminderDialog({
  required BuildContext context,
  String? presetTitle,
  ReminderCategory presetCategory = ReminderCategory.general,
  DateTime? presetTargetUtc,
  String? calendarEventId,
  String? activityId,
  String? learningItemId,
  String? goalId,
  String? milestoneId,
  String? projectId,
  String? taskId,
  String? routineTemplateId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _QuickReminderDialog(
      presetTitle: presetTitle,
      presetCategory: presetCategory,
      presetTargetUtc: presetTargetUtc,
      calendarEventId: calendarEventId,
      activityId: activityId,
      learningItemId: learningItemId,
      goalId: goalId,
      milestoneId: milestoneId,
      projectId: projectId,
      taskId: taskId,
      routineTemplateId: routineTemplateId,
    ),
  );
}

class _QuickReminderDialog extends ConsumerStatefulWidget {
  const _QuickReminderDialog({
    required this.presetCategory,
    this.presetTitle,
    this.presetTargetUtc,
    this.calendarEventId,
    this.activityId,
    this.learningItemId,
    this.goalId,
    this.milestoneId,
    this.projectId,
    this.taskId,
    this.routineTemplateId,
  });

  final String? presetTitle;
  final ReminderCategory presetCategory;
  final DateTime? presetTargetUtc;
  final String? calendarEventId;
  final String? activityId;
  final String? learningItemId;
  final String? goalId;
  final String? milestoneId;
  final String? projectId;
  final String? taskId;
  final String? routineTemplateId;

  @override
  ConsumerState<_QuickReminderDialog> createState() =>
      _QuickReminderDialogState();
}

class _QuickReminderDialogState extends ConsumerState<_QuickReminderDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _leadMinCtrl;
  late final TextEditingController _exactDateCtrl;
  late final TextEditingController _exactTimeCtrl;

  late ReminderCategory _category;
  ReminderTriggerType _triggerType = ReminderTriggerType.relativeBefore;
  String? _selectedTargetKey;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(calendarControllerProvider).preferences;
    final target =
        widget.presetTargetUtc ??
        DateTime.now().toUtc().add(const Duration(hours: 2));
    _titleCtrl = TextEditingController(text: widget.presetTitle ?? '');
    _leadMinCtrl = TextEditingController(
      text: prefs.defaultLeadMinutes.toString(),
    );
    _exactDateCtrl = TextEditingController(
      text: LocalDate(target.year, target.month, target.day).toIsoDate(),
    );
    _exactTimeCtrl = TextEditingController(
      text: LocalWallTime(target.hour, target.minute).toIsoTime(),
    );
    _category = widget.presetCategory;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _leadMinCtrl.dispose();
    _exactDateCtrl.dispose();
    _exactTimeCtrl.dispose();
    super.dispose();
  }

  bool get _hasPresetTarget =>
      widget.calendarEventId != null ||
      widget.activityId != null ||
      widget.learningItemId != null ||
      widget.goalId != null ||
      widget.milestoneId != null ||
      widget.projectId != null ||
      widget.taskId != null;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(calendarControllerProvider);
    final targetChoices = <({String key, String label})>[
      for (final e in s.rawEvents)
        (key: 'cal:${e.id}', label: 'Event: ${e.title}'),
      for (final t in s.tasks) (key: 'task:${t.id}', label: 'Task: ${t.title}'),
      for (final a in s.activities)
        (key: 'act:${a.id}', label: 'Activity: ${a.title}'),
      for (final l in s.learningItems)
        (key: 'learn:${l.id}', label: 'Learning: ${l.title}'),
      for (final g in s.goals) (key: 'goal:${g.id}', label: 'Goal: ${g.title}'),
      for (final p in s.projects)
        (key: 'proj:${p.id}', label: 'Project: ${p.title}'),
    ];
    final effectiveKey =
        _selectedTargetKey ??
        (targetChoices.isEmpty ? null : targetChoices.first.key);

    return AlertDialog(
      scrollable: true,
      title: const Text('Schedule Reminder'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            if (!_hasPresetTarget) ...[
              if (targetChoices.isEmpty)
                const Text(
                  'Create an event, task, activity, learning item, goal, or project first.',
                )
              else
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: effectiveKey,
                  decoration: const InputDecoration(
                    labelText: 'Linked Record *',
                  ),
                  items: [
                    for (final c in targetChoices)
                      DropdownMenuItem<String?>(
                        value: c.key,
                        child: Text(c.label),
                      ),
                  ],
                  onChanged: (v) => setState(() => _selectedTargetKey = v),
                ),
              const SizedBox(height: AppSpacing.sm),
            ],
            AppTextInput(
              label: 'Reminder Title *',
              controller: _titleCtrl,
              hintText: 'e.g. Review flashcards before quiz',
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<ReminderCategory>(
              isExpanded: true,
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final c in ReminderCategory.values)
                  DropdownMenuItem(value: c, child: Text(c.name)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _category = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<ReminderTriggerType>(
              isExpanded: true,
              initialValue: _triggerType,
              decoration: const InputDecoration(labelText: 'Trigger Type'),
              items: [
                for (final t in ReminderTriggerType.values)
                  DropdownMenuItem(value: t, child: Text(t.name)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _triggerType = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            if (_triggerType == ReminderTriggerType.relativeBefore)
              AppTextInput(
                label: 'Minutes Before Event/Deadline *',
                controller: _leadMinCtrl,
              )
            else ...[
              AppTextInput(
                label: 'Exact Date (YYYY-MM-DD) *',
                controller: _exactDateCtrl,
              ),
              const SizedBox(height: AppSpacing.sm),
              AppTextInput(
                label: 'Exact Time (HH:mm) *',
                controller: _exactTimeCtrl,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving || (!_hasPresetTarget && effectiveKey == null)
              ? null
              : () => _submit(effectiveKey),
          child: const Text('Save Reminder'),
        ),
      ],
    );
  }

  Future<void> _submit(String? chosenKey) async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Reminder title is required.');
      return;
    }

    int? leadMin;
    DateTime? exactUtc;
    final baseUtc =
        widget.presetTargetUtc ??
        DateTime.now().toUtc().add(const Duration(hours: 2));

    if (_triggerType == ReminderTriggerType.relativeBefore) {
      leadMin = int.tryParse(_leadMinCtrl.text.trim());
      if (leadMin == null || leadMin < 0) {
        setState(() => _error = 'Lead time must be >= 0 minutes.');
        return;
      }
    } else {
      try {
        final d = LocalDate.parse(_exactDateCtrl.text.trim());
        final wt = _parseWallTime(_exactTimeCtrl.text);
        if (wt == null) throw const FormatException();
        final prefs = ref.read(calendarControllerProvider).preferences;
        final resolved = resolveLocalDateTimeInZone(
          date: d,
          wallTime: wt,
          location: resolveIanaLocation(prefs.preferredTimezone),
        );
        exactUtc = resolved.utcInstant;
      } catch (_) {
        setState(() => _error = 'Invalid exact date/time.');
        return;
      }
    }

    String? calId = widget.calendarEventId;
    String? actId = widget.activityId;
    String? learnId = widget.learningItemId;
    String? goalId = widget.goalId;
    final String? milestoneId = widget.milestoneId;
    String? projId = widget.projectId;
    String? taskId = widget.taskId;

    if (!_hasPresetTarget && chosenKey != null) {
      final parts = chosenKey.split(':');
      final kind = parts[0];
      final id = parts[1];
      if (kind == 'cal') calId = id;
      if (kind == 'act') actId = id;
      if (kind == 'learn') learnId = id;
      if (kind == 'goal') goalId = id;
      if (kind == 'proj') projId = id;
      if (kind == 'task') taskId = id;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await ref
        .read(calendarControllerProvider.notifier)
        .scheduleReminder(
          title: _titleCtrl.text.trim(),
          category: _category,
          triggerType: _triggerType,
          targetEventUtc: baseUtc,
          offsetMinutesBefore: leadMin,
          exactScheduledUtc: exactUtc,
          calendarEventId: calId,
          activityId: actId,
          learningItemId: learnId,
          goalId: goalId,
          milestoneId: milestoneId,
          projectId: projId,
          taskId: taskId,
          routineTemplateId: widget.routineTemplateId,
        );
    if (!mounted) return;
    if (res.reminder == null && res.info.startsWith('Skipped')) {
      setState(() {
        _saving = false;
        _error = res.info;
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

/// Dialog configuring week start, IANA timezone, 24h display, quiet hours, categories, and permissions.
Future<void> showCalendarPreferencesDialog({required BuildContext context}) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _CalendarPreferencesDialog(),
  );
}

class _CalendarPreferencesDialog extends ConsumerStatefulWidget {
  const _CalendarPreferencesDialog();

  @override
  ConsumerState<_CalendarPreferencesDialog> createState() =>
      _CalendarPreferencesDialogState();
}

class _CalendarPreferencesDialogState
    extends ConsumerState<_CalendarPreferencesDialog> {
  late int _weekStart;
  late String _timezone;
  late bool _use24h;
  late bool _quietEnabled;
  late ReminderPermissionStatus _permission;
  late final TextEditingController _quietStartCtrl;
  late final TextEditingController _quietEndCtrl;
  late final TextEditingController _defaultLeadCtrl;
  late Set<ReminderCategory> _categories;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = ref.read(calendarControllerProvider).preferences;
    _weekStart = p.weekStartWeekday;
    _timezone = _commonTimezones.contains(p.preferredTimezone)
        ? p.preferredTimezone
        : 'UTC';
    _use24h = p.use24HourFormat;
    _quietEnabled = p.quietHoursEnabled;
    _permission = p.permissionStatus;
    _categories = Set.from(p.enabledCategories);
    _quietStartCtrl = TextEditingController(
      text: LocalWallTime(
        p.quietHoursStartMinutes ~/ 60,
        p.quietHoursStartMinutes % 60,
      ).toIsoTime(),
    );
    _quietEndCtrl = TextEditingController(
      text: LocalWallTime(
        p.quietHoursEndMinutes ~/ 60,
        p.quietHoursEndMinutes % 60,
      ).toIsoTime(),
    );
    _defaultLeadCtrl = TextEditingController(
      text: p.defaultLeadMinutes.toString(),
    );
  }

  @override
  void dispose() {
    _quietStartCtrl.dispose();
    _quietEndCtrl.dispose();
    _defaultLeadCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Calendar & Reminder Preferences'),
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
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _weekStart,
                  decoration: const InputDecoration(
                    labelText: 'First Day of Week',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: DateTime.monday,
                      child: Text('Monday'),
                    ),
                    DropdownMenuItem(
                      value: DateTime.sunday,
                      child: Text('Sunday'),
                    ),
                    DropdownMenuItem(
                      value: DateTime.saturday,
                      child: Text('Saturday'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _weekStart = v);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _timezone,
                  decoration: const InputDecoration(
                    labelText: 'Display & Scheduling Timezone',
                  ),
                  items: [
                    for (final z in _commonTimezones)
                      DropdownMenuItem(value: z, child: Text(z)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _timezone = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Use 24-hour time format'),
                  value: _use24h,
                  onChanged: (v) => setState(() => _use24h = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Quiet Hours deferral'),
                  value: _quietEnabled,
                  onChanged: (v) => setState(() => _quietEnabled = v),
                ),
                if (_quietEnabled) ...[
                  AppTextInput(
                    label: 'Quiet Hours Start (HH:mm)',
                    controller: _quietStartCtrl,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Quiet Hours End (HH:mm)',
                    controller: _quietEndCtrl,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                AppTextInput(
                  label: 'Default Lead Time (minutes)',
                  controller: _defaultLeadCtrl,
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<ReminderPermissionStatus>(
                  isExpanded: true,
                  initialValue: _permission,
                  decoration: const InputDecoration(
                    labelText: 'Notification Permission State',
                  ),
                  items: [
                    for (final s in ReminderPermissionStatus.values)
                      DropdownMenuItem(value: s, child: Text(s.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _permission = v);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                const Text('Enabled Reminder Categories:'),
                Wrap(
                  spacing: AppSpacing.xs,
                  children: [
                    for (final c in ReminderCategory.values)
                      FilterChip(
                        label: Text(c.name),
                        selected: _categories.contains(c),
                        onSelected: (sel) {
                          setState(() {
                            if (sel) {
                              _categories.add(c);
                            } else {
                              _categories.remove(c);
                            }
                          });
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save Preferences')),
      ],
    );
  }

  Future<void> _save() async {
    final qs = _parseWallTime(_quietStartCtrl.text);
    final qe = _parseWallTime(_quietEndCtrl.text);
    final lead = int.tryParse(_defaultLeadCtrl.text.trim());
    if (qs == null || qe == null || lead == null || lead < 0) {
      setState(
        () => _error = 'Enter valid HH:mm quiet hours and lead minutes.',
      );
      return;
    }
    await ref
        .read(calendarControllerProvider.notifier)
        .updatePreferences(
          ReminderPreferenceConfig(
            weekStartWeekday: _weekStart,
            preferredTimezone: _timezone,
            use24HourFormat: _use24h,
            quietHoursEnabled: _quietEnabled,
            quietHoursStartMinutes: qs.hour * 60 + qs.minute,
            quietHoursEndMinutes: qe.hour * 60 + qe.minute,
            defaultLeadMinutes: lead,
            permissionStatus: _permission,
            enabledCategories: _categories,
            updatedAtUtc: DateTime.now().toUtc(),
          ),
        );
    if (mounted) Navigator.of(context).pop();
  }
}

/// Dialog for exporting visible schedule to RFC 5545 ICS and preview-validating ICS imports.
Future<void> showIcsImportExportDialog({required BuildContext context}) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _IcsImportExportDialog(),
  );
}

class _IcsImportExportDialog extends ConsumerStatefulWidget {
  const _IcsImportExportDialog();

  @override
  ConsumerState<_IcsImportExportDialog> createState() =>
      _IcsImportExportDialogState();
}

class _IcsImportExportDialogState
    extends ConsumerState<_IcsImportExportDialog> {
  final _importCtrl = TextEditingController();
  IcsImportPreview? _preview;
  String? _error;

  @override
  void dispose() {
    _importCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final exported = ref
        .read(calendarControllerProvider.notifier)
        .exportVisibleItemsToIcs();
    return AlertDialog(
      title: const Text('ICS Calendar Export & Import Preview'),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Exported Visible Schedule (${exported.length} chars):',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    borderRadius: AppRadii.cardRadius,
                  ),
                  child: SelectableText(exported, maxLines: 6),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _importCtrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Paste VCALENDAR / ICS to Import',
                    hintText: 'BEGIN:VCALENDAR...',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.xs),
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
                ],
                if (_preview != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Preview: ${_preview!.validEvents.length} valid event(s), '
                    '${_preview!.warnings.length} warning(s), '
                    '${_preview!.errors.length} error(s)',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  for (final e in _preview!.errors) Text('Error: $e'),
                  for (final w in _preview!.warnings) Text('Warning: $w'),
                  for (final ev in _preview!.validEvents)
                    Text('• ${ev.title} (${ev.startDate.toIsoDate()})'),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        OutlinedButton(
          onPressed: () async {
            setState(() => _error = null);
            final p = await ref
                .read(calendarControllerProvider.notifier)
                .previewIcs(_importCtrl.text);
            if (mounted) {
              setState(() {
                _preview = p;
                if (p == null) {
                  _error =
                      ref.read(calendarControllerProvider).errorMessage ??
                      'Invalid ICS payload.';
                }
              });
            }
          },
          child: const Text('Preview ICS'),
        ),
        FilledButton(
          onPressed: (_preview == null || _preview!.validEvents.isEmpty)
              ? null
              : () async {
                  await ref
                      .read(calendarControllerProvider.notifier)
                      .commitIcsImport(_preview!.validEvents);
                  if (context.mounted) Navigator.of(context).pop();
                },
          child: const Text('Import Valid Events'),
        ),
      ],
    );
  }
}
