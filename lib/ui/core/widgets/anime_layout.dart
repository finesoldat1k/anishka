import 'dart:math' as math;

import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Shared geometry for loaded cards and their loading placeholders.
class AnimeCardMetrics {
  AnimeCardMetrics(
    double width, {
    bool dense = false,
    double scale = 1,
    double densityScale = 1,
  }) : titleSize =
           ((dense ? 11.5 : 12.5) +
               (dense ? 0 : 3 * ((width - 180) / 100).clamp(0.0, 1.0))) *
           scale,
       metaSize =
           (11 + (dense ? 0 : 2 * ((width - 180) / 100).clamp(0.0, 1.0))) *
           scale,
       gap = (dense ? 7 : 9) * densityScale;

  factory AnimeCardMetrics.forContext(
    BuildContext context,
    double width, {
    bool dense = false,
  }) {
    final sizing = Theme.of(context).extension<AppSizingTheme>();
    return AnimeCardMetrics(
      width,
      dense: dense,
      scale: sizing?.cardScale ?? 1,
      densityScale: sizing?.densityScale ?? 1,
    );
  }

  final double titleSize;
  final double metaSize;
  final double gap;

  double titleHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(titleSize) * 2.5;

  double metaHeight(BuildContext context) =>
      math.max(12, MediaQuery.textScalerOf(context).scale(metaSize) * 1.55);

  double extent(BuildContext context, double width) =>
      width * 1.5 + gap + titleHeight(context) + 4 + metaHeight(context);
}

class AnimeListMetrics {
  AnimeListMetrics(double width, {this.cardScale = 1, this.densityScale = 1})
    : scale = ((width - 480) / 960).clamp(0.0, 1.0),
      assert(cardScale > 0),
      assert(densityScale > 0);

  final double scale;
  final double cardScale;
  final double densityScale;
  double get posterWidth => (58 + 46 * scale) * cardScale;
  double get titleSize => (13.5 + 5.5 * scale) * cardScale;
  double get metaSize => (11 + 3 * scale) * cardScale;
  double get statusSize => (9.5 + 2 * scale) * cardScale;
  double get padding => (10 + 8 * scale) * densityScale;
  double get gap => (14 + 8 * scale) * densityScale;
  double get spacing => (10 + 4 * scale) * densityScale;
  double get iconSize => (20 + 4 * scale) * cardScale;

  factory AnimeListMetrics.forContext(BuildContext context, double width) {
    final sizing = Theme.of(context).extension<AppSizingTheme>();
    return AnimeListMetrics(
      width,
      cardScale: sizing?.cardScale ?? 1,
      densityScale: sizing?.densityScale ?? 1,
    );
  }

  double extent(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final textHeight =
        (scaler.scale(titleSize) * 1.2).ceilToDouble() * 2 +
        7 +
        (scaler.scale(metaSize) * 1.55).ceilToDouble() +
        8 +
        (scaler.scale(statusSize) * 1.3).ceilToDouble() +
        10;
    return math.max(posterWidth * 1.5, textHeight) + padding * 2 + 2;
  }
}
