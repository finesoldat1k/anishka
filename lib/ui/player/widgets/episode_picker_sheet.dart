import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/app_sheet.dart';
import 'package:anishka/ui/core/widgets/episode_card.dart';
import 'package:anishka/ui/core/widgets/voice_avatar.dart';
import 'package:material_ui/material_ui.dart';

/// In-player episode picker.
///
/// The voiceover is already chosen when the player opens, so the sheet only
/// lists episodes of the current source. Tapping a card closes the sheet and
/// returns the episode; the caller starts playback immediately.
Future<AnimeEpisode?> showEpisodePickerSheet(
  BuildContext context, {
  required List<AnimeEpisode> episodes,
  required String voiceTitle,
  String? voiceLogoUrl,
  String? voiceSource,
  int? currentOrdinal,
  Set<int> watchedEpisodes = const {},
}) {
  if (episodes.isEmpty) return Future<AnimeEpisode?>.value();
  final sorted = [...episodes]..sort((a, b) => a.ordinal.compareTo(b.ordinal));
  return showModalBottomSheet<AnimeEpisode>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.74),
    useSafeArea: true,
    builder: (context) => _EpisodePickerSheet(
      episodes: sorted,
      voiceTitle: voiceTitle,
      voiceLogoUrl: voiceLogoUrl,
      voiceSource: voiceSource,
      currentOrdinal: currentOrdinal,
      watchedEpisodes: watchedEpisodes,
    ),
  );
}

class _EpisodePickerSheet extends StatefulWidget {
  const _EpisodePickerSheet({
    required this.episodes,
    required this.voiceTitle,
    this.voiceLogoUrl,
    this.voiceSource,
    this.currentOrdinal,
    required this.watchedEpisodes,
  });

  final List<AnimeEpisode> episodes;
  final String voiceTitle;
  final String? voiceLogoUrl, voiceSource;
  final int? currentOrdinal;
  final Set<int> watchedEpisodes;

  @override
  State<_EpisodePickerSheet> createState() => _EpisodePickerSheetState();
}

class _EpisodePickerSheetState extends State<_EpisodePickerSheet> {
  final ScrollController _scrollController = AppWheelScrollController();
  bool _positioned = false;

  static const _separator = 8.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_positioned) return;
    _positioned = true;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 720;
    final itemExtent =
        episodeCardExtent(context, compact: compact) + _separator;
    final index = widget.episodes.indexWhere(
      (episode) => episode.ordinal == widget.currentOrdinal,
    );
    if (index < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(
        (4 +
                index * itemExtent -
                (_scrollController.position.viewportDimension - itemExtent) / 2)
            .clamp(0.0, _scrollController.position.maxScrollExtent),
      );
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final compact = media.width < 720;
    final listMaxHeight = media.height * 0.58;

    return AppSheet(
      title: 'серии',
      subtitle: 'озвучка: ${widget.voiceTitle}',
      leading: VoiceAvatar(
        title: widget.voiceTitle,
        logoUrl: widget.voiceLogoUrl,
        source: widget.voiceSource,
        size: 36,
      ),
      scrollable: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: listMaxHeight),
        child: ListView.separated(
          controller: _scrollController,
          shrinkWrap: widget.episodes.length <= 60,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          itemCount: widget.episodes.length,
          separatorBuilder: (context, index) =>
              const SizedBox(height: _separator),
          itemBuilder: (context, index) {
            final episode = widget.episodes[index];
            return EpisodeCard(
              episode: episode,
              current: episode.ordinal == widget.currentOrdinal,
              watched: widget.watchedEpisodes.contains(episode.ordinal),
              currentLabel: 'сейчас',
              compact: compact,
              onTap: episode.hasStream
                  ? () => Navigator.of(context).pop(episode)
                  : null,
            );
          },
        ),
      ),
    );
  }
}
