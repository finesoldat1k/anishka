import 'package:anishka/data/models/theme_palette.dart';
import 'package:flutter/painting.dart';

/// App-wide CSS theme tokens. Applying a palette updates every page, widget,
/// skeleton, dialog and player control that uses these shared colors.
abstract final class AppColors {
  static ThemePalette _palette = ThemePalette.defaultPalette;

  static ThemePalette get palette => _palette;

  static void activate(ThemePalette palette) => _palette = palette;

  static Color _color(String name) => Color(_palette[name]);

  static Color get background => _color('background');
  static Color get backgroundLift => _color('background-lift');
  static Color get surface => _color('surface');
  static Color get surfaceHigh => _color('surface-high');
  static Color get surfaceSoft => _color('surface-soft');

  /// Neutral emphasis (selected tab, focused control, secondary action).
  static Color get accent => _color('accent');
  static Color get accentBright => _color('accent-bright');
  static Color get accentDeep => _color('accent-deep');
  static Color get accentGlow => _color('accent-glow');

  static Color get text => _color('text');
  static Color get textSoft => _color('text-soft');
  static Color get textMuted => _color('text-muted');
  static Color get textFaint => _color('text-faint');
  static Color get border => _color('border');
  static Color get borderStrong => _color('border-strong');

  static Color get favorite => _color('favorite');
  static Color get planned => _color('planned');
  static Color get watching => _color('watching');
  static Color get completed => _color('completed');
  static Color get trailer => _color('trailer');
  static Color get danger => _color('danger');
  static Color get success => _color('success');
  static Color get gold => _color('gold');
  static Color get info => _color('info');

  static LinearGradient get accentGradient => LinearGradient(
    colors: [surfaceSoft, surfaceHigh],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient get posterGradient => LinearGradient(
    colors: [
      background.withValues(alpha: 0),
      background.withValues(alpha: 0.8),
      background,
    ],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: const [0.35, 0.82, 1],
  );

  static LinearGradient get cardGradient => LinearGradient(
    colors: [surfaceHigh, surface],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
