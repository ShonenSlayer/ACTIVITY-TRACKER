import 'package:activity_learning_tracker/app/routing/app_destinations.dart';
import 'package:activity_learning_tracker/app/shell/adaptive_app_shell.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/features/activities/activities_screen.dart';
import 'package:activity_learning_tracker/features/analytics/analytics_screen.dart';
import 'package:activity_learning_tracker/features/assistant/ai_automation_screen.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_screen.dart';
import 'package:activity_learning_tracker/features/dashboard/dashboard_screen.dart';
import 'package:activity_learning_tracker/features/data_management/data_management_screen.dart';
import 'package:activity_learning_tracker/features/focus/focus_screen.dart';
import 'package:activity_learning_tracker/features/goals/goals_screen.dart';
import 'package:activity_learning_tracker/features/learning/learning_screen.dart';
import 'package:activity_learning_tracker/features/notes/notes_screen.dart';
import 'package:activity_learning_tracker/features/notifications/reminders_center_screen.dart';
import 'package:activity_learning_tracker/features/projects/projects_tasks_screen.dart';
import 'package:activity_learning_tracker/features/search/global_search_screen.dart';
import 'package:activity_learning_tracker/features/settings/settings_shell_screen.dart';
import 'package:activity_learning_tracker/features/settings/support_diagnostics_screen.dart';
import 'package:activity_learning_tracker/features/settings/sync_engine_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Creates the application [GoRouter] preserving branch state across all 12 destinations.
GoRouter createAppRouter({String initialLocation = '/home'}) {
  return GoRouter(
    initialLocation: initialLocation,
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Route Not Found')),
      body: AppErrorView(
        title: 'Unknown Route',
        message: 'No destination matches "${state.uri}".',
        secondaryLabel: 'Return Home',
        onSecondary: () => context.go(AppDestination.home.path),
      ),
    ),
    routes: [
      GoRoute(
        path: '/',
        redirect: (context, state) => AppDestination.home.path,
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AdaptiveAppShell(
            navigationShell: navigationShell,
            currentLocation: state.uri.path,
          );
        },
        branches: [
          for (final dest in AppDestination.values)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: dest.path,
                  pageBuilder: (context, state) => NoTransitionPage<void>(
                    key: state.pageKey,
                    child: _buildDestinationScreen(dest),
                  ),
                  routes: dest == AppDestination.settings
                      ? [
                          GoRoute(
                            path: 'data',
                            pageBuilder: (context, state) =>
                                NoTransitionPage<void>(
                                  key: state.pageKey,
                                  child: const DataManagementScreen(),
                                ),
                          ),
                          GoRoute(
                            path: 'assistant',
                            pageBuilder: (context, state) =>
                                NoTransitionPage<void>(
                                  key: state.pageKey,
                                  child: const AiAutomationScreen(),
                                ),
                          ),
                          GoRoute(
                            path: 'support',
                            pageBuilder: (context, state) =>
                                NoTransitionPage<void>(
                                  key: state.pageKey,
                                  child: const SupportDiagnosticsScreen(),
                                ),
                          ),
                          GoRoute(
                            path: 'sync',
                            pageBuilder: (context, state) =>
                                NoTransitionPage<void>(
                                  key: state.pageKey,
                                  child: const SyncEngineScreen(),
                                ),
                          ),
                        ]
                      : const <RouteBase>[],
                ),
              ],
            ),
        ],
      ),
    ],
  );
}

Widget _buildDestinationScreen(AppDestination dest) {
  switch (dest) {
    case AppDestination.home:
      return const DashboardScreen();
    case AppDestination.settings:
      return const SettingsShellScreen();
    case AppDestination.analytics:
      return const AnalyticsScreen();
    case AppDestination.activities:
      return const ActivitiesScreen();
    case AppDestination.learning:
      return const LearningScreen();
    case AppDestination.goals:
      return const GoalsScreen();
    case AppDestination.projects:
      return const ProjectsTasksScreen();
    case AppDestination.calendar:
      return const CalendarScreen();
    case AppDestination.notifications:
      return const RemindersCenterScreen();
    case AppDestination.focus:
      return const FocusScreen();
    case AppDestination.notes:
      return const NotesScreen();
    case AppDestination.search:
      return const GlobalSearchScreen();
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = createAppRouter();
  ref.onDispose(router.dispose);
  return router;
});
