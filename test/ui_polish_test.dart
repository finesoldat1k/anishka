import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anishka/ui/widgets/skeleton.dart';

void main() {
  testWidgets('skeleton highlight keeps moving', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: SkeletonBox(width: 120, height: 40)),
        ),
      ),
    );

    LinearGradient gradient() {
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(SkeletonBox),
          matching: find.byType(Container),
        ),
      );
      return (container.decoration! as BoxDecoration).gradient!
          as LinearGradient;
    }

    final first = gradient().begin;
    await tester.pump(const Duration(milliseconds: 360));
    final second = gradient().begin;

    expect(second, isNot(first));
  });
}
