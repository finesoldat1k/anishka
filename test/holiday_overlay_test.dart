import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anishka/ui/core/widgets/holiday_overlay.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'snow and garland animate without rebuilding or blocking the page',
    (tester) async {
      final enabled = ValueNotifier(true);
      final scroll = ScrollController();
      addTearDown(enabled.dispose);
      addTearDown(scroll.dispose);
      var taps = 0;
      var builds = 0;
      final capture = GlobalKey();
      final page = Builder(
        builder: (context) {
          builds++;
          return Column(
            children: [
              TextButton(
                onPressed: () => taps++,
                child: const Text('кнопка под гирляндой'),
              ),
              Expanded(
                child: ListView.builder(
                  controller: scroll,
                  itemCount: 60,
                  itemBuilder: (context, index) =>
                      SizedBox(height: 48, child: Text('аниме $index')),
                ),
              ),
            ],
          );
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: enabled,
              child: page,
              builder: (context, enabled, child) => RepaintBoundary(
                key: capture,
                child: HolidayOverlay(enabled: enabled, child: child!),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final contentRect = tester.getRect(find.byType(ListView));
      final headerRect = tester.getRect(find.byType(TextButton));
      final garlandRect = tester.getRect(
        find.byKey(const ValueKey('holiday-garland')),
      );
      expect(garlandRect.bottom, lessThanOrEqualTo(headerRect.top));
      final originalBuilds = builds;
      final first = await _pixels(tester, capture);
      await tester.pump(const Duration(milliseconds: 800));
      expect(await _pixels(tester, capture), isNot(orderedEquals(first)));
      expect(builds, originalBuilds);
      await tester.tap(find.text('кнопка под гирляндой'));
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pump(const Duration(seconds: 1));
      expect(taps, 1);
      expect(scroll.offset, greaterThan(0));

      enabled.value = false;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('holiday-snow')), findsNothing);
      expect(find.byKey(const ValueKey('holiday-garland')), findsNothing);
      final undecoratedRect = tester.getRect(find.byType(ListView));
      expect(undecoratedRect.bottom, contentRect.bottom);
      expect(undecoratedRect.width, contentRect.width);
      expect(undecoratedRect.top, contentRect.top - garlandRect.height);
      expect(builds, originalBuilds);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('miniature decorations stay static and never start a timeline', (
    tester,
  ) async {
    final capture = GlobalKey();
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: HolidayDecorations(
              enabled: true,
              child: RepaintBoundary(
                key: capture,
                child: HolidayDecorationPreview(
                  child: SizedBox(
                    width: 220,
                    height: 110,
                    child: ColoredBox(
                      color: const Color(0xFF10151D),
                      child: Center(
                        child: TextButton(
                          onPressed: () => taps++,
                          child: const Text('предпросмотр'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('holiday-preview-snow')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('holiday-preview-garland')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('holiday-snow')), findsNothing);
    expect(find.byKey(const ValueKey('holiday-garland')), findsNothing);
    final first = await _pixels(tester, capture);
    await tester.pump(const Duration(seconds: 2));
    expect(await _pixels(tester, capture), orderedEquals(first));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.tap(find.text('предпросмотр'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reduced motion keeps decorations still and schedules no animation',
    (tester) async {
      final capture = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: RepaintBoundary(
            key: capture,
            child: const HolidayOverlay(
              enabled: true,
              child: ColoredBox(color: Color(0xFF10151D)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('holiday-garland')), findsOneWidget);
      expect(find.byKey(const ValueKey('holiday-snow')), findsNothing);
      final first = await _pixels(tester, capture);
      await tester.pump(const Duration(seconds: 2));
      expect(await _pixels(tester, capture), orderedEquals(first));
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('holiday animation stops while the application is hidden', (
    tester,
  ) async {
    final capture = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: capture,
          child: const HolidayOverlay(
            enabled: true,
            child: ColoredBox(color: Color(0xFF10151D)),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    await tester.pump();
    final paused = await _pixels(tester, capture);
    await tester.pump(const Duration(seconds: 2));
    expect(await _pixels(tester, capture), orderedEquals(paused));
    expect(tester.binding.transientCallbackCount, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(await _pixels(tester, capture), isNot(orderedEquals(paused)));
    expect(tester.takeException(), isNull);
  });

  testWidgets('snow paints above opaque search and page content', (
    tester,
  ) async {
    final capture = GlobalKey();
    final search = GlobalKey();
    final foreground = GlobalKey();
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF10151D),
          body: RepaintBoundary(
            key: capture,
            child: HolidayOverlay(
              enabled: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 64,
                    child: ColoredBox(
                      key: search,
                      color: const Color(0xFF193753),
                      child: const TextField(
                        decoration: InputDecoration(hintText: 'поиск аниме'),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ColoredBox(
                      key: foreground,
                      color: const Color(0xFF193753),
                      child: Center(
                        child: TextButton(
                          onPressed: () => taps++,
                          child: const Text('карточка аниме'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final size = tester.getSize(find.byKey(capture));
    final regions = [
      tester.getRect(find.byKey(search)).deflate(4),
      tester.getRect(find.byKey(foreground)).deflate(32),
    ];
    final first = await _pixels(tester, capture);
    for (final seconds in [1, 3, 7]) {
      await tester.pump(Duration(seconds: seconds));
      final current = await _pixels(tester, capture);
      for (final region in regions) {
        expect(
          _region(current, size, region),
          isNot(orderedEquals(_region(first, size, region))),
          reason: 'snow must remain visible over opaque search and content',
        );
      }
    }
    await tester.tap(find.text('карточка аниме'));
    await tester.pump();
    expect(taps, 1);
    await tester.enterText(find.byType(TextField), 'зимнее аниме');
    await tester.pump();
    expect(find.text('зимнее аниме'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'snow stays visible in the center and adapts to window resizing',
    (tester) async {
      final capture = GlobalKey();
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.black,
            body: RepaintBoundary(
              key: capture,
              child: const HolidayOverlay(
                enabled: true,
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      for (final size in [
        const Size(390, 844),
        const Size(1280, 900),
        const Size(2560, 1440),
        const Size(320, 568),
      ]) {
        tester.view.physicalSize = size;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        final snow = tester.getRect(find.byKey(const ValueKey('holiday-snow')));
        final pixels = await _pixels(tester, capture);
        for (final third in [0, 1, 2]) {
          final area = Rect.fromLTWH(
            snow.left + snow.width * third / 3,
            snow.top + 16,
            snow.width / 3,
            snow.height - 32,
          );
          final region = _region(pixels, size, area);
          var visible = 0;
          for (var pixel = 0; pixel < region.length; pixel += 4) {
            if (region[pixel] >= 40) visible++;
          }
          expect(
            visible / (region.length / 4),
            inInclusiveRange(0.002, 0.035),
            reason:
                'snow must be visible across the canvas at $size, third=$third',
          );
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(768, 1024),
    const Size(1280, 900),
    const Size(1920, 1080),
    const Size(844, 390),
    const Size(320, 240),
  ]) {
    testWidgets('garland clears controls and safe areas at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final sideInset = size.width > size.height ? 24.0 : 0.0;
      final insets = EdgeInsets.fromLTRB(sideInset, 44, sideInset, 24);
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: insets,
              viewPadding: insets,
              textScaler: TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: HolidayOverlay(
              enabled: true,
              child: SafeArea(
                child: Column(
                  children: [
                    TextButton(
                      key: const ValueKey('top-control'),
                      onPressed: () => taps++,
                      child: const Text('поиск'),
                    ),
                    const Expanded(child: SizedBox.expand()),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final garland = tester.getRect(
        find.byKey(const ValueKey('holiday-garland')),
      );
      final control = tester.getRect(find.byKey(const ValueKey('top-control')));
      expect(garland.top, insets.top);
      expect(garland.left, insets.left);
      expect(garland.right, size.width - insets.right);
      expect(garland.height, lessThanOrEqualTo(28));
      expect(garland.bottom, lessThanOrEqualTo(control.top));
      await tester.tap(find.byKey(const ValueKey('top-control')));
      await tester.pump();
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }

  for (final kind in ['dialog', 'sheet', 'viewer']) {
    testWidgets('decorations stop under a $kind and return after closing', (
      tester,
    ) async {
      late BuildContext pageContext;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              HolidayDecorations(enabled: true, child: child!),
          home: Scaffold(
            body: HolidayOverlay(
              child: Builder(
                builder: (context) {
                  pageContext = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final garland = find.byKey(const ValueKey('holiday-garland'));
      expect(garland, findsOneWidget);
      final contentRect = tester.getRect(find.byType(HolidayOverlay));
      switch (kind) {
        case 'dialog':
          showDialog<void>(
            context: pageContext,
            builder: (_) => const AlertDialog(content: Text('диалог')),
          );
        case 'sheet':
          showModalBottomSheet<void>(
            context: pageContext,
            builder: (_) => const SizedBox(height: 200),
          );
        case 'viewer':
          Navigator.of(pageContext).push(
            MaterialPageRoute<void>(
              builder: (_) => const ColoredBox(color: Colors.black),
            ),
          );
      }
      await tester.pumpAndSettle();
      expect(garland, findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      Navigator.of(pageContext).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(garland, findsOneWidget);
      expect(tester.getRect(find.byType(HolidayOverlay)), contentRect);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('closing a nested dialog does not resume the covered page', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: const Scaffold(
          body: HolidayOverlay(enabled: true, child: SizedBox.expand()),
        ),
      ),
    );
    final context = navigator.currentContext!;
    showDialog<void>(
      context: context,
      builder: (_) => const AlertDialog(content: Text('первый')),
    );
    await tester.pumpAndSettle();
    showDialog<void>(
      context: context,
      builder: (_) => const AlertDialog(content: Text('второй')),
    );
    await tester.pumpAndSettle();
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('первый'), findsOneWidget);
    expect(find.byKey(const ValueKey('holiday-garland')), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('holiday-garland')), findsOneWidget);
  });

  testWidgets(
    'snow stays visible with the keyboard and preserves text, selection and focus',
    (tester) async {
      final keyboard = ValueNotifier(false);
      final enabled = ValueNotifier(true);
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(keyboard.dispose);
      addTearDown(enabled.dispose);
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => ValueListenableBuilder(
            valueListenable: keyboard,
            builder: (context, visible, _) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                viewInsets: EdgeInsets.only(bottom: visible ? 250 : 0),
              ),
              child: HolidayDecorations(enabled: true, child: child!),
            ),
          ),
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: enabled,
              child: Align(
                alignment: Alignment.topCenter,
                child: TextField(controller: controller, focusNode: focus),
              ),
              builder: (context, active, child) =>
                  HolidayOverlay(enabled: active, child: child!),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'зимнее аниме');
      controller.selection = const TextSelection.collapsed(offset: 6);
      keyboard.value = true;
      await tester.pump();
      expect(find.byKey(const ValueKey('holiday-snow')), findsOneWidget);
      expect(find.byKey(const ValueKey('holiday-garland')), findsOneWidget);
      for (var iteration = 0; iteration < 6; iteration++) {
        enabled.value = !enabled.value;
        await tester.pump();
        await tester.pump();
        expect(
          find.byKey(const ValueKey('holiday-snow')),
          enabled.value ? findsOneWidget : findsNothing,
        );
        expect(focus.hasFocus, isTrue);
        expect(controller.text, 'зимнее аниме');
        expect(controller.selection.baseOffset, 6);
      }
      focus.unfocus();
      keyboard.value = false;
      await tester.pump();
      expect(find.byKey(const ValueKey('holiday-garland')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'accessibility and ticker changes stop and restart animation live',
    (tester) async {
      final mode = ValueNotifier(0);
      addTearDown(mode.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => ValueListenableBuilder(
            valueListenable: mode,
            builder: (context, mode, _) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: mode == 1,
                accessibleNavigation: mode == 2,
                highContrast: mode == 3,
              ),
              child: TickerMode(enabled: mode != 4, child: child!),
            ),
          ),
          home: const Scaffold(
            body: HolidayOverlay(enabled: true, child: SizedBox.expand()),
          ),
        ),
      );
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      for (var value = 1; value <= 4; value++) {
        mode.value = value;
        await tester.pumpAndSettle();
        expect(tester.binding.transientCallbackCount, 0);
        expect(find.byKey(const ValueKey('holiday-garland')), findsOneWidget);
        if (value != 4) {
          expect(find.byKey(const ValueKey('holiday-snow')), findsNothing);
        }
        mode.value = 0;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.binding.transientCallbackCount, greaterThan(0));
        expect(find.byKey(const ValueKey('holiday-snow')), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('decoration adds no keyboard stops or spoken labels', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HolidayOverlay(
            enabled: true,
            child: Align(
              alignment: Alignment.topLeft,
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('доступная кнопка'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(taps, 1);
    expect(find.bySemanticsLabel('доступная кнопка'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('holiday|снег|гирлянда')),
      findsNothing,
    );
    semantics.dispose();
  });
}

Uint8List _region(Uint8List pixels, Size size, Rect region) {
  const scale = 0.5;
  final imageWidth = (size.width * scale).ceil();
  final left = (region.left * scale).ceil();
  final right = (region.right * scale).floor();
  final top = (region.top * scale).ceil();
  final bottom = (region.bottom * scale).floor();
  final result = BytesBuilder(copy: false);
  for (var y = top; y < bottom; y++) {
    result.add(
      pixels.sublist((y * imageWidth + left) * 4, (y * imageWidth + right) * 4),
    );
  }
  return result.takeBytes();
}

Future<Uint8List> _pixels(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 0.5);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        return data!.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    }))!;
