import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Filter tabs for flexible Learning Center organization.
enum LearningWorkspaceFilter {
  all('All'),
  pathsAndCourses('Paths & Courses'),
  lessonsAndTopics('Lessons & Skills'),
  templates('Templates'),
  archive('Archive'),
  trash('Trash');

  const LearningWorkspaceFilter(this.label);

  final String label;
}

/// Complete detail bundle for one selected [LearningItem].
final class LearningDetailBundle {
  const LearningDetailBundle({
    required this.item,
    required this.childLinks,
    required this.prerequisiteLinks,
    required this.alternativeLinks,
    required this.relatedLinks,
    required this.sessions,
    required this.resources,
    required this.assessments,
    required this.progressSummary,
    this.space,
  });

  final LearningItem item;
  final LearningSpace? space;
  final List<({LearningRelationship link, LearningItem item})> childLinks;
  final List<({LearningRelationship link, LearningItem item})>
  prerequisiteLinks;
  final List<({LearningRelationship link, LearningItem item})> alternativeLinks;
  final List<({LearningRelationship link, LearningItem item})> relatedLinks;
  final List<LearningSession> sessions;
  final List<LearningResource> resources;
  final List<LearningAssessmentRecord> assessments;
  final LearningProgressSummary progressSummary;
}

/// Immutable state for the Learning Center workspace.
final class LearningState {
  const LearningState({
    this.isLoading = false,
    this.errorMessage,
    this.filter = LearningWorkspaceFilter.all,
    this.selectedSpaceId,
    this.standaloneOnlyFilter = false,
    this.searchQuery = '',
    this.spaces = const [],
    this.items = const [],
    this.relationships = const [],
    this.openSessionByItemId = const {},
    this.sessionsByItemId = const {},
    this.reconciliation,
    this.selectedItemId,
    this.selectedDetail,
  });

  final bool isLoading;
  final String? errorMessage;
  final LearningWorkspaceFilter filter;
  final String? selectedSpaceId;
  final bool standaloneOnlyFilter;
  final String searchQuery;
  final List<LearningSpace> spaces;
  final List<LearningItem> items;
  final List<LearningRelationship> relationships;
  final Map<String, LearningSession> openSessionByItemId;
  final Map<String, List<LearningSession>> sessionsByItemId;
  final LearningReconciliationSummary? reconciliation;
  final String? selectedItemId;
  final LearningDetailBundle? selectedDetail;

  LearningState copyWith({
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    LearningWorkspaceFilter? filter,
    String? selectedSpaceId,
    bool clearSelectedSpace = false,
    bool? standaloneOnlyFilter,
    String? searchQuery,
    List<LearningSpace>? spaces,
    List<LearningItem>? items,
    List<LearningRelationship>? relationships,
    Map<String, LearningSession>? openSessionByItemId,
    Map<String, List<LearningSession>>? sessionsByItemId,
    LearningReconciliationSummary? reconciliation,
    String? selectedItemId,
    bool clearSelectedItem = false,
    LearningDetailBundle? selectedDetail,
    bool clearSelectedDetail = false,
  }) {
    return LearningState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      filter: filter ?? this.filter,
      selectedSpaceId: clearSelectedSpace
          ? null
          : (selectedSpaceId ?? this.selectedSpaceId),
      standaloneOnlyFilter: standaloneOnlyFilter ?? this.standaloneOnlyFilter,
      searchQuery: searchQuery ?? this.searchQuery,
      spaces: spaces ?? this.spaces,
      items: items ?? this.items,
      relationships: relationships ?? this.relationships,
      openSessionByItemId: openSessionByItemId ?? this.openSessionByItemId,
      sessionsByItemId: sessionsByItemId ?? this.sessionsByItemId,
      reconciliation: reconciliation ?? this.reconciliation,
      selectedItemId: clearSelectedItem
          ? null
          : (selectedItemId ?? this.selectedItemId),
      selectedDetail: clearSelectedDetail
          ? null
          : (selectedDetail ?? this.selectedDetail),
    );
  }

  List<LearningItem> get visibleItems {
    final q = searchQuery.trim().toLowerCase();
    return items.where((item) {
      final matchesTab = switch (filter) {
        LearningWorkspaceFilter.all =>
          item.lifecycle.deletedAtUtc == null &&
              item.lifecycle.archivedAtUtc == null &&
              !item.isTemplate,
        LearningWorkspaceFilter.pathsAndCourses =>
          item.lifecycle.deletedAtUtc == null &&
              item.lifecycle.archivedAtUtc == null &&
              !item.isTemplate &&
              (item.kind == LearningItemKind.learningPath ||
                  item.kind == LearningItemKind.course ||
                  item.kind == LearningItemKind.subject),
        LearningWorkspaceFilter.lessonsAndTopics =>
          item.lifecycle.deletedAtUtc == null &&
              item.lifecycle.archivedAtUtc == null &&
              !item.isTemplate &&
              (item.kind != LearningItemKind.learningPath &&
                  item.kind != LearningItemKind.course &&
                  item.kind != LearningItemKind.subject),
        LearningWorkspaceFilter.templates =>
          item.lifecycle.deletedAtUtc == null &&
              item.lifecycle.archivedAtUtc == null &&
              item.isTemplate,
        LearningWorkspaceFilter.archive =>
          item.lifecycle.deletedAtUtc == null &&
              item.lifecycle.archivedAtUtc != null,
        LearningWorkspaceFilter.trash => item.lifecycle.deletedAtUtc != null,
      };
      if (!matchesTab) return false;
      if (standaloneOnlyFilter && item.spaceId != null) return false;
      if (!standaloneOnlyFilter &&
          selectedSpaceId != null &&
          item.spaceId != selectedSpaceId) {
        return false;
      }
      if (q.isNotEmpty) {
        final inTitle = item.title.toLowerCase().contains(q);
        final inDesc = item.description.toLowerCase().contains(q);
        final inNotes = item.summaryNotes.toLowerCase().contains(q);
        final inType = item.displayTypeLabel.toLowerCase().contains(q);
        if (!inTitle && !inDesc && !inNotes && !inType) return false;
      }
      return true;
    }).toList();
  }
}

/// Application controller mediating Learning Center UI with [DomainFoundationService].
final class LearningController extends Notifier<LearningState> {
  static const UuidV4Generator _ids = UuidV4Generator();

  @override
  LearningState build() {
    final storageKey = ref.watch(
      storageBootstrapProvider.select((s) => (s.phase, s.database)),
    );
    if (storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null) {
      Future.microtask(reload);
      return const LearningState(isLoading: true);
    }
    return const LearningState();
  }

  ({DriftLearningRepository repo, DomainFoundationService service})?
  _wiredServices() {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return null;
    return (
      repo: DriftLearningRepository(db, _ids),
      service: createDomainFoundationService(db),
    );
  }

  Future<void> reload() async {
    final wired = _wiredServices();
    if (wired == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final spaces = await wired.repo.listLearningSpaces();
      final items = await wired.repo.listLearningItems(
        includeArchived: true,
        includeDeleted: true,
      );
      final relationships = await wired.repo.listRelationships();
      final sessions = await wired.repo.listAllLearningSessions();
      final reconciliation = await wired.service
          .computeLearningReconciliation();

      final openSessionMap = <String, LearningSession>{};
      final sessionsMap = <String, List<LearningSession>>{};
      for (final s in sessions) {
        sessionsMap.putIfAbsent(s.learningItemId, () => []).add(s);
        if (s.status == LearningSessionStatus.active ||
            s.status == LearningSessionStatus.paused) {
          openSessionMap[s.learningItemId] = s;
        }
      }

      LearningDetailBundle? detail;
      final selectedId = state.selectedItemId;
      if (selectedId != null && items.any((i) => i.id == selectedId)) {
        detail = await _loadDetailBundle(
          repo: wired.repo,
          itemId: selectedId,
          allItems: items,
          spaces: spaces,
          allRelationships: relationships,
        );
      }

      state = state.copyWith(
        isLoading: false,
        spaces: spaces,
        items: items,
        relationships: relationships,
        openSessionByItemId: openSessionMap,
        sessionsByItemId: sessionsMap,
        reconciliation: reconciliation,
        selectedDetail: detail,
        clearSelectedItem: selectedId != null && detail == null,
        clearSelectedDetail: detail == null,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  Future<LearningDetailBundle?> _loadDetailBundle({
    required DriftLearningRepository repo,
    required String itemId,
    required List<LearningItem> allItems,
    required List<LearningSpace> spaces,
    required List<LearningRelationship> allRelationships,
  }) async {
    final item = await repo.findLearningItemById(itemId);
    if (item == null) return null;
    final itemById = {for (final i in allItems) i.id: i};
    final space = item.spaceId == null
        ? null
        : spaces.where((s) => s.id == item.spaceId).firstOrNull;
    final sessions = await repo.listSessionsForItem(itemId);
    final resources = await repo.listResourcesForItem(itemId);
    final assessments = await repo.listAssessmentsForItem(itemId);

    final children = <({LearningRelationship link, LearningItem item})>[];
    final prereqs = <({LearningRelationship link, LearningItem item})>[];
    final alternatives = <({LearningRelationship link, LearningItem item})>[];
    final related = <({LearningRelationship link, LearningItem item})>[];

    for (final rel in allRelationships) {
      if (rel.sourceItemId == itemId) {
        final target = itemById[rel.targetItemId];
        if (target == null || target.lifecycle.deletedAtUtc != null) continue;
        switch (rel.kind) {
          case LearningRelationshipKind.contains:
            children.add((link: rel, item: target));
          case LearningRelationshipKind.prerequisite:
            prereqs.add((link: rel, item: target));
          case LearningRelationshipKind.alternative:
            alternatives.add((link: rel, item: target));
          case LearningRelationshipKind.related:
            related.add((link: rel, item: target));
        }
      } else if (rel.targetItemId == itemId &&
          rel.kind == LearningRelationshipKind.related) {
        final src = itemById[rel.sourceItemId];
        if (src != null && src.lifecycle.deletedAtUtc == null) {
          related.add((link: rel, item: src));
        }
      }
    }

    final totalDuration = sessions.fold<Duration>(
      Duration.zero,
      (acc, s) => acc + s.duration,
    );
    final basis = item.masteryEvidenceCount > 0
        ? '${item.masteryEvidenceCount} verified mastery evidence record(s); '
              '${sessions.length} session(s) logged (${totalDuration.inMinutes}m)'
        : 'Study/revision time logged (${totalDuration.inMinutes}m) — 0 verified mastery assessments';

    return LearningDetailBundle(
      item: item,
      space: space,
      childLinks: children,
      prerequisiteLinks: prereqs,
      alternativeLinks: alternatives,
      relatedLinks: related,
      sessions: sessions,
      resources: resources,
      assessments: assessments,
      progressSummary: LearningProgressSummary(
        learningItemId: item.id,
        totalStudyDuration: totalDuration,
        sessionCount: sessions.length,
        masteryEvidenceCount: item.masteryEvidenceCount,
        calculationBasis: basis,
      ),
    );
  }

  void setFilter(LearningWorkspaceFilter filter) =>
      state = state.copyWith(filter: filter);

  void setSpaceFilter({String? spaceId, bool standaloneOnly = false}) =>
      state = state.copyWith(
        selectedSpaceId: spaceId,
        clearSelectedSpace: spaceId == null,
        standaloneOnlyFilter: standaloneOnly,
      );

  void setSearchQuery(String query) =>
      state = state.copyWith(searchQuery: query);

  Future<void> selectItem(String? itemId) async {
    if (itemId == null) {
      state = state.copyWith(
        clearSelectedItem: true,
        clearSelectedDetail: true,
      );
      return;
    }
    final wired = _wiredServices();
    if (wired == null) return;
    final detail = await _loadDetailBundle(
      repo: wired.repo,
      itemId: itemId,
      allItems: state.items,
      spaces: state.spaces,
      allRelationships: state.relationships,
    );
    state = state.copyWith(selectedItemId: itemId, selectedDetail: detail);
  }

  Future<T?> _runPersistedWrite<T>(Future<T> Function() action) async {
    final storageNotifier = ref.read(storageBootstrapProvider.notifier);
    storageNotifier.setSavePhase(PersistenceSavePhase.saving);
    try {
      final result = await action();
      await reload();
      await storageNotifier.refreshMetrics();
      storageNotifier.setSavePhase(PersistenceSavePhase.saved);
      return result;
    } catch (e) {
      storageNotifier.setSavePhase(
        PersistenceSavePhase.failed,
        errorDetail: e.toString(),
      );
      state = state.copyWith(errorMessage: e.toString());
      return null;
    }
  }

  Future<LearningSpace?> createSpace({
    required String title,
    String description = '',
  }) async {
    final wired = _wiredServices();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final space = LearningSpace(
        id: _ids.nextId(),
        title: title,
        description: description,
        lifecycle: LifecycleMetadata.created(DateTime.now().toUtc()),
      );
      await wired.repo.saveLearningSpace(space);
      return space;
    });
  }

  Future<LearningItem?> saveItem({
    required String title,
    required LearningItemKind kind,
    String description = '',
    String summaryNotes = '',
    String? customTypeLabel,
    String? spaceId,
    int? estimatedMinutes,
    bool isOrdered = true,
    bool isTemplate = false,
    String? parentItemId,
    LearningItem? existing,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      final item = existing == null
          ? LearningItem(
              id: _ids.nextId(),
              spaceId: spaceId,
              title: title,
              description: description,
              summaryNotes: summaryNotes,
              kind: kind,
              customTypeLabel: kind == LearningItemKind.custom
                  ? customTypeLabel
                  : null,
              estimatedMinutes: estimatedMinutes,
              isOrdered: isOrdered,
              isTemplate: isTemplate,
              sortOrder: state.items.length,
              lifecycle: LifecycleMetadata.created(nowUtc),
            )
          : existing.copyWith(
              spaceId: spaceId,
              clearSpaceId: spaceId == null,
              title: title,
              description: description,
              summaryNotes: summaryNotes,
              kind: kind,
              customTypeLabel: kind == LearningItemKind.custom
                  ? customTypeLabel
                  : null,
              clearCustomTypeLabel: kind != LearningItemKind.custom,
              estimatedMinutes: estimatedMinutes,
              clearEstimatedMinutes: estimatedMinutes == null,
              isOrdered: isOrdered,
              isTemplate: isTemplate,
              lifecycle: existing.lifecycle.touch(nowUtc),
            );
      await wired.repo.saveLearningItem(item);
      if (existing == null && parentItemId != null) {
        await wired.service.addCycleSafeLearningRelationship(
          sourceItemId: parentItemId,
          targetItemId: item.id,
          kind: LearningRelationshipKind.contains,
          nowUtc: nowUtc,
          sortOrder: state.relationships.length,
        );
      }
      return item;
    });
  }

  Future<LearningItem?> createFromTemplate(
    String templateId, {
    String? titleOverride,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return null;
    return _runPersistedWrite(() {
      return wired.service.instantiateLearningFromTemplate(
        templateId: templateId,
        nowUtc: DateTime.now().toUtc(),
        titleOverride: titleOverride,
      );
    });
  }

  Future<void> setItemStatus(
    LearningItem item,
    LearningCompletionStatus status,
  ) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      final updated = item.copyWith(
        status: status,
        lifecycle: item.lifecycle.touch(DateTime.now().toUtc()),
      );
      await wired.repo.saveLearningItem(updated);
      return updated;
    });
  }

  Future<void> saveSummaryNotes(LearningItem item, String summaryNotes) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      final updated = item.copyWith(
        summaryNotes: summaryNotes,
        lifecycle: item.lifecycle.touch(DateTime.now().toUtc()),
      );
      await wired.repo.saveLearningItem(updated);
      return updated;
    });
  }

  Future<bool> addRelationship({
    required String sourceItemId,
    required String targetItemId,
    required LearningRelationshipKind kind,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return false;
    final res = await _runPersistedWrite(() {
      return wired.service.addCycleSafeLearningRelationship(
        sourceItemId: sourceItemId,
        targetItemId: targetItemId,
        kind: kind,
        nowUtc: DateTime.now().toUtc(),
        sortOrder: state.relationships.length,
      );
    });
    return res != null;
  }

  Future<void> reorderChildRelationship(
    List<({LearningRelationship link, LearningItem item})> children,
    int index,
    int delta,
  ) async {
    final wired = _wiredServices();
    if (wired == null) return;
    final nextIdx = index + delta;
    if (nextIdx < 0 || nextIdx >= children.length) return;
    final ids = children.map((c) => c.link.id).toList();
    final moved = ids.removeAt(index);
    ids.insert(nextIdx, moved);
    await _runPersistedWrite(
      () => wired.service.reorderLearningRelationships(ids),
    );
  }

  Future<void> removeRelationship(String relationshipId) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.repo.removeRelationship(relationshipId),
    );
  }

  Future<void> startSession(String itemId, {required bool isRevision}) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.startLearningSession(
        learningItemId: itemId,
        isRevision: isRevision,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> pauseSession(String sessionId) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.pauseLearningSession(
        sessionId: sessionId,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> resumeSession(String sessionId) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.resumeLearningSession(
        sessionId: sessionId,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> completeSession(String sessionId, {String? notes}) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      final summary = await wired.service.completeLearningSession(
        sessionId: sessionId,
        nowUtc: DateTime.now().toUtc(),
        notesSnapshot: notes,
      );
      await dispatchAutomationTrigger(
        ref,
        triggerType: AutomationTriggerType.learningSessionCompleted,
        triggerEventId: sessionId,
        eventContext: <String, dynamic>{
          'entityType': 'learning_session',
          'entityId': sessionId,
          'status': 'completed',
          'isCompleted': true,
        },
      );
      return summary;
    });
  }

  Future<void> logManualSession({
    required String itemId,
    required int durationMinutes,
    required bool isRevision,
    String notes = '',
  }) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      final now = DateTime.now().toUtc();
      return wired.service.logStudySession(
        session: LearningSession(
          id: _ids.nextId(),
          learningItemId: itemId,
          startedAtUtc: now.subtract(Duration(minutes: durationMinutes)),
          endedAtUtc: now,
          isRevision: isRevision,
          verifiedAssessmentPassed: false,
          notesSnapshot: notes,
        ),
      );
    });
  }

  Future<void> correctSession({
    required String sessionId,
    required int correctedMinutes,
    required String reason,
    required bool isRevision,
    String? notes,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.correctLearningSession(
        sessionId: sessionId,
        correctedMinutes: correctedMinutes,
        reason: reason,
        isRevision: isRevision,
        notesSnapshot: notes,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> recordAssessment({
    required String itemId,
    required String title,
    required bool passed,
    double? scorePercent,
    String evidenceNotes = '',
  }) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      final now = DateTime.now().toUtc();
      return wired.service.recordLearningAssessment(
        assessment: LearningAssessmentRecord(
          id: _ids.nextId(),
          learningItemId: itemId,
          title: title,
          passed: passed,
          scorePercent: scorePercent,
          evidenceNotes: evidenceNotes,
          assessedAtUtc: now,
        ),
        nowUtc: now,
      );
    });
  }

  Future<void> addResource({
    required String itemId,
    required String title,
    required LearningResourceType resourceType,
    required String urlOrPath,
    String notes = '',
  }) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.repo.saveLearningResource(
        LearningResource(
          id: _ids.nextId(),
          learningItemId: itemId,
          title: title,
          resourceType: resourceType,
          urlOrPath: urlOrPath,
          notes: notes,
          createdAtUtc: DateTime.now().toUtc(),
        ),
      );
    });
  }

  Future<void> deleteResource(String resourceId) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.repo.deleteLearningResource(resourceId),
    );
  }

  Future<void> setArchived(String itemId, bool archived) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.setLearningItemLifecycle(
        itemId: itemId,
        archived: archived,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> setTrashed(String itemId, bool trashed) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.setLearningItemLifecycle(
        itemId: itemId,
        trashed: trashed,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> purgePermanently(String itemId) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      await wired.repo.deleteLearningItemPermanently(itemId);
      if (state.selectedItemId == itemId) {
        state = state.copyWith(
          clearSelectedItem: true,
          clearSelectedDetail: true,
        );
      }
    });
  }
}

final learningControllerProvider =
    NotifierProvider<LearningController, LearningState>(LearningController.new);
