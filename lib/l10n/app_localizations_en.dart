// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Activity & Learning Tracker';

  @override
  String get navHome => 'Home';

  @override
  String get navActivities => 'Activities & Habits';

  @override
  String get navLearning => 'Learning';

  @override
  String get navGoals => 'Goals';

  @override
  String get navProjects => 'Projects & Tasks';

  @override
  String get navCalendar => 'Calendar';

  @override
  String get navFocus => 'Focus';

  @override
  String get navNotes => 'Notes & Journal';

  @override
  String get navNotifications => 'Notifications';

  @override
  String get navAnalytics => 'Analytics & Reports';

  @override
  String get navSearch => 'Search';

  @override
  String get navSettings => 'Settings';

  @override
  String get sidebarCollapseTooltip => 'Collapse sidebar (Alt+B)';

  @override
  String get sidebarExpandTooltip => 'Expand sidebar (Alt+B)';

  @override
  String get sidebarExpandedAnnouncement => 'Sidebar expanded';

  @override
  String get sidebarCollapsedAnnouncement => 'Sidebar collapsed';

  @override
  String navigatedToAnnouncement(String destination) {
    return 'Navigated to $destination';
  }

  @override
  String get searchTooltip => 'Search (Ctrl+K)';

  @override
  String get openMenuTooltip => 'Open navigation menu';

  @override
  String get moreNavLabel => 'More';

  @override
  String get allDestinationsTitle => 'All destinations';

  @override
  String get offlineBannerMessage =>
      'Offline mode active. All core workflows remain available locally.';

  @override
  String get localOnlyLabel => 'Local-only';

  @override
  String get nonDurableBannerMessage =>
      'Browser storage is using IndexedDB without persistent OPFS locking; create regular encrypted backups.';

  @override
  String get openDataManagementAction => 'Data Management';

  @override
  String get permissionDeniedBannerMessage =>
      'A requested permission was denied. Manual fallback options remain available.';

  @override
  String get openSettingsAction => 'Open Settings';

  @override
  String get settingsTitle => 'Settings & Diagnostics';

  @override
  String get settingsSubtitle =>
      'Customize appearance, language, accessibility, security, and inspect local-first storage and support diagnostics.';

  @override
  String get themeAccessibilityHeader => 'Theme & Accessibility';

  @override
  String get densityModeLabel => 'Density Mode';

  @override
  String get accentPresetLabel => 'Accent Preset';

  @override
  String get languageRegionHeader => 'Language & Region';

  @override
  String get languageRegionSubtitle =>
      'Switch interface language and RTL/LTR layout direction immediately and persist cleanly across restarts.';

  @override
  String get localeSystemLabel => 'System Default';

  @override
  String get localeEnglishLabel => 'English (LTR)';

  @override
  String get localeSpanishLabel => 'Español (LTR)';

  @override
  String get localeArabicLabel => 'العربية (RTL)';

  @override
  String localePreviewSample(String dateText, int count) {
    return 'Formatted date & count: $dateText · $count items';
  }

  @override
  String get supportCardTitle => 'Help, Feedback & Redacted Diagnostics';

  @override
  String get supportCardDescription =>
      'Read offline quick-start help, review privacy guarantees, export a path- and key-redacted diagnostic bundle, or report an issue.';

  @override
  String get openSupportAction => 'Open Help & Diagnostics';

  @override
  String get supportScreenTitle => 'Help, Privacy & Support Diagnostics';

  @override
  String get supportScreenSubtitle =>
      'Offline quick-start reference, keyboard shortcuts, license summary, and zero-PII diagnostic export.';

  @override
  String get supportReturnToSettings => 'Back to Settings';

  @override
  String get supportQuickStartTitle =>
      'Offline Quick-Start & Accessibility Shortcuts';

  @override
  String get supportPrivacyTitle => 'Privacy & Data Ownership Guarantees';

  @override
  String get supportDiagnosticsTitle => 'Redacted Support Diagnostics Bundle';

  @override
  String get supportGenerateDiagnostics => 'Refresh Redacted Diagnostics';

  @override
  String get supportCopyDiagnostics => 'Copy Bundle JSON';

  @override
  String get supportSaveDiagnostics => 'Save Bundle (.json)';

  @override
  String get supportFeedbackTitle => 'Feedback & Issue Reporting';

  @override
  String get supportOpenIssuesButton =>
      'Open GitHub Issues (Safe Confirmation)';
}
