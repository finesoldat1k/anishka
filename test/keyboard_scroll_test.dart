import 'package:anishka/ui/core/navigation/page_navigation.dart';
import 'package:anishka/ui/core/theme/keyboard_scroll.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late ScrollController page;

  setUp(() {
    page = ScrollController();
    addTearDown(() {
      if (page.hasClients) page.dispose();
    });
  });

  Future<void> pumpApp(
    WidgetTester tester,
    Widget body, {
    ModalRouteStack? modals,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final routeStack = modals ?? ModalRouteStack();
    await tester.pumpWidget(
      KeyboardScroll(
        modals: routeStack,
        child: MaterialApp(
          shortcuts: KeyboardScroll.shortcuts,
          actions: KeyboardScroll.actions,
          navigatorObservers: [routeStack],
          home: Scaffold(body: body),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget tallList(ScrollController controller, {int count = 100}) =>
      ListView.builder(
        controller: controller,
        itemCount: count,
        itemBuilder: (context, index) =>
            SizedBox(height: 50, child: Text('item $index')),
      );

  testWidgets('PageDown scrolls a page and PageUp scrolls back', (
    tester,
  ) async {
    await pumpApp(tester, tallList(page));

    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();
    expect(page.offset, closeTo(0.8 * page.position.viewportDimension, 1));

    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await tester.pump();
    expect(page.offset, 0);
  });

  testWidgets('up and down arrows move focus between vertical controls', (
    tester,
  ) async {
    final first = FocusNode(debugLabel: 'first control');
    final second = FocusNode(debugLabel: 'second control');
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await pumpApp(
      tester,
      FocusTraversalGroup(
        child: Column(
          children: [
            Focus(focusNode: first, child: const Text('first control')),
            Focus(focusNode: second, child: const Text('second control')),
            Expanded(child: tallList(page)),
          ],
        ),
      ),
    );
    first.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(second.hasFocus, isTrue);
    expect(page.offset, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(first.hasFocus, isTrue);
    expect(page.offset, 0);
  });

  testWidgets('Home and End jump to the loaded edges', (tester) async {
    await pumpApp(tester, tallList(page));

    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(page.offset, page.position.maxScrollExtent);

    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    expect(page.offset, 0);
  });

  testWidgets('keys scroll the list that has focus, not the page', (
    tester,
  ) async {
    final inner = ScrollController();
    addTearDown(() {
      if (inner.hasClients) inner.dispose();
    });
    await pumpApp(
      tester,
      ListView(
        controller: page,
        children: [
          const SizedBox(height: 300, child: SizedBox.expand()),
          SizedBox(
            height: 200,
            child: ListView.builder(
              controller: inner,
              itemCount: 40,
              itemBuilder: (context, index) => Focus(
                autofocus: index == 0,
                child: SizedBox(height: 40, child: Text('inner $index')),
              ),
            ),
          ),
          const SizedBox(height: 300, child: SizedBox.expand()),
        ],
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();
    expect(inner.offset, closeTo(0.8 * inner.position.viewportDimension, 1));
    expect(page.offset, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();
    expect(inner.offset, closeTo(1.6 * inner.position.viewportDimension, 1));
    expect(page.offset, 0);
  });

  testWidgets('text fields keep their own arrow, Home and End keys', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'abc');
    controller.selection = const TextSelection.collapsed(offset: 2);
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      Column(
        children: [
          TextField(controller: controller, autofocus: true),
          Expanded(child: tallList(page)),
        ],
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(controller.selection.baseOffset, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(controller.selection.baseOffset, 3);

    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    expect(controller.selection.baseOffset, 0);

    expect(page.offset, 0);
  });

  testWidgets('a widget that consumes arrows keeps them from the page', (
    tester,
  ) async {
    var consumed = 0;
    await pumpApp(
      tester,
      Column(
        children: [
          Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent &&
                  (event.logicalKey == LogicalKeyboardKey.arrowDown ||
                      event.logicalKey == LogicalKeyboardKey.arrowUp)) {
                consumed++;
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: const SizedBox(height: 40),
          ),
          Expanded(child: tallList(page)),
        ],
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(consumed, 1);
    expect(page.offset, 0);
  });

  testWidgets('a pushed page cannot scroll the offstage page behind it', (
    tester,
  ) async {
    await pumpApp(tester, tallList(page));
    final context = tester.element(find.byType(Scaffold));
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => const Scaffold(
          body: Focus(autofocus: true, child: Text('top page')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    expect(page.offset, 0);
  });

  testWidgets('modified arrow shortcuts are not consumed as page scroll', (
    tester,
  ) async {
    var sawControlArrow = false;
    await pumpApp(
      tester,
      Column(
        children: [
          Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                sawControlArrow = HardwareKeyboard.instance.isControlPressed;
                return KeyEventResult.ignored;
              }
              return KeyEventResult.ignored;
            },
            child: const SizedBox(height: 40),
          ),
          Expanded(child: tallList(page)),
        ],
      ),
    );

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

    expect(sawControlArrow, isTrue);
    expect(page.offset, 0);
  });

  testWidgets('PageDown scrolls the open dialog, not the page behind it', (
    tester,
  ) async {
    final modals = ModalRouteStack();
    final sheet = ScrollController();
    addTearDown(() {
      if (sheet.hasClients) sheet.dispose();
    });
    await pumpApp(tester, tallList(page), modals: modals);

    showDialog<void>(
      context: tester.element(find.byType(Scaffold)),
      builder: (context) => SizedBox(
        height: 300,
        child: ListView.builder(
          controller: sheet,
          itemCount: 60,
          itemBuilder: (context, index) =>
              SizedBox(height: 50, child: Text('dialog $index')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();
    expect(sheet.offset, greaterThan(0));
    expect(page.offset, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(sheet.offset, sheet.position.maxScrollExtent);
    expect(page.offset, 0);
  });

  testWidgets('a focused inner list in a modal gets the page key', (
    tester,
  ) async {
    final modals = ModalRouteStack();
    final outer = ScrollController();
    final inner = ScrollController();
    addTearDown(() {
      if (outer.hasClients) outer.dispose();
      if (inner.hasClients) inner.dispose();
    });
    await pumpApp(tester, tallList(page), modals: modals);

    showDialog<void>(
      context: tester.element(find.byType(Scaffold)),
      builder: (context) => SizedBox(
        height: 400,
        child: ListView(
          controller: outer,
          children: [
            SizedBox(
              height: 150,
              child: ListView.builder(
                controller: inner,
                itemCount: 40,
                itemBuilder: (context, index) => Focus(
                  autofocus: index == 0,
                  child: SizedBox(height: 40, child: Text('nested $index')),
                ),
              ),
            ),
            const SizedBox(height: 1000),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();

    expect(inner.offset, closeTo(0.8 * inner.position.viewportDimension, 1));
    expect(outer.offset, 0);
    expect(page.offset, 0);
  });

  testWidgets('arrow keys in a horizontal ribbon do not scroll the page', (
    tester,
  ) async {
    final ribbon = ScrollController();
    addTearDown(() {
      if (ribbon.hasClients) ribbon.dispose();
    });
    await pumpApp(
      tester,
      ListView(
        controller: page,
        children: [
          SizedBox(
            height: 150,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              controller: ribbon,
              itemCount: 30,
              itemBuilder: (context, index) => Focus(
                autofocus: index == 0,
                child: SizedBox(width: 120, child: Text('card $index')),
              ),
            ),
          ),
          ...List.generate(
            40,
            (index) => SizedBox(height: 50, child: Text('item $index')),
          ),
        ],
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(page.offset, 0);
    expect(ribbon.offset, 0);
  });

  testWidgets('keys are ignored when nothing on screen can scroll', (
    tester,
  ) async {
    await pumpApp(tester, const Center(child: Text('nothing here')));

    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    // No exception and no crash is the expectation.
  });
}
