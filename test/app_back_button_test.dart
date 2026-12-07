import 'dart:ui' as ui;

import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'back button paints its surface and border above opaque artwork',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final capture = GlobalKey();
      const artwork = Color(0xFF507090);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: RepaintBoundary(
              key: capture,
              child: AppBackScope(
                onBack: () {},
                child: const ColoredBox(color: artwork),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bounds = tester.getRect(find.byTooltip('назад'));
      expect(bounds.size, const Size(48, 48));
      await tester.runAsync(() async {
        final boundary =
            capture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage();
        try {
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          Color pixel(int x, int y) {
            final index = (y * image.width + x) * 4;
            return Color.fromARGB(
              bytes.getUint8(index + 3),
              bytes.getUint8(index),
              bytes.getUint8(index + 1),
              bytes.getUint8(index + 2),
            );
          }

          final surface = pixel(
            bounds.left.toInt() + 4,
            bounds.center.dy.toInt(),
          );
          final expected = Color.alphaBlend(
            AppColors.backgroundLift.withValues(alpha: 0.94),
            artwork,
          );
          expect(surface.r, closeTo(expected.r, 0.01));
          expect(surface.g, closeTo(expected.g, 0.01));
          expect(surface.b, closeTo(expected.b, 0.01));
          final border = pixel(bounds.center.dx.toInt(), bounds.top.toInt());
          expect(border, isNot(surface));
          expect(border, isNot(artwork));
        } finally {
          image.dispose();
        }
      });
    },
  );
}
