import 'dart:ui' as ui;

import 'package:anishka/ui/core/widgets/holiday_snow_texture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('snow atlas tiles have detail and transparent gutters', (
    tester,
  ) async {
    final image = HolidaySnowTexture.image;
    final pixels = (await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
    ))!.buffer.asUint8List();
    final size = HolidaySnowTexture.tileSize;
    for (var variant = 0; variant < HolidaySnowTexture.variants; variant++) {
      final left = variant % HolidaySnowTexture.columns * size;
      final top = variant ~/ HolidaySnowTexture.columns * size;
      final alphaLevels = <int>{};
      var visible = 0;
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          final alpha = pixels[((top + y) * image.width + left + x) * 4 + 3];
          if (x < 8 || y < 8 || x >= size - 8 || y >= size - 8) {
            expect(
              alpha,
              0,
              reason: 'tile $variant must not bleed into a neighbor',
            );
          }
          if (alpha > 0) {
            visible++;
            if (x >= 32 && x < size - 32 && y >= 32 && y < size - 32) {
              alphaLevels.add(alpha);
            }
          }
        }
      }
      expect(visible / (size * size), inInclusiveRange(0.05, 0.75));
      expect(
        alphaLevels.length,
        greaterThan(48),
        reason: 'tile $variant needs translucent texture detail',
      );
    }
  });
}
