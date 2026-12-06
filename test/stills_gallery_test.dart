import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/details/widgets/stills_gallery.dart';
import 'package:anishka/ui/details/widgets/stills_viewer.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final reducedMotion in [false, true]) {
    testWidgets('stills zoom smoothly and open, reducedMotion=$reducedMotion', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reducedMotion),
            child: child!,
          ),
          home: const Scaffold(
            body: Center(child: StillsGallery(stills: ['', '', ''])),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final image = find
          .descendant(
            of: find.byType(StillsGallery),
            matching: find.byType(AppImage),
          )
          .first;
      final original = tester.getRect(image);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(2, 2));
      await mouse.moveTo(original.center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final intermediate = tester.getRect(image);
      await tester.pumpAndSettle();
      final hovered = tester.getRect(image);
      if (reducedMotion) {
        expect(hovered, original);
      } else {
        expect(intermediate.width, greaterThan(original.width));
        expect(intermediate.width, lessThan(hovered.width));
        expect(hovered.width / original.width, closeTo(1.02 * 1.045, 0.001));
        expect(hovered.center, original.center);
      }
      await mouse.moveTo(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(tester.getRect(image), original);
      await mouse.removePointer();
      await tester.tap(image);
      await tester.pumpAndSettle();
      expect(find.byType(StillsViewer), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
