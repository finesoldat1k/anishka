import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/ui/details/widgets/details_description.dart';
import 'package:anishka/ui/details/widgets/details_meta_line.dart';
import 'package:anishka/ui/details/widgets/details_stills.dart';
import 'package:material_ui/material_ui.dart';

/// Below-hero content: synopsis, genres / studios, then episode stills.
class DetailsBody extends StatelessWidget {
  const DetailsBody({
    super.key,
    required this.anime,
    required this.compact,
    this.loadingStills = false,
  });

  final AnimeWithSources anime;
  final bool compact;
  final bool loadingStills;

  @override
  Widget build(BuildContext context) {
    final details = anime.shikimoriAnime;
    final genres = details.allGenres;
    final studios = details.allStudios;
    final stills = _collectStills();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailsDescription(text: details.descriptionText, compact: compact),
        if (genres.isNotEmpty) ...[
          SizedBox(height: compact ? 18 : 22),
          DetailsMetaLine(
            label: 'жанры:',
            value: genres.join(', ').toLowerCase(),
            compact: compact,
          ),
        ],
        if (studios.isNotEmpty) ...[
          SizedBox(height: compact ? 6 : 8),
          DetailsMetaLine(
            label: 'студия:',
            value: studios.join(', '),
            compact: compact,
          ),
        ],
        if (stills.isNotEmpty || loadingStills) ...[
          SizedBox(height: compact ? 30 : 40),
          DetailsStills(
            stills: stills,
            compact: compact,
            loading: loadingStills,
          ),
        ],
      ],
    );
  }

  List<String> _collectStills() {
    final details = anime.shikimoriAnime;
    final stills = <String>{};
    for (final screenshot in details.screenshots) {
      if (screenshot.isNotEmpty) stills.add(screenshot);
    }

    for (final source in anime.sources) {
      for (final episode in source.release.episodes) {
        final preview = episode.previewUrl;
        if (preview != null && preview.isNotEmpty) stills.add(preview);
      }
    }

    if (stills.isEmpty) {
      final fallback = details.stillUrl ?? details.metadataBackground;
      if (fallback != null && fallback.isNotEmpty) stills.add(fallback);
    }
    return stills.take(18).toList();
  }
}
