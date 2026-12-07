import 'package:anishka/config/discord_config.dart';
import 'package:anishka/data/services/discord/discord_presence_service.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/settings/widgets/discord_settings_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  Widget page(DiscordPresenceService presence, DiscordSettingsCard card) =>
      ChangeNotifierProvider.value(
        value: presence,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(body: SingleChildScrollView(child: card)),
        ),
      );

  testWidgets('official server invite opens externally and can be copied', (
    tester,
  ) async {
    final service = DiscordPresenceService(preferences, supported: true);
    addTearDown(service.dispose);
    Uri? opened;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      page(
        service,
        DiscordSettingsCard(
          open: (uri) async {
            opened = uri;
            return true;
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('discord-join')));
    await tester.pump();
    expect(opened.toString(), DiscordConfig.inviteUrl);
    await tester.tap(find.byKey(const ValueKey('discord-copy-invite')));
    await tester.pump();
    expect(copied, DiscordConfig.inviteUrl);
    expect(find.text('приглашение скопировано'), findsOneWidget);
  });

  testWidgets('failed browser launch keeps invitation accessible', (
    tester,
  ) async {
    final service = DiscordPresenceService(preferences, supported: false);
    addTearDown(service.dispose);
    await tester.pumpWidget(
      page(service, DiscordSettingsCard(open: (_) async => false)),
    );
    await tester.tap(find.byKey(const ValueKey('discord-join')));
    await tester.pump();
    expect(find.textContaining('скопируйте ссылку'), findsOneWidget);
    expect(find.byKey(const ValueKey('discord-copy-invite')), findsOneWidget);
    final toggle = tester.widget<Switch>(
      find.byKey(const ValueKey('discord-presence-switch')),
    );
    expect(toggle.onChanged, isNull);
  });

  testWidgets('activity toggle saves local preference immediately', (
    tester,
  ) async {
    final service = DiscordPresenceService(preferences, supported: true);
    addTearDown(service.dispose);
    await tester.pumpWidget(page(service, const DiscordSettingsCard()));
    await tester.tap(find.byKey(const ValueKey('discord-presence-switch')));
    await tester.pumpAndSettle();
    expect(service.enabled, isFalse);
    expect(preferences.getBool(DiscordPresenceService.preferenceKey), isFalse);
    expect(find.text('активность скрыта'), findsOneWidget);
  });

  testWidgets('community card fits a narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = DiscordPresenceService(preferences, supported: false);
    addTearDown(service.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(child: DiscordSettingsCard()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('официальный discord'), findsOneWidget);
  });
}
