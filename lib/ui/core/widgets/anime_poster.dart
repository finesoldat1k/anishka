import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:material_ui/material_ui.dart';

class AnimeCardPoster extends StatelessWidget {
  const AnimeCardPoster({
    super.key,
    required this.url,
    required this.hovered,
    required this.pillLabel,
    required this.ongoing,
    required this.accent,
    required this.favorite,
    required this.ageRating,
  });

  final String? url;
  final bool hovered;
  final String? pillLabel;
  final bool ongoing;
  final bool accent;
  final bool favorite;
  final String? ageRating;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 190),
    curve: Curves.easeOut,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: hovered
            ? AppColors.accent.withValues(alpha: 0.55)
            : AppColors.border,
      ),
      boxShadow: hovered
          ? [
              BoxShadow(
                color: AppColors.accent.withValues(alpha: 0.18),
                blurRadius: 30,
                spreadRadius: 2,
                offset: const Offset(0, 12),
              ),
            ]
          : null,
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(15),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedScale(
            scale: hovered ? 1.045 : 1,
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            child: AppImage(url: url, memCacheWidth: 520),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x1A000000),
                  Color(0x00000000),
                  Color(0x99000000),
                ],
                stops: [0, 0.55, 1],
              ),
            ),
          ),
          if (pillLabel != null)
            Positioned(
              left: 8,
              right: favorite ? 42 : 8,
              top: 8,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _GlassPill(
                  label: pillLabel!,
                  accent: accent,
                  muted: false,
                  ongoing: ongoing,
                ),
              ),
            ),
          if (favorite)
            const Positioned(right: 8, top: 8, child: _FavoriteMark()),
          if (ageRating != null)
            Positioned(
              left: 8,
              bottom: 8,
              child: _GlassPill(label: ageRating!, muted: true),
            ),
        ],
      ),
    ),
  );
}

class _FavoriteMark extends StatelessWidget {
  const _FavoriteMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: 0.72),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: AppIcon(AppIcons.heart, size: 14, color: AppColors.accentBright),
    );
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({
    required this.label,
    this.accent = false,
    this.muted = false,
    this.ongoing = false,
  });

  final String label;
  final bool accent;
  final bool muted;
  final bool ongoing;

  @override
  Widget build(BuildContext context) {
    Color backgroundColor;
    Color borderColor;
    Color textColor;

    if (ongoing) {
      backgroundColor = AppColors.background.withValues(alpha: 0.85);
      borderColor = Colors.white.withValues(alpha: 0.18);
      textColor = Colors.white;
    } else if (accent) {
      backgroundColor = AppColors.planned.withValues(alpha: 0.92);
      borderColor = Colors.white.withValues(alpha: 0.22);
      textColor = Colors.white;
    } else {
      backgroundColor = AppColors.background.withValues(alpha: 0.70);
      borderColor = Colors.white.withValues(alpha: 0.12);
      textColor = muted ? AppColors.textSoft : Colors.white;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        label.toLowerCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontWeight: FontWeight.w600,
          fontSize: 9.5,
          height: 1.1,
          color: textColor,
        ),
      ),
    );
  }
}
