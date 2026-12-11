import 'package:flutter/material.dart';

import '../features/telemetry/domain/telemetry.dart';

/// Brand tokens for Greenhouse Pulse: deep leaf green with a sunlight amber
/// accent, a warm heat color for temperature, and a cool water color for
/// humidity.
@immutable
class PulsePalette extends ThemeExtension<PulsePalette> {
  const PulsePalette({
    required this.heroStart,
    required this.heroEnd,
    required this.onHero,
    required this.onHeroMuted,
    required this.accent,
    required this.onAccent,
    required this.heat,
    required this.water,
    required this.ok,
    required this.alert,
  });

  final Color heroStart;
  final Color heroEnd;
  final Color onHero;
  final Color onHeroMuted;
  final Color accent;
  final Color onAccent;
  final Color heat;
  final Color water;
  final Color ok;
  final Color alert;

  static const light = PulsePalette(
    heroStart: Color(0xff1d5a40),
    heroEnd: Color(0xff4f8a3a),
    onHero: Colors.white,
    onHeroMuted: Color(0xffd6ecd9),
    accent: Color(0xfff2b63d),
    onAccent: Color(0xff3a2800),
    heat: Color(0xffc8541f),
    water: Color(0xff2a6fb0),
    ok: Color(0xff2e7d4f),
    alert: Color(0xffc0392b),
  );

  static const dark = PulsePalette(
    heroStart: Color(0xff1f6646),
    heroEnd: Color(0xff4b7d34),
    onHero: Colors.white,
    onHeroMuted: Color(0xffcfe6d2),
    accent: Color(0xffffcb66),
    onAccent: Color(0xff3a2800),
    heat: Color(0xffffa577),
    water: Color(0xff8cc4ff),
    ok: Color(0xff8ad8a5),
    alert: Color(0xffff8a7d),
  );

  LinearGradient get hero => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [heroStart, heroEnd],
  );

  Color metric(Metric metric) => switch (metric) {
    Metric.temperature => heat,
    Metric.humidity => water,
  };

  @override
  PulsePalette copyWith({Color? accent, Color? ok, Color? alert}) =>
      PulsePalette(
        heroStart: heroStart,
        heroEnd: heroEnd,
        onHero: onHero,
        onHeroMuted: onHeroMuted,
        accent: accent ?? this.accent,
        onAccent: onAccent,
        heat: heat,
        water: water,
        ok: ok ?? this.ok,
        alert: alert ?? this.alert,
      );

  @override
  PulsePalette lerp(PulsePalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return PulsePalette(
      heroStart: mix(heroStart, other.heroStart),
      heroEnd: mix(heroEnd, other.heroEnd),
      onHero: mix(onHero, other.onHero),
      onHeroMuted: mix(onHeroMuted, other.onHeroMuted),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      heat: mix(heat, other.heat),
      water: mix(water, other.water),
      ok: mix(ok, other.ok),
      alert: mix(alert, other.alert),
    );
  }
}

extension PulseThemeContext on BuildContext {
  PulsePalette get pulse =>
      Theme.of(this).extension<PulsePalette>() ?? PulsePalette.light;
}

ThemeData buildPulseTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff2e6b4f),
        brightness: brightness,
      ).copyWith(
        surface: light ? const Color(0xfff6f9f2) : const Color(0xff101612),
        surfaceContainerLowest: light ? Colors.white : const Color(0xff0b100d),
        surfaceContainerLow: light
            ? const Color(0xfff0f5eb)
            : const Color(0xff161e19),
        surfaceContainer: light
            ? const Color(0xffeaf1e4)
            : const Color(0xff1b241e),
        surfaceContainerHigh: light
            ? const Color(0xffe3ebdc)
            : const Color(0xff222c25),
        surfaceContainerHighest: light
            ? const Color(0xffdbe5d3)
            : const Color(0xff2b362e),
      );
  final radius = BorderRadius.circular(16);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    brightness: brightness,
  );
  final text = base.textTheme.copyWith(
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
    ),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.3,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
    ),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
    ),
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );
  return base.copyWith(
    scaffoldBackgroundColor: colors.surface,
    textTheme: text,
    extensions: [light ? PulsePalette.light : PulsePalette.dark],
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge?.copyWith(
        color: colors.onSurface,
        fontSize: 22,
        letterSpacing: -0.6,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: border(colors.outlineVariant),
      enabledBorder: border(colors.outlineVariant),
      focusedBorder: border(colors.primary, 2),
      errorBorder: border(colors.error),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: radius),
        side: BorderSide(color: colors.outline),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.labelLarge,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      elevation: 0,
      backgroundColor: colors.surfaceContainerLow,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium?.copyWith(
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w500,
        ),
      ),
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: light
          ? PulsePalette.light.accent
          : PulsePalette.dark.accent,
      textColor: light
          ? PulsePalette.light.onAccent
          : PulsePalette.dark.onAccent,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.labelLarge,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: colors.outlineVariant),
      labelStyle: text.labelLarge,
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded)
            : null,
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colors.primary,
      linearTrackColor: colors.primaryContainer,
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
  );
}
