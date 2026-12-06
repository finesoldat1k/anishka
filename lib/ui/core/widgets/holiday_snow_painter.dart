import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anishka/ui/core/widgets/holiday_snow_texture.dart';
import 'package:flutter/widgets.dart';

/// Draws every snowflake in one atlas call with retained numeric buffers.
class HolidaySnowPainter extends CustomPainter {
  HolidaySnowPainter(this.clock, {Listenable? visibility, this.isVisible})
    : super(
        repaint: visibility == null
            ? clock
            : Listenable.merge([clock, visibility]),
      ) {
    for (var index = 0; index < _capacity; index++) {
      final seed = index * _stride;
      final variant = _seeds[seed + 7].toInt();
      final source = index * 4;
      final left = (variant % HolidaySnowTexture.columns) * _tile;
      final top = (variant ~/ HolidaySnowTexture.columns) * _tile;
      _rects[source] = left;
      _rects[source + 1] = top;
      _rects[source + 2] = left + _tile;
      _rects[source + 3] = top + _tile;
      _colors[index] = _tints[_seeds[seed + 6].toInt()];
      final size = _seeds[seed + 5];
      // Crystal detail remains legible; the two granular clumps add fine powder.
      final diameter = variant < 2 ? 3.8 + size * 1.3 : 8.0 + size * 1.4;
      _scales[index] = diameter / 98;
    }
  }

  final Animation<double> clock;
  final bool Function()? isVisible;
  static const _capacity = 360;
  static const _stride = 8;
  static const _tile = HolidaySnowTexture.tileSize * 1.0;
  static const _tints = [0x33FFFFFF, 0x4DFFFFFF, 0x66FFFFFF];
  // Fixed seeds: x, y, depth, phase, drift cycles, size, opacity, texture index.
  static final _seeds = _createSeeds();
  final _transforms = Float32List(_capacity * 4);
  final _rects = Float32List(_capacity * 4);
  final _colors = Int32List(_capacity);
  final _scales = Float32List(_capacity);
  final _falls = Float32List(_capacity);
  final _paint = Paint()..filterQuality = FilterQuality.medium;
  late Float32List _activeTransforms;
  late Float32List _activeRects;
  late Int32List _activeColors;
  Size _size = Size.zero;
  Rect _bounds = Rect.zero;
  int _count = 0;

  static Float32List _createSeeds() {
    final random = math.Random(1225);
    final seeds = Float32List(_capacity * _stride);
    for (var offset = 0; offset < seeds.length; offset += _stride) {
      seeds[offset] = random.nextDouble();
      seeds[offset + 1] = random.nextDouble();
      seeds[offset + 2] = random.nextDouble();
      seeds[offset + 3] = random.nextDouble() * math.pi * 2;
      seeds[offset + 4] = 2 + random.nextInt(3).toDouble();
      seeds[offset + 5] = random.nextInt(6).toDouble();
      seeds[offset + 6] = random.nextInt(_tints.length).toDouble();
      seeds[offset + 7] = random
          .nextInt(HolidaySnowTexture.variants)
          .toDouble();
    }
    return seeds;
  }

  void _layout(Size size) {
    if (_size == size) return;
    _size = size;
    _bounds = Offset.zero & size;
    _count = (size.width * size.height / 4200).round().clamp(48, _capacity);
    // These views share the original buffers and only change on resize.
    _activeTransforms = Float32List.sublistView(_transforms, 0, _count * 4);
    _activeRects = Float32List.sublistView(_rects, 0, _count * 4);
    _activeColors = Int32List.sublistView(_colors, 0, _count);
    for (var index = 0; index < _count; index++) {
      final offset = index * _stride;
      final depth = _seeds[offset + 2] * 0.35 + _seeds[offset + 5] / 5 * 0.65;
      // Integer cycles keep the 120-second loop seamless at any window height.
      _falls[index] = (120 * (14 + depth * 22) / (size.height + 32))
          .round()
          .clamp(1, 240)
          .toDouble();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || isVisible?.call() == false) return;
    _layout(size);
    final time = clock.value;
    final angle = time * math.pi * 2;
    for (var index = 0; index < _count; index++) {
      final offset = index * _stride;
      final phase = _seeds[offset + 3];
      final x =
          _seeds[offset] * (size.width + 64) -
          32 +
          math.sin(angle * _seeds[offset + 4] + phase) *
              (8 + _seeds[offset + 2] * 16);
      final y =
          ((_seeds[offset + 1] + time * _falls[index]) % 1) *
              (size.height + 32) -
          16;
      final rotation = phase + angle * (index.isEven ? 1 : -1);
      final scos = math.cos(rotation) * _scales[index];
      final ssin = math.sin(rotation) * _scales[index];
      final transform = index * 4;
      _transforms[transform] = scos;
      _transforms[transform + 1] = ssin;
      _transforms[transform + 2] = x - (scos - ssin) * _tile / 2;
      _transforms[transform + 3] = y - (ssin + scos) * _tile / 2;
    }
    canvas.save();
    canvas.clipRect(_bounds);
    canvas.drawRawAtlas(
      HolidaySnowTexture.image,
      _activeTransforms,
      _activeRects,
      _activeColors,
      ui.BlendMode.modulate,
      _bounds,
      _paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant HolidaySnowPainter oldDelegate) =>
      oldDelegate.clock != clock || oldDelegate.isVisible != isVisible;
}
