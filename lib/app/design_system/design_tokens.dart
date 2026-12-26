import 'package:material_ui/material_ui.dart';

/// Supported application theme modes including high-contrast accessibility.
enum AppThemePreference { system, light, dark, highContrast }

/// Supported UI language & layout-direction presets (`REQ-NFR-09`).
enum AppLocalePreference {
  system(code: 'system'),
  en(code: 'en'),
  es(code: 'es'),
  ar(code: 'ar');

  const AppLocalePreference({required this.code});

  final String code;

  Locale? get toLocale => switch (this) {
    AppLocalePreference.system => null,
    AppLocalePreference.en => const Locale('en'),
    AppLocalePreference.es => const Locale('es'),
    AppLocalePreference.ar => const Locale('ar'),
  };

  bool get isRtl => this == AppLocalePreference.ar;

  static AppLocalePreference parse(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    for (final v in values) {
      if (v.code == clean || v.name.toLowerCase() == clean) {
        return v;
      }
    }
    return AppLocalePreference.system;
  }
}

/// UI density presets controlling padding, gaps, and list cadence.
enum AppDensityMode {
  compact(scale: 0.78, minTouchTarget: 44),
  comfortable(scale: 1.0, minTouchTarget: 48),
  spacious(scale: 1.24, minTouchTarget: 52);

  const AppDensityMode({required this.scale, required this.minTouchTarget});

  final double scale;
  final double minTouchTarget;
}

/// Curated calm accent presets avoiding garish gradients.
enum AppAccentPreset {
  tealSlate(label: 'Teal Slate', seedColor: Color(0xFF1F6E6C)),
  indigoInk(label: 'Indigo Ink', seedColor: Color(0xFF334E88)),
  forestSage(label: 'Forest Sage', seedColor: Color(0xFF2D6A4F)),
  amberOchre(label: 'Amber Ochre', seedColor: Color(0xFF8C5A1B));

  const AppAccentPreset({required this.label, required this.seedColor});

  final String label;
  final Color seedColor;
}

/// Layout width breakpoints for adaptive desktop, tablet, and mobile shells.
abstract final class AppBreakpoints {
  static const double mobileMax = 599;
  static const double tabletMax = 1023;
  static const double desktopMin = 1024;
  static const double maxContentWidth = 1240;

  static bool isMobile(double width) => width <= mobileMax;
  static bool isTablet(double width) => width > mobileMax && width < desktopMin;
  static bool isDesktop(double width) => width >= desktopMin;
}

/// Spacing scale anchored to a 4px grid and scaled by [AppDensityMode].
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  static double scaled(double base, AppDensityMode density) =>
      (base * density.scale).roundToDouble();
}

/// Consistent corner radius tokens.
abstract final class AppRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;

  static final BorderRadius cardRadius = BorderRadius.circular(md);
  static final BorderRadius controlRadius = BorderRadius.circular(sm);
}

/// Elevation & stroke tokens favoring calm hairline borders over heavy shadows.
abstract final class AppElevation {
  static const double none = 0;
  static const double subtle = 1;
  static const double raised = 3;
}

/// Consistent icon sizing tokens.
abstract final class AppIconSizes {
  static const double sm = 16;
  static const double md = 20;
  static const double lg = 24;
  static const double emptyState = 40;
}

/// Motion duration helper honoring platform and user reduced-motion preferences.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration normal = Duration(milliseconds: 220);

  static Duration resolve(
    BuildContext context,
    Duration duration, {
    bool forceReduced = false,
  }) {
    if (forceReduced || MediaQuery.disableAnimationsOf(context)) {
      return Duration.zero;
    }
    return duration;
  }
}

/// Semantic color extension ensuring status is communicated clearly in all themes.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.success,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.error,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.info,
    required this.infoContainer,
    required this.onInfoContainer,
    required this.neutral,
    required this.surfaceSubtle,
    required this.borderSubtle,
  });

  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color error;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color info;
  final Color infoContainer;
  final Color onInfoContainer;
  final Color neutral;
  final Color surfaceSubtle;
  final Color borderSubtle;

  static const AppSemanticColors light = AppSemanticColors(
    success: Color(0xFF1B6B46),
    successContainer: Color(0xFFE6F4EC),
    onSuccessContainer: Color(0xFF0E3D26),
    warning: Color(0xFF8A5300),
    warningContainer: Color(0xFFFFF4DE),
    onWarningContainer: Color(0xFF4B2B00),
    error: Color(0xFFB3261E),
    errorContainer: Color(0xFFFCE8E6),
    onErrorContainer: Color(0xFF5C100B),
    info: Color(0xFF1B5E8A),
    infoContainer: Color(0xFFE5F2FA),
    onInfoContainer: Color(0xFF0B3552),
    neutral: Color(0xFF546160),
    surfaceSubtle: Color(0xFFF4F6F5),
    borderSubtle: Color(0xFFDCE2E0),
  );

  static const AppSemanticColors dark = AppSemanticColors(
    success: Color(0xFF6DD49B),
    successContainer: Color(0xFF143826),
    onSuccessContainer: Color(0xFFD6F7E4),
    warning: Color(0xFFF5B851),
    warningContainer: Color(0xFF3E2908),
    onWarningContainer: Color(0xFFFFE7BE),
    error: Color(0xFFF28B82),
    errorContainer: Color(0xFF4C1410),
    onErrorContainer: Color(0xFFFCE2DF),
    info: Color(0xFF7CC2F2),
    infoContainer: Color(0xFF103247),
    onInfoContainer: Color(0xFFD9EFFC),
    neutral: Color(0xFFA2B0AE),
    surfaceSubtle: Color(0xFF1B2120),
    borderSubtle: Color(0xFF2E3836),
  );

  static const AppSemanticColors highContrast = AppSemanticColors(
    success: Color(0xFF0B4D2E),
    successContainer: Color(0xFFD9F7E6),
    onSuccessContainer: Color(0xFF002412),
    warning: Color(0xFF663B00),
    warningContainer: Color(0xFFFFEBB8),
    onWarningContainer: Color(0xFF2B1600),
    error: Color(0xFF8C0009),
    errorContainer: Color(0xFFFFDADC),
    onErrorContainer: Color(0xFF3B0002),
    info: Color(0xFF0A3D62),
    infoContainer: Color(0xFFD6EEFF),
    onInfoContainer: Color(0xFF001C33),
    neutral: Color(0xFF2B3332),
    surfaceSubtle: Color(0xFFFFFFFF),
    borderSubtle: Color(0xFF1F2423),
  );

  static const AppSemanticColors highContrastDark = AppSemanticColors(
    success: Color(0xFF8FF2BA),
    successContainer: Color(0xFF0A3320),
    onSuccessContainer: Color(0xFFE8FFF1),
    warning: Color(0xFFFFD07B),
    warningContainer: Color(0xFF3D2600),
    onWarningContainer: Color(0xFFFFF0C7),
    error: Color(0xFFFFB4AB),
    errorContainer: Color(0xFF4A080D),
    onErrorContainer: Color(0xFFFFE3E5),
    info: Color(0xFF9CD6FF),
    infoContainer: Color(0xFF082942),
    onInfoContainer: Color(0xFFE0F2FF),
    neutral: Color(0xFFE3ECEA),
    surfaceSubtle: Color(0xFF171D1C),
    borderSubtle: Color(0xFFD0DBD9),
  );

  @override
  AppSemanticColors copyWith({
    Color? success,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? error,
    Color? errorContainer,
    Color? onErrorContainer,
    Color? info,
    Color? infoContainer,
    Color? onInfoContainer,
    Color? neutral,
    Color? surfaceSubtle,
    Color? borderSubtle,
  }) {
    return AppSemanticColors(
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      error: error ?? this.error,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      info: info ?? this.info,
      infoContainer: infoContainer ?? this.infoContainer,
      onInfoContainer: onInfoContainer ?? this.onInfoContainer,
      neutral: neutral ?? this.neutral,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      borderSubtle: borderSubtle ?? this.borderSubtle,
    );
  }

  @override
  AppSemanticColors lerp(
    covariant ThemeExtension<AppSemanticColors>? other,
    double t,
  ) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      success: Color.lerp(success, other.success, t) ?? success,
      successContainer:
          Color.lerp(successContainer, other.successContainer, t) ??
          successContainer,
      onSuccessContainer:
          Color.lerp(onSuccessContainer, other.onSuccessContainer, t) ??
          onSuccessContainer,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t) ??
          warningContainer,
      onWarningContainer:
          Color.lerp(onWarningContainer, other.onWarningContainer, t) ??
          onWarningContainer,
      error: Color.lerp(error, other.error, t) ?? error,
      errorContainer:
          Color.lerp(errorContainer, other.errorContainer, t) ?? errorContainer,
      onErrorContainer:
          Color.lerp(onErrorContainer, other.onErrorContainer, t) ??
          onErrorContainer,
      info: Color.lerp(info, other.info, t) ?? info,
      infoContainer:
          Color.lerp(infoContainer, other.infoContainer, t) ?? infoContainer,
      onInfoContainer:
          Color.lerp(onInfoContainer, other.onInfoContainer, t) ??
          onInfoContainer,
      neutral: Color.lerp(neutral, other.neutral, t) ?? neutral,
      surfaceSubtle:
          Color.lerp(surfaceSubtle, other.surfaceSubtle, t) ?? surfaceSubtle,
      borderSubtle:
          Color.lerp(borderSubtle, other.borderSubtle, t) ?? borderSubtle,
    );
  }
}

extension ThemeSemanticExtension on ThemeData {
  AppSemanticColors get semanticColors =>
      extension<AppSemanticColors>() ?? AppSemanticColors.light;
}
