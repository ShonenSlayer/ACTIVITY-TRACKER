import 'package:material_ui/material_ui.dart';

/// All 12 planned top-level application destinations.
enum AppDestination {
  home(
    path: '/home',
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
    isPrimaryMobile: true,
    shortcutHint: 'Alt+1',
  ),
  activities(
    path: '/activities',
    label: 'Activities & Habits',
    icon: Icons.check_circle_outline,
    selectedIcon: Icons.check_circle,
    isPrimaryMobile: true,
    shortcutHint: 'Alt+2',
  ),
  learning(
    path: '/learning',
    label: 'Learning',
    icon: Icons.menu_book_outlined,
    selectedIcon: Icons.menu_book,
    isPrimaryMobile: true,
    shortcutHint: 'Alt+3',
  ),
  goals(
    path: '/goals',
    label: 'Goals',
    icon: Icons.flag_outlined,
    selectedIcon: Icons.flag,
    isPrimaryMobile: false,
    shortcutHint: 'Alt+4',
  ),
  projects(
    path: '/projects',
    label: 'Projects & Tasks',
    icon: Icons.view_kanban_outlined,
    selectedIcon: Icons.view_kanban,
    isPrimaryMobile: false,
    shortcutHint: 'Alt+5',
  ),
  calendar(
    path: '/calendar',
    label: 'Calendar',
    icon: Icons.calendar_today_outlined,
    selectedIcon: Icons.calendar_today,
    isPrimaryMobile: false,
    shortcutHint: 'Alt+6',
  ),
  focus(
    path: '/focus',
    label: 'Focus',
    icon: Icons.timer_outlined,
    selectedIcon: Icons.timer,
    isPrimaryMobile: true,
    shortcutHint: 'Alt+7',
  ),
  notes(
    path: '/notes',
    label: 'Notes & Journal',
    icon: Icons.note_alt_outlined,
    selectedIcon: Icons.note_alt,
    isPrimaryMobile: false,
    shortcutHint: 'Alt+8',
  ),
  notifications(
    path: '/notifications',
    label: 'Notifications',
    icon: Icons.notifications_outlined,
    selectedIcon: Icons.notifications,
    isPrimaryMobile: false,
    shortcutHint: 'Alt+9',
  ),
  analytics(
    path: '/analytics',
    label: 'Analytics & Reports',
    icon: Icons.insights_outlined,
    selectedIcon: Icons.insights,
    isPrimaryMobile: false,
    shortcutHint: '',
  ),
  search(
    path: '/search',
    label: 'Search',
    icon: Icons.search_outlined,
    selectedIcon: Icons.search,
    isPrimaryMobile: false,
    shortcutHint: 'Ctrl+K',
  ),
  settings(
    path: '/settings',
    label: 'Settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
    isPrimaryMobile: false,
    shortcutHint: '',
  );

  const AppDestination({
    required this.path,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.isPrimaryMobile,
    required this.shortcutHint,
  });

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool isPrimaryMobile;
  final String shortcutHint;

  static AppDestination fromLocation(String location) {
    for (final dest in AppDestination.values) {
      if (location.startsWith(dest.path)) {
        return dest;
      }
    }
    return AppDestination.home;
  }
}
