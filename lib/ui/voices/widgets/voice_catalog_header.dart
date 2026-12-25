import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/core/widgets/subpage_header.dart';
import 'package:anishka/ui/voices/models/voice_catalog_data.dart';
import 'package:material_ui/material_ui.dart';

class VoiceCatalogHeader extends StatelessWidget {
  const VoiceCatalogHeader({
    super.key,
    required this.title,
    required this.posterUrl,
    required this.backdropUrl,
    required this.gutter,
    required this.catalog,
    required this.loading,
    required this.compact,
  });

  final String title;
  final String? posterUrl;
  final String? backdropUrl;
  final double gutter;
  final VoiceCatalogData catalog;
  final bool loading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final background = AppColors.background;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final width = MediaQuery.sizeOf(context).width;
    final posterFits = width >= 260 * scale;
    final posterWidth = compact ? 56.0 : 78.0;
    // On a wide layout the back button sits beside the poster. On a phone
    // it's in the search toolbar above the scrolling header.
    final padding = EdgeInsets.only(
      left: compact || gutter >= 80 ? 0 : 80 - gutter,
      top: compact ? 8 : 26,
      bottom: compact ? 16 : 28,
      right: compact ? 0 : (width - gutter * 2) * .14,
    );
    return Stack(
      children: [
        if (backdropUrl?.isNotEmpty == true)
          Positioned.fill(
            child: ExcludeSemantics(
              child: FractionallySizedBox(
                widthFactor: compact ? 1 : .68,
                alignment: Alignment.centerRight,
                child: AppImage(
                  url: backdropUrl,
                  alignment: const Alignment(0, -.38),
                  memCacheWidth: 1200,
                  fallback: const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                stops: const [0, .4, .86, 1],
                colors: [
                  background,
                  background.withValues(alpha: .94),
                  background.withValues(alpha: compact ? .67 : .36),
                  background.withValues(alpha: .50),
                ],
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                background.withValues(alpha: .08),
                background.withValues(alpha: .16),
                background,
              ],
              stops: const [0, .46, 1],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: loading
                ? SubpageHeaderSkeleton(
                    compact: compact,
                    leading: posterFits,
                    leadingWidth: posterWidth,
                    padding: padding,
                  )
                : SubpageHeader(
                    padding: padding,
                    eyebrow: 'выбор озвучки · шаг 1 из 2',
                    eyebrowColor: Color.lerp(
                      AppColors.planned,
                      AppColors.text,
                      .42,
                    ),
                    title: title,
                    subtitle: _summary(),
                    subtitleMaxLines: compact ? 2 : 1,
                    compact: compact,
                    leading: posterFits && posterUrl?.isNotEmpty == true
                        ? SizedBox(
                            width: posterWidth,
                            child: AspectRatio(
                              aspectRatio: 2 / 3,
                              child: AppImage(
                                url: posterUrl,
                                borderRadius: BorderRadius.circular(12),
                                memCacheWidth: 200,
                              ),
                            ),
                          )
                        : null,
                  ),
          ),
        ),
      ],
    );
  }

  String _summary() {
    if (catalog.sourceCount == 0) return 'озвучка, оригинал и субтитры';
    return [
      _count(catalog.sourceCount, 'перевод', 'перевода', 'переводов'),
      _count(catalog.libraries.length, 'источник', 'источника', 'источников'),
    ].join(' · ');
  }

  String _count(int count, String one, String few, String many) {
    final word = count % 100 >= 11 && count % 100 <= 14
        ? many
        : switch (count % 10) {
            1 => one,
            2 || 3 || 4 => few,
            _ => many,
          };
    return '$count $word';
  }
}
