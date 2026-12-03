import 'package:anishka/data/models/voiceover_brand.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:material_ui/material_ui.dart';

/// The same studio logo or monogram in lists, episode headers and the player.
class VoiceAvatar extends StatelessWidget {
  const VoiceAvatar({
    super.key,
    required this.title,
    this.logoUrl,
    this.source,
    this.size = 50,
    this.radius,
  });

  final String title;
  final String? logoUrl;
  final String? source;
  final double size;
  final double? radius;

  static String initials(String title) {
    final words = RegExp(
      r'[\p{L}\p{N}][\p{L}\p{M}\p{N}]*',
      unicode: true,
    ).allMatches(title).map((match) => match.group(0)!).toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      final word = words.first;
      return word.characters.take(2).join().toUpperCase();
    }
    return words
        .take(2)
        .map((word) => word.characters.first)
        .join()
        .toUpperCase();
  }

  Color _tone(String identity) {
    // Read the active palette on every build, including after a theme change.
    final tones = [
      AppColors.planned,
      AppColors.watching,
      AppColors.completed,
      AppColors.favorite,
      AppColors.trailer,
      AppColors.textSoft,
    ];
    var sum = 0;
    for (final unit in identity.codeUnits) {
      sum = (sum * 31 + unit) & 0x7fffffff;
    }
    return tones[sum % tones.length];
  }

  Color _textColor(Color tone, Color background) {
    double contrast(Color foreground) {
      final first = foreground.computeLuminance();
      final second = background.computeLuminance();
      return first > second
          ? (first + .05) / (second + .05)
          : (second + .05) / (first + .05);
    }

    for (final candidate in [tone, AppColors.text]) {
      final visible = Color.alphaBlend(candidate, background);
      if (contrast(visible) >= 4.5) return visible;
    }
    return background.computeLuminance() > .179 ? Colors.black : Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    final brand = VoiceoverBrands.find(title, source: source);
    final name = brand?.name ?? title;
    final tone = _tone(brand?.id ?? VoiceoverBrands.normalize(title));
    final scale = Theme.of(context).extension<AppSizingTheme>()?.iconScale ?? 1;
    final extent = size * scale;
    final borderRadius = BorderRadius.circular((radius ?? size * 0.3) * scale);
    final background = Color.alphaBlend(
      tone.withValues(alpha: 0.14),
      AppColors.surface,
    );
    final fallback = DecoratedBox(
      key: const ValueKey('voice-avatar-monogram'),
      decoration: BoxDecoration(color: background),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(extent * .12),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              initials(name),
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontWeight: FontWeight.w700,
                fontSize: extent * 0.29,
                letterSpacing: -0.5,
                color: _textColor(tone, background),
              ),
            ),
          ),
        ),
      ),
    );

    final Widget image;
    if (brand != null) {
      image = Image.asset(
        brand.assetPath,
        fit: BoxFit.contain,
        color: brand.id == 'sameband' ? AppColors.text : null,
        excludeFromSemantics: true,
        frameBuilder: (context, child, frame, synchronous) =>
            frame != null || synchronous ? child : fallback,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    } else if (logoUrl?.trim().isNotEmpty == true) {
      image = AppImage(url: logoUrl, fit: BoxFit.contain, fallback: fallback);
    } else {
      image = fallback;
    }

    return Semantics(
      image: true,
      label: name,
      child: ExcludeSemantics(
        child: Container(
          width: extent,
          height: extent,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: borderRadius),
          foregroundDecoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(color: AppColors.borderStrong),
          ),
          child: image,
        ),
      ),
    );
  }
}
