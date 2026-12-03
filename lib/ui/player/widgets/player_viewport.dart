import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/video_surface.dart';
import 'package:anishka/ui/player/widgets/player_buttons.dart';
import 'package:anishka/ui/player/widgets/player_status_overlay.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Composes video, loading and overlay layers without owning playback state.
class PlayerViewport extends StatelessWidget {
  const PlayerViewport({
    super.key,
    required this.controller,
    required this.loading,
    required this.controlsVisible,
    required this.onActivity,
    required this.onBack,
    required this.gestures,
    required this.header,
    required this.controls,
    required this.episodeAction,
    required this.status,
    required this.feedback,
  });

  final VideoController? controller;
  final bool loading;
  final bool controlsVisible;
  final VoidCallback onActivity;
  final VoidCallback onBack;
  final Widget gestures;
  final Widget header;
  final Widget controls;
  final Widget? episodeAction;
  final Widget status;
  final Widget feedback;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onHover: (_) => onActivity(),
    cursor: controlsVisible
        ? SystemMouseCursors.basic
        : SystemMouseCursors.none,
    child: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Colors.black),
        if (controller != null && !loading)
          Center(child: VideoSurface(controller: controller!)),
        if (loading) ...[
          const PlayerLoadingView(),
          Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              right: false,
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.only(left: 16, top: 12),
                child: PlayerControlButton(
                  tooltip: 'назад',
                  icon: AppIcons.arrowLeft,
                  onPressed: onBack,
                ),
              ),
            ),
          ),
        ] else ...[
          Positioned.fill(child: gestures),
          header,
          controls,
          ?episodeAction,
          status,
          feedback,
        ],
      ],
    ),
  );
}
