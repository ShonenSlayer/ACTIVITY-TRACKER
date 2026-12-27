import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/domain/services/ics_codec.dart';
import 'package:activity_learning_tracker/domain/services/notification_policy_engine.dart';
import 'package:activity_learning_tracker/domain/services/recurrence_engine.dart';
import 'package:activity_learning_tracker/infrastructure/notifications/notification_platform_adapter.dart';
import 'package:timezone/timezone.dart' as tz;

/// Reconciled calendar + reminder summary for Dashboard & Reminders hub.
final class CalendarReconciliationSummary {
  const CalendarReconciliationSummary({
    required this.eventsTodayCount,
    required this.upcomingEventsCount,
    required this.overlappingTodayCount,
    required this.activeRemindersCount,
    required this.upcomingRemindersCount,
    required this.missedRemindersCount,
    required this.inAppFallbackActive,
    required this.todayScheduleLines,
    required this.upcomingReminderLines,
    required this.missedReminderLines,
  });

  final int eventsTodayCount;
  final int upcomingEventsCount;
  final int overlappingTodayCount;
  final int activeRemindersCount;
  final int upcomingRemindersCount;
  final int missedRemindersCount;
  final bool inAppFallbackActive;
  final List<String> todayScheduleLines;
  final List<String> upcomingReminderLines;
  final List<String> missedReminderLines;
}

/// Application service orchestrating unified calendar projection,
/// recurring occurrence/series edits, ICS import/export, and reminder policy lifecycle.
final class CalendarReminderService {
  const CalendarReminderService({
    required this.tx,
    required this.ids,
    required this.calendarRepo,
    required this.activities,
    required this.learning,
    required this.planning,
    required this.focus,
    this.routines,
    this.notes,
    this.platformAdapter = const InAppFallbackNotificationAdapter(),
  });

  final TransactionRunner tx;
  final IdGenerator ids;
  final CalendarReminderRepository calendarRepo;
  final ActivityRepository activities;
  final LearningRepository learning;
  final GoalProjectRepository planning;
  final FocusRepository focus;
  final RoutineRepository? routines;
  final NoteJournalRepository? notes;
  final NotificationPlatformAdapter platformAdapter;

  /// Projects standalone calendar entries + Activity, Learning, Goal, Milestone, Project, Task,
  /// and Focus records over `[rangeStart..rangeEnd]` without duplicating source rows.
  Future<List<CalendarProjectedItem>> projectRange({
    required LocalDate rangeStart,
    required LocalDate rangeEnd,
    required String displayTimezone,
    required DateTime nowUtc,
  }) async {
    final displayLoc = resolveIanaLocation(displayTimezone);
    final items = <CalendarProjectedItem>[];

    // Load rules + overrides once for bounded O(rules) expansion
    final rules = await activities.listRecurrenceRules();
    final ruleById = {for (final r in rules) r.id: r};
    final overridesByRuleId = <String, Map<LocalDate, OccurrenceOverride>>{};
    for (final rule in rules) {
      final list = await activities.listOverridesForRule(rule.id);
      overridesByRuleId[rule.id] = {for (final ov in list) ov.originalDate: ov};
    }

    // 1. Standalone Calendar Events
    final calEvents = await calendarRepo.listCalendarEvents();
    for (final ev in calEvents) {
      if (ev.status == CalendarEventStatus.archived) continue;
      if (ev.recurrenceRuleId != null &&
          ruleById.containsKey(ev.recurrenceRuleId)) {
        final rule = ruleById[ev.recurrenceRuleId]!;
        final occs = RecurrenceEngine.generateOccurrences(
          rule: rule,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
          overrides: overridesByRuleId[rule.id] ?? const {},
        );
        for (final occ in occs) {
          final resolvedSpan = _resolveEventSpanFromOccurrence(
            ev: ev,
            occ: occ,
            displayLoc: displayLoc,
          );
          items.add(
            CalendarProjectedItem(
              projectionId: 'cal:${ev.id}:${occ.originalDate.toIsoDate()}',
              sourceId: ev.id,
              sourceModule: CalendarSourceModule.standalone,
              title: ev.title,
              subtitle: ev.description,
              timeSemantics: ev.timeSemantics,
              localDate: resolvedSpan.localDate,
              endLocalDate: resolvedSpan.endLocalDate,
              isAllDay: ev.isAllDay,
              startWallTime: resolvedSpan.startWallTime,
              endWallTime: resolvedSpan.endWallTime,
              startUtc: resolvedSpan.startUtc,
              endUtc: resolvedSpan.endUtc,
              ianaTimezone: rule.ianaTimezone,
              routePath: '/calendar',
              statusLabel: ev.status.name,
              categoryId: ev.categoryId,
              recurrenceRuleId: rule.id,
              originalRecurrenceDate: occ.originalDate,
              dstAdjustment: occ.dstAdjustment,
              isCompleted: ev.status == CalendarEventStatus.completed,
            ),
          );
        }
      } else if (_dateRangeOverlaps(
        ev.startDate,
        ev.endDate,
        rangeStart,
        rangeEnd,
      )) {
        final span = _resolveStaticEventSpan(ev: ev, displayLoc: displayLoc);
        items.add(
          CalendarProjectedItem(
            projectionId: 'cal:${ev.id}:${ev.startDate.toIsoDate()}',
            sourceId: ev.id,
            sourceModule: CalendarSourceModule.standalone,
            title: ev.title,
            subtitle: ev.description,
            timeSemantics: ev.timeSemantics,
            localDate: span.localDate,
            endLocalDate: span.endLocalDate,
            isAllDay: ev.isAllDay,
            startWallTime: span.startWallTime,
            endWallTime: span.endWallTime,
            startUtc: span.startUtc,
            endUtc: span.endUtc,
            ianaTimezone: ev.ianaTimezone,
            routePath: '/calendar',
            statusLabel: ev.status.name,
            categoryId: ev.categoryId,
            dstAdjustment: span.dstAdjustment,
            isCompleted: ev.status == CalendarEventStatus.completed,
          ),
        );
      }
    }

    // 2. Activities & Occurrences
    final activityDefs = await activities.listActivities();
    final activityById = {for (final a in activityDefs) a.id: a};
    final allOccs = await activities.listAllOccurrences();
    final occByActivityAndDate = <String, ActivityOccurrence>{};
    for (final o in allOccs) {
      if (o.lifecycle.deletedAtUtc != null ||
          o.lifecycle.archivedAtUtc != null) {
        continue;
      }
      occByActivityAndDate['${o.activityId}:${o.localDate.toIsoDate()}'] = o;
      if (o.localDate.compareTo(rangeStart) >= 0 &&
          o.localDate.compareTo(rangeEnd) <= 0) {
        final def = activityById[o.activityId];
        if (def == null || def.isTemplate) continue;
        final isDone = o.status == ActivityExecutionStatus.completed;
        final zonedStart = tz.TZDateTime.from(
          o.scheduledUtc.toUtc(),
          displayLoc,
        );
        items.add(
          CalendarProjectedItem(
            projectionId: 'actocc:${o.id}',
            sourceId: def.id,
            sourceModule: CalendarSourceModule.activity,
            title: def.title,
            subtitle: isDone
                ? 'Activity completed'
                : 'Activity occurrence (${o.status.name})',
            timeSemantics: isDone
                ? CalendarTimeSemantics.actualCompletion
                : CalendarTimeSemantics.scheduled,
            localDate: LocalDate(
              zonedStart.year,
              zonedStart.month,
              zonedStart.day,
            ),
            endLocalDate: LocalDate(
              zonedStart.year,
              zonedStart.month,
              zonedStart.day,
            ),
            isAllDay: false,
            startWallTime: LocalWallTime(zonedStart.hour, zonedStart.minute),
            endWallTime: LocalWallTime(
              (zonedStart.hour + 1) % 24,
              zonedStart.minute,
            ),
            startUtc: o.scheduledUtc.toUtc(),
            endUtc: o.scheduledUtc.toUtc().add(const Duration(minutes: 30)),
            ianaTimezone: displayTimezone,
            routePath: '/activities',
            statusLabel: o.status.name,
            categoryId: def.categoryId,
            recurrenceRuleId: def.recurrenceRuleId,
            isCompleted: isDone,
          ),
        );
      }
    }
    for (final def in activityDefs) {
      if (def.isTemplate || def.recurrenceRuleId == null) continue;
      final rule = ruleById[def.recurrenceRuleId];
      if (rule == null) continue;
      final occs = RecurrenceEngine.generateOccurrences(
        rule: rule,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
        overrides: overridesByRuleId[rule.id] ?? const {},
      );
      for (final occ in occs) {
        if (occByActivityAndDate.containsKey(
          '${def.id}:${occ.localDate.toIsoDate()}',
        )) {
          continue; // Never double-project already materialized occurrence
        }
        final zoned = tz.TZDateTime.from(occ.utcInstant, displayLoc);
        items.add(
          CalendarProjectedItem(
            projectionId: 'actrule:${def.id}:${occ.originalDate.toIsoDate()}',
            sourceId: def.id,
            sourceModule: CalendarSourceModule.activity,
            title: def.title,
            subtitle: 'Scheduled ${def.kind.name}',
            timeSemantics: CalendarTimeSemantics.scheduled,
            localDate: LocalDate(zoned.year, zoned.month, zoned.day),
            endLocalDate: LocalDate(zoned.year, zoned.month, zoned.day),
            isAllDay: false,
            startWallTime: LocalWallTime(zoned.hour, zoned.minute),
            endWallTime: LocalWallTime((zoned.hour + 1) % 24, zoned.minute),
            startUtc: occ.utcInstant,
            endUtc: occ.utcInstant.add(const Duration(minutes: 30)),
            ianaTimezone: rule.ianaTimezone,
            routePath: '/activities',
            statusLabel: def.status.name,
            categoryId: def.categoryId,
            recurrenceRuleId: rule.id,
            originalRecurrenceDate: occ.originalDate,
            dstAdjustment: occ.dstAdjustment,
          ),
        );
      }
    }

    // 3. Tasks (scheduled date/recurrence distinct from deadlines and completion time)
    final allTasks = await planning.listTasks();
    for (final t in allTasks) {
      if (t.status == TaskStatus.cancelled) continue;
      if (t.recurrenceRuleId != null &&
          ruleById.containsKey(t.recurrenceRuleId)) {
        final rule = ruleById[t.recurrenceRuleId]!;
        final occs = RecurrenceEngine.generateOccurrences(
          rule: rule,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
          overrides: overridesByRuleId[rule.id] ?? const {},
        );
        for (final occ in occs) {
          final zoned = tz.TZDateTime.from(occ.utcInstant, displayLoc);
          items.add(
            CalendarProjectedItem(
              projectionId: 'taskrule:${t.id}:${occ.originalDate.toIsoDate()}',
              sourceId: t.id,
              sourceModule: CalendarSourceModule.task,
              title: t.title,
              subtitle: 'Recurring task (${t.priority.name})',
              timeSemantics: CalendarTimeSemantics.scheduled,
              localDate: LocalDate(zoned.year, zoned.month, zoned.day),
              endLocalDate: LocalDate(zoned.year, zoned.month, zoned.day),
              isAllDay: false,
              startWallTime: LocalWallTime(zoned.hour, zoned.minute),
              endWallTime: LocalWallTime((zoned.hour + 1) % 24, zoned.minute),
              startUtc: occ.utcInstant,
              endUtc: occ.utcInstant.add(
                Duration(minutes: t.plannedEffortMinutes ?? 30),
              ),
              ianaTimezone: rule.ianaTimezone,
              routePath: '/projects',
              statusLabel: t.status.name,
              categoryId: t.categoryId,
              recurrenceRuleId: rule.id,
              originalRecurrenceDate: occ.originalDate,
              dstAdjustment: occ.dstAdjustment,
              isCompleted: t.isCompleted,
              isOverdue: t.isOverdueAt(nowUtc),
            ),
          );
        }
      } else if (t.scheduledDate != null &&
          t.scheduledDate!.compareTo(rangeStart) >= 0 &&
          t.scheduledDate!.compareTo(rangeEnd) <= 0) {
        final utcStart = t.scheduledDate!.toUtcMidnight();
        items.add(
          CalendarProjectedItem(
            projectionId: 'tasksched:${t.id}',
            sourceId: t.id,
            sourceModule: CalendarSourceModule.task,
            title: t.title,
            subtitle: 'Scheduled task (${t.priority.name})',
            timeSemantics: CalendarTimeSemantics.scheduled,
            localDate: t.scheduledDate!,
            endLocalDate: t.scheduledDate!,
            isAllDay: true,
            startUtc: utcStart,
            endUtc: utcStart.add(const Duration(hours: 23, minutes: 59)),
            ianaTimezone: displayTimezone,
            routePath: '/projects',
            statusLabel: t.status.name,
            categoryId: t.categoryId,
            isCompleted: t.isCompleted,
            isOverdue: t.isOverdueAt(nowUtc),
          ),
        );
      }

      if (t.deadlineUtc != null) {
        final zonedDue = tz.TZDateTime.from(t.deadlineUtc!.toUtc(), displayLoc);
        final dueDate = LocalDate(zonedDue.year, zonedDue.month, zonedDue.day);
        if (dueDate.compareTo(rangeStart) >= 0 &&
            dueDate.compareTo(rangeEnd) <= 0) {
          items.add(
            CalendarProjectedItem(
              projectionId: 'taskdue:${t.id}',
              sourceId: t.id,
              sourceModule: CalendarSourceModule.task,
              title: 'Deadline: ${t.title}',
              subtitle: 'Task deadline (${t.priority.name})',
              timeSemantics: CalendarTimeSemantics.deadline,
              localDate: dueDate,
              endLocalDate: dueDate,
              isAllDay: false,
              startWallTime: LocalWallTime(zonedDue.hour, zonedDue.minute),
              endWallTime: LocalWallTime(zonedDue.hour, zonedDue.minute),
              startUtc: t.deadlineUtc!.toUtc(),
              endUtc: t.deadlineUtc!.toUtc().add(const Duration(minutes: 15)),
              ianaTimezone: displayTimezone,
              routePath: '/projects',
              statusLabel: t.status.name,
              categoryId: t.categoryId,
              isCompleted: t.isCompleted,
              isOverdue: t.isOverdueAt(nowUtc),
            ),
          );
        }
      }
    }

    // 4. Goals, Projects & Milestones
    final goals = await planning.listGoals();
    for (final g in goals) {
      if (g.isTemplate || g.targetDate == null) continue;
      if (g.targetDate!.compareTo(rangeStart) >= 0 &&
          g.targetDate!.compareTo(rangeEnd) <= 0) {
        items.add(
          CalendarProjectedItem(
            projectionId: 'goal:${g.id}',
            sourceId: g.id,
            sourceModule: CalendarSourceModule.goal,
            title: 'Goal Target: ${g.title}',
            subtitle: '${g.horizon.name} • ${g.priority.name}',
            timeSemantics: CalendarTimeSemantics.dueDate,
            localDate: g.targetDate!,
            endLocalDate: g.targetDate!,
            isAllDay: true,
            startUtc: g.targetDate!.toUtcMidnight(),
            endUtc: g.targetDate!.toUtcMidnight().add(
              const Duration(hours: 23, minutes: 59),
            ),
            ianaTimezone: displayTimezone,
            routePath: '/goals',
            statusLabel: g.status.name,
            categoryId: g.categoryId,
            isCompleted: g.status == GoalStatus.completed,
            isOverdue: g.isOverdueOn(
              LocalDate(nowUtc.year, nowUtc.month, nowUtc.day),
            ),
          ),
        );
      }
    }

    final milestones = await planning.listAllMilestones();
    for (final m in milestones) {
      if (m.targetDate == null) continue;
      if (m.targetDate!.compareTo(rangeStart) >= 0 &&
          m.targetDate!.compareTo(rangeEnd) <= 0) {
        items.add(
          CalendarProjectedItem(
            projectionId: 'milestone:${m.id}',
            sourceId: m.id,
            sourceModule: CalendarSourceModule.milestone,
            title: 'Milestone: ${m.title}',
            subtitle: m.goalId != null ? 'Goal milestone' : 'Project milestone',
            timeSemantics: CalendarTimeSemantics.dueDate,
            localDate: m.targetDate!,
            endLocalDate: m.targetDate!,
            isAllDay: true,
            startUtc: m.targetDate!.toUtcMidnight(),
            endUtc: m.targetDate!.toUtcMidnight().add(
              const Duration(hours: 23, minutes: 59),
            ),
            ianaTimezone: displayTimezone,
            routePath: m.goalId != null ? '/goals' : '/projects',
            statusLabel: m.isCompleted ? 'completed' : 'open',
            isCompleted: m.isCompleted,
          ),
        );
      }
    }

    final projects = await planning.listProjects();
    for (final p in projects) {
      if (p.deadlineDate == null) continue;
      if (p.deadlineDate!.compareTo(rangeStart) >= 0 &&
          p.deadlineDate!.compareTo(rangeEnd) <= 0) {
        items.add(
          CalendarProjectedItem(
            projectionId: 'project:${p.id}',
            sourceId: p.id,
            sourceModule: CalendarSourceModule.project,
            title: 'Project Deadline: ${p.title}',
            subtitle: 'Project (${p.priority.name})',
            timeSemantics: CalendarTimeSemantics.deadline,
            localDate: p.deadlineDate!,
            endLocalDate: p.deadlineDate!,
            isAllDay: true,
            startUtc: p.deadlineDate!.toUtcMidnight(),
            endUtc: p.deadlineDate!.toUtcMidnight().add(
              const Duration(hours: 23, minutes: 59),
            ),
            ianaTimezone: displayTimezone,
            routePath: '/projects',
            statusLabel: p.status.name,
            categoryId: p.categoryId,
            isCompleted: p.status == ProjectStatus.completed,
          ),
        );
      }
    }

    // 5. Learning Sessions (actual completed / active study blocks)
    final learningItems = await learning.listLearningItems();
    final learnTitleById = {for (final i in learningItems) i.id: i.title};
    final sessions = await learning.listAllLearningSessions();
    for (final s in sessions) {
      final z = tz.TZDateTime.from(s.startedAtUtc.toUtc(), displayLoc);
      final ld = LocalDate(z.year, z.month, z.day);
      if (ld.compareTo(rangeStart) < 0 || ld.compareTo(rangeEnd) > 0) continue;
      final title = learnTitleById[s.learningItemId] ?? 'Study Session';
      items.add(
        CalendarProjectedItem(
          projectionId: 'learn:${s.id}',
          sourceId: s.learningItemId,
          sourceModule: CalendarSourceModule.learning,
          title: '${s.isRevision ? 'Revision' : 'Study'}: $title',
          subtitle: 'Logged ${s.duration.inMinutes}m (${s.status.name})',
          timeSemantics: CalendarTimeSemantics.actualCompletion,
          localDate: ld,
          endLocalDate: ld,
          isAllDay: false,
          startWallTime: LocalWallTime(z.hour, z.minute),
          endWallTime: LocalWallTime(
            z.add(s.duration).hour,
            z.add(s.duration).minute,
          ),
          startUtc: s.startedAtUtc.toUtc(),
          endUtc: s.startedAtUtc.toUtc().add(
            s.duration > Duration.zero
                ? s.duration
                : const Duration(minutes: 15),
          ),
          ianaTimezone: displayTimezone,
          routePath: '/learning',
          statusLabel: s.status.name,
          isCompleted: s.status.name == 'completed',
        ),
      );
    }

    // 6. Focus Sessions
    final focusSessions = await focus.listAllFocusSessions();
    for (final f in focusSessions) {
      if (f.segments.isEmpty || f.status == FocusSessionStatus.cancelled) {
        continue;
      }
      final firstStart = f.segments.first.startedAtUtc.toUtc();
      final z = tz.TZDateTime.from(firstStart, displayLoc);
      final ld = LocalDate(z.year, z.month, z.day);
      if (ld.compareTo(rangeStart) < 0 || ld.compareTo(rangeEnd) > 0) continue;
      final dur = f.verifiedActiveDuration;
      final endZ = z.add(dur);
      items.add(
        CalendarProjectedItem(
          projectionId: 'focus:${f.id}',
          sourceId: f.id,
          sourceModule: CalendarSourceModule.focus,
          title: '${f.title} (${dur.inMinutes}m verified)',
          subtitle:
              '${f.plannedFocusMinutes != null ? 'Planned ${f.plannedFocusMinutes}m • ' : ''}'
              'Break ${f.breakDuration.inMinutes}m • ${f.status.name}',
          timeSemantics: f.status == FocusSessionStatus.completed
              ? CalendarTimeSemantics.actualCompletion
              : CalendarTimeSemantics.scheduled,
          localDate: ld,
          endLocalDate: ld,
          isAllDay: false,
          startWallTime: LocalWallTime(z.hour, z.minute),
          endWallTime: LocalWallTime(endZ.hour, endZ.minute),
          startUtc: firstStart,
          endUtc: firstStart.add(
            dur > Duration.zero ? dur : const Duration(minutes: 15),
          ),
          ianaTimezone: displayTimezone,
          routePath: '/focus',
          statusLabel: f.status.name,
          categoryId: f.categoryId,
          isCompleted: f.status == FocusSessionStatus.completed,
        ),
      );
    }

    // 7. Scheduled Routines & Actual Routine Runs
    if (routines != null) {
      final templates = await routines!.listRoutineTemplates();
      for (final rt in templates) {
        if (rt.recurrenceRuleId == null) continue;
        final rule = ruleById[rt.recurrenceRuleId!];
        if (rule == null) continue;
        final occs = RecurrenceEngine.generateOccurrences(
          rule: rule,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
          overrides: overridesByRuleId[rule.id] ?? const {},
        );
        for (final occ in occs) {
          final durMin = rt.totalEstimatedMinutes > 0
              ? rt.totalEstimatedMinutes
              : 30;
          final zStart = tz.TZDateTime.from(occ.utcInstant.toUtc(), displayLoc);
          final endUtc = occ.utcInstant.toUtc().add(Duration(minutes: durMin));
          final zEnd = tz.TZDateTime.from(endUtc, displayLoc);
          items.add(
            CalendarProjectedItem(
              projectionId: 'routine:${rt.id}:${occ.originalDate.toIsoDate()}',
              sourceId: rt.id,
              sourceModule: CalendarSourceModule.routine,
              title: 'Routine: ${rt.title}',
              subtitle:
                  '${rt.steps.length} steps (~${rt.totalEstimatedMinutes}m est.)',
              timeSemantics: CalendarTimeSemantics.scheduled,
              localDate: LocalDate(zStart.year, zStart.month, zStart.day),
              endLocalDate: LocalDate(zEnd.year, zEnd.month, zEnd.day),
              isAllDay: false,
              startWallTime: LocalWallTime(zStart.hour, zStart.minute),
              endWallTime: LocalWallTime(zEnd.hour, zEnd.minute),
              startUtc: occ.utcInstant.toUtc(),
              endUtc: endUtc,
              ianaTimezone: rule.ianaTimezone,
              routePath: '/focus',
              statusLabel: 'scheduled',
              categoryId: rt.categoryId,
              recurrenceRuleId: rule.id,
              originalRecurrenceDate: occ.originalDate,
              dstAdjustment: occ.dstAdjustment,
            ),
          );
        }
      }

      final runs = await routines!.listAllRoutineRuns();
      for (final rr in runs) {
        if (rr.status == RoutineRunStatus.cancelled) continue;
        final z = tz.TZDateTime.from(rr.startedAtUtc.toUtc(), displayLoc);
        final ld = LocalDate(z.year, z.month, z.day);
        if (ld.compareTo(rangeStart) < 0 || ld.compareTo(rangeEnd) > 0) {
          continue;
        }
        final tracked = Duration(seconds: rr.totalTrackedSeconds);
        final endZ = z.add(
          tracked > Duration.zero ? tracked : const Duration(minutes: 15),
        );
        items.add(
          CalendarProjectedItem(
            projectionId: 'routinerun:${rr.id}',
            sourceId: rr.id,
            sourceModule: CalendarSourceModule.routine,
            title: 'Routine Run: ${rr.titleSnapshot}',
            subtitle:
                '${rr.completedStepsCount}/${rr.steps.length} completed (${rr.status.name})',
            timeSemantics: CalendarTimeSemantics.actualCompletion,
            localDate: ld,
            endLocalDate: ld,
            isAllDay: false,
            startWallTime: LocalWallTime(z.hour, z.minute),
            endWallTime: LocalWallTime(endZ.hour, endZ.minute),
            startUtc: rr.startedAtUtc.toUtc(),
            endUtc: rr.startedAtUtc.toUtc().add(
              tracked > Duration.zero ? tracked : const Duration(minutes: 15),
            ),
            ianaTimezone: displayTimezone,
            routePath: '/focus',
            statusLabel: rr.status.name,
            isCompleted: rr.status == RoutineRunStatus.completed,
          ),
        );
      }
    }

    // 8. Dated Journal Entries & Calendar-linked Notes (non-duplicating projections)
    if (notes != null) {
      final allNotes = await notes!.listNotes();
      for (final n in allNotes) {
        if (!n.isJournalEntry || n.journalDate == null) continue;
        final jd = n.journalDate!;
        if (jd.compareTo(rangeStart) < 0 || jd.compareTo(rangeEnd) > 0) {
          continue;
        }
        items.add(
          CalendarProjectedItem(
            projectionId: 'journal:${n.id}',
            sourceId: n.id,
            sourceModule: CalendarSourceModule.note,
            title: 'Journal: ${n.title}',
            subtitle: n.moodTag != null && n.moodTag!.isNotEmpty
                ? 'Entry (${n.moodTag})'
                : 'Daily journal entry',
            timeSemantics: CalendarTimeSemantics.actualCompletion,
            localDate: jd,
            endLocalDate: jd,
            isAllDay: true,
            startUtc: jd.toUtcMidnight(),
            endUtc: jd.toUtcMidnight().add(
              const Duration(hours: 23, minutes: 59),
            ),
            ianaTimezone: displayTimezone,
            routePath: '/notes',
            statusLabel: n.isDraft ? 'draft' : 'saved',
            isCompleted: !n.isDraft,
          ),
        );
      }
    }

    items.sort((a, b) => a.startUtc.compareTo(b.startUtc));
    return _markOverlaps(items);
  }

  List<CalendarProjectedItem> _markOverlaps(
    List<CalendarProjectedItem> sorted,
  ) {
    final result = List<CalendarProjectedItem>.from(sorted);
    for (var i = 0; i < result.length; i++) {
      if (result[i].isAllDay) continue;
      for (var j = i + 1; j < result.length; j++) {
        if (result[j].isAllDay) continue;
        if (!result[j].startUtc.isBefore(result[i].endUtc)) break;
        result[i] = result[i].copyWith(isOverlapping: true);
        result[j] = result[j].copyWith(isOverlapping: true);
      }
    }
    return result;
  }

  ({
    LocalDate localDate,
    LocalDate endLocalDate,
    LocalWallTime? startWallTime,
    LocalWallTime? endWallTime,
    DateTime startUtc,
    DateTime endUtc,
    DstAdjustment dstAdjustment,
  })
  _resolveEventSpanFromOccurrence({
    required CalendarEventEntry ev,
    required ResolvedOccurrence occ,
    required tz.Location displayLoc,
  }) {
    if (ev.isAllDay) {
      return (
        localDate: occ.localDate,
        endLocalDate: occ.localDate,
        startWallTime: null,
        endWallTime: null,
        startUtc: occ.localDate.toUtcMidnight(),
        endUtc: occ.localDate.toUtcMidnight().add(
          const Duration(hours: 23, minutes: 59),
        ),
        dstAdjustment: occ.dstAdjustment,
      );
    }
    final dur = _eventTimedDuration(ev);
    final zonedStart = tz.TZDateTime.from(occ.utcInstant, displayLoc);
    final zonedEnd = zonedStart.add(dur);
    return (
      localDate: LocalDate(zonedStart.year, zonedStart.month, zonedStart.day),
      endLocalDate: LocalDate(zonedEnd.year, zonedEnd.month, zonedEnd.day),
      startWallTime: LocalWallTime(zonedStart.hour, zonedStart.minute),
      endWallTime: LocalWallTime(zonedEnd.hour, zonedEnd.minute),
      startUtc: occ.utcInstant,
      endUtc: occ.utcInstant.add(dur),
      dstAdjustment: occ.dstAdjustment,
    );
  }

  ({
    LocalDate localDate,
    LocalDate endLocalDate,
    LocalWallTime? startWallTime,
    LocalWallTime? endWallTime,
    DateTime startUtc,
    DateTime endUtc,
    DstAdjustment dstAdjustment,
  })
  _resolveStaticEventSpan({
    required CalendarEventEntry ev,
    required tz.Location displayLoc,
  }) {
    if (ev.isAllDay) {
      return (
        localDate: ev.startDate,
        endLocalDate: ev.endDate,
        startWallTime: null,
        endWallTime: null,
        startUtc: ev.startDate.toUtcMidnight(),
        endUtc: ev.endDate.toUtcMidnight().add(
          const Duration(hours: 23, minutes: 59),
        ),
        dstAdjustment: DstAdjustment.none,
      );
    }
    final evLoc = resolveIanaLocation(ev.ianaTimezone);
    final startRes = resolveLocalDateTimeInZone(
      date: ev.startDate,
      wallTime: ev.startWallTime!,
      location: evLoc,
    );
    final dur = _eventTimedDuration(ev);
    final startUtc = startRes.utcInstant;
    final endUtc = startUtc.add(dur);
    final zonedStart = tz.TZDateTime.from(startUtc, displayLoc);
    final zonedEnd = tz.TZDateTime.from(endUtc, displayLoc);
    return (
      localDate: LocalDate(zonedStart.year, zonedStart.month, zonedStart.day),
      endLocalDate: LocalDate(zonedEnd.year, zonedEnd.month, zonedEnd.day),
      startWallTime: LocalWallTime(zonedStart.hour, zonedStart.minute),
      endWallTime: LocalWallTime(zonedEnd.hour, zonedEnd.minute),
      startUtc: startUtc,
      endUtc: endUtc,
      dstAdjustment: startRes.adjustment,
    );
  }

  Duration _eventTimedDuration(CalendarEventEntry ev) {
    if (ev.isAllDay || ev.startWallTime == null) {
      return const Duration(hours: 24);
    }
    if (ev.endWallTime == null) return const Duration(minutes: 60);
    final dayDelta = ev.endDate
        .toUtcMidnight()
        .difference(ev.startDate.toUtcMidnight())
        .inDays;
    final sMin = ev.startWallTime!.hour * 60 + ev.startWallTime!.minute;
    final eMin = ev.endWallTime!.hour * 60 + ev.endWallTime!.minute;
    final total = dayDelta * 1440 + (eMin - sMin);
    return Duration(minutes: total <= 0 ? 30 : total);
  }

  bool _dateRangeOverlaps(
    LocalDate aStart,
    LocalDate aEnd,
    LocalDate bStart,
    LocalDate bEnd,
  ) => aEnd.compareTo(bStart) >= 0 && aStart.compareTo(bEnd) <= 0;

  /// Modifies or cancels ONE occurrence of a recurring rule without altering series history.
  Future<OccurrenceOverride> overrideSingleOccurrence({
    required String ruleId,
    required LocalDate originalDate,
    LocalDate? rescheduledDate,
    LocalWallTime? overrideWallTime,
    bool cancelled = false,
  }) {
    return tx.runInTransaction(() async {
      final existing = await activities.listOverridesForRule(ruleId);
      final match = existing
          .where((o) => o.originalDate == originalDate)
          .firstOrNull;
      final ov = OccurrenceOverride(
        id: match?.id ?? ids.nextId(),
        ruleId: ruleId,
        originalDate: originalDate,
        rescheduledDate: rescheduledDate,
        overrideWallTime: overrideWallTime,
        cancelled: cancelled,
      );
      await activities.saveOccurrenceOverride(ov);
      return ov;
    });
  }

  /// Splits a recurring calendar event series from [splitFromDate] forward,
  /// preserving historical occurrences cleanly.
  Future<({CalendarEventEntry futureEvent, RecurrenceRule futureRule})>
  editRecurringEventThisAndFuture({
    required CalendarEventEntry event,
    required LocalDate splitFromDate,
    required LocalWallTime newWallTime,
    required int newInterval,
    required DateTime nowUtc,
  }) {
    if (event.recurrenceRuleId == null) {
      throw const ValidationException('Event is not recurring.');
    }
    return tx.runInTransaction(() async {
      final originalRule = await activities.findRecurrenceRuleById(
        event.recurrenceRuleId!,
      );
      if (originalRule == null) {
        throw NotFoundException(
          'RecurrenceRule "${event.recurrenceRuleId}" not found.',
        );
      }
      final split = RecurrenceEngine.splitSeries(
        original: originalRule,
        splitFromDate: splitFromDate,
        newRuleId: ids.nextId(),
        newWallTime: newWallTime,
        newInterval: newInterval,
      );
      await activities.saveRecurrenceRule(split.pastRule);
      await activities.saveRecurrenceRule(split.futureRule);

      final dur = _eventTimedDuration(event);
      final nextEndMin =
          newWallTime.hour * 60 + newWallTime.minute + dur.inMinutes;
      final futureEvent = CalendarEventEntry(
        id: ids.nextId(),
        title: event.title,
        description: event.description,
        notes: event.notes,
        categoryId: event.categoryId,
        startDate: splitFromDate,
        endDate: splitFromDate,
        isAllDay: event.isAllDay,
        startWallTime: event.isAllDay ? null : newWallTime,
        endWallTime: event.isAllDay
            ? null
            : LocalWallTime((nextEndMin ~/ 60) % 24, nextEndMin % 60),
        ianaTimezone: split.futureRule.ianaTimezone,
        recurrenceRuleId: split.futureRule.id,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await calendarRepo.saveCalendarEvent(futureEvent);
      return (futureEvent: futureEvent, futureRule: split.futureRule);
    });
  }

  /// Schedules a deduplicated, quiet-hours-aware reminder for any supported record.
  Future<({ReminderRecord? reminder, ReminderPolicyDecision decision})>
  scheduleReminder({
    required String title,
    required ReminderCategory category,
    required ReminderTriggerType triggerType,
    required DateTime targetEventUtc,
    required DateTime nowUtc,
    int? offsetMinutesBefore,
    DateTime? exactScheduledUtc,
    String? calendarEventId,
    String? activityId,
    String? learningItemId,
    String? goalId,
    String? milestoneId,
    String? projectId,
    String? taskId,
    String? routineTemplateId,
  }) {
    return tx.runInTransaction(() async {
      final prefs = await calendarRepo.loadPreferences();
      final requestedUtc = triggerType == ReminderTriggerType.exactDateTime
          ? exactScheduledUtc!.toUtc()
          : targetEventUtc.toUtc().subtract(
              Duration(
                minutes: offsetMinutesBefore ?? prefs.defaultLeadMinutes,
              ),
            );
      final targetId =
          calendarEventId ??
          activityId ??
          learningItemId ??
          goalId ??
          milestoneId ??
          projectId ??
          taskId ??
          routineTemplateId;
      if (targetId == null) {
        throw const ValidationException(
          'Reminder requires a valid target entity.',
        );
      }

      final activeReminders = (await calendarRepo.listReminders())
          .where(
            (r) =>
                r.deliveryStatus == ReminderDeliveryStatus.scheduled ||
                r.deliveryStatus == ReminderDeliveryStatus.snoozed,
          )
          .toList();
      final activeKeys = {for (final r in activeReminders) r.deduplicationKey};
      final dedupKey = NotificationPolicyEngine.buildDedupKey(
        targetEntityId: targetId,
        scheduledForUtc: requestedUtc,
        triggerType: triggerType,
      );

      final decision = NotificationPolicyEngine.evaluateSchedule(
        requestedUtc: requestedUtc,
        category: category,
        dedupKey: dedupKey,
        activeDedupKeys: activeKeys,
        preferences: prefs,
      );

      if (!decision.allowed) {
        return (reminder: null, decision: decision);
      }

      final utc = nowUtc.toUtc();
      final reminder = ReminderRecord(
        id: ids.nextId(),
        title: title,
        category: category,
        triggerType: triggerType,
        offsetMinutesBefore: triggerType == ReminderTriggerType.relativeBefore
            ? (offsetMinutesBefore ?? prefs.defaultLeadMinutes)
            : null,
        exactScheduledUtc: triggerType == ReminderTriggerType.exactDateTime
            ? requestedUtc
            : null,
        scheduledForUtc: requestedUtc,
        effectiveDeliveryUtc: decision.effectiveDeliveryUtc,
        deferredByQuietHours: decision.deferredByQuietHours,
        deliveryStatus: ReminderDeliveryStatus.scheduled,
        deduplicationKey: dedupKey,
        calendarEventId: calendarEventId,
        activityId: activityId,
        learningItemId: learningItemId,
        goalId: goalId,
        milestoneId: milestoneId,
        projectId: projectId,
        taskId: taskId,
        routineTemplateId: routineTemplateId,
        lifecycle: LifecycleMetadata.created(utc),
      );
      await calendarRepo.saveReminder(reminder);
      if (prefs.permissionStatus == ReminderPermissionStatus.granted) {
        await platformAdapter.scheduleNativeBestEffort(reminder);
      }
      await calendarRepo.appendReminderHistory(
        ReminderHistoryRecord(
          id: ids.nextId(),
          reminderId: reminder.id,
          status: ReminderDeliveryStatus.scheduled,
          summary: decision.deferredByQuietHours
              ? 'Scheduled & deferred until quiet hours end (${decision.effectiveDeliveryUtc.toIso8601String()})'
              : 'Scheduled (${decision.reason})',
          occurredAtUtc: utc,
        ),
      );
      return (reminder: reminder, decision: decision);
    });
  }

  Future<ReminderRecord> snoozeReminder({
    required String reminderId,
    required Duration duration,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final existing = await calendarRepo.findReminderById(reminderId);
      if (existing == null) {
        throw NotFoundException('Reminder "$reminderId" not found.');
      }
      final prefs = await calendarRepo.loadPreferences();
      final snoozed = NotificationPolicyEngine.applySnooze(
        reminder: existing,
        duration: duration,
        nowUtc: nowUtc,
        preferences: prefs,
      );
      await calendarRepo.saveReminder(snoozed);
      await platformAdapter.cancelNative(snoozed.id);
      if (prefs.permissionStatus == ReminderPermissionStatus.granted) {
        await platformAdapter.scheduleNativeBestEffort(snoozed);
      }
      await calendarRepo.appendReminderHistory(
        ReminderHistoryRecord(
          id: ids.nextId(),
          reminderId: snoozed.id,
          status: ReminderDeliveryStatus.snoozed,
          summary:
              'Snoozed until ${snoozed.effectiveDeliveryUtc.toIso8601String()}',
          occurredAtUtc: nowUtc.toUtc(),
        ),
      );
      return snoozed;
    });
  }

  Future<ReminderRecord> dismissReminder({
    required String reminderId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final existing = await calendarRepo.findReminderById(reminderId);
      if (existing == null) {
        throw NotFoundException('Reminder "$reminderId" not found.');
      }
      final utc = nowUtc.toUtc();
      final updated = existing.copyWith(
        deliveryStatus: ReminderDeliveryStatus.dismissed,
        dismissedAtUtc: utc,
        clearSnoozedUntil: true,
        lastEvaluatedUtc: utc,
        lifecycle: existing.lifecycle.touch(utc),
      );
      await calendarRepo.saveReminder(updated);
      await platformAdapter.cancelNative(updated.id);
      await calendarRepo.appendReminderHistory(
        ReminderHistoryRecord(
          id: ids.nextId(),
          reminderId: updated.id,
          status: ReminderDeliveryStatus.dismissed,
          summary: 'Dismissed by user',
          occurredAtUtc: utc,
        ),
      );
      return updated;
    });
  }

  Future<ReminderRecord> cancelReminder({
    required String reminderId,
    required DateTime nowUtc,
    String reason = 'Cancelled by user',
  }) {
    return tx.runInTransaction(() async {
      final existing = await calendarRepo.findReminderById(reminderId);
      if (existing == null) {
        throw NotFoundException('Reminder "$reminderId" not found.');
      }
      final utc = nowUtc.toUtc();
      final updated = existing.copyWith(
        deliveryStatus: ReminderDeliveryStatus.cancelled,
        clearSnoozedUntil: true,
        lastEvaluatedUtc: utc,
        lifecycle: existing.lifecycle.touch(utc),
      );
      await calendarRepo.saveReminder(updated);
      await platformAdapter.cancelNative(updated.id);
      await calendarRepo.appendReminderHistory(
        ReminderHistoryRecord(
          id: ids.nextId(),
          reminderId: updated.id,
          status: ReminderDeliveryStatus.cancelled,
          summary: reason,
          occurredAtUtc: utc,
        ),
      );
      return updated;
    });
  }

  /// Synchronizes reminders across restarts, offline gaps, and completed/cancelled target records.
  Future<({int cancelledCompleted, int markedMissed})> reconcileAndRecover(
    DateTime nowUtc,
  ) {
    return tx.runInTransaction(() async {
      final utc = nowUtc.toUtc();
      final reminders = await calendarRepo.listReminders();
      final calEvents = await calendarRepo.listCalendarEvents(
        includeArchived: true,
        includeDeleted: true,
      );
      final calById = {for (final e in calEvents) e.id: e};
      final tasks = await planning.listTasks(
        includeArchived: true,
        includeDeleted: true,
      );
      final taskById = {for (final t in tasks) t.id: t};
      final goals = await planning.listGoals(
        includeArchived: true,
        includeDeleted: true,
      );
      final goalById = {for (final g in goals) g.id: g};
      final milestones = await planning.listAllMilestones(
        includeArchived: true,
        includeDeleted: true,
      );
      final milestoneById = {for (final m in milestones) m.id: m};
      final projects = await planning.listProjects(
        includeArchived: true,
        includeDeleted: true,
      );
      final projectById = {for (final p in projects) p.id: p};
      final acts = await activities.listActivities(
        includeArchived: true,
        includeDeleted: true,
      );
      final actById = {for (final a in acts) a.id: a};
      final routineList = routines == null
          ? const <RoutineTemplate>[]
          : await routines!.listRoutineTemplates(
              includeArchived: true,
              includeDeleted: true,
            );
      final routineById = {for (final rt in routineList) rt.id: rt};

      var cancelledCount = 0;
      final remainingOpen = <ReminderRecord>[];

      for (final r in reminders) {
        final isActive =
            r.deliveryStatus == ReminderDeliveryStatus.scheduled ||
            r.deliveryStatus == ReminderDeliveryStatus.snoozed ||
            r.deliveryStatus == ReminderDeliveryStatus.missed;
        if (!isActive) continue;

        final shouldCancel = _isTargetDoneOrInactive(
          r,
          calById: calById,
          taskById: taskById,
          goalById: goalById,
          milestoneById: milestoneById,
          projectById: projectById,
          actById: actById,
          routineById: routineById,
        );
        if (shouldCancel) {
          final cancelled = r.copyWith(
            deliveryStatus: ReminderDeliveryStatus.cancelled,
            clearSnoozedUntil: true,
            lastEvaluatedUtc: utc,
            lifecycle: r.lifecycle.touch(utc),
          );
          await calendarRepo.saveReminder(cancelled);
          await platformAdapter.cancelNative(cancelled.id);
          await calendarRepo.appendReminderHistory(
            ReminderHistoryRecord(
              id: ids.nextId(),
              reminderId: cancelled.id,
              status: ReminderDeliveryStatus.cancelled,
              summary: 'Auto-cancelled because linked record completed/closed',
              occurredAtUtc: utc,
            ),
          );
          cancelledCount++;
        } else {
          remainingOpen.add(r);
        }
      }

      final missedList = NotificationPolicyEngine.evaluateDueOrMissed(
        reminders: remainingOpen,
        nowUtc: utc,
      );
      final missedIds = <String>{};
      for (final m in missedList) {
        missedIds.add(m.id);
        await calendarRepo.saveReminder(m);
        await platformAdapter.cancelNative(m.id);
        await calendarRepo.appendReminderHistory(
          ReminderHistoryRecord(
            id: ids.nextId(),
            reminderId: m.id,
            status: ReminderDeliveryStatus.missed,
            summary: 'Reminder window elapsed before delivery confirmation',
            occurredAtUtc: utc,
          ),
        );
      }
      final prefs = await calendarRepo.loadPreferences();
      final nativeAllowed =
          prefs.permissionStatus == ReminderPermissionStatus.granted;
      for (final r in remainingOpen) {
        if (missedIds.contains(r.id)) continue;
        final catEnabled = prefs.enabledCategories.contains(r.category);
        if (!nativeAllowed || !catEnabled) {
          await platformAdapter.cancelNative(r.id);
          continue;
        }
        if (r.deliveryStatus != ReminderDeliveryStatus.missed &&
            r.effectiveDeliveryUtc.toUtc().isAfter(utc)) {
          await platformAdapter.scheduleNativeBestEffort(r);
        }
      }
      return (
        cancelledCompleted: cancelledCount,
        markedMissed: missedList.length,
      );
    });
  }

  bool _isTargetDoneOrInactive(
    ReminderRecord r, {
    required Map<String, CalendarEventEntry> calById,
    required Map<String, TaskItem> taskById,
    required Map<String, Goal> goalById,
    required Map<String, Milestone> milestoneById,
    required Map<String, Project> projectById,
    required Map<String, ActivityDefinition> actById,
    Map<String, RoutineTemplate> routineById = const {},
  }) {
    if (r.calendarEventId != null) {
      final ev = calById[r.calendarEventId!];
      if (ev == null ||
          ev.lifecycle.deletedAtUtc != null ||
          ev.lifecycle.archivedAtUtc != null ||
          ev.status == CalendarEventStatus.completed ||
          ev.status == CalendarEventStatus.cancelled) {
        return true;
      }
    }
    if (r.taskId != null) {
      final t = taskById[r.taskId!];
      if (t == null ||
          t.lifecycle.deletedAtUtc != null ||
          t.lifecycle.archivedAtUtc != null ||
          t.status == TaskStatus.completed ||
          t.status == TaskStatus.cancelled) {
        return true;
      }
    }
    if (r.goalId != null) {
      final g = goalById[r.goalId!];
      if (g == null ||
          g.lifecycle.deletedAtUtc != null ||
          g.lifecycle.archivedAtUtc != null ||
          g.status == GoalStatus.completed ||
          g.status == GoalStatus.cancelled) {
        return true;
      }
    }
    if (r.milestoneId != null) {
      final m = milestoneById[r.milestoneId!];
      if (m == null ||
          m.lifecycle.deletedAtUtc != null ||
          m.lifecycle.archivedAtUtc != null ||
          m.isCompleted) {
        return true;
      }
    }
    if (r.projectId != null) {
      final p = projectById[r.projectId!];
      if (p == null ||
          p.lifecycle.deletedAtUtc != null ||
          p.lifecycle.archivedAtUtc != null ||
          p.status == ProjectStatus.completed ||
          p.status == ProjectStatus.cancelled) {
        return true;
      }
    }
    if (r.activityId != null) {
      final a = actById[r.activityId!];
      if (a == null ||
          a.lifecycle.deletedAtUtc != null ||
          a.lifecycle.archivedAtUtc != null ||
          (a.kind == ActivityKind.oneTime &&
              a.status == ActivityExecutionStatus.completed)) {
        return true;
      }
    }
    if (r.routineTemplateId != null && routineById.isNotEmpty) {
      final rt = routineById[r.routineTemplateId!];
      if (rt == null ||
          rt.lifecycle.deletedAtUtc != null ||
          rt.lifecycle.archivedAtUtc != null) {
        return true;
      }
    }
    return false;
  }

  Future<IcsImportPreview> previewIcsImport({
    required String rawIcs,
    required DateTime nowUtc,
  }) async {
    final prefs = await calendarRepo.loadPreferences();
    return IcsCodec.parseWithPreview(
      rawIcs: rawIcs,
      ids: ids,
      defaultTimezone: prefs.preferredTimezone,
      nowUtc: nowUtc,
    );
  }

  Future<int> commitIcsImport(List<CalendarEventEntry> events) {
    return tx.runInTransaction(() async {
      for (final ev in events) {
        await calendarRepo.saveCalendarEvent(ev);
      }
      return events.length;
    });
  }

  Future<CalendarReconciliationSummary> computeCalendarReconciliation({
    required LocalDate today,
    required DateTime nowUtc,
  }) async {
    final prefs = await calendarRepo.loadPreferences();
    final projected = await projectRange(
      rangeStart: today,
      rangeEnd: today.addDays(7),
      displayTimezone: prefs.preferredTimezone,
      nowUtc: nowUtc,
    );
    final todayItems = projected
        .where(
          (i) =>
              i.localDate.compareTo(today) <= 0 &&
              i.endLocalDate.compareTo(today) >= 0,
        )
        .toList();
    final upcomingItems = projected
        .where((i) => i.localDate.compareTo(today) > 0)
        .toList();

    final reminders = await calendarRepo.listReminders();
    final upcomingRem = reminders
        .where(
          (r) =>
              r.deliveryStatus == ReminderDeliveryStatus.scheduled ||
              r.deliveryStatus == ReminderDeliveryStatus.snoozed,
        )
        .toList();
    final missedRem = reminders
        .where((r) => r.deliveryStatus == ReminderDeliveryStatus.missed)
        .toList();

    return CalendarReconciliationSummary(
      eventsTodayCount: todayItems.length,
      upcomingEventsCount: upcomingItems.length,
      overlappingTodayCount: todayItems.where((i) => i.isOverlapping).length,
      activeRemindersCount: upcomingRem.length + missedRem.length,
      upcomingRemindersCount: upcomingRem.length,
      missedRemindersCount: missedRem.length,
      inAppFallbackActive:
          prefs.permissionStatus == ReminderPermissionStatus.denied ||
          prefs.permissionStatus == ReminderPermissionStatus.unsupported,
      todayScheduleLines: todayItems
          .take(4)
          .map(
            (i) =>
                '${i.isAllDay ? 'All day' : i.startWallTime?.toIsoTime() ?? ''} • ${i.title} (${i.timeSemantics.name})',
          )
          .toList(),
      upcomingReminderLines: upcomingRem
          .take(4)
          .map(
            (r) =>
                '${r.title} • ${r.effectiveDeliveryUtc.toIso8601String().substring(0, 16)} (${r.deliveryStatus.name})',
          )
          .toList(),
      missedReminderLines: missedRem
          .take(4)
          .map((r) => 'Missed: ${r.title}')
          .toList(),
    );
  }
}
