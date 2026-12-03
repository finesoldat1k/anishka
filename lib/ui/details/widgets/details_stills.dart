import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/details/widgets/stills_gallery.dart';
import 'package:material_ui/material_ui.dart';

class DetailsStills extends StatelessWidget {
  const DetailsStills({
    super.key,
    required this.stills,
    required this.compact,
    this.loading = false,
  });

  final List<String> stills;
  final bool compact;
  final bool loading;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'кадры из серий',
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontWeight: FontWeight.w500,
              fontSize: compact ? 14 : 16,
              letterSpacing: -0.4,
              color: AppColors.text,
            ),
          ),
        ],
      ),
      const SizedBox(height: 3),
      Text(
        loading ? 'загружаем кадры...' : _stillsLabel(stills.length),
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 11,
          color: AppColors.textMuted,
        ),
      ),
      SizedBox(height: compact ? 12 : 16),
      if (loading)
        _StillsSkeleton(compact: compact)
      else
        StillsGallery(stills: stills, compact: compact),
    ],
  );
}

String _stillsLabel(int count) {
  final mod100 = count % 100;
  final mod10 = count % 10;
  final word = (mod100 >= 11 && mod100 <= 14)
      ? 'кадров'
      : switch (mod10) {
          1 => 'кадр',
          2 || 3 || 4 => 'кадра',
          _ => 'кадров',
        };
  return '$count $word';
}

class _StillsSkeleton extends StatelessWidget {
  const _StillsSkeleton({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final height = compact ? 118.0 : 172.0;
    final width = height * 16 / 9;
    return SkeletonRail(
      height: height,
      itemWidth: width,
      itemBuilder: (context, index) => const SkeletonBox(borderRadius: 12),
    );
  }
}
