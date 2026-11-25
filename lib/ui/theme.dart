import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../settings/settings.dart';

/// App-specific theme data, reachable through `Theme.of(context)` so every
/// widget rebuilds when the visual style changes.
@immutable
class RestTheme extends ThemeExtension<RestTheme> {
  const RestTheme({required this.style, required this.clockFont, this.translucent = false});

  final UiStyle style;

  /// Let an animated background show through Material panels.
  final bool translucent;

  /// Text style used for big clock numerals.
  final TextStyle clockFont;

  bool get glass => style == UiStyle.glass;

  static RestTheme of(BuildContext context) => Theme.of(context).extension<RestTheme>()!;

  @override
  RestTheme copyWith({UiStyle? style, TextStyle? clockFont, bool? translucent}) => RestTheme(
        style: style ?? this.style,
        clockFont: clockFont ?? this.clockFont,
        translucent: translucent ?? this.translucent,
      );

  @override
  RestTheme lerp(RestTheme? other, double t) => t < 0.5 || other == null ? this : other;
}

/// Builds the dark, OLED-friendly theme for the given style.
ThemeData buildTheme({required ColorScheme scheme, required UiStyle style, bool translucent = false}) {
  final glass = style == UiStyle.glass;
  final colors = glass
      ? scheme.copyWith(
          surface: Colors.black,
          onSurface: Colors.white,
          onSurfaceVariant: Colors.white70,
          outlineVariant: Colors.white24,
        )
      : scheme.copyWith(surface: Colors.black);

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colors,
    scaffoldBackgroundColor: Colors.black,
    splashFactory: InkSparkle.splashFactory,
  );

  final textTheme = glass
      ? GoogleFonts.interTightTextTheme(base.textTheme)
      : GoogleFonts.googleSansFlexTextTheme(base.textTheme);

  final clockFont = glass
      ? GoogleFonts.interTight(fontWeight: FontWeight.w200, color: Colors.white)
      : GoogleFonts.googleSansFlex(fontWeight: FontWeight.w500, color: colors.primary);

  return base.copyWith(
    textTheme: textTheme.apply(
      bodyColor: colors.onSurface,
      displayColor: colors.onSurface,
    ),
    extensions: [RestTheme(style: style, clockFont: clockFont, translucent: translucent)],
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    }),
    switchTheme: glass
        ? SwitchThemeData(
            trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected)
                ? colors.primary.withValues(alpha: 0.85)
                : Colors.white.withValues(alpha: 0.12)),
            trackOutlineColor: WidgetStatePropertyAll(Colors.white.withValues(alpha: 0.25)),
            thumbColor: const WidgetStatePropertyAll(Colors.white),
          )
        : null,
    segmentedButtonTheme: glass
        ? SegmentedButtonThemeData(
            style: ButtonStyle(
              side: WidgetStatePropertyAll(BorderSide(color: Colors.white.withValues(alpha: 0.25))),
              backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected)
                  ? Colors.white.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.04)),
              foregroundColor: const WidgetStatePropertyAll(Colors.white),
            ),
          )
        : null,
    sliderTheme: glass
        ? SliderThemeData(
            activeTrackColor: Colors.white.withValues(alpha: 0.9),
            inactiveTrackColor: Colors.white.withValues(alpha: 0.15),
            thumbColor: Colors.white,
          )
        : null,
  );
}
