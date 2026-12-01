import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anishka/core/theme/app_scroll_behavior.dart';

void main() {
  testWidgets('app scroll behavior never inserts a scrollbar', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(
          body: ListView.builder(
            itemCount: 80,
            itemBuilder: (context, index) =>
                SizedBox(height: 48, child: Text('$index')),
          ),
        ),
      ),
    );

    expect(find.byType(Scrollbar), findsNothing);
  });
}
