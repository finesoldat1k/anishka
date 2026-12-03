import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/player/view_models/frame_preview_controller.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

/// Frame and timestamp for a hovered seek position.
class PlayerSeekPreview extends StatelessWidget {
  const PlayerSeekPreview({
    super.key,
    required this.preview,
    required this.position,
    required this.width,
  });

  final FramePreviewController? preview;
  final Duration position;
  final double width;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: preview ?? const AlwaysStoppedAnimation(0),
    builder: (context, _) {
      final bytes = preview?.bytes;
      return Container(
        key: const ValueKey('seek-preview'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.borderStrong),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (bytes != null)
              Image.memory(
                bytes,
                width: width,
                height: width * 9 / 16,
                fit: BoxFit.contain,
                gaplessPlayback: false,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              child: Text(
                formatDuration(position),
                style: const TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 12,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (bytes == null)
              Padding(
                padding: const EdgeInsets.only(left: 8, right: 8, bottom: 7),
                child: Text(
                  preview?.loading == true
                      ? 'загружаем кадр…'
                      : 'кадр недоступен',
                  style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                ),
              ),
          ],
        ),
      );
    },
  );
}
