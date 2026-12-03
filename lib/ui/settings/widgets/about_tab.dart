import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/widgets/about_brand.dart';
import 'package:anishka/ui/settings/widgets/settings_source_grid.dart';
import 'package:material_ui/material_ui.dart';

/// Static product information, privacy notes, and attribution links.
class AboutTab extends StatelessWidget {
  const AboutTab({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AboutBrand(),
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
            const SettingsSourceGrid(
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
            const SettingsSourceGrid(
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
        child: const SettingsSourceGrid(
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
