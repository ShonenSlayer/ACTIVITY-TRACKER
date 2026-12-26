import 'dart:async';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/application/services/global_search_service.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_preferences_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final class GlobalSearchState {
  const GlobalSearchState({
    this.isLoading = false,
    this.query = '',
    this.selectedTypes = const {},
    this.fromDate,
    this.toDate,
    this.includeArchived = false,
    this.includeDeleted = false,
    this.sortOrder = GlobalSearchSortOrder.relevance,
    this.groupedByType = true,
    this.items = const [],
    this.totalCount = 0,
    this.hasMore = false,
    this.groupedCounts = const {},
    this.recentSearches = const [],
    this.errorMessage,
  });

  final bool isLoading;
  final String query;
  final Set<GlobalSearchEntityType> selectedTypes;
  final LocalDate? fromDate;
  final LocalDate? toDate;
  final bool includeArchived;
  final bool includeDeleted;
  final GlobalSearchSortOrder sortOrder;
  final bool groupedByType;
  final List<GlobalSearchResult> items;
  final int totalCount;
  final bool hasMore;
  final Map<GlobalSearchEntityType, int> groupedCounts;
  final List<String> recentSearches;
  final String? errorMessage;

  GlobalSearchState copyWith({
    bool? isLoading,
    String? query,
    Set<GlobalSearchEntityType>? selectedTypes,
    LocalDate? fromDate,
    bool clearFromDate = false,
    LocalDate? toDate,
    bool clearToDate = false,
    bool? includeArchived,
    bool? includeDeleted,
    GlobalSearchSortOrder? sortOrder,
    bool? groupedByType,
    List<GlobalSearchResult>? items,
    int? totalCount,
    bool? hasMore,
    Map<GlobalSearchEntityType, int>? groupedCounts,
    List<String>? recentSearches,
    String? errorMessage,
    bool clearError = false,
  }) {
    return GlobalSearchState(
      isLoading: isLoading ?? this.isLoading,
      query: query ?? this.query,
      selectedTypes: selectedTypes ?? this.selectedTypes,
      fromDate: clearFromDate ? null : (fromDate ?? this.fromDate),
      toDate: clearToDate ? null : (toDate ?? this.toDate),
      includeArchived: includeArchived ?? this.includeArchived,
      includeDeleted: includeDeleted ?? this.includeDeleted,
      sortOrder: sortOrder ?? this.sortOrder,
      groupedByType: groupedByType ?? this.groupedByType,
      items: items ?? this.items,
      totalCount: totalCount ?? this.totalCount,
      hasMore: hasMore ?? this.hasMore,
      groupedCounts: groupedCounts ?? this.groupedCounts,
      recentSearches: recentSearches ?? this.recentSearches,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final class GlobalSearchController extends Notifier<GlobalSearchState> {
  static const int pageSize = 30;
  Timer? _debounce;
  int _generation = 0;

  @override
  GlobalSearchState build() {
    ref.onDispose(() {
      _debounce?.cancel();
      _debounce = null;
    });
    final key = ref.watch(
      storageBootstrapProvider.select(
        (s) => (s.phase, s.database, s.analyticsEpoch),
      ),
    );
    if (key.$1 == StorageInitPhase.ready && key.$2 != null) {
      Future.microtask(_initAndSearch);
      return const GlobalSearchState(isLoading: true);
    }
    return const GlobalSearchState();
  }

  Future<void> _initAndSearch() async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    final prefs = await DriftPreferencesRepository(db)
        .loadDashboardPreferences();
    if (!ref.mounted) return;
    if (prefs != null) {
      state = state.copyWith(recentSearches: prefs.recentSearches);
    }
    await executeSearch(resetOffset: true);
  }

  void setQueryDebounced(String raw) {
    _debounce?.cancel();
    state = state.copyWith(query: raw, clearError: true);
    final gen = ++_generation;
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!ref.mounted || gen != _generation) return;
      unawaited(executeSearch(resetOffset: true));
    });
  }

  Future<void> submitQuery(String raw) async {
    _debounce?.cancel();
    final gen = ++_generation;
    final clean = raw.trim();
    state = state.copyWith(query: raw, clearError: true);
    final db = ref.read(storageBootstrapProvider).database;
    if (db != null && clean.isNotEmpty) {
      final recents = await DriftPreferencesRepository(db)
          .recordRecentSearch(clean, nowUtc: DateTime.now().toUtc());
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(recentSearches: recents);
    }
    if (!ref.mounted || gen != _generation) return;
    await executeSearch(resetOffset: true);
  }

  Future<void> clearRecentSearches() async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    await DriftPreferencesRepository(db)
        .clearRecentSearches(nowUtc: DateTime.now().toUtc());
    if (!ref.mounted) return;
    state = state.copyWith(recentSearches: const []);
  }

  Future<void> toggleEntityType(GlobalSearchEntityType type) async {
    final next = Set<GlobalSearchEntityType>.of(state.selectedTypes);
    if (!next.add(type)) {
      next.remove(type);
    }
    state = state.copyWith(selectedTypes: next);
    await executeSearch(resetOffset: true);
  }

  Future<void> clearEntityTypes() async {
    state = state.copyWith(selectedTypes: const {});
    await executeSearch(resetOffset: true);
  }

  Future<void> setDateRange({LocalDate? from, LocalDate? to}) async {
    state = state.copyWith(
      fromDate: from,
      clearFromDate: from == null,
      toDate: to,
      clearToDate: to == null,
    );
    await executeSearch(resetOffset: true);
  }

  Future<void> setIncludeArchived(bool value) async {
    state = state.copyWith(includeArchived: value);
    await executeSearch(resetOffset: true);
  }

  Future<void> setIncludeDeleted(bool value) async {
    state = state.copyWith(includeDeleted: value);
    await executeSearch(resetOffset: true);
  }

  Future<void> setSortOrder(GlobalSearchSortOrder order) async {
    state = state.copyWith(sortOrder: order);
    await executeSearch(resetOffset: true);
  }

  void setGroupedByType(bool grouped) {
    state = state.copyWith(groupedByType: grouped);
  }

  void cancelSearch() {
    _debounce?.cancel();
    _generation++;
    state = state.copyWith(query: '', isLoading: false, clearError: true);
    unawaited(executeSearch(resetOffset: true));
  }

  Future<void> executeSearch({bool resetOffset = true}) async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    final gen = ++_generation;
    final service = createGlobalSearchService(db);
    final offset = resetOffset ? 0 : state.items.length;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final page = await service.search(
        GlobalSearchCriteria(
          query: state.query,
          entityTypes: state.selectedTypes,
          fromDate: state.fromDate,
          toDate: state.toDate,
          includeArchived: state.includeArchived,
          includeDeleted: state.includeDeleted,
          sortOrder: state.sortOrder,
          limit: pageSize,
          offset: offset,
        ),
      );
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        isLoading: false,
        items: resetOffset ? page.items : [...state.items, ...page.items],
        totalCount: page.totalCount,
        hasMore: page.hasMore,
        groupedCounts: page.groupedCounts,
      );
    } catch (e) {
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Search error: $e',
      );
    }
  }
}

final globalSearchControllerProvider =
    NotifierProvider<GlobalSearchController, GlobalSearchState>(
      GlobalSearchController.new,
    );
