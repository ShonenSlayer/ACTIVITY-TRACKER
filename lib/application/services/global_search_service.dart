import 'dart:collection';

import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/domain/services/note_rich_content_codec.dart';

enum GlobalSearchEntityType {
  activity('Activities & Habits', '/activities'),
  learningItem('Learning Items', '/learning'),
  learningResource('Learning Resources', '/learning'),
  flashcardDeck('Flashcard Decks', '/learning'),
  goal('Goals', '/goals'),
  milestone('Milestones', '/goals'),
  project('Projects', '/projects'),
  task('Tasks & Subtasks', '/projects'),
  calendarEvent('Calendar Events', '/calendar'),
  reminder('Reminders', '/notifications'),
  focusSession('Focus Sessions', '/focus'),
  routine('Routines', '/focus'),
  note('Notes', '/notes'),
  journalEntry('Daily Journal', '/notes'),
  tag('Tags', '/activities');

  const GlobalSearchEntityType(this.label, this.route);
  final String label;
  final String route;
}

enum GlobalSearchSortOrder {
  relevance('Relevance'),
  updatedDesc('Recently Updated'),
  titleAsc('Title (A–Z)');

  const GlobalSearchSortOrder(this.label);
  final String label;
}

final class GlobalSearchCriteria {
  const GlobalSearchCriteria({
    this.query = '',
    this.entityTypes = const {},
    this.fromDate,
    this.toDate,
    this.includeArchived = false,
    this.includeDeleted = false,
    this.sortOrder = GlobalSearchSortOrder.relevance,
    this.limit = 30,
    this.offset = 0,
  });

  final String query;
  final Set<GlobalSearchEntityType> entityTypes;
  final LocalDate? fromDate;
  final LocalDate? toDate;
  final bool includeArchived;
  final bool includeDeleted;
  final GlobalSearchSortOrder sortOrder;
  final int limit;
  final int offset;
}

final class GlobalSearchResult {
  const GlobalSearchResult({
    required this.id,
    required this.entityType,
    required this.title,
    required this.subtitle,
    required this.matchedExcerpt,
    required this.route,
    required this.updatedAtUtc,
    required this.relevanceScore,
    this.anchorDate,
    this.tags = const [],
    this.isArchived = false,
    this.isDeleted = false,
  });

  final String id;
  final GlobalSearchEntityType entityType;
  final String title;
  final String subtitle;
  final String matchedExcerpt;
  final String route;
  final DateTime updatedAtUtc;
  final int relevanceScore;
  final LocalDate? anchorDate;
  final List<String> tags;
  final bool isArchived;
  final bool isDeleted;
}

final class GlobalSearchPage {
  const GlobalSearchPage({
    required this.items,
    required this.totalCount,
    required this.hasMore,
    required this.groupedCounts,
  });

  final List<GlobalSearchResult> items;
  final int totalCount;
  final bool hasMore;
  final Map<GlobalSearchEntityType, int> groupedCounts;
}

/// Offline local-first cross-module search coordinator combining FTS5 note search
/// with deterministic indexed/filtered discovery across all supported modules.
final class GlobalSearchService {
  const GlobalSearchService({
    required this.activities,
    required this.learning,
    required this.planning,
    required this.calendarRepo,
    required this.focusRepo,
    required this.routineRepo,
    required this.notesRepo,
    this.flashcards,
  });

  final ActivityRepository activities;
  final LearningRepository learning;
  final GoalProjectRepository planning;
  final CalendarReminderRepository calendarRepo;
  final FocusRepository focusRepo;
  final RoutineRepository routineRepo;
  final NoteJournalRepository notesRepo;
  final FlashcardRepository? flashcards;

  bool _wantsType(GlobalSearchCriteria c, GlobalSearchEntityType type) =>
      c.entityTypes.isEmpty || c.entityTypes.contains(type);

  bool _inDateBounds(LocalDate? date, GlobalSearchCriteria c) {
    if (c.fromDate == null && c.toDate == null) return true;
    if (date == null) return false;
    if (c.fromDate != null && date.compareTo(c.fromDate!) < 0) return false;
    if (c.toDate != null && date.compareTo(c.toDate!) > 0) return false;
    return true;
  }

  LocalDate _utcToLocalDate(DateTime utc) {
    final l = utc.toLocal();
    return LocalDate(l.year, l.month, l.day);
  }

  int _scoreTextMatch({
    required String queryLower,
    required String title,
    String secondary = '',
    List<String> tagLabels = const [],
    bool ftsMatched = false,
  }) {
    if (queryLower.isEmpty) return 10;
    final tLower = title.toLowerCase();
    final sLower = secondary.toLowerCase();
    final tagMatch = tagLabels.any((t) => t.toLowerCase().contains(queryLower));

    if (tLower == queryLower) return 100;
    if (tLower.startsWith(queryLower)) return 85;
    if (tLower.contains(queryLower)) return 70;
    if (tagMatch) return 55;
    if (ftsMatched) return 45;
    if (sLower.contains(queryLower)) return 30;
    return 0;
  }

  Future<GlobalSearchPage> search(GlobalSearchCriteria criteria) async {
    final rawQ = criteria.query.trim();
    final qLower = rawQ.toLowerCase();
    final tags = await activities.listTags();
    final tagById = {for (final t in tags) t.id: t.name};

    final allHits = <GlobalSearchResult>[];

    // 1. Tags discovery
    if (_wantsType(criteria, GlobalSearchEntityType.tag) &&
        !criteria.includeDeleted) {
      for (final t in tags) {
        if (!_inDateBounds(_utcToLocalDate(t.createdAtUtc), criteria)) {
          continue;
        }
        final score = _scoreTextMatch(queryLower: qLower, title: t.name);
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: t.id,
              entityType: GlobalSearchEntityType.tag,
              title: '#${t.name}',
              subtitle: 'Shared Tag across Activities, Tasks & Notes',
              matchedExcerpt: t.name,
              route: GlobalSearchEntityType.tag.route,
              updatedAtUtc: t.createdAtUtc,
              anchorDate: _utcToLocalDate(t.createdAtUtc),
              relevanceScore: score,
            ),
          );
        }
      }
    }

    // 2. Activities & Habits
    if (_wantsType(criteria, GlobalSearchEntityType.activity)) {
      final actList = await activities.listActivities(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      final actTagMap = await activities.listAllActivityTagIds();
      for (final a in actList) {
        if (a.isTemplate) continue;
        final d = _utcToLocalDate(a.lifecycle.updatedAtUtc);
        if (!_inDateBounds(d, criteria)) continue;
        final tNames = [
          for (final tid in actTagMap[a.id] ?? const <String>[])
            if (tagById.containsKey(tid)) tagById[tid]!,
        ];
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: a.title,
          secondary: '${a.description} ${a.kind.name}',
          tagLabels: tNames,
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: a.id,
              entityType: GlobalSearchEntityType.activity,
              title: a.title,
              subtitle: '${a.kind.name} • ${a.status.name}',
              matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                a.description.isEmpty ? a.title : a.description,
                query: rawQ,
              ),
              route: GlobalSearchEntityType.activity.route,
              updatedAtUtc: a.lifecycle.updatedAtUtc,
              anchorDate: d,
              tags: tNames,
              isArchived: a.lifecycle.archivedAtUtc != null,
              isDeleted: a.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    // 3. Learning Items & Learning Resources
    if (_wantsType(criteria, GlobalSearchEntityType.learningItem) ||
        _wantsType(criteria, GlobalSearchEntityType.learningResource)) {
      final items = await learning.listLearningItems(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      if (_wantsType(criteria, GlobalSearchEntityType.learningItem)) {
        for (final i in items) {
          if (i.isTemplate) continue;
          final d = _utcToLocalDate(i.lifecycle.updatedAtUtc);
          if (!_inDateBounds(d, criteria)) continue;
          final score = _scoreTextMatch(
            queryLower: qLower,
            title: i.title,
            secondary:
                '${i.description} ${i.summaryNotes} ${i.displayTypeLabel}',
          );
          if (score > 0) {
            allHits.add(
              GlobalSearchResult(
                id: i.id,
                entityType: GlobalSearchEntityType.learningItem,
                title: i.title,
                subtitle: '${i.displayTypeLabel} • ${i.status.name}',
                matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                  i.summaryNotes.isNotEmpty
                      ? i.summaryNotes
                      : (i.description.isEmpty ? i.title : i.description),
                  query: rawQ,
                ),
                route: GlobalSearchEntityType.learningItem.route,
                updatedAtUtc: i.lifecycle.updatedAtUtc,
                anchorDate: d,
                isArchived: i.lifecycle.archivedAtUtc != null,
                isDeleted: i.lifecycle.deletedAtUtc != null,
                relevanceScore: score,
              ),
            );
          }
        }
      }
      if (_wantsType(criteria, GlobalSearchEntityType.learningResource) &&
          !criteria.includeDeleted) {
        final itemById = {for (final i in items) i.id: i};
        final resources = await learning.listAllLearningResources();
        for (final r in resources) {
          final parent = itemById[r.learningItemId];
          if (parent == null) continue;
          final d = _utcToLocalDate(r.createdAtUtc);
          if (!_inDateBounds(d, criteria)) continue;
          final score = _scoreTextMatch(
            queryLower: qLower,
            title: r.title,
            secondary: '${r.urlOrPath} ${r.notes} ${parent.title}',
          );
          if (score > 0) {
            allHits.add(
              GlobalSearchResult(
                id: r.id,
                entityType: GlobalSearchEntityType.learningResource,
                title: r.title,
                subtitle: '${r.resourceType.name} • ${parent.title}',
                matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                  r.notes.isEmpty ? r.urlOrPath : r.notes,
                  query: rawQ,
                ),
                route: GlobalSearchEntityType.learningResource.route,
                updatedAtUtc: r.createdAtUtc,
                anchorDate: d,
                relevanceScore: score,
              ),
            );
          }
        }
      }
    }

    // 3b. Flashcard Decks & Cards
    if (flashcards != null &&
        _wantsType(criteria, GlobalSearchEntityType.flashcardDeck)) {
      final decks = await flashcards!.listDecks(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      final cards = await flashcards!.listCards(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      final cardsByDeck = <String, List<String>>{};
      for (final c in cards) {
        cardsByDeck
            .putIfAbsent(c.deckId, () => [])
            .add('${c.frontMarkdown} ${c.backMarkdown}');
      }
      for (final deck in decks) {
        final d = _utcToLocalDate(deck.lifecycle.updatedAtUtc);
        if (!_inDateBounds(d, criteria)) continue;
        final cardSnippet = (cardsByDeck[deck.id] ?? const <String>[]).join(
          ' ',
        );
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: deck.title,
          secondary: '${deck.description} ${deck.category} $cardSnippet',
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: deck.id,
              entityType: GlobalSearchEntityType.flashcardDeck,
              title: deck.title,
              subtitle:
                  'Flashcard Deck${deck.category.isEmpty ? "" : " • ${deck.category}"}',
              matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                deck.description.isEmpty ? cardSnippet : deck.description,
                query: rawQ,
              ),
              route: GlobalSearchEntityType.flashcardDeck.route,
              updatedAtUtc: deck.lifecycle.updatedAtUtc,
              anchorDate: d,
              isArchived: deck.lifecycle.archivedAtUtc != null,
              isDeleted: deck.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    // 4. Goals, Milestones, Projects & Tasks/Subtasks
    if (_wantsType(criteria, GlobalSearchEntityType.goal)) {
      final goals = await planning.listGoals(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      for (final g in goals) {
        if (g.isTemplate) continue;
        final anchor =
            g.targetDate ?? _utcToLocalDate(g.lifecycle.updatedAtUtc);
        if (!_inDateBounds(anchor, criteria)) continue;
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: g.title,
          secondary: '${g.description} ${g.notes} ${g.status.name}',
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: g.id,
              entityType: GlobalSearchEntityType.goal,
              title: g.title,
              subtitle: 'Goal (${g.horizon.name}) • ${g.status.name}',
              matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                g.description.isEmpty ? g.notes : g.description,
                query: rawQ,
              ),
              route: GlobalSearchEntityType.goal.route,
              updatedAtUtc: g.lifecycle.updatedAtUtc,
              anchorDate: anchor,
              isArchived: g.lifecycle.archivedAtUtc != null,
              isDeleted: g.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    if (_wantsType(criteria, GlobalSearchEntityType.milestone)) {
      final milestones = await planning.listAllMilestones(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      for (final m in milestones) {
        final anchor =
            m.targetDate ?? _utcToLocalDate(m.lifecycle.updatedAtUtc);
        if (!_inDateBounds(anchor, criteria)) continue;
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: m.title,
          secondary: '${m.description} ${m.notes}',
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: m.id,
              entityType: GlobalSearchEntityType.milestone,
              title: m.title,
              subtitle: m.isCompleted
                  ? 'Milestone • Completed'
                  : 'Milestone • Open',
              matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                m.description.isEmpty ? m.title : m.description,
                query: rawQ,
              ),
              route: GlobalSearchEntityType.milestone.route,
              updatedAtUtc: m.lifecycle.updatedAtUtc,
              anchorDate: anchor,
              isArchived: m.lifecycle.archivedAtUtc != null,
              isDeleted: m.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    if (_wantsType(criteria, GlobalSearchEntityType.project)) {
      final projects = await planning.listProjects(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      for (final p in projects) {
        final anchor =
            p.deadlineDate ?? _utcToLocalDate(p.lifecycle.updatedAtUtc);
        if (!_inDateBounds(anchor, criteria)) continue;
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: p.title,
          secondary: '${p.description} ${p.notes} ${p.status.name}',
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: p.id,
              entityType: GlobalSearchEntityType.project,
              title: p.title,
              subtitle: 'Project • ${p.status.name}',
              matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                p.description.isEmpty ? p.notes : p.description,
                query: rawQ,
              ),
              route: GlobalSearchEntityType.project.route,
              updatedAtUtc: p.lifecycle.updatedAtUtc,
              anchorDate: anchor,
              isArchived: p.lifecycle.archivedAtUtc != null,
              isDeleted: p.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    if (_wantsType(criteria, GlobalSearchEntityType.task)) {
      final tasks = await planning.listTasks(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      final taskTags = await planning.listAllTaskTagIds();
      for (final t in tasks) {
        final anchor =
            t.scheduledDate ?? _utcToLocalDate(t.lifecycle.updatedAtUtc);
        if (!_inDateBounds(anchor, criteria)) continue;
        final tNames = [
          for (final tid in taskTags[t.id] ?? const <String>[])
            if (tagById.containsKey(tid)) tagById[tid]!,
        ];
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: t.title,
          secondary: '${t.description} ${t.notes} ${t.status.name}',
          tagLabels: tNames,
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: t.id,
              entityType: GlobalSearchEntityType.task,
              title: t.title,
              subtitle:
                  '${t.parentTaskId != null ? "Subtask" : "Task"} • ${t.status.name} (${t.priority.name})',
              matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                t.description.isEmpty ? t.notes : t.description,
                query: rawQ,
              ),
              route: GlobalSearchEntityType.task.route,
              updatedAtUtc: t.lifecycle.updatedAtUtc,
              anchorDate: anchor,
              tags: tNames,
              isArchived: t.lifecycle.archivedAtUtc != null,
              isDeleted: t.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    // 5. Calendar Events & Reminders
    if (_wantsType(criteria, GlobalSearchEntityType.calendarEvent)) {
      final events = await calendarRepo.listCalendarEvents(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      for (final e in events) {
        if (!_inDateBounds(e.startDate, criteria)) continue;
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: e.title,
          secondary: '${e.description} ${e.timeSemantics.name}',
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: e.id,
              entityType: GlobalSearchEntityType.calendarEvent,
              title: e.title,
              subtitle:
                  'Calendar Event (${e.startDate.toIsoDate()}) • ${e.status.name}',
              matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                e.description.isEmpty ? e.title : e.description,
                query: rawQ,
              ),
              route: GlobalSearchEntityType.calendarEvent.route,
              updatedAtUtc: e.lifecycle.updatedAtUtc,
              anchorDate: e.startDate,
              isArchived: e.lifecycle.archivedAtUtc != null,
              isDeleted: e.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    if (_wantsType(criteria, GlobalSearchEntityType.reminder)) {
      final rems = await calendarRepo.listReminders(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      for (final r in rems) {
        final anchor = _utcToLocalDate(r.effectiveDeliveryUtc);
        if (!_inDateBounds(anchor, criteria)) continue;
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: r.title,
          secondary: '${r.category} ${r.deliveryStatus.name}',
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: r.id,
              entityType: GlobalSearchEntityType.reminder,
              title: r.title,
              subtitle: 'Reminder (${r.deliveryStatus.name}) • ${r.category}',
              matchedExcerpt:
                  '${r.title} • ${anchor.toIsoDate()} (${r.deliveryStatus.name})',
              route: GlobalSearchEntityType.reminder.route,
              updatedAtUtc: r.lifecycle.updatedAtUtc,
              anchorDate: anchor,
              isArchived: r.lifecycle.archivedAtUtc != null,
              isDeleted: r.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    // 6. Focus Sessions & Routines
    if (_wantsType(criteria, GlobalSearchEntityType.focusSession)) {
      final sessions = await focusRepo.listAllFocusSessions(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      for (final f in sessions) {
        final anchor = _utcToLocalDate(f.lifecycle.updatedAtUtc);
        if (!_inDateBounds(anchor, criteria)) continue;
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: f.title,
          secondary: '${f.notes} ${f.status.name}',
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: f.id,
              entityType: GlobalSearchEntityType.focusSession,
              title: f.title,
              subtitle:
                  'Focus Session • ${f.verifiedActiveDuration.inMinutes}m verified (${f.status.name})',
              matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                f.notes.isEmpty ? f.title : f.notes,
                query: rawQ,
              ),
              route: GlobalSearchEntityType.focusSession.route,
              updatedAtUtc: f.lifecycle.updatedAtUtc,
              anchorDate: anchor,
              isArchived: f.lifecycle.archivedAtUtc != null,
              isDeleted: f.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    if (_wantsType(criteria, GlobalSearchEntityType.routine)) {
      final routines = await routineRepo.listRoutineTemplates(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      for (final r in routines) {
        final anchor = _utcToLocalDate(r.lifecycle.updatedAtUtc);
        if (!_inDateBounds(anchor, criteria)) continue;
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: r.title,
          secondary:
              '${r.description} ${r.steps.map((s) => s.title).join(' ')}',
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: r.id,
              entityType: GlobalSearchEntityType.routine,
              title: r.title,
              subtitle: 'Routine • ${r.steps.length} step(s)',
              matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                r.description.isEmpty ? r.title : r.description,
                query: rawQ,
              ),
              route: GlobalSearchEntityType.routine.route,
              updatedAtUtc: r.lifecycle.updatedAtUtc,
              anchorDate: anchor,
              isArchived: r.lifecycle.archivedAtUtc != null,
              isDeleted: r.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    // 7. Notes & Daily Journal (FTS5 indexed search + privacy/trash isolation)
    if (_wantsType(criteria, GlobalSearchEntityType.note) ||
        _wantsType(criteria, GlobalSearchEntityType.journalEntry)) {
      final ftsIds = (rawQ.isNotEmpty && !criteria.includeDeleted)
          ? (await notesRepo.searchNoteIds(rawQ, limit: 200)).toSet()
          : const <String>{};
      final notes = await notesRepo.listNotes(
        includeArchived: criteria.includeArchived,
        includeDeleted: criteria.includeDeleted,
      );
      final noteTagMap = await notesRepo.listAllNoteTagIds();

      for (final n in notes) {
        if (n.isTemplate) continue;
        final kind = n.isJournalEntry
            ? GlobalSearchEntityType.journalEntry
            : GlobalSearchEntityType.note;
        if (!_wantsType(criteria, kind)) continue;
        final anchor = n.isJournalEntry
            ? (n.journalDate ?? _utcToLocalDate(n.lifecycle.updatedAtUtc))
            : _utcToLocalDate(n.lifecycle.updatedAtUtc);
        if (!_inDateBounds(anchor, criteria)) continue;

        final tNames = [
          for (final tid in noteTagMap[n.id] ?? const <String>[])
            if (tagById.containsKey(tid)) tagById[tid]!,
        ];
        final score = _scoreTextMatch(
          queryLower: qLower,
          title: n.title,
          secondary: '${n.body} ${n.moodTag ?? ''}',
          tagLabels: tNames,
          ftsMatched: ftsIds.contains(n.id),
        );
        if (score > 0) {
          allHits.add(
            GlobalSearchResult(
              id: n.id,
              entityType: kind,
              title: n.title,
              subtitle: n.isJournalEntry
                  ? 'Journal (${anchor.toIsoDate()})'
                  : (n.isPinned ? 'Pinned Note' : 'Note'),
              matchedExcerpt: NoteRichContentCodec.extractExcerpt(
                n.body,
                query: rawQ,
              ),
              route: kind.route,
              updatedAtUtc: n.lifecycle.updatedAtUtc,
              anchorDate: anchor,
              tags: tNames,
              isArchived: n.lifecycle.archivedAtUtc != null,
              isDeleted: n.lifecycle.deletedAtUtc != null,
              relevanceScore: score,
            ),
          );
        }
      }
    }

    // Sort cleanly
    allHits.sort((a, b) {
      return switch (criteria.sortOrder) {
        GlobalSearchSortOrder.relevance => () {
          final cmp = b.relevanceScore.compareTo(a.relevanceScore);
          return cmp != 0 ? cmp : b.updatedAtUtc.compareTo(a.updatedAtUtc);
        }(),
        GlobalSearchSortOrder.updatedDesc => b.updatedAtUtc.compareTo(
          a.updatedAtUtc,
        ),
        GlobalSearchSortOrder.titleAsc => a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        ),
      };
    });

    final groupedCounts = SplayTreeMap<GlobalSearchEntityType, int>(
      (a, b) => a.index.compareTo(b.index),
    );
    for (final h in allHits) {
      groupedCounts[h.entityType] = (groupedCounts[h.entityType] ?? 0) + 1;
    }

    final start = criteria.offset.clamp(0, allHits.length);
    final end = (start + criteria.limit).clamp(start, allHits.length);
    return GlobalSearchPage(
      items: allHits.sublist(start, end),
      totalCount: allHits.length,
      hasMore: end < allHits.length,
      groupedCounts: groupedCounts,
    );
  }
}
