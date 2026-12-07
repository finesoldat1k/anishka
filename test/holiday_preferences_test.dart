import 'dart:ui' show Tristate;

import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/holiday_overlay.dart';
import 'package:anishka/ui/core/widgets/holiday_preference_artwork.dart';
import 'package:anishka/ui/core/widgets/holiday_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'disabled atmosphere keeps its artwork without enabling page effects',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: HolidayDecorations(
              enabled: false,
              child: HolidayOverlay(
                child: SingleChildScrollView(
                  child: HolidayPreferences(enabled: false, onChanged: (_) {}),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('новогодняя атмосфера'), findsOneWidget);
      expect(find.byType(HolidayPreferenceArtwork), findsOneWidget);
      expect(find.byKey(const ValueKey('holiday-snow')), findsNothing);
      expect(find.byKey(const ValueKey('holiday-garland')), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [320.0, 390.0, 1280.0]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('holiday control fits width $width with text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final enabled = ValueNotifier(true);
        addTearDown(enabled.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: ValueListenableBuilder(
                  valueListenable: enabled,
                  builder: (context, value, _) => HolidayPreferences(
                    enabled: value,
                    onChanged: (value) => enabled.value = value,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final toggle = find.byKey(const ValueKey('holiday-decorations-switch'));
        final title = find.text('праздничное оформление');
        expect(tester.getRect(title).overlaps(tester.getRect(toggle)), isFalse);
        await tester.ensureVisible(title);
        await tester.tap(title);
        await tester.pumpAndSettle();
        expect(enabled.value, isFalse);
        expect(tester.widget<Switch>(toggle).value, isFalse);
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(enabled.value, isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'holiday setting has one labelled switch and keyboard activation',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final enabled = ValueNotifier(true);
      addTearDown(enabled.dispose);
      var changes = 0;
      var nextActions = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Column(
              children: [
                ValueListenableBuilder(
                  valueListenable: enabled,
                  builder: (context, value, _) => HolidayPreferences(
                    enabled: value,
                    onChanged: (value) {
                      changes++;
                      enabled.value = value;
                    },
                  ),
                ),
                TextButton(
                  onPressed: () => nextActions++,
                  child: const Text('следующее действие'),
                ),
              ],
            ),
          ),
        ),
      );
      final toggle = find.byKey(const ValueKey('holiday-decorations-switch'));
      final node = tester.getSemantics(toggle);
      expect(node.label, contains('праздничное оформление'));
      expect(node.flagsCollection.isToggled, Tristate.isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(enabled.value, isFalse);
      expect(changes, 1);
      expect(
        tester.getSemantics(toggle).flagsCollection.isToggled,
        Tristate.isFalse,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(changes, 1);
      expect(nextActions, 1);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(changes, 2);
      semantics.dispose();
    },
  );
}
