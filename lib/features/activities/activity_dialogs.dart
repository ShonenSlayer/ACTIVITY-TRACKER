import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/features/activities/activities_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Prompts the user to log a validated numeric measurement value.
Future<double?> showLogMeasurementValueDialog({
  required BuildContext context,
  required ActivityDefinition activity,
}) {
  return showDialog<double>(
    context: context,
    builder: (_) => _LogMeasurementValueDialog(activity: activity),
  );
}

class _LogMeasurementValueDialog extends StatefulWidget {
  const _LogMeasurementValueDialog({required this.activity});

  final ActivityDefinition activity;

  @override
  State<_LogMeasurementValueDialog> createState() =>
      _LogMeasurementValueDialogState();
}

class _LogMeasurementValueDialogState
    extends State<_LogMeasurementValueDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.activity.measurement.targetValue?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.activity.measurement;
    return AlertDialog(
      scrollable: true,
      title: Text('Log ${widget.activity.title}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Unit: ${m.unit} • '
            'Range: ${m.minValue}..${m.maxValue?.toString() ?? 'unbounded'}',
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextInput(
            label: 'Value (${m.unit})',
            controller: _controller,
            errorText: _error,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = double.tryParse(_controller.text.trim());
            if (parsed == null) {
              setState(() => _error = 'Enter a valid number.');
              return;
            }
            try {
              m.validateValue(parsed);
              Navigator.of(context).pop(parsed);
            } catch (e) {
              setState(() => _error = e.toString());
            }
          },
          child: const Text('Complete & Save'),
        ),
      ],
    );
  }
}

/// Prompts for occurrence correction status, optional value, and required audit reason.
Future<({ActivityExecutionStatus status, double? value, String reason})?>
showOccurrenceCorrectionDialog({
  required BuildContext context,
  required ActivityDefinition activity,
  required ActivityOccurrence occurrence,
}) {
  return showDialog<
    ({ActivityExecutionStatus status, double? value, String reason})
  >(
    context: context,
    builder: (_) =>
        _OccurrenceCorrectionDialog(activity: activity, occurrence: occurrence),
  );
}

class _OccurrenceCorrectionDialog extends StatefulWidget {
  const _OccurrenceCorrectionDialog({
    required this.activity,
    required this.occurrence,
  });

  final ActivityDefinition activity;
  final ActivityOccurrence occurrence;

  @override
  State<_OccurrenceCorrectionDialog> createState() =>
      _OccurrenceCorrectionDialogState();
}

class _OccurrenceCorrectionDialogState
    extends State<_OccurrenceCorrectionDialog> {
  late ActivityExecutionStatus _status;
  late final TextEditingController _valueCtrl;
  late final TextEditingController _reasonCtrl;
  String? _valueError;
  String? _reasonError;

  @override
  void initState() {
    super.initState();
    _status = widget.occurrence.status;
    _valueCtrl = TextEditingController(
      text: widget.occurrence.recordedValue?.toString() ?? '',
    );
    _reasonCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _valueCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final occ = widget.occurrence;
    final activity = widget.activity;
    return AlertDialog(
      scrollable: true,
      title: Text('Correct ${occ.localDate.toIsoDate()}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current: ${occ.status.name}'
              '${occ.recordedValue == null ? '' : ' (${occ.recordedValue} ${activity.measurement.unit})'}',
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<ActivityExecutionStatus>(
              isExpanded: true,
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Corrected Status'),
              items: [
                for (final s in const [
                  ActivityExecutionStatus.completed,
                  ActivityExecutionStatus.planned,
                  ActivityExecutionStatus.skipped,
                  ActivityExecutionStatus.missed,
                  ActivityExecutionStatus.cancelled,
                ])
                  DropdownMenuItem(value: s, child: Text(s.name)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _status = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Corrected Value (${activity.measurement.unit}, optional)',
              controller: _valueCtrl,
              errorText: _valueError,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Correction Reason (required for audit)',
              controller: _reasonCtrl,
              hintText: 'e.g. Logged wrong unit earlier',
              errorText: _reasonError,
            ),
            Semantics(
              container: true,
              liveRegion: true,
              label: '${_valueError ?? ''} ${_reasonError ?? ''}'.trim(),
              child: const SizedBox.shrink(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final reason = _reasonCtrl.text.trim();
            final reasonErr = reason.isEmpty
                ? 'Reason is required for audit trail.'
                : null;
            double? parsed;
            String? valErr;
            final rawVal = _valueCtrl.text.trim();
            if (rawVal.isNotEmpty) {
              parsed = double.tryParse(rawVal);
              if (parsed == null) {
                valErr = 'Corrected value must be numeric.';
              } else {
                try {
                  activity.measurement.validateValue(parsed);
                } catch (e) {
                  valErr = e.toString();
                }
              }
            }
            if (reasonErr != null || valErr != null) {
              setState(() {
                _reasonError = reasonErr;
                _valueError = valErr;
              });
              return;
            }
            Navigator.of(context)
                .pop((status: _status, value: parsed, reason: reason));
          },
          child: const Text('Apply Correction'),
        ),
      ],
    );
  }
}

/// Full Advanced Create & Edit dialog supporting recurrence, taxonomy, targets, and custom fields.
Future<void> showAdvancedActivityDialog({
  required BuildContext context,
  required WidgetRef ref,
  ActivityDetailBundle? editingBundle,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _AdvancedActivityDialog(editingBundle: editingBundle),
  );
}

class _AdvancedActivityDialog extends ConsumerStatefulWidget {
  const _AdvancedActivityDialog({this.editingBundle});

  final ActivityDetailBundle? editingBundle;

  @override
  ConsumerState<_AdvancedActivityDialog> createState() =>
      _AdvancedActivityDialogState();
}

class _AdvancedActivityDialogState
    extends ConsumerState<_AdvancedActivityDialog> {
  static const _ids = UuidV4Generator();

  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _unitCtrl;
  late final TextEditingController _minCtrl;
  late final TextEditingController _maxCtrl;
  late final TextEditingController _targetCtrl;
  late final TextEditingController _intervalCtrl;
  late final TextEditingController _tzCtrl;
  late final Map<String, TextEditingController> _cfCtrls;

  late ActivityKind _kind;
  late MeasurementKind _measurementKind;
  late TargetDirection _targetDirection;
  late bool _isTemplate;
  late bool _enableRecurrence;
  late RecurrenceFrequency _frequency;
  late Set<int> _weekdays;
  late int _hour;
  late int _minute;
  String? _categoryId;
  late Set<String> _tagIds;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.editingBundle?.activity;
    final rule = widget.editingBundle?.recurrenceRule;
    final state = ref.read(activitiesControllerProvider);

    _titleCtrl = TextEditingController(text: existing?.title ?? '');
    _descCtrl = TextEditingController(text: existing?.description ?? '');
    _unitCtrl = TextEditingController(
      text: existing?.measurement.unit ?? 'done',
    );
    _minCtrl = TextEditingController(
      text: (existing?.measurement.minValue ?? 0).toString(),
    );
    _maxCtrl = TextEditingController(
      text: existing?.measurement.maxValue?.toString() ?? '',
    );
    _targetCtrl = TextEditingController(
      text: existing?.measurement.targetValue?.toString() ?? '',
    );
    _intervalCtrl = TextEditingController(
      text: (rule?.interval ?? 1).toString(),
    );
    _tzCtrl = TextEditingController(text: rule?.ianaTimezone ?? 'UTC');

    _kind = existing?.kind ?? ActivityKind.habit;
    _measurementKind = existing?.measurement.kind ?? MeasurementKind.boolean;
    _targetDirection =
        existing?.measurement.targetDirection ?? TargetDirection.atLeast;
    _isTemplate = existing?.isTemplate ?? false;
    _enableRecurrence = rule != null || _kind != ActivityKind.oneTime;
    _frequency = rule?.frequency ?? RecurrenceFrequency.daily;
    _weekdays = {...?rule?.byWeekdays};
    _hour = rule?.wallTime.hour ?? 9;
    _minute = rule?.wallTime.minute ?? 0;
    _categoryId = existing?.categoryId;
    _tagIds = {
      for (final t in widget.editingBundle?.tags ?? const <Tag>[]) t.id,
    };

    final existingCfMap = {
      for (final v
          in widget.editingBundle?.customFieldValues ??
              const <ActivityCustomFieldValue>[])
        v.fieldId: v.valueText,
    };
    _cfCtrls = {
      for (final f in state.customFields)
        f.id: TextEditingController(text: existingCfMap[f.id] ?? ''),
    };
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _unitCtrl.dispose();
    _minCtrl.dispose();
    _maxCtrl.dispose();
    _targetCtrl.dispose();
    _intervalCtrl.dispose();
    _tzCtrl.dispose();
    for (final c in _cfCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activitiesState = ref.watch(activitiesControllerProvider);
    final isEditing = widget.editingBundle != null;

    return AlertDialog(
      title: Text(isEditing ? 'Edit Activity' : 'Advanced Create Activity'),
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
                AppTextInput(label: 'Title *', controller: _titleCtrl),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Description',
                  controller: _descCtrl,
                  hintText: 'Optional notes, intent, or checklist summary',
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<ActivityKind>(
                  isExpanded: true,
                  initialValue: _kind,
                  decoration: const InputDecoration(labelText: 'Activity Type'),
                  items: [
                    for (final k in ActivityKind.values)
                      DropdownMenuItem(value: k, child: Text(k.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _kind = v;
                        if (v == ActivityKind.habit ||
                            v == ActivityKind.recurring) {
                          _enableRecurrence = true;
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                if (activitiesState.categories.isNotEmpty) ...[
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _categoryId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Uncategorized'),
                      ),
                      for (final c in activitiesState.categories)
                        DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(
                            c.parentId == null ? c.name : '↳ ${c.name}',
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _categoryId = v),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                if (activitiesState.tags.isNotEmpty) ...[
                  Text('Tags', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: AppSpacing.xxs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final tag in activitiesState.tags)
                        FilterChip(
                          label: Text(tag.name),
                          selected: _tagIds.contains(tag.id),
                          onSelected: (sel) => setState(() {
                            if (sel) {
                              _tagIds.add(tag.id);
                            } else {
                              _tagIds.remove(tag.id);
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<MeasurementKind>(
                        isExpanded: true,
                        initialValue: _measurementKind,
                        decoration: const InputDecoration(
                          labelText: 'Measurement',
                        ),
                        items: [
                          for (final m in MeasurementKind.values)
                            DropdownMenuItem(value: m, child: Text(m.name)),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() {
                              _measurementKind = v;
                              if (_unitCtrl.text.trim().isEmpty ||
                                  _unitCtrl.text == 'done') {
                                _unitCtrl.text = switch (v) {
                                  MeasurementKind.boolean => 'done',
                                  MeasurementKind.duration => 'min',
                                  MeasurementKind.count => 'times',
                                  MeasurementKind.distance => 'km',
                                  MeasurementKind.quantity => 'units',
                                  MeasurementKind.percentage => '%',
                                  MeasurementKind.milestone => 'steps',
                                  MeasurementKind.customNumeric => 'pts',
                                };
                              }
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: AppTextInput(
                        label: 'Unit *',
                        controller: _unitCtrl,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: AppTextInput(label: 'Min', controller: _minCtrl),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: AppTextInput(
                        label: 'Max (optional)',
                        controller: _maxCtrl,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: AppTextInput(
                        label: 'Target',
                        controller: _targetCtrl,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<TargetDirection>(
                  isExpanded: true,
                  initialValue: _targetDirection,
                  decoration: const InputDecoration(
                    labelText: 'Target Direction',
                  ),
                  items: [
                    for (final d in TargetDirection.values)
                      DropdownMenuItem(value: d, child: Text(d.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _targetDirection = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Save as reusable template'),
                  value: _isTemplate,
                  onChanged: (v) => setState(() => _isTemplate = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Recurring schedule (RFC 5545 + IANA TZ)'),
                  value: _enableRecurrence,
                  onChanged: (v) => setState(() => _enableRecurrence = v),
                ),
                if (_enableRecurrence) ...[
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<RecurrenceFrequency>(
                          isExpanded: true,
                          initialValue: _frequency,
                          decoration: const InputDecoration(
                            labelText: 'Frequency',
                          ),
                          items: [
                            for (final f in RecurrenceFrequency.values)
                              DropdownMenuItem(value: f, child: Text(f.name)),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _frequency = v);
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: AppTextInput(
                          label: 'Interval',
                          controller: _intervalCtrl,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  AppTextInput(
                    label: 'IANA Timezone (e.g. UTC, America/New_York)',
                    controller: _tzCtrl,
                  ),
                  if (_frequency == RecurrenceFrequency.weekly) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xxs,
                      children: [
                        for (final entry in const [
                          (1, 'Mon'),
                          (2, 'Tue'),
                          (3, 'Wed'),
                          (4, 'Thu'),
                          (5, 'Fri'),
                          (6, 'Sat'),
                          (7, 'Sun'),
                        ])
                          FilterChip(
                            label: Text(entry.$2),
                            selected: _weekdays.contains(entry.$1),
                            onSelected: (sel) => setState(() {
                              if (sel) {
                                _weekdays.add(entry.$1);
                              } else {
                                _weekdays.remove(entry.$1);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                ],
                if (activitiesState.customFields.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Custom Fields',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  for (final field in activitiesState.customFields) ...[
                    AppTextInput(
                      label: '${field.name} (${field.fieldType.name})',
                      controller: _cfCtrls[field.id],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                  ],
                ],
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
          child: Text(_saving ? 'Saving...' : 'Save Activity'),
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
      final minVal = double.tryParse(_minCtrl.text.trim()) ?? 0;
      final maxRaw = _maxCtrl.text.trim();
      final maxVal = maxRaw.isEmpty ? null : double.parse(maxRaw);
      final targetRaw = _targetCtrl.text.trim();
      final targetVal = targetRaw.isEmpty ? null : double.parse(targetRaw);

      final measurement = MeasurementDefinition(
        kind: _measurementKind,
        unit: _unitCtrl.text.trim(),
        precision: _measurementKind == MeasurementKind.boolean ? 0 : 1,
        minValue: minVal,
        maxValue: maxVal,
        targetValue: targetVal,
        targetDirection: _targetDirection,
      )..validate();

      RecurrenceRule? rule;
      if (_enableRecurrence) {
        final interval = int.parse(_intervalCtrl.text.trim());
        final now = DateTime.now();
        final startDate =
            widget.editingBundle?.recurrenceRule?.startLocalDate ??
            LocalDate(now.year, now.month, now.day);
        rule = RecurrenceRule(
          id: widget.editingBundle?.recurrenceRule?.id ?? _ids.nextId(),
          frequency: _frequency,
          interval: interval,
          startLocalDate: startDate,
          wallTime: LocalWallTime(_hour, _minute),
          ianaTimezone: _tzCtrl.text.trim(),
          byWeekdays: _weekdays,
        );
      }

      final cfMap = <String, String>{
        for (final entry in _cfCtrls.entries) entry.key: entry.value.text,
      };

      final saved = await ref
          .read(activitiesControllerProvider.notifier)
          .saveAdvanced(
            existing: widget.editingBundle?.activity,
            title: _titleCtrl.text,
            description: _descCtrl.text.trim(),
            kind: _kind,
            measurement: measurement,
            categoryId: _categoryId,
            tagIds: _tagIds.toList(),
            customFieldValuesByFieldId: cfMap,
            isTemplate: _isTemplate,
            recurrenceRule: rule,
          );
      if (!mounted) return;
      if (saved == null) {
        setState(() {
          _saving = false;
          _error =
              ref.read(activitiesControllerProvider).errorMessage ??
              'Unable to save activity.';
        });
        return;
      }
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }
}

/// Manages categories (and subcategories), tags, and custom fields cleanly.
Future<void> showTaxonomyManagerDialog({required BuildContext context}) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _TaxonomyManagerDialog(),
  );
}

class _TaxonomyManagerDialog extends ConsumerStatefulWidget {
  const _TaxonomyManagerDialog();

  @override
  ConsumerState<_TaxonomyManagerDialog> createState() =>
      _TaxonomyManagerDialogState();
}

class _TaxonomyManagerDialogState
    extends ConsumerState<_TaxonomyManagerDialog> {
  final _catCtrl = TextEditingController();
  final _tagCtrl = TextEditingController();
  final _cfCtrl = TextEditingController();
  String? _parentCategoryId;
  CustomFieldType _cfType = CustomFieldType.text;
  String? _catError;
  String? _tagError;
  String? _cfError;

  @override
  void dispose() {
    _catCtrl.dispose();
    _tagCtrl.dispose();
    _cfCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(activitiesControllerProvider);
    final notifier = ref.read(activitiesControllerProvider.notifier);

    return AlertDialog(
      title: const Text('Categories, Tags & Custom Fields'),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: MediaQuery.sizeOf(context).height * 0.65,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Categories & Subcategories',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Semantics(
                  container: true,
                  liveRegion: true,
                  label:
                      '${_catError ?? ''} ${_tagError ?? ''} ${_cfError ?? ''}'
                          .trim(),
                  child: const SizedBox.shrink(),
                ),
                Row(
                  children: [
                    Expanded(
                      child: AppTextInput(
                        label: 'Category Name',
                        controller: _catCtrl,
                        errorText: _catError,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    AppSecondaryButton(
                      label: 'Add Category',
                      onPressed: () async {
                        if (_catCtrl.text.trim().isEmpty) {
                          setState(
                            () => _catError = 'Category name is required.',
                          );
                          return;
                        }
                        setState(() => _catError = null);
                        await notifier.createCategory(
                          name: _catCtrl.text,
                          parentId: _parentCategoryId,
                        );
                        _catCtrl.clear();
                      },
                    ),
                  ],
                ),
                if (state.categories.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _parentCategoryId,
                    decoration: const InputDecoration(
                      labelText: 'Parent Category (optional for subcategory)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Top-level category'),
                      ),
                      for (final c in state.categories)
                        DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(c.name),
                        ),
                    ],
                    onChanged: (v) => setState(() => _parentCategoryId = v),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Text('Tags', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: AppTextInput(
                        label: 'Tag Name',
                        controller: _tagCtrl,
                        errorText: _tagError,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    AppSecondaryButton(
                      label: 'Add Tag',
                      onPressed: () async {
                        if (_tagCtrl.text.trim().isEmpty) {
                          setState(() => _tagError = 'Tag name is required.');
                          return;
                        }
                        setState(() => _tagError = null);
                        await notifier.createTag(name: _tagCtrl.text);
                        _tagCtrl.clear();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Custom Fields',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                AppTextInput(
                  label: 'Field Name',
                  controller: _cfCtrl,
                  errorText: _cfError,
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<CustomFieldType>(
                        isExpanded: true,
                        initialValue: _cfType,
                        decoration: const InputDecoration(
                          labelText: 'Field Type',
                        ),
                        items: [
                          for (final t in CustomFieldType.values)
                            DropdownMenuItem(value: t, child: Text(t.name)),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _cfType = v);
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    AppSecondaryButton(
                      label: 'Add Field',
                      onPressed: () async {
                        if (_cfCtrl.text.trim().isEmpty) {
                          setState(() => _cfError = 'Field name is required.');
                          return;
                        }
                        setState(() => _cfError = null);
                        await notifier.createCustomField(
                          name: _cfCtrl.text,
                          fieldType: _cfType,
                        );
                        _cfCtrl.clear();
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
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// Dialog allowing explicit audited manual correction of verified active time
/// on an open, recoverable, or completed activity timer session.
Future<({int activeSeconds, String reason})?>
showActivitySessionCorrectionDialog({
  required BuildContext context,
  required ActivitySession session,
  required DateTime nowUtc,
}) {
  return showDialog<({int activeSeconds, String reason})>(
    context: context,
    builder: (_) =>
        _ActivitySessionCorrectionDialog(session: session, nowUtc: nowUtc),
  );
}

class _ActivitySessionCorrectionDialog extends StatefulWidget {
  const _ActivitySessionCorrectionDialog({
    required this.session,
    required this.nowUtc,
  });

  final ActivitySession session;
  final DateTime nowUtc;

  @override
  State<_ActivitySessionCorrectionDialog> createState() =>
      _ActivitySessionCorrectionDialogState();
}

class _ActivitySessionCorrectionDialogState
    extends State<_ActivitySessionCorrectionDialog> {
  late final TextEditingController _minutesCtrl;
  final _reasonCtrl = TextEditingController();
  String? _minutesError;
  String? _reasonError;

  @override
  void initState() {
    super.initState();
    final currentSecs = widget.session
        .verifiedActiveDurationAt(widget.nowUtc)
        .inSeconds;
    final mins = currentSecs / 60.0;
    _minutesCtrl = TextEditingController(
      text: mins == mins.roundToDouble()
          ? mins.toInt().toString()
          : mins.toStringAsFixed(1),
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
    final s = widget.session;
    final active = s.verifiedActiveDurationAt(widget.nowUtc);
    final paused = s.pausedDurationAt(widget.nowUtc);
    final gapMins = (s.uncertainGapSeconds / 60.0).toStringAsFixed(1);
    final titleText = s.titleSnapshot.trim().isEmpty
        ? 'Activity Session'
        : s.titleSnapshot.trim();
    final activeError = _minutesError ?? _reasonError;

    return AlertDialog(
      scrollable: true,
      title: const Text('Correct Activity Session Duration'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titleText, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Status: ${s.status.name} • '
              'Verified active: ${active.inMinutes}m ${active.inSeconds % 60}s • '
              'Paused: ${paused.inMinutes}m • '
              'Uncertain gap: ${gapMins}m',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (activeError != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  activeError,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Corrected Active Minutes',
              controller: _minutesCtrl,
              hintText: 'e.g. 25',
              errorText: _minutesError,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Correction Reason (required for audit)',
              controller: _reasonCtrl,
              hintText: 'e.g. Forgot to pause during phone call',
              errorText: _reasonError,
              textInputAction: TextInputAction.done,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = double.tryParse(_minutesCtrl.text.trim());
            final reason = _reasonCtrl.text.trim();
            String? minErr;
            String? resErr;
            if (parsed == null ||
                !parsed.isFinite ||
                parsed < 0 ||
                parsed > 1440) {
              minErr = 'Enter valid non-negative minutes (0–1440).';
            }
            if (reason.isEmpty) {
              resErr = 'Reason is required for audit trail.';
            }
            if (minErr != null || resErr != null) {
              setState(() {
                _minutesError = minErr;
                _reasonError = resErr;
              });
              return;
            }
            Navigator.of(context)
                .pop((activeSeconds: (parsed! * 60).round(), reason: reason));
          },
          child: const Text('Apply Session Correction'),
        ),
      ],
    );
  }
}
