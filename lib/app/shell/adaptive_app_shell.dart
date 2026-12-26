import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/routing/app_destinations.dart';
import 'package:activity_learning_tracker/app/states/database_unlock_view.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

String _localizedDestinationLabel(AppDestination dest, AppLocalizations? l10n) {
  if (l10n == null) return dest.label;
  return switch (dest) {
    AppDestination.home => l10n.navHome,
    AppDestination.activities => l10n.navActivities,
    AppDestination.learning => l10n.navLearning,
    AppDestination.goals => l10n.navGoals,
    AppDestination.projects => l10n.navProjects,
    AppDestination.calendar => l10n.navCalendar,
    AppDestination.focus => l10n.navFocus,
    AppDestination.notes => l10n.navNotes,
    AppDestination.notifications => l10n.navNotifications,
    AppDestination.analytics => l10n.navAnalytics,
    AppDestination.search => l10n.navSearch,
    AppDestination.settings => l10n.navSettings,
  };
}

/// Adaptive navigation shell for desktop, tablet, mobile, and web/PWA viewports.
class AdaptiveAppShell extends ConsumerStatefulWidget {
  const AdaptiveAppShell({
    required this.navigationShell,
    required this.currentLocation,
    super.key,
  });

  final StatefulNavigationShell navigationShell;
  final String currentLocation;

  @override
  ConsumerState<AdaptiveAppShell> createState() => _AdaptiveAppShellState();
}

class _AdaptiveAppShellState extends ConsumerState<AdaptiveAppShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final FocusScopeNode _workspaceScopeNode = FocusScopeNode(
    debugLabel: 'WorkspaceScope',
  );
  bool _sidebarExpanded = true;
  bool _lastIsDesktop = true;
  String _shellAnnouncement = '';

  @override
  void dispose() {
    _workspaceScopeNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AdaptiveAppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIdx = oldWidget.navigationShell.currentIndex;
    final newIdx = widget.navigationShell.currentIndex;
    if (oldWidget.currentLocation != widget.currentLocation ||
        oldIdx != newIdx) {
      final dest = AppDestination.fromLocation(widget.currentLocation);
      final l10n = AppLocalizations.of(context);
      final label = _localizedDestinationLabel(dest, l10n);
      _shellAnnouncement =
          l10n?.navigatedToAnnouncement(label) ?? 'Navigated to $label';
      if (dest != AppDestination.search) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _workspaceScopeNode.requestFocus();
        });
      }
    }
  }

  void _goToBranch(int index) {
    final dest = AppDestination.values[index];
    final l10n = AppLocalizations.of(context);
    final label = _localizedDestinationLabel(dest, l10n);
    setState(() {
      _shellAnnouncement =
          l10n?.navigatedToAnnouncement(label) ?? 'Navigated to $label';
    });
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
    if (dest != AppDestination.search) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _workspaceScopeNode.requestFocus();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final identity = ref.watch(appIdentityProvider);
    final themeSettings = ref.watch(themeSettingsProvider);
    final storage = ref.watch(storageBootstrapProvider);
    final activeDest = AppDestination.fromLocation(widget.currentLocation);
    final activeIndex = widget.navigationShell.currentIndex;

    final mobileDestinations = AppDestination.values
        .where((d) => d.isPrimaryMobile)
        .toList();
    final mobileSelectedIdx = mobileDestinations.indexOf(activeDest);

    final shellContent = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isDesktop = AppBreakpoints.isDesktop(width);
        final isTablet = AppBreakpoints.isTablet(width);
        _lastIsDesktop = isDesktop;

        final header = _ShellTopBar(
          title: _localizedDestinationLabel(activeDest, l10n),
          showMenuButton: !isDesktop,
          onMenuPressed: () => _scaffoldKey.currentState?.openDrawer(),
          storage: storage,
          onSearchPressed: () {
            _goToBranch(AppDestination.search.index);
            ref.read(searchFocusRequestProvider.notifier).requestFocus();
          },
        );

        final banners = _GlobalStatusBanners(
          storage: storage,
          onExportRecovery: () => context.go('/settings/data'),
          onOpenSettings: () => _goToBranch(AppDestination.settings.index),
        );

        final mainWorkspace = Column(
          children: [
            Semantics(
              container: true,
              liveRegion: true,
              label: _shellAnnouncement,
              child: const SizedBox.shrink(),
            ),
            header,
            const Divider(height: 1),
            banners,
            Expanded(
              child: switch (storage.phase) {
                StorageInitPhase.loading => const AppLoadingView(
                  message: 'Opening local storage...',
                ),
                StorageInitPhase.locked => const DatabaseUnlockView(),
                StorageInitPhase.error => AppErrorView(
                  title: 'Storage Unavailable',
                  message:
                      storage.errorMessage ?? 'Unable to open local database.',
                  onRetry: () =>
                      ref.read(storageBootstrapProvider.notifier).initialize(),
                  secondaryLabel: 'Open Settings',
                  onSecondary: () => _goToBranch(AppDestination.settings.index),
                ),
                StorageInitPhase.idle ||
                StorageInitPhase.ready ||
                StorageInitPhase.unavailable => FocusScope(
                  node: _workspaceScopeNode,
                  child: widget.navigationShell,
                ),
              },
            ),
          ],
        );

        if (isDesktop) {
          return Scaffold(
            key: _scaffoldKey,
            body: SafeArea(
              child: Row(
                children: [
                  _DesktopSidebar(
                    appName: identity.applicationName,
                    shortName: identity.shortName,
                    expanded: _sidebarExpanded,
                    selectedIndex: activeIndex,
                    reduceMotion: themeSettings.reduceMotion,
                    onToggleExpanded: () => setState(() {
                      _sidebarExpanded = !_sidebarExpanded;
                      _shellAnnouncement = _sidebarExpanded
                          ? (l10n?.sidebarExpandedAnnouncement ??
                                'Sidebar expanded')
                          : (l10n?.sidebarCollapsedAnnouncement ??
                                'Sidebar collapsed');
                    }),
                    onSelect: _goToBranch,
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: mainWorkspace),
                ],
              ),
            ),
          );
        }

        if (isTablet) {
          final railDestinations = AppDestination.values.take(7).toList();
          final railIdx = railDestinations.indexOf(activeDest);
          return Scaffold(
            key: _scaffoldKey,
            drawer: _NavigationDrawerSheet(
              appName: identity.applicationName,
              selectedIndex: activeIndex,
              isOffline: storage.isOfflineMode,
              onSelect: (index) {
                Navigator.of(context).pop();
                _goToBranch(index);
              },
            ),
            body: SafeArea(
              child: Row(
                children: [
                  LayoutBuilder(
                    builder: (context, railConstraints) {
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: railConstraints.maxHeight,
                          ),
                          child: IntrinsicHeight(
                            child: NavigationRail(
                              selectedIndex: railIdx >= 0 ? railIdx : null,
                              labelType: NavigationRailLabelType.all,
                              onDestinationSelected: _goToBranch,
                              trailing: Padding(
                                padding: const EdgeInsets.only(
                                  top: AppSpacing.sm,
                                ),
                                child: IconButton(
                                  tooltip:
                                      l10n?.allDestinationsTitle ??
                                      'All destinations',
                                  onPressed: () =>
                                      _scaffoldKey.currentState?.openDrawer(),
                                  icon: const Icon(Icons.apps),
                                ),
                              ),
                              destinations: [
                                for (final d in railDestinations)
                                  NavigationRailDestination(
                                    icon: Icon(d.icon),
                                    selectedIcon: Icon(d.selectedIcon),
                                    label: Text(
                                      _localizedDestinationLabel(d, l10n),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: mainWorkspace),
                ],
              ),
            ),
          );
        }

        // Mobile layout (< 600px).
        return Scaffold(
          key: _scaffoldKey,
          drawer: _NavigationDrawerSheet(
            appName: identity.applicationName,
            selectedIndex: activeIndex,
            isOffline: storage.isOfflineMode,
            onSelect: (index) {
              Navigator.of(context).pop();
              _goToBranch(index);
            },
          ),
          body: SafeArea(child: mainWorkspace),
          bottomNavigationBar: NavigationBar(
            selectedIndex: mobileSelectedIdx >= 0 ? mobileSelectedIdx : 4,
            onDestinationSelected: (idx) {
              if (idx < mobileDestinations.length) {
                _goToBranch(mobileDestinations[idx].index);
              } else {
                _scaffoldKey.currentState?.openDrawer();
              }
            },
            destinations: [
              for (final d in mobileDestinations)
                NavigationDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.selectedIcon),
                  label: _localizedDestinationLabel(d, l10n).split(' ').first,
                ),
              NavigationDestination(
                icon: const Icon(Icons.menu),
                label: l10n?.moreNavLabel ?? 'More',
              ),
            ],
          ),
        );
      },
    );

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
          _goToBranch(AppDestination.search.index);
          ref.read(searchFocusRequestProvider.notifier).requestFocus();
        },
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () {
          _goToBranch(AppDestination.search.index);
          ref.read(searchFocusRequestProvider.notifier).requestFocus();
        },
        const SingleActivator(LogicalKeyboardKey.keyB, alt: true): () {
          if (!_lastIsDesktop) return;
          setState(() {
            _sidebarExpanded = !_sidebarExpanded;
            _shellAnnouncement = _sidebarExpanded
                ? (l10n?.sidebarExpandedAnnouncement ?? 'Sidebar expanded')
                : (l10n?.sidebarCollapsedAnnouncement ?? 'Sidebar collapsed');
          });
        },
        const SingleActivator(LogicalKeyboardKey.digit1, alt: true): () =>
            _goToBranch(0),
        const SingleActivator(LogicalKeyboardKey.digit2, alt: true): () =>
            _goToBranch(1),
        const SingleActivator(LogicalKeyboardKey.digit3, alt: true): () =>
            _goToBranch(2),
        const SingleActivator(LogicalKeyboardKey.digit4, alt: true): () =>
            _goToBranch(3),
        const SingleActivator(LogicalKeyboardKey.digit5, alt: true): () =>
            _goToBranch(4),
        const SingleActivator(LogicalKeyboardKey.digit6, alt: true): () =>
            _goToBranch(5),
        const SingleActivator(LogicalKeyboardKey.digit7, alt: true): () =>
            _goToBranch(6),
        const SingleActivator(LogicalKeyboardKey.digit8, alt: true): () =>
            _goToBranch(7),
        const SingleActivator(LogicalKeyboardKey.digit9, alt: true): () =>
            _goToBranch(8),
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        child: FocusTraversalGroup(child: shellContent),
      ),
    );
  }
}

class _ShellTopBar extends StatelessWidget {
  const _ShellTopBar({
    required this.title,
    required this.showMenuButton,
    required this.onMenuPressed,
    required this.storage,
    required this.onSearchPressed,
  });

  final String title;
  final bool showMenuButton;
  final VoidCallback onMenuPressed;
  final StorageBootstrapState storage;
  final VoidCallback onSearchPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final singleLineTopBar = (constraints.maxWidth / textScale) >= 680;
          final titleWidget = Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge,
              maxLines: singleLineTopBar ? 1 : 2,
              overflow: TextOverflow.ellipsis,
            ),
          );
          final searchButton = IconButton(
            tooltip: l10n?.searchTooltip ?? 'Search (Ctrl+K)',
            onPressed: onSearchPressed,
            icon: const Icon(Icons.search),
          );
          final saveChip = Flexible(
            flex: 0,
            child: AppSaveStatusChip(
              phase: storage.savePhase,
              errorDetail: storage.errorMessage,
            ),
          );

          if (singleLineTopBar) {
            return Row(
              children: [
                if (showMenuButton)
                  IconButton(
                    tooltip: l10n?.openMenuTooltip ?? 'Open navigation menu',
                    onPressed: onMenuPressed,
                    icon: const Icon(Icons.menu),
                  ),
                titleWidget,
                searchButton,
                const SizedBox(width: AppSpacing.xs),
                saveChip,
                const SizedBox(width: AppSpacing.xs),
                AppSyncStatusBadge(isOffline: storage.isOfflineMode),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (showMenuButton)
                    IconButton(
                      tooltip: l10n?.openMenuTooltip ?? 'Open navigation menu',
                      onPressed: onMenuPressed,
                      icon: const Icon(Icons.menu),
                    ),
                  titleWidget,
                  searchButton,
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppSaveStatusChip(
                    phase: storage.savePhase,
                    errorDetail: storage.errorMessage,
                  ),
                  if (constraints.maxWidth >= 420)
                    AppSyncStatusBadge(isOffline: storage.isOfflineMode),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GlobalStatusBanners extends StatelessWidget {
  const _GlobalStatusBanners({
    required this.storage,
    required this.onExportRecovery,
    required this.onOpenSettings,
  });

  final StorageBootstrapState storage;
  final VoidCallback onExportRecovery;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    if (!storage.isDurable) {
      children.add(
        AppNonDurableStorageBanner(
          backendName: storage.backendName,
          onExportRecovery: onExportRecovery,
        ),
      );
    }
    if (storage.isOfflineMode) {
      final l10n = AppLocalizations.of(context);
      children.add(
        AppAdvisoryBanner(
          title: l10n?.localOnlyLabel ?? 'Offline Mode',
          message: l10n?.offlineBannerMessage ?? 'Working locally with on-device storage. Core features remain available offline.',
          tone: AppSemanticTone.info,
          icon: Icons.cloud_off_outlined,
        ),
      );
    }
    if (storage.isPermissionDenied) {
      final l10n = AppLocalizations.of(context);
      children.add(
        AppAdvisoryBanner(
          title: 'Optional Permission Declined',
          message: l10n?.permissionDeniedBannerMessage ?? 'Notifications remain optional; reminders stay queued inside the app.',
          tone: AppSemanticTone.warning,
          icon: Icons.notifications_off_outlined,
          actionLabel: l10n?.openSettingsAction ?? 'Review Settings',
          onAction: onOpenSettings,
        ),
      );
    }
    if (children.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        0,
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.xs),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.appName,
    required this.shortName,
    required this.expanded,
    required this.selectedIndex,
    required this.reduceMotion,
    required this.onToggleExpanded,
    required this.onSelect,
  });

  final String appName;
  final String shortName;
  final bool expanded;
  final int selectedIndex;
  final bool reduceMotion;
  final VoidCallback onToggleExpanded;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final semantic = Theme.of(context).semanticColors;
    final duration = AppMotion.resolve(
      context,
      AppMotion.fast,
      forceReduced: reduceMotion,
    );

    return AnimatedContainer(
      duration: duration,
      width: expanded ? 260 : 80,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showExpanded = expanded && constraints.maxWidth >= 160;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Row(
                    mainAxisAlignment: showExpanded
                        ? MainAxisAlignment.start
                        : MainAxisAlignment.center,
                    children: [
                      if (showExpanded) ...[
                        Icon(
                          Icons.track_changes,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              appName,
                              style: Theme.of(context).textTheme.titleMedium,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      IconButton(
                        tooltip: expanded
                            ? (AppLocalizations.of(context)
                                      ?.sidebarCollapseTooltip ??
                                  'Collapse sidebar (Alt+B)')
                            : (AppLocalizations.of(context)
                                      ?.sidebarExpandTooltip ??
                                  'Expand sidebar (Alt+B)'),
                        onPressed: onToggleExpanded,
                        icon: Icon(
                          expanded
                              ? Icons.navigate_before
                              : Icons.navigate_next,
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(color: semantic.borderSubtle, height: 1),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: AppSpacing.xs,
                    ),
                    itemCount: AppDestination.values.length,
                    itemBuilder: (context, idx) {
                      return _DesktopSidebarItem(
                        destination: AppDestination.values[idx],
                        expanded: showExpanded,
                        selected: idx == selectedIndex,
                        onTap: () => onSelect(idx),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DesktopSidebarItem extends StatefulWidget {
  const _DesktopSidebarItem({
    required this.destination,
    required this.expanded,
    required this.selected,
    required this.onTap,
  });

  final AppDestination destination;
  final bool expanded;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_DesktopSidebarItem> createState() => _DesktopSidebarItemState();
}

class _DesktopSidebarItemState extends State<_DesktopSidebarItem> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final dest = widget.destination;
    final selected = widget.selected;
    final expanded = widget.expanded;
    final scheme = Theme.of(context).colorScheme;
    final labelText = _localizedDestinationLabel(
      dest,
      AppLocalizations.of(context),
    );
    final semanticLabel = dest.shortcutHint.isEmpty
        ? labelText
        : '$labelText, ${dest.shortcutHint}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: MergeSemantics(
        child: Semantics(
          selected: selected,
          label: semanticLabel,
          child: Tooltip(
            message: expanded
                ? (dest.shortcutHint.isEmpty
                      ? labelText
                      : '$labelText (${dest.shortcutHint})')
                : labelText,
            excludeFromSemantics: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: AppRadii.controlRadius,
                border: Border.all(
                  color: _isFocused
                      ? (selected ? scheme.onPrimaryContainer : scheme.primary)
                      : Colors.transparent,
                  width: 2.5,
                ),
              ),
              child: Material(
                color: selected ? scheme.primaryContainer : Colors.transparent,
                borderRadius: AppRadii.controlRadius,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.onTap,
                  onFocusChange: (focused) =>
                      setState(() => _isFocused = focused),
                  borderRadius: AppRadii.controlRadius,
                  child: ExcludeSemantics(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        child: Row(
                          mainAxisAlignment: expanded
                              ? MainAxisAlignment.start
                              : MainAxisAlignment.center,
                          children: [
                            Icon(
                              selected ? dest.selectedIcon : dest.icon,
                              color: selected
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurfaceVariant,
                            ),
                            if (expanded) ...[
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  labelText,
                                  maxLines: 2,
                                  softWrap: true,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight: selected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        color: selected
                                            ? scheme.onPrimaryContainer
                                            : scheme.onSurface,
                                      ),
                                ),
                              ),
                              if (dest.shortcutHint.isNotEmpty) ...[
                                const SizedBox(width: AppSpacing.xxs),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: Text(
                                      dest.shortcutHint,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            color: selected
                                                ? scheme.onPrimaryContainer
                                                : scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavigationDrawerSheet extends StatelessWidget {
  const _NavigationDrawerSheet({
    required this.appName,
    required this.selectedIndex,
    required this.isOffline,
    required this.onSelect,
  });

  final String appName;
  final int selectedIndex;
  final bool isOffline;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      appName,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  AppSyncStatusBadge(isOffline: isOffline),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (var idx = 0; idx < AppDestination.values.length; idx++)
                      ListTile(
                        selected: idx == selectedIndex,
                        leading: Icon(
                          idx == selectedIndex
                              ? AppDestination.values[idx].selectedIcon
                              : AppDestination.values[idx].icon,
                        ),
                        title: Text(
                          _localizedDestinationLabel(
                            AppDestination.values[idx],
                            l10n,
                          ),
                        ),
                        onTap: () => onSelect(idx),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
