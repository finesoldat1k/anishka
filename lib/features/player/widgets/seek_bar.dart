import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../frame_preview_controller.dart';

class PlayerSeekBar extends StatefulWidget {
  const PlayerSeekBar({
    super.key,
    required this.value,
    required this.total,
    required this.buffer,
    required this.onStart,
    required this.onChanged,
    required this.onEnd,
    this.preview,
    this.onHoverChanged,
  });

  final double value;
  final double total;
  final double buffer;
  final ValueChanged<double> onStart;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onEnd;
  final FramePreviewController? preview;
  final ValueChanged<bool>? onHoverChanged;

  @override
  State<PlayerSeekBar> createState() => _PlayerSeekBarState();
}

class _PlayerSeekBarState extends State<PlayerSeekBar> {
  double? _hover;
  bool _dragging = false;
  bool _hovered = false;

  void _show(double value) {
    if (widget.total <= 0) return;
    setState(() => _hover = value.clamp(0, widget.total));
    widget.preview?.show(Duration(milliseconds: _hover!.round()));
  }

  void _hide() {
    setState(() => _hover = null);
    widget.preview?.hide();
    widget.onHoverChanged?.call(false);
  }

  @override
  void didUpdateWidget(PlayerSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preview != widget.preview) {
      _hover = null;
      _dragging = false;
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const inset = 14.0;
      final trackWidth = constraints.maxWidth - inset * 2;
      final hover = _hover;
      final previewWidth = constraints.maxWidth.clamp(1.0, 192.0);
      final x = hover == null || widget.total <= 0
          ? 0.0
          : inset + hover / widget.total * trackWidth;
      return MouseRegion(
        onEnter: (_) {
          _hovered = true;
          widget.onHoverChanged?.call(true);
        },
        onExit: (_) {
          _hovered = false;
          if (!_dragging) _hide();
        },
        onHover: (event) {
          if (!_dragging && trackWidth > 0) {
            widget.onHoverChanged?.call(true);
            _show((event.localPosition.dx - inset) / trackWidth * widget.total);
          }
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            SizedBox(
              height: 40,
              child: Slider(
                key: const ValueKey('player-seek-slider'),
                padding: const EdgeInsets.symmetric(horizontal: inset),
                value: widget.value,
                max: widget.total <= 0 ? 1 : widget.total,
                secondaryTrackValue: widget.buffer,
                onChangeStart: widget.total <= 0
                    ? null
                    : (value) {
                        _dragging = true;
                        widget.onStart(value);
                        _show(value);
                      },
                onChanged: widget.total <= 0
                    ? null
                    : (value) {
                        widget.onChanged(value);
                        _show(value);
                      },
                onChangeEnd: widget.total <= 0
                    ? null
                    : (value) {
                        _dragging = false;
                        widget.onEnd(value);
                        if (_hovered) {
                          _show(value);
                        } else {
                          _hide();
                        }
                      },
              ),
            ),
            if (hover != null)
              Positioned(
                left: (x - previewWidth / 2).clamp(
                  0,
                  constraints.maxWidth - previewWidth,
                ),
                bottom: 42,
                width: previewWidth,
                child: IgnorePointer(
                  child: ListenableBuilder(
                    listenable:
                        widget.preview ?? const AlwaysStoppedAnimation(0),
                    builder: (context, _) {
                      final bytes = widget.preview?.bytes;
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
                                width: previewWidth,
                                height: previewWidth * 9 / 16,
                                fit: BoxFit.contain,
                                gaplessPlayback: false,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 7,
                              ),
                              child: Text(
                                formatDuration(
                                  Duration(milliseconds: hover.round()),
                                ),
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
                                padding: const EdgeInsets.only(
                                  left: 8,
                                  right: 8,
                                  bottom: 7,
                                ),
                                child: Text(
                                  widget.preview?.loading == true
                                      ? 'загружаем кадр…'
                                      : 'кадр недоступен',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
