import 'package:flutter/material.dart';

abstract final class AppSpacing {
  static const double s4 = 4,
      s8 = 8,
      s12 = 12,
      s16 = 16,
      s20 = 20,
      s24 = 24,
      s32 = 32,
      s40 = 40,
      s48 = 48;
}

abstract final class AppColors {
  static const primary = Color(0xFFB91C32), primaryDark = Color(0xFF881527);
  static const accent = primary, critical = primary, urgent = Color(0xFF9A5800);
  static const warning = Color(0xFFF59E0B), normal = Color(0xFF245E8A);
  static const eligible = Color(0xFF16845E), cooldown = Color(0xFF667085);
  static const background = Color(0xFFFFF9F6), surface = Colors.white;
  static const textPrimary = Color(0xFF17212D),
      textSecondary = Color(0xFF667085);
  static const rose = Color(0xFFFCE8EC),
      mint = Color(0xFFE9F7F0),
      border = Color(0xFFE9E6E4);
}

/// Foregrounds for status text and icons on plain or lightly tinted surfaces.
/// The original brand colors remain available for solid backgrounds.
abstract final class AppStatusColors {
  static Color foreground(ColorScheme scheme, Color color) {
    final dark = scheme.brightness == Brightness.dark;
    if (color == AppColors.primary || color == AppColors.primaryDark) {
      return scheme.primary;
    }
    if (color == AppColors.eligible) {
      return dark ? scheme.secondary : const Color(0xFF0C6547);
    }
    if (color == AppColors.urgent || color == AppColors.warning) {
      return dark ? const Color(0xFFFFCD83) : const Color(0xFF825100);
    }
    if (color == AppColors.normal) {
      return dark ? const Color(0xFF9FD3FF) : AppColors.normal;
    }
    if (color == AppColors.cooldown) return scheme.onSurfaceVariant;
    if (color == AppColors.textPrimary) return scheme.onSurface;
    return color;
  }
}

abstract final class AppTheme {
  static ThemeData get lightTheme => _build(Brightness.light);
  static ThemeData get darkTheme => _build(Brightness.dark);
  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: brightness,
        ).copyWith(
          primary: dark ? const Color(0xFFFFA7B4) : AppColors.primary,
          onPrimary: dark ? const Color(0xFF5F0016) : Colors.white,
          primaryContainer: dark ? const Color(0xFF64172A) : AppColors.rose,
          onPrimaryContainer: dark
              ? const Color(0xFFFFD9DF)
              : AppColors.primaryDark,
          secondary: dark ? const Color(0xFF8DD9B8) : AppColors.eligible,
          onSecondary: dark ? const Color(0xFF003827) : Colors.white,
          surface: dark ? const Color(0xFF151B24) : AppColors.surface,
          onSurface: dark ? const Color(0xFFF1F1F3) : AppColors.textPrimary,
          onSurfaceVariant: dark
              ? const Color(0xFFB9C1CE)
              : AppColors.textSecondary,
          outline: dark ? const Color(0xFF929BAD) : const Color(0xFF737E90),
          outlineVariant: dark ? const Color(0xFF363E4B) : AppColors.border,
          error: dark ? const Color(0xFFFFB4AB) : AppColors.primary,
        );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: 'Inter',
    );
    final text = base.textTheme
        .copyWith(
          displaySmall: TextStyle(
            fontSize: 36,
            height: 1.15,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.3,
            color: scheme.onSurface,
          ),
          headlineLarge: TextStyle(
            fontSize: 30,
            height: 1.2,
            fontWeight: FontWeight.w800,
            letterSpacing: -.9,
            color: scheme.onSurface,
          ),
          headlineMedium: TextStyle(
            fontSize: 26,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -.7,
            color: scheme.onSurface,
          ),
          titleLarge: TextStyle(
            fontSize: 21,
            height: 1.3,
            fontWeight: FontWeight.w700,
            letterSpacing: -.4,
            color: scheme.onSurface,
          ),
          titleMedium: TextStyle(
            fontSize: 17,
            height: 1.4,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
          bodyLarge: TextStyle(
            fontSize: 16,
            height: 1.55,
            color: scheme.onSurface,
          ),
          bodyMedium: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: scheme.onSurface,
          ),
          labelLarge: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: .1,
            color: scheme.onSurface,
          ),
        )
        .apply(fontFamily: 'Inter');
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );
    WidgetStateProperty<BorderSide?> focusSide(
      Color color, [
      BorderSide? rest,
    ]) => WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: color, width: 2)
          : rest,
    );
    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: dark
          ? const Color(0xFF0E141D)
          : AppColors.background,
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? const Color(0xFF0E141D) : AppColors.background,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          elevation: 0,
          shape: shape,
          textStyle: text.labelLarge,
        ).copyWith(side: focusSide(scheme.onPrimary)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: shape,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        ).copyWith(side: focusSide(scheme.onPrimary)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              minimumSize: const Size(48, 52),
              shape: shape,
            ).copyWith(
              side: focusSide(
                scheme.primary,
                BorderSide(color: scheme.outline),
              ),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: shape,
        ).copyWith(side: focusSide(scheme.primary)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        height: 76,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: shape,
        backgroundColor: scheme.inverseSurface,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primaryContainer,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: LifePulsePageTransitionsBuilder(),
          TargetPlatform.iOS: LifePulsePageTransitionsBuilder(),
          TargetPlatform.windows: LifePulsePageTransitionsBuilder(),
          TargetPlatform.linux: LifePulsePageTransitionsBuilder(),
          TargetPlatform.macOS: LifePulsePageTransitionsBuilder(),
        },
      ),
    );
  }
}

class LifePulsePageTransitionsBuilder extends PageTransitionsBuilder {
  const LifePulsePageTransitionsBuilder();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, .025),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
