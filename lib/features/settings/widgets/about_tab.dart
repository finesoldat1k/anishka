import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:anishka/ui/icons/app_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/widgets/app_ink_well.dart';
import '../../../ui/widgets/brand_mark.dart';
import '../../../ui/widgets/preference_card.dart';

/// Static product information, privacy notes, and attribution links.
class AboutTab extends StatelessWidget {
  const AboutTab({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.planned.withValues(alpha: 0.16),
              AppColors.surface,
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.planned.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            BrandMark(size: 48, showName: false),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'анишка',
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.background.withValues(alpha: .4),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '1.0.0',
                          style: preferenceHintStyle.copyWith(fontSize: 10.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('аниме без лишнего', style: preferenceHintStyle),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'что это',
        icon: AppIcons.sparkle,
        child: Text(
          'анишка — спокойный клиент для аниме. каталог и поиск работают '
          'через shikimori, серии воспроизводятся с открытых источников, '
          'а библиотека хранится на вашем устройстве.',
          style: _bodyStyle,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'источники данных',
        subtitle: 'каталог и все доступные видеобиблиотеки',
        icon: AppIcons.broadcast,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('каталог и метаданные', style: _sourceGroupStyle),
            const SizedBox(height: 8),
            const _SourceGrid(
              sources: [
                (
                  name: 'shikimori',
                  role: 'каталог, поиск и кадры',
                  url: 'https://shikimori.io',
                ),
                (
                  name: 'anilist',
                  role: 'постеры и метаданные',
                  url: 'https://anilist.co',
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text('видеобиблиотеки', style: _sourceGroupStyle),
            const SizedBox(height: 8),
            const _SourceGrid(
              sources: [
                (
                  name: 'anilibria',
                  role: 'озвучка и hls-серии',
                  url: 'https://anilibria.top',
                ),
                (
                  name: 'yani',
                  role: 'агрегатор студий и серий',
                  url: 'https://yani.tv',
                ),
                (
                  name: 'kodik',
                  role: 'озвучки и hls-потоки',
                  url: 'https://kodik.info',
                ),
                (
                  name: 'hdrezka',
                  role: 'озвучки, сериалы и фильмы',
                  url: 'https://hdrezka-home.tv',
                ),
                (
                  name: 'animevost',
                  role: 'озвучка и mp4-серии',
                  url: 'https://animevost.org',
                ),
                (
                  name: 'sameband',
                  role: 'озвучка sameband studio',
                  url: 'https://sameband.studio',
                ),
                (
                  name: 'sibnet',
                  role: 'видеохостинг и поиск',
                  url: 'https://video.sibnet.ru',
                ),
                (
                  name: 'anilib.me',
                  role: 'озвучка animelib',
                  url: 'https://animelib.org',
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'библиотека и приватность',
        icon: AppIcons.lock,
        child: Text(
          'избранное, закладки и прогресс просмотра хранятся локально. '
          'аккаунт не нужен, аналитика не собирается.',
          style: _bodyStyle,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'дисклеймер',
        icon: AppIcons.gavel,
        child: Text(
          'приложение не хранит и не распространяет видео. серии, постеры '
          'и описания принадлежат их авторам и правообладателям. '
          'все видеобиблиотеки доступны сразу, а часто выбранные поднимаются выше в списке озвучек.',
          style: _bodyStyle,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'разработка',
        icon: AppIcons.buildings,
        child: const _SourceGrid(
          sources: [
            (
              name: 'flutter',
              role: 'единый интерфейс',
              url: 'https://flutter.dev',
            ),
            (
              name: 'media_kit',
              role: 'воспроизведение видео',
              url: 'https://github.com/media-kit/media-kit',
            ),
            (
              name: 'go_router',
              role: 'навигация',
              url: 'https://pub.dev/packages/go_router',
            ),
          ],
        ),
      ),
    ],
  );
}

TextStyle get _bodyStyle => TextStyle(
  fontFamily: AppFonts.body,
  fontSize: 13,
  height: 1.6,
  color: AppColors.textSoft,
);

TextStyle get _sourceGroupStyle => TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.w600,
  letterSpacing: .2,
  color: AppColors.textMuted,
);

class _SourceRow extends StatelessWidget {
  const _SourceRow({required this.name, required this.role, required this.url});

  final String name;
  final String role;
  final String url;

  Future<void> _open() async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // External links are optional.
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.backgroundLift.withValues(alpha: .5),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: AppInkWell(
      onTap: _open,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.planned.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                name.characters.first.toLowerCase(),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.planned,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.toLowerCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    role.toLowerCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: preferenceHintStyle.copyWith(fontSize: 10.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppIcon(
              AppIcons.arrowSquareOut,
              size: 15,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    ),
  );
}

class _SourceGrid extends StatelessWidget {
  const _SourceGrid({required this.sources});

  final List<({String name, String role, String url})> sources;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = ((constraints.maxWidth + 10) / (250 * scale + 10))
          .floor()
          .clamp(1, 3);
      final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          for (final source in sources)
            SizedBox(
              width: width,
              child: _SourceRow(
                name: source.name,
                role: source.role,
                url: source.url,
              ),
            ),
        ],
      );
    },
  );
}
