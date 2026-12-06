import 'dart:math' as math;
import 'dart:ui' as ui;

/// A small, shared GPU atlas, generated once without asset I/O or network work.
/// Its eight transparent tiles include granular clumps and different ice crystals.
abstract final class HolidaySnowTexture {
  static const tileSize = 128;
  static const columns = 4;
  static const variants = 8;
  static const _bounds = ui.Rect.fromLTWH(-64, -64, 128, 128);
  static const _white = ui.Color(0xFFFFFFFF);

  // Retained for the process, shared across pages and preference toggles.
  // 512 × 256 RGBA uses 512 KiB before the small mip chain.
  static final ui.Image image = _create();

  static ui.Image _create() {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    for (var variant = 0; variant < variants; variant++) {
      canvas.save();
      canvas.translate(
        (variant % columns + 0.5) * tileSize,
        (variant ~/ columns + 0.5) * tileSize,
      );
      // A hard gutter prevents even the faintest blur tail from leaking into
      // neighboring sprites on either Skia or CanvasKit.
      canvas.clipRect(_bounds.deflate(9), doAntiAlias: false);
      _tile(canvas, variant);
      canvas.restore();
    }
    final picture = recorder.endRecording();
    try {
      // Rasterization happens once on the raster thread; no texture is rebuilt
      // while animating. Drawing the atlas does not read pixels back to the CPU.
      return picture.toImageSync(columns * tileSize, 2 * tileSize);
    } finally {
      picture.dispose();
    }
  }

  static void _tile(ui.Canvas canvas, int variant) {
    final random = math.Random(1225 + variant * 97);
    canvas.saveLayer(_bounds, ui.Paint());
    if (variant < 2) {
      _clump(canvas, random, variant);
    } else {
      _crystal(canvas, variant);
    }
    // Directional light gives the ice a bright core and cooler translucent edges.
    canvas.drawRect(
      _bounds,
      ui.Paint()
        ..blendMode = ui.BlendMode.srcIn
        ..shader = ui.Gradient.linear(
          const ui.Offset(-30, -38),
          const ui.Offset(38, 42),
          const [ui.Color(0xE8D6EDFF), _white, ui.Color(0xD9BEDCF1)],
          const [0, 0.42, 1],
        ),
    );
    // Grain changes alpha as well as color. The pits and ice chips are baked
    // into each tile, so their detail costs nothing extra on animation frames.
    final pits = ui.Paint()..blendMode = ui.BlendMode.dstOut;
    for (var grain = 0; grain < 190; grain++) {
      pits.color = _white.withValues(alpha: 0.06 + random.nextDouble() * 0.26);
      canvas.drawCircle(
        ui.Offset(
          random.nextDouble() * 110 - 55,
          random.nextDouble() * 110 - 55,
        ),
        0.6 + random.nextDouble() * 2.8,
        pits,
      );
    }
    final chips = ui.Paint()
      ..blendMode = ui.BlendMode.srcATop
      ..color = const ui.Color(0x87FFFFFF);
    for (var grain = 0; grain < 70; grain++) {
      final x = random.nextDouble() * 100 - 50;
      final y = random.nextDouble() * 100 - 50;
      canvas.drawOval(
        ui.Rect.fromCenter(
          center: ui.Offset(x, y),
          width: 0.7 + random.nextDouble() * 1.7,
          height: 1.2 + random.nextDouble() * 2.8,
        ),
        chips,
      );
    }
    canvas.restore();
  }

  static void _clump(ui.Canvas canvas, math.Random random, int variant) {
    final silhouette = ui.Path();
    for (var step = 0; step < 96; step++) {
      final angle = step * math.pi * 2 / 96;
      final radius =
          42 +
          math.sin(angle * 5 + variant) * 4 +
          math.sin(angle * 11) * 2.3 +
          random.nextDouble() * 4;
      final x = math.cos(angle) * radius;
      final y = math.sin(angle) * radius * (variant == 0 ? 0.91 : 1);
      if (step == 0) {
        silhouette.moveTo(x, y);
      } else {
        silhouette.lineTo(x, y);
      }
    }
    silhouette.close();
    canvas.drawPath(
      silhouette,
      ui.Paint()
        ..color = const ui.Color(0x42FFFFFF)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2.5),
    );
    canvas.drawPath(
      silhouette,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          const ui.Offset(-8, -10),
          65,
          const [_white, ui.Color(0xEBFFFFFF), ui.Color(0x18FFFFFF)],
          const [0, 0.58, 1],
        ),
    );
    // Frosty cracks break up the broad surface of the larger clumps.
    final facets = ui.Paint()
      ..blendMode = ui.BlendMode.dstOut
      ..color = const ui.Color(0x29FFFFFF)
      ..strokeWidth = variant == 0 ? 2.4 : 3.2
      ..strokeCap = ui.StrokeCap.round;
    for (var facet = 0; facet < 13; facet++) {
      final center = ui.Offset(
        random.nextDouble() * 50 - 25,
        random.nextDouble() * 50 - 25,
      );
      final angle = random.nextDouble() * math.pi;
      final arm = ui.Offset(math.cos(angle), math.sin(angle)) * 10;
      canvas.drawLine(center - arm, center + arm, facets);
    }
  }

  static void _crystal(ui.Canvas canvas, int variant) {
    final stems = ui.Path();
    final branches = ui.Path();
    final facets = ui.Path();
    final arms = variant == 7 ? 12 : 6;
    for (var arm = 0; arm < arms; arm++) {
      final angle = arm * math.pi * 2 / arms - math.pi / 2;
      final x = math.cos(angle);
      final y = math.sin(angle);
      final radius = variant == 7 && arm.isOdd ? 33.0 : 49.0;
      stems
        ..moveTo(0, 0)
        ..lineTo(x * radius, y * radius);
      final levels = variant == 3 ? 4 : 3;
      for (var level = 0; level < levels; level++) {
        final distance = 12 + level * (variant == 3 ? 9.0 : 12.0);
        if (distance > radius - 7) continue;
        final length = (radius - distance) * (variant == 6 ? 0.38 : 0.5);
        final cx = x * distance;
        final cy = y * distance;
        branches
          ..moveTo(cx + x * length - y * length, cy + y * length + x * length)
          ..lineTo(cx, cy)
          ..lineTo(cx + x * length + y * length, cy + y * length - x * length);
      }
      if (variant == 4 || variant == 5) {
        final width = variant == 4 ? 8.0 : 5.5;
        facets
          ..moveTo(x * 44, y * 44)
          ..lineTo(x * 24 - y * width, y * 24 + x * width)
          ..lineTo(x * 10, y * 10)
          ..lineTo(x * 24 + y * width, y * 24 - x * width)
          ..close();
      }
    }
    final edge = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round
      ..strokeWidth = 7
      ..color = const ui.Color(0x35FFFFFF)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 1.2);
    canvas.drawPath(stems, edge);
    canvas.drawPath(branches, edge);
    final ice = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round
      ..color = _white
      ..strokeWidth = variant == 6 ? 4.5 : 6.5;
    canvas.drawPath(stems, ice);
    ice.strokeWidth = variant == 3 ? 3.4 : 4.6;
    canvas.drawPath(branches, ice);
    canvas.drawPath(facets, ui.Paint()..color = const ui.Color(0xDFFFFFFF));
    final core = ui.Path();
    final coreRadius = variant == 4 ? 20.0 : 9.0;
    for (var corner = 0; corner < 6; corner++) {
      final angle = corner * math.pi / 3;
      final x = math.cos(angle) * coreRadius;
      final y = math.sin(angle) * coreRadius;
      if (corner == 0) {
        core.moveTo(x, y);
      } else {
        core.lineTo(x, y);
      }
    }
    core.close();
    canvas.drawPath(core, ui.Paint()..color = const ui.Color(0xF2FFFFFF));
  }
}
