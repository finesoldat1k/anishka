import 'package:flutter/widgets.dart';

const double kMaxContentWidth = 1640;

double pagePadding(double width) {
  if (width >= 1400) return 44;
  if (width >= 900) return 32;
  if (width >= 600) return 24;
  return 16;
}

/// Insets for sliver lists whose header is centered in a constrained box.
double pageGutter(double width, {required double maxWidth}) {
  final contentWidth = width.clamp(0.0, maxWidth);
  return (width - contentWidth) / 2 + pagePadding(contentWidth);
}

bool isCompactWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 760;
