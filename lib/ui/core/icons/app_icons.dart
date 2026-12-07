import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.textDirection,
    this.fill,
    this.weight,
    this.grade,
    this.opticalSize,
    this.shadows,
    this.applyTextScaling,
    this.blendMode,
  });

  final IconData? icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final TextDirection? textDirection;
  final double? fill;
  final double? weight;
  final double? grade;
  final double? opticalSize;
  final List<Shadow>? shadows;
  final bool? applyTextScaling;
  final BlendMode? blendMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = theme.extension<AppSizingTheme>()?.iconScale ?? 1;
    final defaultSize = IconTheme.of(context).size ?? 24;
    return Icon(
      icon,
      size: (size ?? defaultSize) * scale,
      color: color,
      semanticLabel: semanticLabel,
      textDirection: textDirection,
      fill: fill,
      weight: weight,
      grade: grade,
      opticalSize: opticalSize,
      shadows: shadows,
      applyTextScaling: applyTextScaling,
      blendMode: blendMode,
    );
  }
}

/// Phosphor icon set (regular weight), bundled with the app.
///
/// Material icons were only ever placeholders in anishka. Phosphor's rounded,
/// friendly geometry matches the Unbounded + Onest typography much better and
/// keeps the interface consistent on every platform.
abstract final class AppIcons {
  static const _family = 'Phosphor';

  static const arrowLeft = IconData(0xe058, fontFamily: _family);
  static const arrowRight = IconData(0xe06c, fontFamily: _family);
  static const arrowClockwise = IconData(0xe036, fontFamily: _family);
  static const arrowCounterClockwise = IconData(0xe038, fontFamily: _family);
  static const arrowSquareOut = IconData(0xe5de, fontFamily: _family);

  static const play = IconData(0xe3d0, fontFamily: _family);
  static const playCircle = IconData(0xe3d2, fontFamily: _family);
  static const pause = IconData(0xe39e, fontFamily: _family);
  static const skipBack = IconData(0xe5a4, fontFamily: _family);
  static const skipForward = IconData(0xe5a6, fontFamily: _family);
  static const clockCounterClockwise = IconData(0xe1a0, fontFamily: _family);
  static const clockClockwise = IconData(0xe19e, fontFamily: _family);
  static const speakerHigh = IconData(0xe44a, fontFamily: _family);
  static const speakerSlash = IconData(0xe45a, fontFamily: _family);
  static const cornersOut = IconData(0xe1d0, fontFamily: _family);
  static const cornersIn = IconData(0xe1ce, fontFamily: _family);
  static const speedometer = IconData(0xee74, fontFamily: _family);
  static const gear = IconData(0xe270, fontFamily: _family);

  static const heart = IconData(0xe2a8, fontFamily: _family);
  static const star = IconData(0xe46a, fontFamily: _family);
  static const bookmark = IconData(0xe0e8, fontFamily: _family);
  static const bookmarkSimple = IconData(0xe0ea, fontFamily: _family);
  static const check = IconData(0xe182, fontFamily: _family);
  static const checkCircle = IconData(0xe184, fontFamily: _family);
  static const circle = IconData(0xe18a, fontFamily: _family);
  static const sparkle = IconData(0xe6a2, fontFamily: _family);

  static const caretLeft = IconData(0xe138, fontFamily: _family);
  static const caretRight = IconData(0xe13a, fontFamily: _family);
  static const caretDown = IconData(0xe136, fontFamily: _family);
  static const x = IconData(0xe4f6, fontFamily: _family);
  static const trash = IconData(0xe4a6, fontFamily: _family);
  static const list = IconData(0xe2f0, fontFamily: _family);
  static const squaresFour = IconData(0xe464, fontFamily: _family);

  static const magnifyingGlass = IconData(0xe30c, fontFamily: _family);
  static const magnifyingGlassMinus = IconData(0xe30e, fontFamily: _family);
  static const magnifyingGlassPlus = IconData(0xe310, fontFamily: _family);
  static const globe = IconData(0xe288, fontFamily: _family);
  static const compass = IconData(0xe1c8, fontFamily: _family);
  static const house = IconData(0xe2c2, fontFamily: _family);
  static const funnel = IconData(0xe266, fontFamily: _family);
  static const dotsThree = IconData(0xe1fe, fontFamily: _family);
  static const dotsThreeVertical = IconData(0xe208, fontFamily: _family);

  static const eye = IconData(0xe220, fontFamily: _family);
  static const images = IconData(0xe836, fontFamily: _family);
  static const imageBroken = IconData(0xe7a8, fontFamily: _family);
  static const filmStrip = IconData(0xe792, fontFamily: _family);
  static const filmSlate = IconData(0xe8c2, fontFamily: _family);
  static const video = IconData(0xe740, fontFamily: _family);
  static const television = IconData(0xe754, fontFamily: _family);
  static const waveform = IconData(0xe802, fontFamily: _family);
  static const subtitles = IconData(0xe1a8, fontFamily: _family);

  static const link = IconData(0xe2e2, fontFamily: _family);
  static const linkBreak = IconData(0xe2e4, fontFamily: _family);
  static const tag = IconData(0xe478, fontFamily: _family);
  static const info = IconData(0xe2ce, fontFamily: _family);
  static const warningCircle = IconData(0xe4e2, fontFamily: _family);
  static const lock = IconData(0xe2fa, fontFamily: _family);
  static const textT = IconData(0xe48a, fontFamily: _family);
  static const calendar = IconData(0xe108, fontFamily: _family);
  static const buildings = IconData(0xe102, fontFamily: _family);
  static const gavel = IconData(0xea32, fontFamily: _family);
  static const plugs = IconData(0xeb56, fontFamily: _family);
  static const broadcast = IconData(0xe0f2, fontFamily: _family);
  static const discordLogo = IconData(0xe61a, fontFamily: _family);
  static const highDefinition = IconData(0xea8e, fontFamily: _family);
  static const cloudSlash = IconData(0xe1b6, fontFamily: _family);
}
