import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';

const brand = Color(0xFFC8102E);
const ink = Color(0xFF0F172A);
const secondary = Color(0xFF475569);
const background = Color(0xFFF7F8FA);
const border = Color(0xFFDDE3EB);
const tint = Color(0xFFFFF1F3);

class AppSettings extends ChangeNotifier {
  AppSettings(this.preferences)
    : largeText = preferences.getBool('largeText') ?? false,
      highContrast = preferences.getBool('highContrast') ?? false,
      reduceMotion = preferences.getBool('reduceMotion') ?? false;

  final SharedPreferences preferences;
  bool largeText;
  bool highContrast;
  bool reduceMotion;

  Future<void> update(String key, bool value) async {
    final saved = await preferences.setBool(key, value);
    if (!saved) throw StateError('No se pudo guardar la preferencia.');
    switch (key) {
      case 'largeText':
        largeText = value;
      case 'highContrast':
        highContrast = value;
      case 'reduceMotion':
        reduceMotion = value;
    }
    notifyListeners();
  }

  Future<void> reset() async {
    // Update the UI only after every preference write succeeds.
    for (final key in ['largeText', 'highContrast', 'reduceMotion']) {
      if (!await preferences.setBool(key, false)) {
        throw StateError('No se pudo guardar la preferencia.');
      }
    }
    largeText = false;
    highContrast = false;
    reduceMotion = false;
    notifyListeners();
  }

  ThemeData get theme {
    final colors = ColorScheme.fromSeed(seedColor: brand).copyWith(
      primary: highContrast ? ink : brand,
      onPrimary: Colors.white,
      surface: highContrast ? Colors.white : background,
      onSurface: ink,
      onSurfaceVariant: highContrast ? ink : secondary,
      outline: highContrast ? ink : border,
    );
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.outline),
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'PlusJakartaSans',
      colorScheme: colors,
      scaffoldBackgroundColor: colors.surface,
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
        titleLarge: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        bodyMedium: TextStyle(fontSize: 14, height: 1.5),
        bodySmall: TextStyle(fontSize: 12, height: 1.5),
      ).apply(bodyColor: ink, displayColor: ink),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: const TextStyle(
          color: ink,
          fontFamily: 'PlusJakartaSans',
          fontSize: 24,
          fontWeight: FontWeight.w800,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: outline,
        enabledBorder: outline,
        focusedBorder: outline.copyWith(
          borderSide: BorderSide(color: colors.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          backgroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide(color: colors.outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: tint,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 12,
            color: states.contains(WidgetState.selected)
                ? colors.primary
                : colors.onSurfaceVariant,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w400,
          ),
        ),
      ),
      pageTransitionsTheme: reduceMotion
          ? const PageTransitionsTheme(
              builders: {
                TargetPlatform.android: _NoTransitions(),
                TargetPlatform.iOS: _NoTransitions(),
                TargetPlatform.windows: _NoTransitions(),
              },
            )
          : const PageTransitionsTheme(),
    );
  }
}

class _NoTransitions extends PageTransitionsBuilder {
  const _NoTransitions();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

class DesignIcon extends StatelessWidget {
  const DesignIcon(this.asset, {super.key, this.size = 20, this.color});
  final String asset;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/$asset.svg',
    width: size,
    height: size,
    colorFilter: color == null
        ? null
        : ColorFilter.mode(color!, BlendMode.srcIn),
    excludeFromSemantics: true,
  );
}

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'UTP Enfoque',
    child: ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            'assets/icons/home_birretevectoreditable.svg',
            width: 44.72,
            height: 32.68,
          ),
          const SizedBox(width: 5.16),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'UTP',
                style: TextStyle(
                  fontFamily: 'Michroma',
                  fontSize: 7.74,
                  letterSpacing: 1.29,
                  height: 1.44,
                ),
              ),
              Text(
                'Enfoque',
                style: TextStyle(
                  fontSize: 17.2,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    required this.child,
    super.key,
    this.color,
    this.padding = 16,
    this.borderColor,
  });
  final Widget child;
  final Color? color;
  final double padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: color ?? Colors.white,
      border: Border.all(
        color: borderColor ?? Theme.of(context).colorScheme.outline,
      ),
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );
}
