import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/skill_competency.dart';
import 'package:activity_learning_tracker/features/learning/learning_dialogs.dart';
import 'package:activity_learning_tracker/features/learning/learning_pro_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Skills Competency Matrix & Rubric-Based Verification View (`REQ-LRN-06`).
///
/// Strictly separates study hours logged from verified competency levels.
class SkillsMatrixView extends ConsumerStatefulWidget {
  const SkillsMatrixView({super.key});

  @override
  ConsumerState<SkillsMatrixView> createState() => _SkillsMatrixViewState();
}

class _SkillsMatrixViewState extends ConsumerState<SkillsMatrixView> {
  bool _tableMode = false;
  SkillCompetencyLevel? _levelFilter;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(learningProControllerProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (state.isLoading && state.skillProfiles.isEmpty) {
      return const AppLoadingView(
        message: 'Loading skills competency matrix...',
      );
    }

    final filtered = state.skillProfiles
        .where(
          (p) => _levelFilter == null || p.currentVerifiedLevel == _levelFilter,
        )
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title: 'Skills Competency Matrix & Rubrics',
          headingLevel: 2,
          subtitle:
              'Study hours logged stay strictly separate from verified competency. '
              'Competency levels advance only through passed rubric assessments.',
          trailing: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppSecondaryButton(
                label: _tableMode ? 'Card View' : 'Table View',
                icon: _tableMode
                    ? Icons.view_agenda
                    : Icons.table_chart_outlined,
                onPressed: () => setState(() => _tableMode = !_tableMode),
              ),
              AppPrimaryButton(
                label: 'New Skill Item',
                icon: Icons.add,
                onPressed: () => showLearningItemDialog(context: context),
              ),
            ],
          ),
        ),
        SizedBox(height: pad),
        const AppAdvisoryBanner(
          title: 'Mastery Verification Rule',
          message: 'Time spent studying, session counts, and flashcard review counts NEVER promote a skill automatically. Define explicit rubric criteria and run verified assessments.',
          tone: AppSemanticTone.info,
          icon: Icons.verified_outlined,
        ),
        SizedBox(height: pad),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            ChoiceChip(
              label: const Text('All Levels'),
              selected: _levelFilter == null,
              onSelected: (_) => setState(() => _levelFilter = null),
            ),
            for (final lvl in SkillCompetencyLevel.values)
              ChoiceChip(
                label: Text(lvl.label),
                selected: _levelFilter == lvl,
                onSelected: (_) => setState(() => _levelFilter = lvl),
              ),
          ],
        ),
        SizedBox(height: pad),
        if (filtered.isEmpty)
          const AppEmptyStateView(
            title: 'No skill profiles match this filter',
            description: 'Add a Learning Item with kind "Skill" or select a different competency level filter.',
            icon: Icons.psychology_outlined,
          )
        else if (_tableMode)
          AppCard(
            density: density,
            child: Semantics(
              container: true,
              label: 'Skills competency table, ${filtered.length} skills',
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  dataRowMinHeight: 48,
                  dataRowMaxHeight: double.infinity,
                  headingRowHeight: 64,
                  columns: const [
                    DataColumn(label: Text('Skill')),
                    DataColumn(label: Text('Verified Level')),
                    DataColumn(label: Text('Target')),
                    DataColumn(label: Text('Criteria'), numeric: true),
                    DataColumn(label: Text('Passed / Total')),
                    DataColumn(
                      label: Text('Study Time (Not Proof)'),
                      numeric: true,
                    ),
                    DataColumn(label: Text('Actions')),
                  ],
                  rows: [
                    for (final p in filtered)
                      DataRow(
                        cells: [
                          DataCell(Text(p.skillTitle)),
                          DataCell(Text(p.currentVerifiedLevel.label)),
                          DataCell(Text(p.targetLevel.label)),
                          DataCell(
                            Semantics(
                              label: '${p.criteriaCount} rubric criteria',
                              excludeSemantics: true,
                              child: Text('${p.criteriaCount}'),
                            ),
                          ),
                          DataCell(
                            Semantics(
                              label:
                                  '${p.passedAssessmentCount} of ${p.assessmentCount} assessments passed',
                              excludeSemantics: true,
                              child: Text(
                                '${p.passedAssessmentCount}/${p.assessmentCount}',
                              ),
                            ),
                          ),
                          DataCell(
                            Semantics(
                              label:
                                  '${p.totalStudyMinutes} minutes logged (not proof)',
                              excludeSemantics: true,
                              child: Text('${p.totalStudyMinutes}m'),
                            ),
                          ),
                          DataCell(
                            Builder(
                              builder: (context) {
                                final itemCriteria =
                                    state.rubricCriteriaByItem[p
                                        .learningItemId] ??
                                    const <RubricCriterion>[];
                                return Wrap(
                                  spacing: AppSpacing.xs,
                                  children: [
                                    TextButton(
                                      onPressed: () => showDialog<void>(
                                        context: context,
                                        builder: (_) =>
                                            _AddRubricCriterionDialog(
                                              profile: p,
                                            ),
                                      ),
                                      child: Text(
                                        'Add Criterion (${p.skillTitle})',
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: itemCriteria.isEmpty
                                          ? null
                                          : () => showDialog<void>(
                                              context: context,
                                              builder: (_) =>
                                                  _EvaluateRubricDialog(
                                                    profile: p,
                                                    criteria: itemCriteria,
                                                  ),
                                            ),
                                      child: Text(
                                        'Evaluate Rubric (${p.skillTitle})',
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          )
        else
          for (final p in filtered) ...[
            _SkillProfileCard(
              profile: p,
              criteria:
                  state.rubricCriteriaByItem[p.learningItemId] ??
                  const <RubricCriterion>[],
              assessments:
                  state.assessmentsByItem[p.learningItemId] ??
                  const <LearningAssessmentRecord>[],
              density: density,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

class _SkillProfileCard extends ConsumerWidget {
  const _SkillProfileCard({
    required this.profile,
    required this.criteria,
    required this.assessments,
    required this.density,
  });

  final SkillCompetencyProfile profile;
  final List<RubricCriterion> criteria;
  final List<LearningAssessmentRecord> assessments;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tone = profile.currentVerifiedLevel.rank >= 3
        ? AppSemanticTone.success
        : (profile.currentVerifiedLevel == SkillCompetencyLevel.unassessed
              ? AppSemanticTone.neutral
              : AppSemanticTone.info);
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
              Semantics(
                header: true,
                headingLevel: 3,
                child: Text(
                  profile.skillTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AppStatusBadge(
                label: 'Verified: ${profile.currentVerifiedLevel.label}',
                tone: tone,
                icon: Icons.verified_outlined,
              ),
              AppStatusBadge(
                label: 'Target: ${profile.targetLevel.label}',
                tone: AppSemanticTone.neutral,
              ),
              AppStatusBadge(
                label: 'Time Logged: ${profile.totalStudyMinutes}m',
                tone: AppSemanticTone.neutral,
                icon: Icons.schedule,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(profile.verificationBasis),
          if (profile.linkedContextTitles.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Linked courses/paths: ${profile.linkedContextTitles.join(', ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Rubric Criteria (${criteria.length}): '
            '${criteria.isEmpty ? "None defined yet" : criteria.map((c) => "${c.title} (>=${c.passingThresholdPercent.toStringAsFixed(0)}%, w=${c.weight})").join(" • ")}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (assessments.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Assessment History (${assessments.length}): '
              '${assessments.take(3).map((a) => "${a.title} [${a.passed ? (a.awardedSkillLevel?.label ?? "Passed") : "Not Passed"}]").join(" • ")}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppSecondaryButton(
                label: 'Add Rubric Criterion',
                semanticLabel: 'Add rubric criterion for ${profile.skillTitle}',
                icon: Icons.rule_outlined,
                onPressed: () => _openAddCriterionDialog(context, profile),
              ),
              AppPrimaryButton(
                label: 'Evaluate Rubric',
                semanticLabel: 'Evaluate rubric for ${profile.skillTitle}',
                icon: Icons.fact_check_outlined,
                onPressed: criteria.isEmpty
                    ? null
                    : () => _openEvaluateDialog(context, profile, criteria),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openAddCriterionDialog(
    BuildContext context,
    SkillCompetencyProfile profile,
  ) {
    return showDialog<void>(
      context: context,
      builder: (_) => _AddRubricCriterionDialog(profile: profile),
    );
  }

  Future<void> _openEvaluateDialog(
    BuildContext context,
    SkillCompetencyProfile profile,
    List<RubricCriterion> criteria,
  ) {
    return showDialog<void>(
      context: context,
      builder: (_) =>
          _EvaluateRubricDialog(profile: profile, criteria: criteria),
    );
  }
}

class _AddRubricCriterionDialog extends ConsumerStatefulWidget {
  const _AddRubricCriterionDialog({required this.profile});
  final SkillCompetencyProfile profile;

  @override
  ConsumerState<_AddRubricCriterionDialog> createState() =>
      _AddRubricCriterionDialogState();
}

class _AddRubricCriterionDialogState
    extends ConsumerState<_AddRubricCriterionDialog> {
  final _titleCtrl = TextEditingController();
  final _thresholdCtrl = TextEditingController(text: '75');
  final _weightCtrl = TextEditingController(text: '1');
  SkillCompetencyLevel _target = SkillCompetencyLevel.proficient;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _thresholdCtrl.dispose();
    _weightCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('Add Criterion: ${widget.profile.skillTitle}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextInput(
            label: 'Criterion Title *',
            controller: _titleCtrl,
            hintText: 'e.g. Handles edge cases in unit tests',
            errorText: _error,
          ),
          const SizedBox(height: AppSpacing.xs),
          AppTextInput(
            label: 'Passing Threshold (%)',
            controller: _thresholdCtrl,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: AppSpacing.xs),
          AppTextInput(
            label: 'Weight (1+)',
            controller: _weightCtrl,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<SkillCompetencyLevel>(
            initialValue: _target,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Target Competency Level',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final lvl in SkillCompetencyLevel.values)
                if (lvl != SkillCompetencyLevel.unassessed)
                  DropdownMenuItem(value: lvl, child: Text(lvl.label)),
            ],
            onChanged: _saving
                ? null
                : (v) {
                    if (v != null) setState(() => _target = v);
                  },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  if (_titleCtrl.text.trim().isEmpty) {
                    setState(() => _error = 'Criterion title is required.');
                    return;
                  }
                  final thresh =
                      double.tryParse(_thresholdCtrl.text.trim()) ?? 70.0;
                  final weight = int.tryParse(_weightCtrl.text.trim()) ?? 1;
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  final ok = await ref
                      .read(learningProControllerProvider.notifier)
                      .addRubricCriterion(
                        learningItemId: widget.profile.learningItemId,
                        title: _titleCtrl.text,
                        passingThresholdPercent: thresh.clamp(0.0, 100.0),
                        weight: weight < 1 ? 1 : weight,
                        targetLevel: _target,
                      );
                  if (!context.mounted) return;
                  if (!ok) {
                    setState(() {
                      _saving = false;
                      _error =
                          ref
                              .read(learningProControllerProvider)
                              .errorMessage ??
                          'Could not add rubric criterion.';
                    });
                    return;
                  }
                  Navigator.of(context).pop();
                },
          child: Text(_saving ? 'Saving...' : 'Add Criterion'),
        ),
      ],
    );
  }
}

class _EvaluateRubricDialog extends ConsumerStatefulWidget {
  const _EvaluateRubricDialog({required this.profile, required this.criteria});

  final SkillCompetencyProfile profile;
  final List<RubricCriterion> criteria;

  @override
  ConsumerState<_EvaluateRubricDialog> createState() =>
      _EvaluateRubricDialogState();
}

class _EvaluateRubricDialogState extends ConsumerState<_EvaluateRubricDialog> {
  final _titleCtrl = TextEditingController(text: 'Rubric Check');
  final _notesCtrl = TextEditingController();
  late final Map<String, TextEditingController> _scoreCtrls;
  final Map<String, String> _criterionErrors = <String, String>{};
  String? _error;
  String? _saveError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _scoreCtrls = {
      for (final c in widget.criteria)
        c.id: TextEditingController(
          text: c.passingThresholdPercent.toStringAsFixed(0),
        ),
    };
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    for (final c in _scoreCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('Evaluate Rubric: ${widget.profile.skillTitle}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextInput(
            label: 'Assessment Title *',
            controller: _titleCtrl,
            errorText: _error,
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final c in widget.criteria) ...[
            AppTextInput(
              label:
                  '${c.title} (Pass >= ${c.passingThresholdPercent.toStringAsFixed(0)}%, w=${c.weight})',
              controller: _scoreCtrls[c.id]!,
              errorText: _criterionErrors[c.id],
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          AppTextInput(
            label: 'Evidence / Notes',
            controller: _notesCtrl,
            maxLines: 2,
          ),
          if (_saveError != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Semantics(
              liveRegion: true,
              child: Text(
                _saveError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  if (_titleCtrl.text.trim().isEmpty) {
                    setState(() {
                      _error = 'Assessment title is required.';
                      _criterionErrors.clear();
                      _saveError = null;
                    });
                    return;
                  }
                  final scores = <String, double>{};
                  final errors = <String, String>{};
                  for (final c in widget.criteria) {
                    final parsed = double.tryParse(
                      _scoreCtrls[c.id]!.text.trim(),
                    );
                    if (parsed == null || parsed < 0 || parsed > 100) {
                      errors[c.id] = 'Enter a score from 0 to 100.';
                    } else {
                      scores[c.id] = parsed;
                    }
                  }
                  if (errors.isNotEmpty) {
                    setState(() {
                      _error = null;
                      _saveError = null;
                      _criterionErrors
                        ..clear()
                        ..addAll(errors);
                    });
                    return;
                  }
                  setState(() {
                    _saving = true;
                    _error = null;
                    _saveError = null;
                    _criterionErrors.clear();
                  });
                  final res = await ref
                      .read(learningProControllerProvider.notifier)
                      .evaluateRubricAssessment(
                        learningItemId: widget.profile.learningItemId,
                        title: _titleCtrl.text,
                        scoreByCriterionId: scores,
                        additionalEvidenceNotes: _notesCtrl.text,
                      );
                  if (!context.mounted) return;
                  if (res == null) {
                    setState(() {
                      _saving = false;
                      _saveError =
                          ref
                              .read(learningProControllerProvider)
                              .errorMessage ??
                          'Could not record evaluation.';
                    });
                    return;
                  }
                  Navigator.of(context).pop();
                },
          child: Text(_saving ? 'Recording...' : 'Record Evaluation'),
        ),
      ],
    );
  }
}
