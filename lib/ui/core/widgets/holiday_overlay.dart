import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Decorations paint above the app without taking space, focus, or pointer input.
class HolidayOverlay extends StatelessWidget {
  const HolidayOverlay({super.key, required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      if (enabled)
        const Positioned.fill(
          child: IgnorePointer(child: ExcludeSemantics(child: _HolidayScene())),
        ),
    ],
  );
}

class _HolidayScene extends StatefulWidget {
  const _HolidayScene();

  @override
  State<_HolidayScene> createState() => _HolidaySceneState();
}

class _HolidaySceneState extends State<_HolidayScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 120),
  );
  late final AppLifecycleListener _lifecycle;
  late bool _foreground;
  bool _motionAllowed = true;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        _syncAnimation();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionAllowed =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (_foreground && _motionAllowed) {
      if (!_clock.isAnimating) _clock.repeat();
    } else {
      _clock.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(
          key: const ValueKey('holiday-snow'),
          painter: _SnowPainter(_clock),
          isComplex: true,
          willChange: true,
        ),
      ),
      Positioned(
        top: MediaQuery.paddingOf(context).top,
        left: 0,
        right: 0,
        height: 64,
        child: RepaintBoundary(
          child: CustomPaint(
            key: const ValueKey('holiday-garland'),
            painter: _GarlandPainter(_clock),
            willChange: true,
          ),
        ),
      ),
    ],
  );
}

class _Snowflake {
  _Snowflake(math.Random random)
    : x = random.nextDouble(),
      y = random.nextDouble(),
      depth = random.nextDouble(),
      phase = random.nextDouble() * math.pi * 2,
      falls = 4 + random.nextInt(7),
      drifts = 2 + random.nextInt(4);

  final double x;
  final double y;
  final double depth;
  final double phase;
  final int falls;
  final int drifts;
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.clock) : super(repaint: clock);

  final Animation<double> clock;
  static final _flakes = List.generate(180, (_) => _Snowflake(_random));
  static final _random = math.Random(1225);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final count = (size.width * size.height / 12500).round().clamp(28, 180);
    final time = clock.value;
    final angle = time * math.pi * 2;
    final paint = Paint()..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final flake in _flakes.take(count)) {
      final radius = 0.8 + flake.depth * 2;
      final x =
          flake.x * (size.width + 48) -
          24 +
          math.sin(angle * flake.drifts + flake.phase) * (8 + flake.depth * 16);
      final y = ((flake.y + time * flake.falls) % 1) * (size.height + 32) - 16;
      paint.color = const Color(0xFFEAF5FF)
          .withValues(alpha: 0.16 + flake.depth * 0.44);
      if (flake.depth > 0.87) {
        // A few larger six-point crystals sit in front of the fine powder.
        paint.strokeWidth = 0.85;
        final rotation = angle * 2 + flake.phase;
        for (var spoke = 0; spoke < 3; spoke++) {
          final direction = rotation + spoke * math.pi / 3;
          final arm =
              Offset(math.cos(direction), math.sin(direction)) * (radius * 1.5);
          canvas.drawLine(Offset(x, y) - arm, Offset(x, y) + arm, paint);
        }
      } else {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.clock != clock;
}

class _GarlandPainter extends CustomPainter {
  _GarlandPainter(this.clock) : super(repaint: clock);

  final Animation<double> clock;
  static const _colors = [
    Color(0xFFFFCB70),
    Color(0xFFFF7D87),
    Color(0xFF77DDB2),
    Color(0xFF8BC7FF),
    Color(0xFFD2ABFF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final segments = math.max(1, (size.width / 260).round());
    final span = size.width / segments;
    double wireY(double x) => 5 + 17 * math.sin((x % span) / span * math.pi);
    final wire = Path()..moveTo(0, wireY(0));
    for (var x = 2.0; x <= size.width + 2; x += 2) {
      wire.lineTo(x, wireY(x));
    }
    canvas.drawPath(
      wire,
      Paint()
        ..color = const Color(0x8C061B18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.6,
    );
    canvas.drawPath(
      wire,
      Paint()
        ..color = const Color(0xFF416855)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    final bulbCount = math.max(1, (size.width / 38).floor());
    final spacing = size.width / bulbCount;
    final angle = clock.value * math.pi * 2;
    for (var index = 0; index < bulbCount; index++) {
      final x = (index + 0.5) * spacing;
      final y = wireY(x);
      final color = _colors[index % _colors.length];
      final glow =
          0.55 + 0.45 * (0.5 + 0.5 * math.sin(angle * 24 + index * 1.1));
      final sway = math.sin(angle * 12 + index * 0.8) * 0.07;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(sway);
      canvas.drawLine(
        Offset.zero,
        const Offset(0, 8),
        Paint()
          ..color = const Color(0xFF416855)
          ..strokeWidth = 1.2,
      );
      final center = const Offset(0, 15);
      final halo = Rect.fromCircle(center: center, radius: 18);
      canvas.drawCircle(
        center,
        18,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: glow * 0.32),
              color.withValues(alpha: 0),
            ],
          ).createShader(halo),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-3.2, 6, 6.4, 4),
          const Radius.circular(1.3),
        ),
        Paint()..color = const Color(0xFF9C9270),
      );
      const bulbRect = Rect.fromLTWH(-4.3, 9, 8.6, 13);
      canvas.drawOval(
        bulbRect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.3, -0.35),
            radius: 0.9,
            colors: [
              Color.lerp(color, const Color(0xFFFFFFFF), 0.7)!,
              color.withValues(alpha: 0.7 + glow * 0.3),
              color.withValues(alpha: 0.35 + glow * 0.3),
            ],
          ).createShader(bulbRect),
      );
      canvas.drawOval(
        const Rect.fromLTWH(-2.3, 10.8, 2, 4.5),
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: glow * 0.7),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _GarlandPainter oldDelegate) =>
      oldDelegate.clock != clock;
}
