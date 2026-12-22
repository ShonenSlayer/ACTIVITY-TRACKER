/// Configurable application identity so public branding is never hardcoded.
class AppIdentityConfig {
  /// Creates an [AppIdentityConfig].
  const AppIdentityConfig({
    required this.applicationName,
    required this.shortName,
    required this.packageId,
  });

  /// Default provisional identity prior to final brand selection.
  static const AppIdentityConfig defaultConfig = AppIdentityConfig(
    applicationName: 'Activity & Learning Tracker',
    shortName: 'Tracker',
    packageId: 'org.activitylearningtracker.app',
  );

  /// Full display name shown in window titles and about screens.
  final String applicationName;

  /// Compact display name for constrained UI chrome.
  final String shortName;

  /// Canonical application identifier.
  final String packageId;
}
