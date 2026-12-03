import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/core/widgets/subpage_header.dart';
import 'package:material_ui/material_ui.dart';

class VoiceCatalogHeader extends StatelessWidget {
  const VoiceCatalogHeader({
    super.key,
    required this.title,
    required this.posterUrl,
    required this.sourceCount,
    required this.groupCount,
    required this.loading,
    required this.compact,
  });

  final String title;
  final String? posterUrl;
  final int sourceCount;
  final int groupCount;
  final bool loading;
  final bool compact;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 980),
      child: loading
          ? SubpageHeaderSkeleton(compact: compact)
          : SubpageHeader(
              eyebrow: 'воспроизведение · шаг 1',
              title: title,
              subtitle: sourceCount == 0
                  ? 'озвучка, оригинал и субтитры'
                  : '$sourceCount ${_voicesLabel(sourceCount)} · '
                        '$groupCount ${_librariesLabel(groupCount)}',
              compact: compact,
              leading: posterUrl == null || posterUrl!.isEmpty
                  ? null
                  : SizedBox(
                      width: compact ? 42 : 50,
                      child: AspectRatio(
                        aspectRatio: 2 / 3,
                        child: AppImage(
                          url: posterUrl!,
                          borderRadius: BorderRadius.circular(9),
                          memCacheWidth: 150,
                        ),
                      ),
                    ),
            ),
    ),
  );

  String _voicesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'вариант перевода';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'варианта перевода';
    }
    return 'вариантов перевода';
  }

  String _librariesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'источник';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'источника';
    }
    return 'источников';
  }
}
