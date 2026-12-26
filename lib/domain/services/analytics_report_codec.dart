import 'dart:convert';
import 'dart:typed_data';

import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/domain/services/csv_portability_codec.dart';
import 'package:activity_learning_tracker/domain/services/document_export_codec.dart';

/// Pure-Dart multi-format export codec for [UnifiedAnalyticsReport].
/// Supports RFC 4180 CSV, Structured JSON, PDF 1.4, and OOXML XLSX (.xlsx)
/// with offline pure-Dart generators and spreadsheet formula neutralization.
abstract final class AnalyticsReportCodec {
  static String _csvCell(Object? value) =>
      CsvPortabilityCodec.escapeCell(value?.toString() ?? '');

  static String toCsvReport(UnifiedAnalyticsReport report) {
    final buf = StringBuffer();
    buf.writeln('section,metric_id,metric_name,value,unit,provenance,notes');
    buf.writeln(
      [
        'scope',
        'date_range',
        'Report Date Range',
        '${report.rangeStart.toIsoDate()}..${report.rangeEnd.toIsoDate()}',
        'ISO',
        'DirectlyConfigured',
        'Timezone=${report.displayTimezone}; PartialPeriod=${report.isPartialPeriod}; Scope=${report.filter.moduleScope.name}',
      ].map(_csvCell).join(','),
    );
    buf.writeln(
      [
        'activities',
        'completed_occurrences',
        'Completed Activity Occurrences',
        report.activities.completedOccurrences,
        'count',
        'Recorded',
        'Total=${report.activities.totalOccurrences}; Skipped=${report.activities.skippedOccurrences}; Missed=${report.activities.missedOccurrences}',
      ].map(_csvCell).join(','),
    );
    buf.writeln(
      [
        'activities',
        'completion_rate_pct',
        'Activity Completion Rate',
        report.activities.completionRatePercent?.toStringAsFixed(1) ?? 'N/A',
        'percent',
        'Calculated',
        'Missed never auto-completed',
      ].map(_csvCell).join(','),
    );
    buf.writeln(
      [
        'learning',
        'study_minutes',
        'Study Duration',
        report.learning.totalStudyMinutes,
        'minutes',
        'Recorded',
        'Revision=${report.learning.totalRevisionMinutes}m; MasteryPassedAssessments=${report.learning.assessmentsPassedCount}/${report.learning.assessmentsCount}',
      ].map(_csvCell).join(','),
    );
    buf.writeln(
      [
        'planning',
        'tasks_completed_in_range',
        'Tasks Completed (Unique)',
        report.planning.tasksCompletedInRange,
        'count',
        'Recorded',
        'Open=${report.planning.tasksOpenNowCount}; Overdue=${report.planning.tasksOverdueNowCount}; Blocked=${report.planning.tasksBlockedNowCount}',
      ].map(_csvCell).join(','),
    );
    buf.writeln(
      [
        'planning',
        'effort_planned_vs_actual',
        'Planned vs Actual Task Effort',
        '${report.planning.plannedEffortMinutes}/${report.planning.actualEffortMinutes}',
        'minutes',
        'Estimated vs Recorded',
        'Missing estimates omitted cleanly',
      ].map(_csvCell).join(','),
    );
    buf.writeln(
      [
        'focus',
        'verified_focus_minutes',
        'Verified Active Focus Time',
        report.focusRoutines.totalVerifiedActiveDuration.inMinutes,
        'minutes',
        'Recorded',
        'Break=${report.focusRoutines.totalBreakDuration.inMinutes}m; Uncertain=${report.focusRoutines.totalUncertainDuration.inMinutes}m; CompletedSessions=${report.focusRoutines.completedSessionsCount}',
      ].map(_csvCell).join(','),
    );
    buf.writeln(
      [
        'routines',
        'completed_routine_runs',
        'Completed Routine Runs',
        report.focusRoutines.completedRoutineRuns,
        'count',
        'Recorded',
        'SkippedSteps=${report.focusRoutines.totalRoutineStepsSkipped}',
      ].map(_csvCell).join(','),
    );
    buf.writeln(
      [
        'notes_journal',
        'journal_entries_in_range',
        'Daily Journal Entries in Range',
        report.notesJournal.journalEntriesInRange,
        'count',
        'Recorded',
        'Private bodies excluded from analytics export',
      ].map(_csvCell).join(','),
    );
    for (final p in report.dailyTrends) {
      buf.writeln(
        [
          'daily_trend',
          p.date.toIsoDate(),
          'Daily Breakdown',
          'occ=${p.completedOccurrences}; tasks=${p.tasksCompleted}; focusMin=${p.focusMinutes}; learnMin=${p.learningMinutes}; journal=${p.journalEntries}',
          'composite',
          'Calculated',
          '',
        ].map(_csvCell).join(','),
      );
    }
    return buf.toString();
  }

  static String toJsonReport(UnifiedAnalyticsReport report) {
    final payload = {
      'schema': 'alt-analytics-report/v1',
      'exported_at_utc': DateTime.now().toUtc().toIso8601String(),
      'privacy_guarantee': 'Aggregate counts and metadata only; private note/journal body contents are never exported here.',
      'scope': {
        'preset': report.filter.preset.name,
        'range_start': report.rangeStart.toIsoDate(),
        'range_end': report.rangeEnd.toIsoDate(),
        'display_timezone': report.displayTimezone,
        'is_partial_period': report.isPartialPeriod,
        'module_scope': report.filter.moduleScope.name,
      },
      'activities': {
        'active_count': report.activities.activeActivitiesCount,
        'habits_count': report.activities.activeHabitsCount,
        'total_occurrences': report.activities.totalOccurrences,
        'completed_occurrences': report.activities.completedOccurrences,
        'skipped_occurrences': report.activities.skippedOccurrences,
        'missed_occurrences': report.activities.missedOccurrences,
        'completion_rate_percent': report.activities.completionRatePercent,
        'active_session_minutes': report.activities.activeSessionMinutes,
        'quantity_by_unit': report.activities.quantityByUnit,
        'provenance': 'calculated_and_recorded',
      },
      'learning': {
        'total_items': report.learning.totalItemsCount,
        'completed_items': report.learning.completedItemsCount,
        'study_minutes': report.learning.totalStudyMinutes,
        'revision_minutes': report.learning.totalRevisionMinutes,
        'assessments_count': report.learning.assessmentsCount,
        'assessments_passed': report.learning.assessmentsPassedCount,
        'average_score_percent': report.learning.averageAssessmentScore,
        'implies_mastery_from_time_only': false,
      },
      'planning': {
        'active_goals': report.planning.activeGoalsCount,
        'completed_goals': report.planning.completedGoalsCount,
        'manual_progress_goals': report.planning.manualProgressGoalsCount,
        'calculated_progress_goals':
            report.planning.calculatedProgressGoalsCount,
        'milestones_completed': report.planning.milestonesCompleted,
        'milestones_total': report.planning.milestonesTotal,
        'tasks_completed_in_range': report.planning.tasksCompletedInRange,
        'tasks_open': report.planning.tasksOpenNowCount,
        'tasks_overdue': report.planning.tasksOverdueNowCount,
        'planned_effort_minutes_estimated':
            report.planning.plannedEffortMinutes,
        'actual_effort_minutes_recorded': report.planning.actualEffortMinutes,
      },
      'focus_routines': {
        'verified_active_minutes':
            report.focusRoutines.totalVerifiedActiveDuration.inMinutes,
        'break_minutes': report.focusRoutines.totalBreakDuration.inMinutes,
        'uncertain_minutes':
            report.focusRoutines.totalUncertainDuration.inMinutes,
        'planned_minutes': report.focusRoutines.totalPlannedDuration.inMinutes,
        'completed_sessions': report.focusRoutines.completedSessionsCount,
        'completed_routine_runs': report.focusRoutines.completedRoutineRuns,
        'routine_steps_skipped': report.focusRoutines.totalRoutineStepsSkipped,
      },
      'notes_journal': {
        'active_notes': report.notesJournal.activeNotesCount,
        'notes_created_in_range': report.notesJournal.notesCreatedInRange,
        'journal_entries_in_range': report.notesJournal.journalEntriesInRange,
        'distinct_journal_days': report.notesJournal.distinctJournalDaysInRange,
        'pinned_notes': report.notesJournal.pinnedNotesCount,
        'knowledge_connections': report.notesJournal.knowledgeConnectionsCount,
      },
      'daily_trends': [
        for (final p in report.dailyTrends)
          {
            'date': p.date.toIsoDate(),
            'completed_occurrences': p.completedOccurrences,
            'tasks_completed': p.tasksCompleted,
            'focus_minutes': p.focusMinutes,
            'learning_minutes': p.learningMinutes,
            'journal_entries': p.journalEntries,
          },
      ],
      'metric_definitions': [
        for (final d in report.metricDefinitions)
          {
            'id': d.id,
            'name': d.name,
            'module': d.module,
            'provenance': d.provenance.label,
            'definition': d.definition,
          },
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Exports a deterministic multi-page PDF 1.4 summary report.
  static Uint8List toPdfBytes(UnifiedAnalyticsReport report) {
    final lines = <String>[
      'Date Range: ${report.rangeStart.toIsoDate()} .. ${report.rangeEnd.toIsoDate()} (${report.displayTimezone})',
      'Module Scope: ${report.filter.moduleScope.label} | Partial Period: ${report.isPartialPeriod}',
      'Privacy Guarantee: Aggregate counts and metadata only; private note/journal body text excluded.',
      '',
      '=== Summary Metrics ===',
      'Activities Completed: ${report.activities.completedOccurrences} / ${report.activities.totalOccurrences} '
          '(Skipped ${report.activities.skippedOccurrences}, Missed ${report.activities.missedOccurrences})',
      'Activity Completion Rate: ${report.activities.completionRatePercent?.toStringAsFixed(1) ?? 'N/A'}%',
      'Learning Study Duration: ${report.learning.totalStudyMinutes} min '
          '(Revision ${report.learning.totalRevisionMinutes} min, Passed Assessments ${report.learning.assessmentsPassedCount}/${report.learning.assessmentsCount})',
      'Tasks Completed in Range: ${report.planning.tasksCompletedInRange} '
          '(Open ${report.planning.tasksOpenNowCount}, Overdue ${report.planning.tasksOverdueNowCount}, Blocked ${report.planning.tasksBlockedNowCount})',
      'Planned vs Actual Task Effort: ${report.planning.plannedEffortMinutes} / ${report.planning.actualEffortMinutes} min',
      'Verified Active Focus Time: ${report.focusRoutines.totalVerifiedActiveDuration.inMinutes} min '
          '(Break ${report.focusRoutines.totalBreakDuration.inMinutes} min, Completed Sessions ${report.focusRoutines.completedSessionsCount})',
      'Completed Routine Runs: ${report.focusRoutines.completedRoutineRuns} '
          '(Skipped Steps ${report.focusRoutines.totalRoutineStepsSkipped})',
      'Daily Journal Entries in Range: ${report.notesJournal.journalEntriesInRange}',
      '',
      '=== Daily Trend Breakdown ===',
      for (final p in report.dailyTrends)
        '${p.date.toIsoDate()}: occ=${p.completedOccurrences}, tasks=${p.tasksCompleted}, '
            'focus=${p.focusMinutes}m, learn=${p.learningMinutes}m, journal=${p.journalEntries}',
    ];
    return DocumentExportCodec.generatePdfBytes(
      title: 'Activity & Learning Tracker — Analytics Report',
      subtitle:
          '${report.rangeStart.toIsoDate()} .. ${report.rangeEnd.toIsoDate()} (${report.filter.moduleScope.label})',
      lines: lines,
      generatedAtUtc: DateTime.now().toUtc(),
    );
  }

  /// Exports a deterministic OOXML `.xlsx` spreadsheet workbook.
  static Uint8List toXlsxBytes(UnifiedAnalyticsReport report) {
    const headers = [
      'Section',
      'Metric ID',
      'Metric Name',
      'Value',
      'Unit',
      'Provenance',
      'Notes',
    ];
    final rows = <List<Object?>>[
      [
        'scope',
        'date_range',
        'Report Date Range',
        '${report.rangeStart.toIsoDate()}..${report.rangeEnd.toIsoDate()}',
        'ISO',
        'DirectlyConfigured',
        'Timezone=${report.displayTimezone}; PartialPeriod=${report.isPartialPeriod}',
      ],
      [
        'activities',
        'completed_occurrences',
        'Completed Activity Occurrences',
        report.activities.completedOccurrences,
        'count',
        'Recorded',
        'Total=${report.activities.totalOccurrences}; Skipped=${report.activities.skippedOccurrences}; Missed=${report.activities.missedOccurrences}',
      ],
      [
        'activities',
        'completion_rate_pct',
        'Activity Completion Rate',
        report.activities.completionRatePercent ?? 'N/A',
        'percent',
        'Calculated',
        'Missed never auto-completed',
      ],
      [
        'learning',
        'study_minutes',
        'Study Duration',
        report.learning.totalStudyMinutes,
        'minutes',
        'Recorded',
        'Revision=${report.learning.totalRevisionMinutes}m; Passed=${report.learning.assessmentsPassedCount}/${report.learning.assessmentsCount}',
      ],
      [
        'planning',
        'tasks_completed_in_range',
        'Tasks Completed (Unique)',
        report.planning.tasksCompletedInRange,
        'count',
        'Recorded',
        'Open=${report.planning.tasksOpenNowCount}; Overdue=${report.planning.tasksOverdueNowCount}; Blocked=${report.planning.tasksBlockedNowCount}',
      ],
      [
        'planning',
        'planned_effort_minutes',
        'Planned Task Effort',
        report.planning.plannedEffortMinutes,
        'minutes',
        'Estimated',
        'Actual=${report.planning.actualEffortMinutes}m',
      ],
      [
        'focus',
        'verified_focus_minutes',
        'Verified Active Focus Time',
        report.focusRoutines.totalVerifiedActiveDuration.inMinutes,
        'minutes',
        'Recorded',
        'Break=${report.focusRoutines.totalBreakDuration.inMinutes}m; CompletedSessions=${report.focusRoutines.completedSessionsCount}',
      ],
      [
        'routines',
        'completed_routine_runs',
        'Completed Routine Runs',
        report.focusRoutines.completedRoutineRuns,
        'count',
        'Recorded',
        'SkippedSteps=${report.focusRoutines.totalRoutineStepsSkipped}',
      ],
      [
        'notes_journal',
        'journal_entries_in_range',
        'Daily Journal Entries in Range',
        report.notesJournal.journalEntriesInRange,
        'count',
        'Recorded',
        'Private bodies excluded from analytics export',
      ],
      for (final p in report.dailyTrends)
        [
          'daily_trend',
          p.date.toIsoDate(),
          'Daily Breakdown',
          p.completedOccurrences,
          'completed_occurrences',
          'Calculated',
          'tasks=${p.tasksCompleted}; focusMin=${p.focusMinutes}; learnMin=${p.learningMinutes}; journal=${p.journalEntries}',
        ],
    ];
    return DocumentExportCodec.generateXlsxBytes(
      sheetName: 'Analytics Report',
      headers: headers,
      rows: rows,
    );
  }
}
