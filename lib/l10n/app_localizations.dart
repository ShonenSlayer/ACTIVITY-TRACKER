import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
    Locale('es'),
  ];

  /// Default product title when not overridden by branding config.
  ///
  /// In en, this message translates to:
  /// **'Activity & Learning Tracker'**
  String get appTitle;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navActivities.
  ///
  /// In en, this message translates to:
  /// **'Activities & Habits'**
  String get navActivities;

  /// No description provided for @navLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get navLearning;

  /// No description provided for @navGoals.
  ///
  /// In en, this message translates to:
  /// **'Goals'**
  String get navGoals;

  /// No description provided for @navProjects.
  ///
  /// In en, this message translates to:
  /// **'Projects & Tasks'**
  String get navProjects;

  /// No description provided for @navCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get navCalendar;

  /// No description provided for @navFocus.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get navFocus;

  /// No description provided for @navNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes & Journal'**
  String get navNotes;

  /// No description provided for @navNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get navNotifications;

  /// No description provided for @navAnalytics.
  ///
  /// In en, this message translates to:
  /// **'Analytics & Reports'**
  String get navAnalytics;

  /// No description provided for @navSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get navSearch;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @sidebarCollapseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Collapse sidebar (Alt+B)'**
  String get sidebarCollapseTooltip;

  /// No description provided for @sidebarExpandTooltip.
  ///
  /// In en, this message translates to:
  /// **'Expand sidebar (Alt+B)'**
  String get sidebarExpandTooltip;

  /// No description provided for @sidebarExpandedAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Sidebar expanded'**
  String get sidebarExpandedAnnouncement;

  /// No description provided for @sidebarCollapsedAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Sidebar collapsed'**
  String get sidebarCollapsedAnnouncement;

  /// No description provided for @navigatedToAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Navigated to {destination}'**
  String navigatedToAnnouncement(String destination);

  /// No description provided for @searchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search (Ctrl+K)'**
  String get searchTooltip;

  /// No description provided for @openMenuTooltip.
  ///
  /// In en, this message translates to:
  /// **'Open navigation menu'**
  String get openMenuTooltip;

  /// No description provided for @moreNavLabel.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get moreNavLabel;

  /// No description provided for @allDestinationsTitle.
  ///
  /// In en, this message translates to:
  /// **'All destinations'**
  String get allDestinationsTitle;

  /// No description provided for @offlineBannerMessage.
  ///
  /// In en, this message translates to:
  /// **'Offline mode active. All core workflows remain available locally.'**
  String get offlineBannerMessage;

  /// No description provided for @localOnlyLabel.
  ///
  /// In en, this message translates to:
  /// **'Local-only'**
  String get localOnlyLabel;

  /// No description provided for @nonDurableBannerMessage.
  ///
  /// In en, this message translates to:
  /// **'Browser storage is using IndexedDB without persistent OPFS locking; create regular encrypted backups.'**
  String get nonDurableBannerMessage;

  /// No description provided for @openDataManagementAction.
  ///
  /// In en, this message translates to:
  /// **'Data Management'**
  String get openDataManagementAction;

  /// No description provided for @permissionDeniedBannerMessage.
  ///
  /// In en, this message translates to:
  /// **'A requested permission was denied. Manual fallback options remain available.'**
  String get permissionDeniedBannerMessage;

  /// No description provided for @openSettingsAction.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get openSettingsAction;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings & Diagnostics'**
  String get settingsTitle;

  /// No description provided for @settingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Customize appearance, language, accessibility, security, and inspect local-first storage and support diagnostics.'**
  String get settingsSubtitle;

  /// No description provided for @themeAccessibilityHeader.
  ///
  /// In en, this message translates to:
  /// **'Theme & Accessibility'**
  String get themeAccessibilityHeader;

  /// No description provided for @densityModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Density Mode'**
  String get densityModeLabel;

  /// No description provided for @accentPresetLabel.
  ///
  /// In en, this message translates to:
  /// **'Accent Preset'**
  String get accentPresetLabel;

  /// No description provided for @languageRegionHeader.
  ///
  /// In en, this message translates to:
  /// **'Language & Region'**
  String get languageRegionHeader;

  /// No description provided for @languageRegionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Switch interface language and RTL/LTR layout direction immediately and persist cleanly across restarts.'**
  String get languageRegionSubtitle;

  /// No description provided for @localeSystemLabel.
  ///
  /// In en, this message translates to:
  /// **'System Default'**
  String get localeSystemLabel;

  /// No description provided for @localeEnglishLabel.
  ///
  /// In en, this message translates to:
  /// **'English (LTR)'**
  String get localeEnglishLabel;

  /// No description provided for @localeSpanishLabel.
  ///
  /// In en, this message translates to:
  /// **'Español (LTR)'**
  String get localeSpanishLabel;

  /// No description provided for @localeArabicLabel.
  ///
  /// In en, this message translates to:
  /// **'العربية (RTL)'**
  String get localeArabicLabel;

  /// No description provided for @localePreviewSample.
  ///
  /// In en, this message translates to:
  /// **'Formatted date & count: {dateText} · {count} items'**
  String localePreviewSample(String dateText, int count);

  /// No description provided for @supportCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Help, Feedback & Redacted Diagnostics'**
  String get supportCardTitle;

  /// No description provided for @supportCardDescription.
  ///
  /// In en, this message translates to:
  /// **'Read offline quick-start help, review privacy guarantees, export a path- and key-redacted diagnostic bundle, or report an issue.'**
  String get supportCardDescription;

  /// No description provided for @openSupportAction.
  ///
  /// In en, this message translates to:
  /// **'Open Help & Diagnostics'**
  String get openSupportAction;

  /// No description provided for @supportScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Help, Privacy & Support Diagnostics'**
  String get supportScreenTitle;

  /// No description provided for @supportScreenSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Offline quick-start reference, keyboard shortcuts, license summary, and zero-PII diagnostic export.'**
  String get supportScreenSubtitle;

  /// No description provided for @supportReturnToSettings.
  ///
  /// In en, this message translates to:
  /// **'Back to Settings'**
  String get supportReturnToSettings;

  /// No description provided for @supportQuickStartTitle.
  ///
  /// In en, this message translates to:
  /// **'Offline Quick-Start & Accessibility Shortcuts'**
  String get supportQuickStartTitle;

  /// No description provided for @supportPrivacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy & Data Ownership Guarantees'**
  String get supportPrivacyTitle;

  /// No description provided for @supportDiagnosticsTitle.
  ///
  /// In en, this message translates to:
  /// **'Redacted Support Diagnostics Bundle'**
  String get supportDiagnosticsTitle;

  /// No description provided for @supportGenerateDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Refresh Redacted Diagnostics'**
  String get supportGenerateDiagnostics;

  /// No description provided for @supportCopyDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Copy Bundle JSON'**
  String get supportCopyDiagnostics;

  /// No description provided for @supportSaveDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Save Bundle (.json)'**
  String get supportSaveDiagnostics;

  /// No description provided for @supportFeedbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Feedback & Issue Reporting'**
  String get supportFeedbackTitle;

  /// No description provided for @supportOpenIssuesButton.
  ///
  /// In en, this message translates to:
  /// **'Open GitHub Issues (Safe Confirmation)'**
  String get supportOpenIssuesButton;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en', 'es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
