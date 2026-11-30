import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

const _rates = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

// Keep normal speed at the center, with three slower and four faster steps.
double _positionFor(double rate) =>
    rate <= 1 ? (rate - 0.25) / 1.5 : 0.5 + (rate - 1) / 2;

String _label(double rate) =>
    '${rate.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}×';

class PlayerSpeedPanel extends StatefulWidget {
  const PlayerSpeedPanel({
    super.key,
    required this.rate,
    required this.onChanged,
  });

  final double rate;
  final ValueChanged<double> onChanged;

  @override
  State<PlayerSpeedPanel> createState() => _PlayerSpeedPanelState();
}

class _PlayerSpeedPanelState extends State<PlayerSpeedPanel> {
  late double _rate = widget.rate;
  final _focus = FocusNode(debugLabel: 'playback speed');

  int get _index => (_rate / 0.25).round().clamp(1, _rates.length) - 1;

  void _select(double rate) {
    if (_rate == rate) return;
    setState(() => _rate = rate);
    widget.onChanged(rate);
  }

  void _step(int delta) =>
      _select(_rates[(_index + delta).clamp(0, _rates.length - 1)]);

  void _selectPosition(double position) {
    var nearest = _rates.first;
    for (final rate in _rates.skip(1)) {
      if ((_positionFor(rate) - position).abs() <
          (_positionFor(nearest) - position).abs()) {
        nearest = rate;
      }
    }
    _select(nearest);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowDown) {
      _step(-1);
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp) {
      _step(1);
    } else if (key == LogicalKeyboardKey.home) {
      _select(_rates.first);
    } else if (key == LogicalKeyboardKey.end) {
      _select(_rates.last);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: Text(
          _label(_rate),
          key: const ValueKey('player-speed-label'),
          style: const TextStyle(
            fontFamily: AppFonts.display,
            fontSize: 36,
            fontWeight: FontWeight.w500,
            color: AppColors.text,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        'шаг 0,25× · применяется сразу',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: AppColors.textMuted),
      ),
      const SizedBox(height: 20),
      DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
          child: Column(
            children: [
              Semantics(
                slider: true,
                label: 'скорость воспроизведения',
                value: _label(_rate),
                increasedValue: _index < _rates.length - 1
                    ? _label(_rates[_index + 1])
                    : null,
                decreasedValue: _index > 0 ? _label(_rates[_index - 1]) : null,
                onIncrease: _index < _rates.length - 1 ? () => _step(1) : null,
                onDecrease: _index > 0 ? () => _step(-1) : null,
                child: Focus(
                  focusNode: _focus,
                  onKeyEvent: _onKey,
                  child: Listener(
                    onPointerDown: (_) => _focus.requestFocus(),
                    child: ExcludeFocus(
                      child: ExcludeSemantics(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 16,
                            ),
                          ),
                          child: Slider(
                            key: const ValueKey('player-speed-slider'),
                            value: _positionFor(_rate).clamp(0, 1),
                            onChanged: _selectPosition,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    SizedBox(
                      height: 10,
                      width: double.infinity,
                      child: CustomPaint(painter: _SpeedTicks(_rate)),
                    ),
                    const SizedBox(height: 8),
                    const Row(
                      children: [
                        Expanded(child: Text('0,25×')),
                        Text('1×', style: TextStyle(color: AppColors.text)),
                        Expanded(child: Text('2×', textAlign: TextAlign.right)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Center(
        child: TextButton(
          onPressed: () => _select(1),
          child: const Text('вернуть 1×'),
        ),
      ),
    ],
  );
}

class _SpeedTicks extends CustomPainter {
  const _SpeedTicks(this.rate);
  final double rate;

  @override
  void paint(Canvas canvas, Size size) {
    for (final step in _rates) {
      final x = _positionFor(step) * size.width;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, step == 1 ? 10 : 6),
        Paint()
          ..color = step == rate ? AppColors.planned : AppColors.textFaint
          ..strokeWidth = step == 1 ? 2 : 1
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_SpeedTicks oldDelegate) => oldDelegate.rate != rate;
}
