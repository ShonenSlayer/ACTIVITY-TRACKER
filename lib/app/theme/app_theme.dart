import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Builds consistent Light, Dark, and High-Contrast Material themes from tokens.
abstract final class AppThemeFactory {
  static ThemeData build({
    required Brightness brightness,
    required AppAccentPreset accent,
    required AppDensityMode density,
    bool highContrast = false,
    bool reduceMotion = false,
  }) {
    final isDark = brightness == Brightness.dark;
    final semantic = highContrast
        ? (isDark
              ? AppSemanticColors.highContrastDark
              : AppSemanticColors.highContrast)
        : (isDark ? AppSemanticColors.dark : AppSemanticColors.light);

    final baseScheme = ColorScheme.fromSeed(
      seedColor: accent.seedColor,
      brightness: brightness,
    );

    final colorScheme = highContrast
        ? (isDark
              ? baseScheme.copyWith(
                  primary: const Color(0xFF7CE8E4),
                  onPrimary: const Color(0xFF001413),
                  primaryContainer: const Color(0xFF0F5754),
                  onPrimaryContainer: const Color(0xFFE6FFFE),
                  secondary: const Color(0xFFB3DDF2),
                  onSecondary: const Color(0xFF001722),
                  surface: const Color(0xFF070909),
                  surfaceContainerLowest: const Color(0xFF000000),
                  surfaceContainerLow: const Color(0xFF101414),
                  surfaceContainer: const Color(0xFF171D1C),
                  onSurface: const Color(0xFFFFFFFF),
                  onSurfaceVariant: const Color(0xFFE3ECEA),
                  outline: const Color(0xFFD0DBD9),
                  outlineVariant: const Color(0xFF98A6A3),
                  error: const Color(0xFFFFB4AB),
                  onError: const Color(0xFF3B0004),
                )
              : baseScheme.copyWith(
                  primary: const Color(0xFF0A3D3B),
                  onPrimary: const Color(0xFFFFFFFF),
                  primaryContainer: const Color(0xFF155E5B),
                  onPrimaryContainer: const Color(0xFFFFFFFF),
                  secondary: const Color(0xFF183A4A),
                  onSecondary: const Color(0xFFFFFFFF),
                  surface: const Color(0xFFFFFFFF),
                  surfaceContainerLowest: const Color(0xFFFFFFFF),
                  surfaceContainerLow: const Color(0xFFF3F6F5),
                  surfaceContainer: const Color(0xFFE8EEEC),
                  onSurface: const Color(0xFF0B0E0D),
                  onSurfaceVariant: const Color(0xFF1E2423),
                  outline: const Color(0xFF1F2423),
                  outlineVariant: const Color(0xFF424A48),
                  error: const Color(0xFF8C0009),
                  onError: const Color(0xFFFFFFFF),
                ))
        : (isDark
              ? baseScheme.copyWith(
                  surface: const Color(0xFF121716),
                  surfaceContainerLowest: const Color(0xFF0D1110),
                  surfaceContainerLow: const Color(0xFF181E1D),
                  surfaceContainer: const Color(0xFF1E2625),
                  outline: const Color(0xFF83918E),
                )
              : baseScheme.copyWith(
                  surface: const Color(0xFFF8FAF9),
                  surfaceContainerLowest: const Color(0xFFFFFFFF),
                  surfaceContainerLow: const Color(0xFFF2F5F4),
                  surfaceContainer: const Color(0xFFEBF0EE),
                  outline: const Color(0xFF5D6B68),
                ));

    final visualDensity = switch (density) {
      AppDensityMode.compact => VisualDensity.compact,
      AppDensityMode.comfortable => VisualDensity.standard,
      AppDensityMode.spacious => const VisualDensity(
        horizontal: 1,
        vertical: 1,
      ),
    };

    final pageTransitions = PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _AdaptiveReducedMotionTransitionsBuilder(
          forceReduced: reduceMotion,
          fallback: const ZoomPageTransitionsBuilder(),
        ),
        TargetPlatform.iOS: _AdaptiveReducedMotionTransitionsBuilder(
          forceReduced: reduceMotion,
          fallback: const ZoomPageTransitionsBuilder(),
        ),
        TargetPlatform.windows: _AdaptiveReducedMotionTransitionsBuilder(
          forceReduced: reduceMotion,
          fallback: const ZoomPageTransitionsBuilder(),
        ),
        TargetPlatform.linux: _AdaptiveReducedMotionTransitionsBuilder(
          forceReduced: reduceMotion,
          fallback: const ZoomPageTransitionsBuilder(),
        ),
        TargetPlatform.macOS: _AdaptiveReducedMotionTransitionsBuilder(
          forceReduced: reduceMotion,
          fallback: const ZoomPageTransitionsBuilder(),
        ),
      },
    );

    final focusBorderColor = colorScheme.primary;
    final focusOutline = WidgetStateProperty.resolveWith<BorderSide?>((states) {
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: focusBorderColor, width: 2.5);
      }
      return null;
    });

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      visualDensity: visualDensity,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      scaffoldBackgroundColor: colorScheme.surface,
      pageTransitionsTheme: pageTransitions,
      textTheme: _buildTypography(colorScheme),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: colorScheme.onPrimary, width: 2.5);
            }
            return null;
          }),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          side: WidgetStateProperty.resolveWith<BorderSide>((states) {
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: focusBorderColor, width: 2.5);
            }
            return BorderSide(color: colorScheme.outline);
          }),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          side: focusOutline,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          side: focusOutline,
        ),
      ),
      chipTheme: ChipThemeData(
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: focusBorderColor, width: 2.5);
          }
          return BorderSide(color: colorScheme.outline);
        }),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.cardRadius,
          side: BorderSide(
            color: highContrast ? colorScheme.outline : semantic.borderSubtle,
            width: highContrast ? 1.5 : 1,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: AppElevation.none,
        color: colorScheme.surfaceContainerLowest,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.cardRadius,
          side: BorderSide(
            color: highContrast ? colorScheme.outline : semantic.borderSubtle,
            width: highContrast ? 1.5 : 1,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: AppRadii.controlRadius,
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadii.controlRadius,
          borderSide: BorderSide(
            color: colorScheme.outline,
            width: highContrast ? 1.5 : 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadii.controlRadius,
          borderSide: BorderSide(color: colorScheme.primary, width: 2.5),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: semantic.borderSubtle,
        thickness: highContrast ? 1.5 : 1,
        space: 1,
      ),
      extensions: [semantic],
    );
  }

  static TextTheme _buildTypography(ColorScheme scheme) {
    return TextTheme(
      headlineSmall: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.25,
        color: scheme.onSurface,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.3,
        color: scheme.onSurface,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: scheme.onSurface,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: scheme.onSurface,
      ),
      bodyMedium: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: scheme.onSurface,
      ),
      labelLarge: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        height: 1.25,
        color: scheme.onSurface,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.25,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
}

class _AdaptiveReducedMotionTransitionsBuilder extends PageTransitionsBuilder {
  const _AdaptiveReducedMotionTransitionsBuilder({
    required this.forceReduced,
    required this.fallback,
  });

  final bool forceReduced;
  final PageTransitionsBuilder fallback;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (forceReduced || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return fallback.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
