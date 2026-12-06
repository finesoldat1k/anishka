import 'package:flutter/widgets.dart';

const double kMaxContentWidth = 1640;

double pagePadding(double width) {
  if (width >= 1400) return 44;
  if (width >= 900) return 32;
  if (width >= 600) return 24;
  return 16;
}

/// Keeps foreground content inside system gestures while allowing page
/// backgrounds to extend edge-to-edge.
EdgeInsets pageInsets(
  BuildContext context, {
  required double horizontal,
  double top = 0,
  double bottom = 0,
}) {
  final safeArea = MediaQuery.paddingOf(context);
  return EdgeInsets.fromLTRB(
    horizontal + safeArea.left,
    top,
    horizontal + safeArea.right,
    bottom,
  );
}

/// Insets for sliver lists whose header is centered in a constrained box.
double pageGutter(double width, {required double maxWidth}) {
  final contentWidth = width.clamp(0.0, maxWidth);
  return (width - contentWidth) / 2 + pagePadding(contentWidth);
}

bool isCompactWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 760;
