import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_config_store.dart';
import 'package:anishka/data/storage/app_data_files.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/onboarding_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/holiday_snow_painter.dart';
import 'package:anishka/ui/core/widgets/theme_choices.dart';
import 'package:anishka/ui/onboarding/onboarding_screen.dart';
import 'package:anishka/ui/onboarding/view_models/onboarding_view_model.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppColors.activate(ThemePalette.defaultPalette);
  });

  test(
    'completion survives recreation and concurrent calls share the write',
    () async {
      final preferences = await SharedPreferences.getInstance();
      final onboarding = OnboardingStore(preferences);
      addTearDown(onboarding.dispose);
      expect(onboarding.completed, isFalse);
      final first = onboarding.complete();
      expect(onboarding.complete(), same(first));
      await first;
      final restored = OnboardingStore(preferences);
      addTearDown(restored.dispose);
      expect(restored.completed, isTrue);
    },
  );

  test(
    'theme previews live and discarding leaves saved preferences intact',
    () async {
      final stores = await _Stores.create();
      stores.settings.selectTheme('forest');
      stores.playback.setVolume(37);
      final model = stores.model();
      model
        ..setTheme('ocean')
        ..setViewMode(AnimeViewMode.list)
        ..setTextSize(AppTextSize.large)
        ..setHolidayDecorations(true)
        ..setQuality(VideoQualityPreference.q720)
        ..setAudioLanguage(AudioLanguagePreference.japanese)
        ..setSubtitles(SubtitlePreference.english);
      expect(stores.settings.themeId, 'forest');
      expect(stores.settings.themePalette, same(ThemePalette.ocean));
      expect(stores.settings.viewMode, AnimeViewMode.grid);
      expect(stores.settings.holidayDecorations, isFalse);
      expect(stores.playback.quality, VideoQualityPreference.auto);
      model.dispose();
      expect(stores.settings.themeId, 'forest');
      expect(stores.settings.themePalette, same(ThemePalette.forest));
      expect(stores.playback.volume, 37);
      expect(stores.settings.holidayDecorations, isFalse);
      expect(stores.onboarding.completed, isFalse);
    },
  );

  test('discarding setup preserves a newer theme preview', () async {
    final stores = await _Stores.create();
    final model = stores.model();
    model.setTheme('ocean');
    stores.settings.previewTheme(ThemePalette.forest);
    model.dispose();
    expect(stores.settings.themePalette, same(ThemePalette.forest));
  });

  test(
    'draft starts from existing settings and applies only basic preferences',
    () async {
      final stores = await _Stores.create();
      stores.settings
        ..selectTheme('forest')
        ..setHolidayDecorations(true);
      stores.playback
        ..setQuality(VideoQualityPreference.q480)
        ..setVolume(37)
        ..setAutoNextEpisode(true);
      final model = stores.model();
      addTearDown(model.dispose);
      expect(model.themeId, 'forest');
      expect(model.holidayDecorations, isTrue);
      expect(model.quality, VideoQualityPreference.q480);
      model
        ..setTheme('ocean')
        ..setViewMode(AnimeViewMode.list)
        ..setTextSize(AppTextSize.large)
        ..setQuality(VideoQualityPreference.q720)
        ..setAudioLanguage(AudioLanguagePreference.japanese)
        ..setSubtitles(SubtitlePreference.english);
      expect(await model.finish(), isTrue);
      expect(stores.settings.themeId, 'ocean');
      expect(stores.settings.themePalette, same(ThemePalette.ocean));
      expect(stores.settings.viewMode, AnimeViewMode.list);
      expect(stores.settings.textSize, AppTextSize.large);
      expect(stores.settings.holidayDecorations, isTrue);
      expect(stores.playback.quality, VideoQualityPreference.q720);
      expect(stores.playback.audioLanguage, AudioLanguagePreference.japanese);
      expect(stores.playback.subtitles, SubtitlePreference.english);
      expect(stores.playback.volume, 37);
      expect(stores.playback.autoNextEpisode, isTrue);
      expect(stores.onboarding.completed, isTrue);
    },
  );

  test(
    'quick start completes setup while keeping current preferences',
    () async {
      final stores = await _Stores.create();
      final model = stores.model();
      addTearDown(model.dispose);
      model
        ..setTheme('ocean')
        ..setHolidayDecorations(true);
      expect(await model.finish(applyChanges: false), isTrue);
      expect(stores.settings.themeId, 'graphite');
      expect(stores.settings.holidayDecorations, isFalse);
      expect(stores.settings.themePalette, same(ThemePalette.defaultPalette));
      expect(stores.onboarding.completed, isTrue);
    },
  );

  for (final initiallyEnabled in [false, true]) {
    test('setup saves holiday atmosphere from $initiallyEnabled', () async {
      final files = _MemoryFiles();
      final stores = await _Stores.create(files: files);
      stores.settings.setHolidayDecorations(initiallyEnabled);
      final model = stores.model();
      addTearDown(model.dispose);
      expect(model.holidayDecorations, initiallyEnabled);
      model.setHolidayDecorations(!initiallyEnabled);
      expect(stores.settings.holidayDecorations, initiallyEnabled);
      expect(await model.finish(), isTrue);
      expect(stores.settings.holidayDecorations, !initiallyEnabled);
      expect(
        jsonDecode(
          files.contents['config.json']!,
        )['settings']['appearance']['holidayDecorations'],
        !initiallyEnabled,
      );
    });
  }

  test('first launch completes only after config writes finish', () async {
    final files = _MemoryFiles();
    final stores = await _Stores.create(files: files);
    final model = stores.model();
    addTearDown(model.dispose);
    files.gate = Completer<void>();
    model.setQuality(VideoQualityPreference.q720);
    final saving = model.finish();
    await Future<void>.delayed(Duration.zero);
    expect(model.saving, isTrue);
    expect(stores.onboarding.completed, isFalse);
    files.gate!.complete();
    expect(await saving, isTrue);
    expect(stores.onboarding.completed, isTrue);
    expect(
      jsonDecode(
        files.contents['config.json']!,
      )['settings']['playback']['quality'],
      'q720',
    );
  });

  test(
    'failed config saving leaves setup open and can be retried unchanged',
    () async {
      final files = _MemoryFiles();
      final stores = await _Stores.create(files: files);
      final model = stores.model();
      addTearDown(model.dispose);
      files.failWrites = true;
      model.setTheme('ocean');
      expect(await model.finish(), isFalse);
      expect(model.error, isNotNull);
      expect(stores.onboarding.completed, isFalse);
      files.failWrites = false;
      expect(await model.finish(), isTrue);
      expect(model.error, isNull);
      expect(stores.onboarding.completed, isTrue);
      expect(
        jsonDecode(
          files.contents['config.json']!,
        )['settings']['appearance']['themeId'],
        'ocean',
      );
    },
  );

  test(
    'duplicate saves are ignored and a disposed model publishes no result',
    () async {
      final preferences = await SharedPreferences.getInstance();
      final onboarding = _DelayedCompletion(preferences);
      final stores = await _Stores.create(onboarding: onboarding);
      final model = stores.model();
      var notifications = 0;
      model.addListener(() => notifications++);
      final saving = model.finish();
      expect(await model.finish(), isFalse);
      expect(onboarding.calls, 1);
      model.dispose();
      onboarding.ready.complete();
      expect(await saving, isFalse);
      expect(notifications, 1);
    },
  );

  for (final canExit in [false, true]) {
    testWidgets('Enter advances and finishes setup once, canExit=$canExit', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final preferences = await SharedPreferences.getInstance();
      final completion = _DelayedCompletion(preferences);
      final stores = await _Stores.create(onboarding: completion);
      await _pumpSetup(tester, stores, canExit: canExit);
      await _choose(tester, 'theme-choice-ocean');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('welcome-step-1')), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('welcome-step-2')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('welcome-step-3')), findsOneWidget);

      await _choose(tester, 'welcome-review-edit-0');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('welcome-step-3')), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(completion.calls, 1);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      completion.ready.complete();
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(stores.settings.themeId, 'ocean');
      expect(completion.completed, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Enter does not advance setup behind a dialog or with Control', (
    tester,
  ) async {
    final stores = await _Stores.create();
    await _pumpSetup(tester, stores);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('welcome-step-0')), findsOneWidget);

    unawaited(
      showDialog<void>(
        context: tester.element(find.byType(OnboardingScreen)),
        builder: (_) => const AlertDialog(content: Text('диалог')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('welcome-step-1')), findsNothing);
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('welcome-step-0')), findsOneWidget);
    await _leaveSetup(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'app theme and review follow the draft and back restores the saved theme',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stores = await _Stores.create();
      await _pumpSetup(tester, stores);
      final background = AppColors.background;
      await _choose(tester, 'theme-choice-ocean');
      final setupContext = tester.element(find.byType(OnboardingScreen));
      expect(
        Theme.of(setupContext).colorScheme.surface,
        Color(ThemePalette.ocean['surface']),
      );
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        Color(ThemePalette.ocean['background']),
      );
      final preview = tester.widget<Container>(
        find.byKey(const ValueKey('welcome-appearance-preview')),
      );
      expect(
        (preview.decoration as BoxDecoration).color,
        Color(ThemePalette.ocean['background']),
      );
      await _choose(tester, 'welcome-next');
      expect(find.text('новогодняя атмосфера'), findsOneWidget);
      await _choose(tester, 'holiday-decorations-switch');
      expect(stores.settings.holidayDecorations, isFalse);
      await _choose(tester, 'catalog-view-list');
      expect(
        find.byKey(const ValueKey('welcome-preview-list')),
        findsOneWidget,
      );
      final regularText = tester.getSize(find.text('аниме на вечер')).height;
      await _choose(tester, 'appearance-scale-AppTextSize-AppTextSize.large');
      expect(
        tester.getSize(find.text('аниме на вечер')).height,
        greaterThan(regularText),
      );
      expect(stores.settings.themeId, 'graphite');
      expect(stores.settings.textSize, AppTextSize.standard);
      expect(AppColors.background, Color(ThemePalette.ocean['background']));
      await _choose(tester, 'welcome-go-2');
      await _choose(tester, 'preferred-quality-q720');
      await _choose(tester, 'welcome-next');
      final review = find.byKey(const ValueKey('welcome-review'));
      for (final label in [
        'океан',
        'список · крупный текст',
        '720p · аудио: авто · субтитры: авто',
      ]) {
        expect(
          find.descendant(of: review, matching: find.text(label)),
          findsOneWidget,
        );
      }
      await _choose(tester, 'welcome-review-edit-0');
      expect(find.byKey(const ValueKey('welcome-step-0')), findsOneWidget);
      expect(
        tester.widget<ThemeChoices>(find.byType(ThemeChoices)).selectedId,
        'ocean',
      );
      await _choose(tester, 'welcome-next');
      expect(find.byKey(const ValueKey('welcome-step-3')), findsOneWidget);
      await _choose(tester, 'welcome-go-1');
      expect(
        find.byKey(const ValueKey('welcome-preview-list')),
        findsOneWidget,
      );
      await _leaveSetup(tester);
      expect(stores.settings.themeId, 'graphite');
      expect(AppColors.background, background);
      expect(stores.settings.holidayDecorations, isFalse);
      expect(stores.playback.quality, VideoQualityPreference.auto);
      expect(stores.onboarding.completed, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  for (final canExit in [false, true]) {
    testWidgets(
      'holiday effects preview live without saving, canExit=$canExit',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final stores = await _Stores.create();
        await _pumpSetup(tester, stores, canExit: canExit);
        await _choose(tester, 'welcome-go-1');
        final snow = find.byKey(const ValueKey('holiday-snow'));
        final garland = find.byKey(const ValueKey('holiday-garland'));
        final previewSnow = find.byKey(const ValueKey('holiday-preview-snow'));
        final previewGarland = find.byKey(
          const ValueKey('holiday-preview-garland'),
        );
        expect(snow, findsNothing);
        expect(garland, findsNothing);
        expect(previewSnow, findsNothing);
        expect(previewGarland, findsNothing);

        await _choose(tester, 'holiday-decorations-switch');
        expect(snow, findsOneWidget);
        expect(garland, findsOneWidget);
        expect(previewSnow, findsOneWidget);
        expect(previewGarland, findsOneWidget);
        expect(stores.settings.holidayDecorations, isFalse);
        final clock =
            (tester.widget<CustomPaint>(snow).painter! as HolidaySnowPainter)
                .clock;
        final before = clock.value;
        await tester.pump(const Duration(milliseconds: 600));
        expect(clock.value, greaterThan(before));
        await _choose(tester, 'welcome-go-2');
        expect(snow, findsOneWidget);
        await _choose(tester, 'welcome-go-1');
        await _choose(tester, 'holiday-decorations-switch');
        expect(snow, findsNothing);
        expect(garland, findsNothing);
        expect(previewSnow, findsNothing);
        expect(previewGarland, findsNothing);
        expect(tester.binding.transientCallbackCount, 0);

        await _choose(tester, 'holiday-decorations-switch');
        if (canExit) {
          await _leaveSetup(tester);
        } else {
          await _choose(tester, 'welcome-go-3');
          await _choose(tester, 'welcome-secondary');
        }
        expect(find.byType(OnboardingScreen), findsNothing);
        expect(stores.settings.holidayDecorations, isFalse);
        expect(snow, findsNothing);
        expect(garland, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'previewed text keeps the same size after saving that preference',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stores = await _Stores.create();
      await _pumpSetup(tester, stores);
      await _choose(tester, 'welcome-go-1');
      await _choose(tester, 'catalog-view-list');
      await _choose(tester, 'appearance-scale-AppTextSize-AppTextSize.large');
      final draftText = tester.getSize(find.text('аниме на вечер')).height;
      await _leaveSetup(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      stores.settings.setTextSize(AppTextSize.large);
      await _pumpSetup(tester, stores);
      await _choose(tester, 'welcome-go-1');
      await _choose(tester, 'catalog-view-list');
      expect(
        tester.getSize(find.text('аниме на вечер')).height,
        closeTo(draftText, 0.01),
      );
      await _choose(
        tester,
        'appearance-scale-AppTextSize-AppTextSize.standard',
      );
      expect(
        tester.getSize(find.text('аниме на вечер')).height,
        lessThan(draftText),
      );
      await _leaveSetup(tester);
      expect(stores.settings.textSize, AppTextSize.large);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'setting up later from the last step discards draft preferences',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stores = await _Stores.create();
      await _pumpSetup(tester, stores, canExit: false);
      await _choose(tester, 'theme-choice-ocean');
      await _choose(tester, 'welcome-go-1');
      await _choose(tester, 'holiday-decorations-switch');
      await _choose(tester, 'welcome-go-2');
      await _choose(tester, 'preferred-quality-q720');
      await _choose(tester, 'welcome-next');
      expect(find.text('настроить позже'), findsOneWidget);
      await _choose(tester, 'welcome-secondary');
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(stores.onboarding.completed, isTrue);
      expect(stores.settings.themeId, 'graphite');
      expect(stores.settings.holidayDecorations, isFalse);
      expect(
        AppColors.background,
        Color(ThemePalette.defaultPalette['background']),
      );
      expect(stores.playback.quality, VideoQualityPreference.auto);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'phone sections and review return directly to the chosen controls',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stores = await _Stores.create();
      await _pumpSetup(tester, stores);
      await _choose(tester, 'theme-choice-monochrome');
      await _choose(tester, 'welcome-next');
      await _choose(tester, 'holiday-decorations-switch');
      await _choose(tester, 'welcome-go-2');
      await _choose(tester, 'preferred-audio-japanese');
      await _choose(tester, 'preferred-subtitles-off');
      await _choose(tester, 'welcome-next');
      expect(find.byKey(const ValueKey('welcome-step-3')), findsOneWidget);
      expect(find.text('включена · снег и огоньки'), findsOneWidget);
      await _choose(tester, 'welcome-review-edit-holiday');
      expect(find.byKey(const ValueKey('welcome-step-1')), findsOneWidget);
      expect(
        tester
            .widget<Switch>(
              find.byKey(const ValueKey('holiday-decorations-switch')),
            )
            .value,
        isTrue,
      );
      await _choose(tester, 'welcome-next');
      for (final step in [0, 1, 2]) {
        await _choose(tester, 'welcome-review-edit-$step');
        expect(find.byKey(ValueKey('welcome-step-$step')), findsOneWidget);
        await _choose(tester, 'welcome-next');
        expect(find.byKey(const ValueKey('welcome-step-3')), findsOneWidget);
      }
      await _choose(tester, 'welcome-next');
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(stores.settings.themeId, 'monochrome');
      expect(stores.settings.holidayDecorations, isTrue);
      expect(stores.playback.audioLanguage, AudioLanguagePreference.japanese);
      expect(stores.playback.subtitles, SubtitlePreference.off);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(390, 844), 1.8),
    (const Size(1280, 900), 1.0),
    (const Size(844, 390), 1.0),
    (const Size(320, 640), 2.0),
    (const Size(320, 568), 3.0),
  ]) {
    testWidgets('setup steps and actions fit $size at text scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      addTearDown(tester.view.reset);
      final stores = await _Stores.create();
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const OnboardingScreen(canExit: true),
          ),
          GoRoute(
            path: '/settings',
            builder: (_, _) => const Scaffold(body: Text('настройки')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppSettingsStore>.value(
              value: stores.settings,
            ),
            ChangeNotifierProvider<PlaybackSettingsStore>.value(
              value: stores.playback,
            ),
          ],
          child: MaterialApp.router(
            theme: buildAppTheme(palette: stores.settings.themePalette),
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (var step = 0; step < OnboardingViewModel.stepCount; step++) {
        expect(find.byKey(ValueKey('welcome-step-$step')), findsOneWidget);
        expect(tester.takeException(), isNull);
        final next = find.byKey(const ValueKey('welcome-next'));
        final original = tester.getRect(next);
        expect(original.bottom, lessThanOrEqualTo(size.height - 16));
        expect(next.hitTestable(), findsOneWidget);
        await tester.drag(
          find.byKey(const ValueKey('welcome-content')),
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(next), original);
        if (step < OnboardingViewModel.stepCount - 1) {
          await tester.tap(next);
          await tester.pumpAndSettle();
        }
      }
      await _leaveSetup(tester);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(stores.onboarding.completed, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _leaveSetup(WidgetTester tester) async {
  await tester.tap(
    find
        .descendant(
          of: find.byType(AppBackScope),
          matching: find.byType(AppBackButton),
        )
        .last,
  );
  await _settleSetup(tester);
}

Future<void> _choose(WidgetTester tester, String key) async {
  if (key.startsWith('welcome-go-') &&
      find.byKey(ValueKey(key)).evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('welcome-sections')));
    await _settleSetup(tester);
  }
  final choice = find.byKey(ValueKey(key));
  await tester.ensureVisible(choice);
  await tester.tap(choice);
  await _settleSetup(tester);
}

Future<void> _settleSetup(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
  if (find.byKey(const ValueKey('holiday-snow')).evaluate().isEmpty) {
    await tester.pumpAndSettle();
  }
}

Future<void> _pumpSetup(
  WidgetTester tester,
  _Stores stores, {
  bool canExit = true,
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => OnboardingScreen(
          onboarding: stores.onboarding,
          canExit: canExit,
          nextLocation: '/settings',
        ),
      ),
      GoRoute(
        path: '/settings',
        builder: (_, _) => const Scaffold(body: Text('настройки')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppSettingsStore>.value(value: stores.settings),
        ChangeNotifierProvider<PlaybackSettingsStore>.value(
          value: stores.playback,
        ),
      ],
      child: ListenableBuilder(
        listenable: stores.settings,
        builder: (context, _) => MaterialApp.router(
          theme: buildAppTheme(palette: stores.settings.themePalette),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(stores.settings.textSize.scale),
            ),
            child: child!,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _Stores {
  _Stores(this.settings, this.playback, this.onboarding);
  final AppSettingsStore settings;
  final PlaybackSettingsStore playback;
  final OnboardingStore onboarding;

  static Future<_Stores> create({
    _MemoryFiles? files,
    OnboardingStore? onboarding,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final config = files == null
        ? null
        : await AppConfigStore.open(
            files: files,
            themeIds: AppThemeDefinition.builtIns
                .map((theme) => theme.id)
                .toSet(),
          );
    if (config != null) addTearDown(config.dispose);
    final settings = AppSettingsStore(preferences, config: config);
    final playback = PlaybackSettingsStore(preferences, config: config);
    final setup = onboarding ?? OnboardingStore(preferences);
    addTearDown(settings.dispose);
    addTearDown(playback.dispose);
    addTearDown(setup.dispose);
    return _Stores(settings, playback, setup);
  }

  OnboardingViewModel model() => OnboardingViewModel(
    settings: settings,
    playback: playback,
    onboarding: onboarding,
  );
}

class _DelayedCompletion extends OnboardingStore {
  _DelayedCompletion(super.preferences);
  final ready = Completer<void>();
  var calls = 0;

  @override
  Future<void> complete() async {
    calls++;
    await ready.future;
    await super.complete();
  }
}

class _MemoryFiles implements AppDataFiles {
  final contents = <String, String>{};
  bool failWrites = false;
  Completer<void>? gate;
  @override
  String get directory => '/memory';
  @override
  bool get isVirtual => true;
  @override
  String pathFor(String name) => '$directory/$name';
  @override
  Future<String?> read(String name, {int maxBytes = 8 * 1024 * 1024}) async =>
      contents[name];
  @override
  Future<void> writeAtomic(String name, String value) async {
    await gate?.future;
    if (failWrites) throw StateError('write failed');
    contents[name] = value;
  }

  @override
  Future<void> delete(String name) async {
    contents.remove(name);
  }

  @override
  Future<List<String>> listLibraryAnime() async => const [];

  @override
  Future<List<String>> listThemes() async => [];
  @override
  Stream<void> watchThemes() => const Stream.empty();
}
