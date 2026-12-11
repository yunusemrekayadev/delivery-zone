import 'package:flutter/material.dart';

/// Brand tokens for Delivery Zone: an electric route blue with a signal
/// yellow accent, three distinct zone colors, and enter and exit colors.
@immutable
class FleetPalette extends ThemeExtension<FleetPalette> {
  const FleetPalette({
    required this.heroStart,
    required this.heroEnd,
    required this.onHero,
    required this.onHeroMuted,
    required this.accent,
    required this.onAccent,
    required this.live,
    required this.warning,
    required this.enter,
    required this.exit,
    required this.zones,
  });

  final Color heroStart;
  final Color heroEnd;
  final Color onHero;
  final Color onHeroMuted;
  final Color accent;
  final Color onAccent;
  final Color live;
  final Color warning;
  final Color enter;
  final Color exit;
  final List<Color> zones;

  static const light = FleetPalette(
    heroStart: Color(0xff1b2a6b),
    heroEnd: Color(0xff3555c4),
    onHero: Colors.white,
    onHeroMuted: Color(0xffd3dcf7),
    accent: Color(0xffffd23f),
    onAccent: Color(0xff2e2300),
    live: Color(0xff1f8a55),
    warning: Color(0xffb26b00),
    enter: Color(0xff1f8a55),
    exit: Color(0xffd0522f),
    zones: [Color(0xff3555c4), Color(0xffd0522f), Color(0xff1f8a73)],
  );

  static const dark = FleetPalette(
    heroStart: Color(0xff23357f),
    heroEnd: Color(0xff4364d6),
    onHero: Colors.white,
    onHeroMuted: Color(0xffd3dcf7),
    accent: Color(0xffffdb5c),
    onAccent: Color(0xff2e2300),
    live: Color(0xff7fe0ab),
    warning: Color(0xffffc46b),
    enter: Color(0xff7fe0ab),
    exit: Color(0xffff9c7d),
    zones: [Color(0xff9db3ff), Color(0xffff9c7d), Color(0xff7fdcc8)],
  );

  LinearGradient get hero => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [heroStart, heroEnd],
  );

  Color zone(int index) => zones[index % zones.length];

  @override
  FleetPalette copyWith({Color? accent}) => FleetPalette(
    heroStart: heroStart,
    heroEnd: heroEnd,
    onHero: onHero,
    onHeroMuted: onHeroMuted,
    accent: accent ?? this.accent,
    onAccent: onAccent,
    live: live,
    warning: warning,
    enter: enter,
    exit: exit,
    zones: zones,
  );

  @override
  FleetPalette lerp(FleetPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return FleetPalette(
      heroStart: mix(heroStart, other.heroStart),
      heroEnd: mix(heroEnd, other.heroEnd),
      onHero: mix(onHero, other.onHero),
      onHeroMuted: mix(onHeroMuted, other.onHeroMuted),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      live: mix(live, other.live),
      warning: mix(warning, other.warning),
      enter: mix(enter, other.enter),
      exit: mix(exit, other.exit),
      zones: [
        for (var i = 0; i < zones.length; i++) mix(zones[i], other.zone(i)),
      ],
    );
  }
}

extension FleetThemeContext on BuildContext {
  FleetPalette get fleet =>
      Theme.of(this).extension<FleetPalette>() ?? FleetPalette.light;
}

ThemeData buildFleetTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff2f4bb0),
        brightness: brightness,
      ).copyWith(
        surface: light ? const Color(0xfff6f7fc) : const Color(0xff0f121b),
        surfaceContainerLowest: light ? Colors.white : const Color(0xff0a0c13),
        surfaceContainerLow: light
            ? const Color(0xfff0f2fa)
            : const Color(0xff151925),
        surfaceContainer: light
            ? const Color(0xffeaedf7)
            : const Color(0xff1a1f2c),
        surfaceContainerHigh: light
            ? const Color(0xffe3e7f3)
            : const Color(0xff222836),
        surfaceContainerHighest: light
            ? const Color(0xffdbe0ef)
            : const Color(0xff2b3241),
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
    extensions: [light ? FleetPalette.light : FleetPalette.dark],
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
          ? FleetPalette.light.accent
          : FleetPalette.dark.accent,
      textColor: light
          ? FleetPalette.light.onAccent
          : FleetPalette.dark.onAccent,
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
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: colors.surface,
      indicatorColor: colors.secondaryContainer,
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
