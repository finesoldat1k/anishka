import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart' show AppFonts;
import 'package:anishka/ui/details/widgets/trailer_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Trailer section below related releases.
class TrailerSection extends StatefulWidget {
  const TrailerSection({
    super.key,
    required this.trailerYoutubeId,
    required this.trailerThumbnail,
    required this.trailerTitle,
    this.compact = false,
  });

  final String? trailerYoutubeId;
  final String? trailerThumbnail;
  final String? trailerTitle;
  final bool compact;

  @override
  State<TrailerSection> createState() => _TrailerSectionState();
}

class _TrailerSectionState extends State<TrailerSection> {
  Player? _player;
  VideoController? _controller;
  bool _playing = false;

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  Future<void> _ensurePlayer() async {
    if (_player != null) return;
    _player = Player(
      configuration: PlayerConfiguration(
        logLevel: const bool.fromEnvironment('dart.library.html')
            ? MPVLogLevel.error
            : MPVLogLevel.error,
      ),
    );
    _controller = VideoController(_player!);
    await _player!.setVolume(0.8);
  }

  Future<void> _playTrailer() async {
    await _ensurePlayer();
    final url = 'https://www.youtube.com/watch?v=${widget.trailerYoutubeId}';
    await _player!.open(Media(url), play: true);
    setState(() => _playing = true);
  }

  Future<void> _pauseTrailer() async {
    await _player?.pause();
    setState(() => _playing = false);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.trailerYoutubeId == null || widget.trailerYoutubeId!.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(
          0.0,
          widget.compact ? 320.0 : 420.0,
        );
        final height = width * 9 / 16;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'трейлеры',
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontWeight: FontWeight.w500,
                fontSize: widget.compact ? 14 : 16,
                letterSpacing: -0.4,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: width,
              height: height,
              child: TrailerCard(
                youtubeId: widget.trailerYoutubeId!,
                thumbnail: widget.trailerThumbnail,
                title: widget.trailerTitle ?? 'Трейлер',
                width: width,
                compact: widget.compact,
                playing: _playing,
                onPlay: _playTrailer,
                onPause: _pauseTrailer,
                controller: _controller,
              ),
            ),
            const SizedBox(height: 10),
          ],
        );
      },
    );
  }
}
