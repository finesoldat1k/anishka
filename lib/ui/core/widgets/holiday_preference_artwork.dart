import 'dart:math' as math;

import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// The illustration stays festive when the app-wide effects are switched off.
class HolidayPreferenceArtwork extends StatelessWidget {
  const HolidayPreferenceArtwork({super.key});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _WinterPainter(
            fir: Color.lerp(AppColors.watching, AppColors.planned, .26)!,
            surface: AppColors.surface,
            light: AppColors.gold,
            accent: AppColors.planned,
            snow: AppColors.text,
          ),
        ),
      ),
    );
  }
}

/// A static, pointer-transparent garland and snow, confined to the card.
class HolidayPreferenceBackdrop extends StatelessWidget {
  const HolidayPreferenceBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _BackdropPainter(
            fir: Color.lerp(AppColors.watching, AppColors.planned, .26)!,
            light: AppColors.gold,
            accent: AppColors.planned,
            secondary: AppColors.completed,
            rose: AppColors.trailer,
            snow: AppColors.textSoft,
          ),
        ),
      ),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter({
    required this.fir,
    required this.light,
    required this.accent,
    required this.secondary,
    required this.rose,
    required this.snow,
  });

  final Color fir;
  final Color light;
  final Color accent;
  final Color secondary;
  final Color rose;
  final Color snow;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final glowCenter = Offset(size.width - 65, 100);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: [light.withValues(alpha: .09), light.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: glowCenter, radius: 140)),
    );

    // Repeated shallow swags keep the bulbs close to the edge at every width.
    final swags = math.max(1, (size.width / 280).round());
    final span = (size.width - 16) / swags;
    double wireY(double x) {
      final phase = ((x - 8) / span).clamp(0.0, swags.toDouble());
      return 8 + math.sin((phase % 1) * math.pi) * 8;
    }

    final wire = Path()..moveTo(8, wireY(8));
    for (var x = 10.0; x < size.width - 8; x += 2) {
      wire.lineTo(x, wireY(x));
    }
    wire.lineTo(size.width - 8, wireY(size.width - 8));
    canvas.drawPath(
      wire,
      Paint()
        ..color = fir.withValues(alpha: .5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final needles = Paint()
      ..color = fir.withValues(alpha: .32)
      ..strokeWidth = .8
      ..strokeCap = StrokeCap.round;
    for (var x = 12.0; x < size.width - 12; x += 12) {
      final y = wireY(x);
      canvas.drawLine(Offset(x - 3, y - 3), Offset(x + 2, y), needles);
      canvas.drawLine(Offset(x - 2, y + 3), Offset(x + 3, y), needles);
    }

    final bulbs = math.max(6, (size.width / 37).round());
    final colors = [light, accent, fir, light, rose, secondary];
    for (var i = 0; i < bulbs; i++) {
      final x = 18 + (size.width - 36) * (i + .5) / bulbs;
      final y = wireY(x);
      final drop = i.isEven ? 5.0 : 8.0;
      final bulb = Offset(x, y + drop + 3);
      final color = colors[i % colors.length];
      canvas.drawLine(
        Offset(x, y),
        Offset(x, y + drop),
        Paint()
          ..color = fir.withValues(alpha: .6)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(
        bulb,
        13,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: .22), color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: bulb, radius: 13)),
      );
      canvas.drawOval(
        Rect.fromCenter(center: bulb, width: 4.2, height: 7),
        Paint()..color = color.withValues(alpha: .95),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: bulb.translate(-.5, -.8),
          width: 1.3,
          height: 3.2,
        ),
        Paint()..color = Color.lerp(color, Colors.white, .65)!,
      );
    }

    // Snow sits in the margin and around the trees, clear of the text/control.
    final snowPaint = Paint()..color = snow.withValues(alpha: .24);
    for (var i = 0; i < 9; i++) {
      final x = size.width - 10 - ((i * 43 + 13) % 112);
      final y = 45.0 + ((i * 29 + 7) % 118);
      canvas.drawCircle(Offset(x, y), i % 3 == 0 ? 1.2 : .7, snowPaint);
    }
    _snowflake(
      canvas,
      Offset(size.width - 20, 66),
      3.2,
      snow.withValues(alpha: .4),
    );
    _snowflake(
      canvas,
      Offset(size.width - 119, 128),
      2.3,
      snow.withValues(alpha: .3),
    );
    _snowflake(canvas, const Offset(9, 66), 2.5, snow.withValues(alpha: .32));
    for (final point in [
      const Offset(12, 42),
      const Offset(7, 96),
      Offset(8, size.height - 65),
      Offset(size.width - 8, size.height - 43),
    ]) {
      canvas.drawCircle(point, .9, snowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter oldDelegate) =>
      oldDelegate.fir != fir ||
      oldDelegate.light != light ||
      oldDelegate.accent != accent ||
      oldDelegate.secondary != secondary ||
      oldDelegate.rose != rose ||
      oldDelegate.snow != snow;
}

class _WinterPainter extends CustomPainter {
  const _WinterPainter({
    required this.fir,
    required this.surface,
    required this.light,
    required this.accent,
    required this.snow,
  });

  final Color fir;
  final Color surface;
  final Color light;
  final Color accent;
  final Color snow;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    final scale = math.min(size.width / 106, size.height / 104);
    canvas.translate(
      (size.width - 106 * scale) / 2,
      (size.height - 104 * scale) / 2,
    );
    canvas.scale(scale);
    canvas.drawOval(
      const Rect.fromLTWH(7, 91, 94, 7),
      Paint()..color = snow.withValues(alpha: .1),
    );
    _tree(canvas, const Offset(24, 93), .66, .48);
    _tree(canvas, const Offset(84, 93), .76, .58);
    _tree(canvas, const Offset(54, 96), 1, 1);

    final garland = Path()
      ..moveTo(43, 46)
      ..quadraticBezierTo(53, 52, 65, 47)
      ..moveTo(37, 63)
      ..quadraticBezierTo(54, 72, 73, 65)
      ..moveTo(30, 81)
      ..quadraticBezierTo(54, 90, 79, 82);
    canvas.drawPath(
      garland,
      Paint()
        ..color = light.withValues(alpha: .45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
    for (final (point, color) in [
      (const Offset(48, 48), light),
      (const Offset(60, 49), accent),
      (const Offset(43, 66), accent),
      (const Offset(56, 68), light),
      (const Offset(69, 67), light),
      (const Offset(37, 83), light),
      (const Offset(51, 85), light),
      (const Offset(67, 85), accent),
      (const Offset(76, 83), light),
    ]) {
      canvas.drawCircle(
        point,
        4.5,
        Paint()..color = color.withValues(alpha: .14),
      );
      canvas.drawCircle(point, 1.6, Paint()..color = color);
      canvas.drawCircle(
        point.translate(-.35, -.4),
        .55,
        Paint()..color = snow.withValues(alpha: .8),
      );
    }
    canvas.drawCircle(
      const Offset(54, 14),
      15,
      Paint()
        ..shader = RadialGradient(
          colors: [light.withValues(alpha: .22), light.withValues(alpha: 0)],
        ).createShader(const Rect.fromLTWH(39, -1, 30, 30)),
    );
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + i * math.pi / 5;
      final radius = i.isEven ? 5.5 : 2.5;
      final x = 54 + math.cos(angle) * radius;
      final y = 14 + math.sin(angle) * radius;
      if (i == 0) {
        star.moveTo(x, y);
      } else {
        star.lineTo(x, y);
      }
    }
    star.close();
    canvas.drawPath(star, Paint()..color = light);
    _snowflake(canvas, const Offset(17, 24), 3, snow.withValues(alpha: .65));
    _snowflake(canvas, const Offset(91, 43), 2.5, snow.withValues(alpha: .5));
    canvas.restore();
  }

  void _tree(Canvas canvas, Offset base, double scale, double opacity) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.scale(scale);
    final color = Color.lerp(surface, fir, .48 + .2 * opacity)!;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-2, -10, 4, 11),
        const Radius.circular(1),
      ),
      Paint()..color = light.withValues(alpha: opacity * .55),
    );
    final tree = Path()
      ..moveTo(0, -77)
      ..lineTo(-15, -49)
      ..lineTo(-9, -50)
      ..lineTo(-24, -30)
      ..lineTo(-15, -32)
      ..lineTo(-32, -9)
      ..quadraticBezierTo(0, 0, 32, -9)
      ..lineTo(15, -32)
      ..lineTo(24, -30)
      ..lineTo(9, -50)
      ..lineTo(15, -49)
      ..close();
    canvas.drawPath(tree, Paint()..color = color);
    canvas.save();
    canvas.clipPath(tree);
    canvas.drawRect(
      const Rect.fromLTWH(-33, -78, 33, 78),
      Paint()..color = fir.withValues(alpha: .13 * opacity),
    );
    canvas.restore();
    final snowPaint = Paint()
      ..color = snow.withValues(alpha: .38 * opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(-15, -49)
        ..quadraticBezierTo(0, -45, 15, -49)
        ..moveTo(-24, -30)
        ..quadraticBezierTo(0, -24, 24, -30)
        ..moveTo(-32, -9)
        ..quadraticBezierTo(0, 0, 32, -9),
      snowPaint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WinterPainter oldDelegate) =>
      oldDelegate.fir != fir ||
      oldDelegate.surface != surface ||
      oldDelegate.light != light ||
      oldDelegate.accent != accent ||
      oldDelegate.snow != snow;
}

void _snowflake(Canvas canvas, Offset center, double radius, Color color) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = .8
    ..strokeCap = StrokeCap.round;
  for (var i = 0; i < 3; i++) {
    final angle = i * math.pi / 3;
    final ray = Offset(math.cos(angle), math.sin(angle)) * radius;
    canvas.drawLine(center - ray, center + ray, paint);
  }
}
