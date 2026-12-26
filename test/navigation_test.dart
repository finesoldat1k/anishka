import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anishka/app/anishka_app.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/onboarding_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/navigation/app_transition_page.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/anime_card.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/app_background.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/catalog_search_field.dart';
import 'package:anishka/ui/core/widgets/episode_card.dart';
import 'package:anishka/ui/core/widgets/gradient_button.dart';
import 'package:anishka/ui/core/widgets/holiday_snow_painter.dart';
import 'package:anishka/ui/details/details_screen.dart';
import 'package:anishka/ui/details/widgets/stills_viewer.dart';
import 'package:anishka/ui/episodes/episodes_screen.dart';
import 'package:anishka/ui/home/home_screen.dart';
import 'package:anishka/ui/home/ongoing_screen.dart';
import 'package:anishka/ui/home/widgets/library_view.dart';
import 'package:anishka/ui/home/widgets/ongoing_section.dart';
import 'package:anishka/ui/home/widgets/ongoing_view.dart';
import 'package:anishka/ui/onboarding/onboarding_screen.dart';
import 'package:anishka/ui/player/player_screen.dart';
import 'package:anishka/ui/related/related_screen.dart';
import 'package:anishka/ui/search/search_screen.dart';
import 'package:anishka/ui/settings/settings_screen.dart';
import 'package:anishka/ui/voices/voiceover_screen.dart';
import 'package:anishka/utils/keyboard.dart';
import 'package:anishka/utils/layout.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'first launch applies setup and subsequent launches open the app',
    (tester) async {
      final fixture = await _Fixture.create(
        tester,
        grid: true,
        firstLaunch: true,
      );
      final app = fixture.app as AnishkaApp;
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      expect(fixture.repository.catalogPages, isEmpty);
      expect(find.byType(AppBackButton), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      await _welcomeChoice(tester, 'theme-choice-ocean');
      _expectAppPalette(tester, ThemePalette.ocean);
      await _welcomeChoice(tester, 'welcome-next');
      await _welcomeChoice(tester, 'catalog-view-list');
      await _welcomeChoice(
        tester,
        'appearance-scale-AppTextSize-AppTextSize.large',
      );
      expect(app.settings.themeId, 'graphite');
      _expectAppPalette(tester, ThemePalette.ocean);
      await _welcomeChoice(tester, 'welcome-next');
      await _welcomeChoice(tester, 'preferred-quality-q720');
      await _welcomeChoice(tester, 'preferred-audio-japanese');
      await _welcomeChoice(tester, 'preferred-subtitles-english');
      await _welcomeChoice(tester, 'welcome-next');
      await _welcomeChoice(tester, 'welcome-next');
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(app.settings.themeId, 'ocean');
      _expectAppPalette(tester, ThemePalette.ocean);
      expect(app.settings.viewMode, AnimeViewMode.list);
      expect(app.settings.textSize, AppTextSize.large);
      expect(app.playback.quality, VideoQualityPreference.q720);
      expect(app.playback.audioLanguage, AudioLanguagePreference.japanese);
      expect(app.playback.subtitles, SubtitlePreference.english);
      expect(app.onboarding!.completed, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final restored = OnboardingStore(await SharedPreferences.getInstance());
      addTearDown(restored.dispose);
      await tester.pumpWidget(
        AnishkaApp(
          services: app.services,
          library: app.library,
          search: app.search,
          playback: app.playback,
          settings: app.settings,
          onboarding: restored,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('setup reopened from settings can discard or save its draft', (
    tester,
  ) async {
    final fixture = await _Fixture.create(
      tester,
      grid: true,
      firstLaunch: true,
    );
    final app = fixture.app as AnishkaApp;
    await app.onboarding!.complete();
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('настройки'));
    await tester.pumpAndSettle();
    final backButtonBounds = tester.getRect(find.byType(AppBackButton));
    await _welcomeChoice(tester, 'open-basic-setup');
    expect(find.byType(AppBackButton), findsOneWidget);
    expect(tester.getRect(find.byType(AppBackButton)), backButtonBounds);
    await _welcomeChoice(tester, 'theme-choice-ocean');
    _expectAppPalette(tester, ThemePalette.ocean);
    await tester.tap(find.byTooltip('назад'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(app.settings.themeId, 'graphite');
    _expectAppPalette(tester, ThemePalette.defaultPalette);
    await _welcomeChoice(tester, 'open-basic-setup');
    await _welcomeChoice(tester, 'theme-choice-ocean');
    await _welcomeChoice(tester, 'welcome-next');
    await _welcomeChoice(tester, 'welcome-next');
    await _welcomeChoice(tester, 'welcome-next');
    await _welcomeChoice(tester, 'welcome-next');
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(app.settings.themeId, 'ocean');
    _expectAppPalette(tester, ThemePalette.ocean);
    expect(tester.takeException(), isNull);
  });

  for (final initiallyEnabled in [false, true]) {
    testWidgets(
      'quick setup previews holiday effects, cancels and saves from $initiallyEnabled',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: true);
        final app = fixture.app as AnishkaApp;
        await tester.pumpWidget(app);
        await tester.pumpAndSettle();
        app.settings.setHolidayDecorations(initiallyEnabled);
        await _settleWelcome(tester);
        await tester.tap(find.byTooltip('настройки'));
        await _settleWelcome(tester);
        final snow = find.byKey(const ValueKey('holiday-snow'));
        final garland = find.byKey(const ValueKey('holiday-garland'));
        void expectEffects(bool enabled) {
          expect(snow, enabled ? findsOneWidget : findsNothing);
          expect(garland, enabled ? findsOneWidget : findsNothing);
        }

        expectEffects(initiallyEnabled);
        await _welcomeChoice(tester, 'open-basic-setup');
        await _welcomeChoice(tester, 'welcome-go-1');
        expectEffects(initiallyEnabled);
        await _welcomeChoice(tester, 'holiday-decorations-switch');
        expectEffects(!initiallyEnabled);
        expect(app.settings.holidayDecorations, initiallyEnabled);
        await tester.tap(
          find
              .descendant(
                of: find.byType(OnboardingScreen),
                matching: find.byType(AppBackButton),
              )
              .last,
        );
        await _settleWelcome(tester);
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.byType(OnboardingScreen), findsNothing);
        expectEffects(initiallyEnabled);
        expect(app.settings.holidayDecorations, initiallyEnabled);

        await _welcomeChoice(tester, 'open-basic-setup');
        await _welcomeChoice(tester, 'welcome-go-1');
        expect(
          tester
              .widget<Switch>(
                find.byKey(const ValueKey('holiday-decorations-switch')),
              )
              .value,
          initiallyEnabled,
        );
        await _welcomeChoice(tester, 'holiday-decorations-switch');
        await _welcomeChoice(tester, 'welcome-go-3');
        expectEffects(!initiallyEnabled);
        await _welcomeChoice(tester, 'welcome-next');
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.byType(OnboardingScreen), findsNothing);
        expect(app.settings.holidayDecorations, !initiallyEnabled);
        expectEffects(!initiallyEnabled);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final action in ['Escape', 'system back', 'route replacement']) {
    testWidgets('leaving quick setup via $action restores the app theme', (
      tester,
    ) async {
      final fixture = await _Fixture.create(tester, grid: true);
      final app = fixture.app as AnishkaApp;
      app.settings.selectTheme('forest');
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('настройки'));
      await tester.pumpAndSettle();
      await _welcomeChoice(tester, 'open-basic-setup');
      await _welcomeChoice(tester, 'theme-choice-ocean');
      await _welcomeChoice(tester, 'welcome-next');
      _expectAppPalette(tester, ThemePalette.ocean);
      if (action == 'route replacement') {
        GoRouter.of(tester.element(find.byType(OnboardingScreen)))
            .go('/settings');
      } else {
        await _navigateBack(tester, action);
      }
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(app.settings.themeId, 'forest');
      _expectAppPalette(tester, ThemePalette.forest);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('first launch keeps the requested deep link after quick start', (
    tester,
  ) async {
    final fixture = await _Fixture.create(
      tester,
      grid: true,
      firstLaunch: true,
    );
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(OnboardingScreen)));
    router.go('/anime/shikimori/17');
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await _welcomeChoice(tester, 'welcome-secondary');
    expect(find.byType(DetailsScreen), findsOneWidget);
    expect(router.state.uri.path, '/anime/shikimori/17');
    expect(tester.takeException(), isNull);
  });

  testWidgets('snow continues across page pushes, back and route replacement', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    (fixture.app as AnishkaApp).settings.setHolidayDecorations(true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    Animation<double> snowClock() =>
        (tester
                    .widget<CustomPaint>(
                      find.byKey(const ValueKey('holiday-snow')),
                    )
                    .painter!
                as HolidaySnowPainter)
            .clock;
    final clock = snowClock();
    final layer = find.byKey(const ValueKey('holiday-snow'));
    final snowElement = tester.element(layer);
    final snowBounds = tester.getRect(layer);
    expect(clock.value, greaterThan(0));
    for (final path in ['/search', '/settings', '/anime/shikimori/1']) {
      final before = clock.value;
      unawaited(router.push<void>(path));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.element(layer), same(snowElement));
      expect(tester.getRect(layer), snowBounds);
      expect(
        find.ancestor(of: layer, matching: find.byType(FadeTransition)),
        findsNothing,
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(snowClock(), same(clock));
      expect(tester.element(layer), same(snowElement));
      expect(clock.value, greaterThan(before));
      final beforeBack = clock.value;
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(snowClock(), same(clock));
      expect(tester.element(layer), same(snowElement));
      expect(clock.value, greaterThan(beforeBack));
    }
    final beforeReplacement = clock.value;
    router.go('/settings');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(snowClock(), same(clock));
    expect(tester.element(layer), same(snowElement));
    expect(clock.value, greaterThan(beforeReplacement));
    final settingsContext = tester.element(find.byType(SettingsScreen));
    unawaited(
      showDialog<void>(
        context: settingsContext,
        builder: (_) => const AlertDialog(content: Text('пауза')),
      ),
    );
    await tester.pumpAndSettle();
    final paused = clock.value;
    await tester.pump(const Duration(seconds: 2));
    expect(clock.value, paused);
    Navigator.of(settingsContext).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(snowClock(), same(clock));
    expect(clock.value, greaterThan(paused));
    expect(tester.takeException(), isNull);
  });

  testWidgets('home and search stay aligned after a live text scale change', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final initial = tester.getRect(find.byTooltip('открыть поиск'));
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    await tester.pumpAndSettle();
    final enlarged = tester.getRect(find.byTooltip('открыть поиск'));
    expect(enlarged.height, greaterThan(initial.height));
    await tester.tap(find.byTooltip('открыть поиск'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(CatalogSearchField)), enlarged);
    await tester.tap(find.byTooltip('назад'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byTooltip('открыть поиск')), enlarged);
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byTooltip('открыть поиск')), initial);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search returns with one mouse click while editing text', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final fixture = await _Fixture.create(tester, grid: true);
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('открыть поиск'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'аниме');
    await tester.pump(const Duration(milliseconds: 600));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    final back = tester.getCenter(find.byTooltip('назад'));
    await mouse.addPointer(location: back);
    await mouse.down(back);
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
      reason: 'header actions must not dismiss input before handling the tap',
    );
    await mouse.up();
    await tester.pumpAndSettle();
    await mouse.removePointer();
    expect(find.byType(SearchScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('app routes choose motion for their destination', (tester) async {
    final fixture = await _Fixture.create(tester, grid: true);
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    for (final (path, kind, screen) in [
      ('/search', AppTransitionKind.search, SearchScreen),
      ('/settings', AppTransitionKind.settings, SettingsScreen),
      ('/anime/shikimori/1', AppTransitionKind.details, DetailsScreen),
      ('/anime/shikimori/1/voices', AppTransitionKind.drillIn, VoiceoverScreen),
      (
        '/anime/shikimori/1/voices/test/episodes',
        AppTransitionKind.drillIn,
        EpisodesScreen,
      ),
      (
        '/anime/shikimori/1/related',
        AppTransitionKind.collection,
        RelatedScreen,
      ),
    ]) {
      router.go(path);
      await tester.pumpAndSettle();
      final route = ModalRoute.of(tester.element(find.byType(screen)))!;
      expect((route.settings as AppTransitionPage<void>).kind, kind);
      expect(tester.takeException(), isNull);
    }
  });

  for (final (size, scale, holiday) in [
    (const Size(320, 568), 1.0, false),
    (const Size(390, 844), 1.0, true),
    (const Size(390, 844), 1.8, true),
    (const Size(1280, 900), 1.0, false),
    (const Size(1920, 1080), 1.0, true),
    (const Size(844, 390), 1.0, true),
  ]) {
    testWidgets(
      'home and search field bounds match during navigation at $size, scale=$scale, holiday=$holiday',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: true);
        tester.view.physicalSize = size;
        tester.view.padding = FakeViewPadding(
          top: size.height > size.width ? 28 : 0,
          left: size.width > size.height ? 24 : 0,
          right: size.width > size.height ? 24 : 0,
          bottom: 16,
        );
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();
        if (holiday) {
          (fixture.app as AnishkaApp).settings.setHolidayDecorations(true);
          await tester.pump();
        }
        final homeBounds = tester.getRect(find.byTooltip('открыть поиск'));
        final settingsBounds = tester.getRect(find.byTooltip('настройки'));
        expect(
          homeBounds.left,
          tester.view.padding.left +
              pageGutter(
                size.width -
                    tester.view.padding.left -
                    tester.view.padding.right,
                maxWidth: kMaxContentWidth,
              ),
        );
        expect(settingsBounds.left, homeBounds.right + 10);
        final searchBounds = homeBounds;
        final homeLabel = tester.getTopLeft(find.text('поиск аниме'));
        final labelSelection = TextSelection(baseOffset: 0, extentOffset: 3);
        final homeTextBoxes = tester
            .renderObject<RenderParagraph>(find.text('поиск аниме'))
            .getBoxesForSelection(labelSelection)
            .map((box) => box.toRect())
            .toList();
        final magnifier = find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon && widget.icon == AppIcons.magnifyingGlass,
        );
        final homeIcon = tester.getRect(magnifier);
        await tester.tap(find.byTooltip('открыть поиск'));
        await tester.pump();
        for (final milliseconds in [0, 80, 100, 300]) {
          await tester.pump(Duration(milliseconds: milliseconds));
          expect(
            tester.getRect(find.byType(CatalogSearchField)),
            searchBounds,
            reason:
                'search keeps the home field bounds throughout the transition',
          );
          final backBounds = tester.getRect(find.byTooltip('назад'));
          expect(backBounds.size, const Size(48, 48));
          if (searchBounds.left >= tester.view.padding.left + 76) {
            expect(backBounds.left, tester.view.padding.left + 16);
            expect(backBounds.top, homeBounds.top);
            expect(backBounds.right + 12, lessThanOrEqualTo(searchBounds.left));
          } else {
            expect(backBounds.left, searchBounds.left);
            expect(
              backBounds.top,
              greaterThanOrEqualTo(searchBounds.bottom + 10),
            );
          }
          expect(backBounds.overlaps(searchBounds), isFalse);
          expect(
            tester.getRect(
              find.descendant(
                of: find.byType(SearchScreen),
                matching: find.byTooltip('настройки'),
              ),
            ),
            settingsBounds,
          );
          expect(
            tester.getRect(
              find.descendant(
                of: find.byType(CatalogSearchField),
                matching: magnifier,
              ),
            ),
            homeIcon,
          );
          expect(
            tester.getTopLeft(
              find.descendant(
                of: find.byType(SearchScreen),
                matching: find.text('поиск аниме'),
              ),
            ),
            homeLabel,
          );
          expect(
            tester
                .renderObject<RenderParagraph>(
                  find.descendant(
                    of: find.byType(SearchScreen),
                    matching: find.text('поиск аниме'),
                  ),
                )
                .getBoxesForSelection(labelSelection)
                .map((box) => box.toRect())
                .toList(),
            homeTextBoxes,
            reason: 'the hint glyphs keep the same typography',
          );
        }
        final field = find.byType(TextField);
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
        tester.view.viewInsets = FakeViewPadding(
          bottom: size.height < 500 ? 160 : 280,
        );
        await tester.pump();
        await tester.enterText(field, 'зимнее аниме');
        await tester.pump(const Duration(milliseconds: 600));
        expect(tester.getRect(find.byType(CatalogSearchField)), searchBounds);
        await tester.tap(find.byTooltip('очистить'));
        await tester.pump();
        expect(tester.getRect(find.byType(CatalogSearchField)), searchBounds);
        expect(tester.widget<TextField>(field).controller!.text, isEmpty);
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.tap(find.byTooltip('назад'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.getRect(find.byTooltip('открыть поиск')), homeBounds);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('search adapts back navigation while resizing the window', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    const sizes = [
      Size(1920, 1080),
      Size(1280, 900),
      Size(390, 844),
      Size(1751, 900),
      Size(1752, 900),
    ];
    final homeBounds = <Size, Rect>{};
    await tester.pumpWidget(fixture.app);
    for (final size in sizes) {
      tester.view.physicalSize = size;
      tester.view.padding = const FakeViewPadding(left: 24, right: 24);
      await tester.pumpAndSettle();
      homeBounds[size] = tester.getRect(find.byTooltip('открыть поиск'));
    }
    await tester.tap(find.byTooltip('открыть поиск'));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, 'зимнее аниме');
    await tester.pump(const Duration(milliseconds: 600));

    for (final size in [...sizes, sizes.first]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      final searchBounds = tester.getRect(find.byType(CatalogSearchField));
      final backBounds = tester.getRect(find.byTooltip('назад'));
      expect(searchBounds, homeBounds[size]);
      expect(backBounds.overlaps(searchBounds), isFalse);
      if (size.width >= 1752) {
        expect(backBounds.top, searchBounds.top);
        expect(backBounds.left, 40);
        expect(backBounds.right + 12, lessThanOrEqualTo(searchBounds.left));
      } else {
        expect(backBounds.top, greaterThanOrEqualTo(searchBounds.bottom + 10));
        expect(backBounds.left, searchBounds.left);
      }
      expect(tester.widget<TextField>(field).controller!.text, 'зимнее аниме');
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.byTooltip('назад'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    testWidgets('holiday snow remains visible on real headers at $size', (
      tester,
    ) async {
      final fixture = await _Fixture.create(tester, grid: true);
      tester.view.physicalSize = size;
      final capture = GlobalKey();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        RepaintBoundary(key: capture, child: fixture.app),
      );
      await tester.pumpAndSettle();
      tester
          .widget<AnishkaApp>(find.byType(AnishkaApp))
          .settings
          .setHolidayDecorations(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      Future<void> expectSnow(Finder header) async {
        final region = tester.getRect(header).deflate(2);
        var snowyFrames = 0;
        for (final milliseconds in [500, 1000, 2000]) {
          await tester.pump(Duration(milliseconds: milliseconds));
          final withSnow = await _headerPixels(tester, capture, region);
          // Keep the page, focus, layout and garland at the same time while
          // removing just the snow through the reduced-motion setting.
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          await tester.pump();
          final withoutSnow = await _headerPixels(tester, capture, region);
          if (!listEquals(withSnow, withoutSnow)) snowyFrames++;
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
          await tester.pump();
        }
        expect(
          snowyFrames,
          greaterThan(0),
          reason: 'snow must paint over the actual header at $size',
        );
      }

      await expectSnow(find.byTooltip('открыть поиск'));
      await tester.tap(find.byTooltip('открыть поиск'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      final field = find.byType(TextField);
      await expectSnow(field);

      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const ValueKey('holiday-snow')), findsOneWidget);
      await expectSnow(field);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      await tester.enterText(field, 'зимнее аниме');
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('зимнее аниме'), findsOneWidget);
      expect(find.byKey(const ValueKey('holiday-snow')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(390, 844), 1.8),
    (const Size(768, 1024), 1.3),
    (const Size(1280, 900), 1.0),
    (const Size(844, 390), 1.0),
  ]) {
    testWidgets('holiday pages remain usable at $size and text scale $scale', (
      tester,
    ) async {
      final fixture = await _Fixture.create(tester, grid: true);
      tester.view.physicalSize = size;
      tester.view.padding = FakeViewPadding(
        top: size.height > size.width ? 28 : 0,
        left: size.width > size.height ? 24 : 0,
        right: size.width > size.height ? 24 : 0,
        bottom: 16,
      );
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(fixture.app);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'after home loaded');
      final settings = tester
          .widget<AnishkaApp>(find.byType(AnishkaApp))
          .settings;
      final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
      settings.setHolidayDecorations(true);
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'after enabling holiday');
      final garland = find.byKey(const ValueKey('holiday-garland'));
      final snow = find.byKey(const ValueKey('holiday-snow'));
      expect(garland, findsOneWidget);
      expect(
        tester.getRect(garland).bottom,
        lessThanOrEqualTo(tester.getRect(find.byTooltip('открыть поиск')).top),
      );
      expect(
        tester.getRect(snow).top,
        lessThanOrEqualTo(tester.getRect(find.byTooltip('открыть поиск')).top),
      );
      await tester.tap(find.byTooltip('открыть поиск'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(SearchScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'after opening search');
      expect(
        tester.getRect(garland).bottom,
        lessThanOrEqualTo(tester.getRect(find.byTooltip('назад')).top),
      );
      expect(
        tester.getRect(snow).top,
        lessThanOrEqualTo(tester.getRect(find.byType(TextField)).top),
      );
      await tester.enterText(find.byType(TextField), 'зимнее аниме');
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull, reason: 'after search query');
      if (size.height > 600) {
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'with keyboard open');
        expect(snow, findsOneWidget);
        expect(garland, findsOneWidget);
        expect(find.text('зимнее аниме'), findsOneWidget);
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pump();
        expect(garland, findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('search-filters-button')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'with filters open');
      expect(snow, findsNothing);
      expect(garland, findsNothing);
      await tester.tap(find.text('отмена'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull, reason: 'after closing filters');
      expect(garland, findsOneWidget);

      router.go('/anime/shikimori/1');
      await tester.pump();
      expect(
        tester.takeException(),
        isNull,
        reason: 'during details transition',
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        tester.takeException(),
        isNull,
        reason: 'after details transition',
      );
      await tester.pump();
      expect(find.byType(DetailsScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'after opening details');
      expect(garland, findsOneWidget);
      expect(
        tester.getRect(garland).bottom,
        lessThanOrEqualTo(tester.getRect(find.byTooltip('назад')).top),
      );
      final navigator = Navigator.of(
        tester.element(find.byType(DetailsScreen)),
      );
      unawaited(
        navigator.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const StillsViewer(stills: [''], initialIndex: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StillsViewer), findsOneWidget);
      expect(garland, findsNothing);
      navigator.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(garland, findsOneWidget);

      router.go('/settings');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'after opening settings');
      expect(
        tester.getRect(garland).bottom,
        lessThanOrEqualTo(tester.getRect(find.byTooltip('назад')).top),
      );
      final toggle = find.byKey(const ValueKey('holiday-decorations-switch'));
      await tester.ensureVisible(toggle);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull, reason: 'after revealing toggle');
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(settings.holidayDecorations, isFalse);
      expect(garland, findsNothing);
      expect(snow, findsNothing);
      expect(tester.takeException(), isNull, reason: 'after holiday toggle');
    });
  }

  for (final push in [false, true]) {
    testWidgets(
      'holiday decorations follow the preference and pause for playback, push=$push',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: true);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();
        final settings = tester
            .widget<AnishkaApp>(find.byType(AnishkaApp))
            .settings;
        final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
        final snow = find.byKey(const ValueKey('holiday-snow'));
        expect(snow, findsNothing);
        settings.setHolidayDecorations(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(snow, findsOneWidget);

        final source = AnimeSource(
          id: 'test',
          shikimoriAnime: _items.first.toDetailsPreview(),
          release: AnimeRelease.fromJson({
            'id': 42,
            'episodes': [
              {
                'id': 'episode-1',
                'ordinal': 1,
                'resolver_source': 'test',
                'resolver_id': '1',
              },
            ],
          }),
          voiceover: const GenericVoiceover(
            id: 'test',
            title: 'тест',
            subtitle: '',
            source: 'test',
          ),
          sourceType: 'test',
        );
        fixture.repository.playbackSource = source;
        if (push) {
          unawaited(router.push('/watch/42/1', extra: source));
        } else {
          router.go('/watch/42/1', extra: source);
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump();
        expect(find.byType(PlayerScreen), findsOneWidget);
        expect(
          (ModalRoute.of(tester.element(find.byType(PlayerScreen)))!.settings
                  as AppTransitionPage<void>)
              .kind,
          AppTransitionKind.playback,
        );
        expect(snow, findsNothing);

        if (push) {
          router.pop();
        } else {
          router.go('/');
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(snow, findsOneWidget);
        settings.setHolidayDecorations(false);
        await tester.pumpAndSettle();
        expect(snow, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'actions have one tab stop, a visible ring and native activation',
    (tester) async {
      final activated = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Column(
              children: [
                for (final label in ['first', 'second'])
                  AppInkWell(
                    onTap: () => activated.add(label),
                    child: Text(label),
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final first = find.widgetWithText(AppInkWell, 'first');
      final decoration =
          tester
                  .widget<Container>(
                    find
                        .descendant(of: first, matching: find.byType(Container))
                        .first,
                  )
                  .foregroundDecoration!
              as ShapeDecoration;
      expect(
        (decoration.shape as RoundedRectangleBorder).side.color,
        Colors.white,
      );
      expect((decoration.shape as RoundedRectangleBorder).side.width, 3);
      expect(decoration.shadows, isNotEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(activated, ['first']);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(activated, ['first', 'second']);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(activated, ['first', 'second', 'first']);
    },
  );

  testWidgets('back precedes page content in keyboard traversal', (
    tester,
  ) async {
    final activated = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: AppBackScope(
            onBack: () => activated.add('back'),
            child: Center(
              child: AppInkWell(
                onTap: () => activated.add('content'),
                child: const Text('content'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(activated, ['back']);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(activated, ['back', 'content']);
  });

  testWidgets('viewer supports arrows, boundaries, thumbnails and Escape', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StillsViewer(
                    stills: List.filled(40, ''),
                    initialIndex: 22,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('23 / 40'), findsOneWidget);
    final rail = tester.widget<ListView>(find.byType(ListView));
    expect(rail.controller!.offset, greaterThan(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('24 / 40'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('23 / 40'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('40 / 40'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('1 / 40'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(StillsViewer), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(StillsViewer), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text editing and modified shortcuts are detected', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TextField(focusNode: focus)),
      ),
    );
    focus.requestFocus();
    await tester.pump();
    expect(isEditingText, isTrue);
    await tester.enterText(find.byType(TextField), 'm f k n поиск');
    expect(find.text('m f k n поиск'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    expect(hasShortcutModifier, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(hasShortcutModifier, isFalse);
    focus.unfocus();
    await tester.pump();
    expect(isEditingText, isFalse);
  });

  testWidgets('Escape clears focus before back and home exit confirmation', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('хочешь выйти?'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('хочешь выйти?'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('хочешь выйти?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('хочешь выйти?'), findsNothing);
  });

  testWidgets('wheel in the side gutter scrolls the home catalog', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final catalog = find.descendant(
      of: find.byType(OngoingView),
      matching: find.byType(CustomScrollView),
    );
    final position = _position(tester, catalog);
    expect(position.pixels, 0);

    await tester.sendEventToBinding(
      const PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: Offset(10, 430),
        scrollDelta: Offset(0, 240),
      ),
    );
    await tester.pump();
    expect(position.pixels, greaterThan(0));
  });

  for (final recovering in [false, true]) {
    for (final exit in ['Escape', 'back button', 'system back']) {
      testWidgets(
        'interface remains usable after leaving player via $exit, recovering=$recovering',
        (tester) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.linux;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          final highlightStrategy = FocusManager.instance.highlightStrategy;
          FocusManager.instance.highlightStrategy =
              FocusHighlightStrategy.alwaysTraditional;
          addTearDown(
            () => FocusManager.instance.highlightStrategy = highlightStrategy,
          );
          final fixture = await _Fixture.create(tester, grid: true);
          if (recovering) fixture.repository.stream.complete(null);
          await tester.pumpWidget(fixture.app);
          await tester.pumpAndSettle();
          final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
          await tester.tap(find.byType(AnimeCard).hitTestable().first);
          await tester.pumpAndSettle();

          final anime = _items.first.toDetailsPreview();
          final release = AnimeRelease.fromJson({
            'id': 42,
            'name': {'main': anime.displayTitle},
            'shikimori': {'id': anime.id},
            'episodes': [
              for (var ordinal = 1; ordinal <= 80; ordinal++)
                {
                  'id': 'episode-$ordinal',
                  'ordinal': ordinal,
                  'duration': 1440,
                  'resolver_source': 'test',
                  'resolver_id': '$ordinal',
                },
            ],
          });
          const voice = GenericVoiceover(
            id: 'test:озвучка / dub',
            title: 'тестовая озвучка',
            subtitle: 'тест',
            source: 'test',
          );
          unawaited(
            router.push<void>(
              '/watch/42/64',
              extra: AnimeSource(
                id: 'test',
                shikimoriAnime: anime,
                release: release,
                voiceover: voice,
                sourceType: 'test',
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.byType(PlayerScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (recovering) {
            expect(find.text('восстанавливаем видео'), findsOneWidget);
          }
          await tester.tap(find.byTooltip('следующая серия'));
          await tester.pump();
          expect(fixture.library.progressFor(anime.id)?.watchedEpisodes, {64});
          expect(fixture.library.lastEpisodeFor(anime.id), 65);

          await _navigateBack(tester, exit);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(tester.takeException(), isNull);
          await tester.pumpAndSettle();
          expect(find.byType(PlayerScreen), findsNothing);
          expect(find.byType(EpisodesScreen), findsOneWidget);
          expect(
            router.state.uri.path,
            '/anime/shikimori/${anime.id}/voices/'
            '${Uri.encodeComponent(voice.id)}/episodes',
          );
          expect(router.state.uri.queryParameters['episode'], '65');
          final current = find.byWidgetPredicate(
            (widget) => widget is EpisodeCard && widget.current,
          );
          expect(current, findsOneWidget);
          expect(tester.widget<EpisodeCard>(current).episode.ordinal, 65);
          expect(current.hitTestable(), findsOneWidget);
          expect(tester.getCenter(current).dy, closeTo(450, 1));
          expect(fixture.library.progressFor(anime.id)?.episode, 65);
          expect(fixture.library.progressFor(anime.id)?.voice, voice.id);
          if (!recovering) {
            fixture.repository.stream.complete(null);
            await tester.pump();
          }

          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(hasKeyboardNavigationFocus, isTrue);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pump();
          expect(hasKeyboardNavigationFocus, isFalse);
          expect(find.byType(EpisodesScreen), findsOneWidget);
          await tester.tap(current, kind: PointerDeviceKind.mouse);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.byType(PlayerScreen), findsOneWidget);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.byType(EpisodesScreen), findsOneWidget);
          expect(current.hitTestable(), findsOneWidget);

          await _navigateBack(tester, exit);
          await tester.pumpAndSettle();
          expect(find.byType(VoiceoverScreen), findsOneWidget);
          expect(router.state.uri.path, '/anime/shikimori/${anime.id}/voices');
          await _navigateBack(tester, exit);
          await tester.pumpAndSettle();
          expect(find.byType(DetailsScreen), findsOneWidget);
          expect(
            tester
                .widget<DetailsScreen>(find.byType(DetailsScreen))
                .shikimoriId,
            anime.id,
          );
          expect(router.state.uri.path, '/anime/shikimori/${anime.id}');
          final favorite = find.widgetWithText(GradientButton, 'в избранном');
          await tester.ensureVisible(favorite);
          await tester.tap(favorite);
          await tester.pumpAndSettle();
          expect(
            find.widgetWithText(GradientButton, 'в избранное'),
            findsOneWidget,
          );

          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(hasKeyboardNavigationFocus, isTrue);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pump();
          expect(hasKeyboardNavigationFocus, isFalse);
          await tester.tap(find.byTooltip('назад'));
          await tester.pumpAndSettle();
          expect(find.byType(HomeScreen), findsOneWidget);
          await tester.tap(find.byTooltip('открыть поиск'));
          await tester.pumpAndSettle();
          expect(find.byType(SearchScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('direct player link returns to its voice and a late episode', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    final anime = _items.first.toDetailsPreview();
    const voice = AniLibriaVoiceover(releaseId: 42, members: []);
    final release = AnimeRelease.fromJson({
      'id': 42,
      'shikimori': {'id': anime.id},
      'episodes': [
        for (var index = 1; index <= 100; index++)
          {
            'id': 'episode-$index',
            'ordinal': index * 2,
            'resolver_source': 'test',
            'resolver_id': '$index',
          },
      ],
    });
    fixture.repository.playbackSource = AnimeSource(
      id: 'test',
      shikimoriAnime: anime,
      release: release,
      voiceover: voice,
      sourceType: 'test',
    );
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    router.go('/watch/42/148?voice=${Uri.encodeComponent(voice.id)}');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(router.canPop(), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsNothing);
    expect(find.byType(EpisodesScreen), findsOneWidget);
    expect(
      tester.widget<EpisodesScreen>(find.byType(EpisodesScreen)).voiceId,
      voice.id,
    );
    expect(find.text('хочешь выйти?'), findsNothing);
    final current = find.byWidgetPredicate(
      (widget) => widget is EpisodeCard && widget.current,
    );
    expect(tester.widget<EpisodeCard>(current).episode.ordinal, 148);
    expect(current.hitTestable(), findsOneWidget);
    expect(tester.getCenter(current).dy, closeTo(450, 1));
    await _navigateBack(tester, 'system back');
    await tester.pumpAndSettle();
    expect(find.byType(VoiceoverScreen), findsOneWidget);
    expect(router.state.uri.path, '/anime/shikimori/${anime.id}/voices');
    await _navigateBack(tester, 'system back');
    await tester.pumpAndSettle();
    expect(find.byType(DetailsScreen), findsOneWidget);
    expect(router.state.uri.path, '/anime/shikimori/${anime.id}');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'play goes to the saved episode and back through voices and details',
    (tester) async {
      final fixture = await _Fixture.create(tester, grid: true);
      final anime = _items.first.toDetailsPreview();
      final release = AnimeRelease.fromJson({
        'id': 42,
        'shikimori': {'id': anime.id},
        'episodes': [
          for (var index = 1; index <= 90; index++)
            {
              'id': 'ep-$index',
              'ordinal': index,
              'resolver_source': 'test',
              'resolver_id': '$index',
            },
        ],
      });
      AnimeSource track(
        String id, {
        String provider = 'test',
        MediaLanguage language = MediaLanguage.russian,
      }) => AnimeSource(
        id: id,
        shikimoriAnime: anime,
        release: release,
        voiceover: GenericVoiceover(
          id: id,
          title: id,
          subtitle: '',
          source: provider,
          translation: TranslationInfo(audioLanguage: language),
        ),
        sourceType: provider,
      );
      final saved = track(
        'вторая / студия',
        provider: 'community',
        language: MediaLanguage.japanese,
      );
      fixture.repository.playbackSource = track('первая');
      fixture.repository.additionalSources = [
        for (var i = 1; i <= 15; i++) track('перевод $i', provider: 'extra-$i'),
        track('дубляж', provider: 'community'),
        track(
          'оригинал',
          provider: 'community',
          language: MediaLanguage.japanese,
        ),
        saved,
      ];
      fixture.library
        ..saveProgress(
          releaseId: anime.id,
          episode: 63,
          voice: 'первая',
          watched: true,
        )
        ..saveProgress(
          releaseId: anime.id,
          episode: 64,
          voice: saved.voiceover.id,
          positionSeconds: 231,
        );
      await tester.pumpWidget(fixture.app);
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
      router.push('/anime/shikimori/${anime.id}');
      await tester.pumpAndSettle();
      final play = find.widgetWithText(GradientButton, 'воспроизвести');
      expect(find.text('сменить озвучку'), findsNothing);
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(find.byType(VoiceoverScreen), findsNothing);
      final screen = tester.widget<EpisodesScreen>(find.byType(EpisodesScreen));
      expect(screen.voiceId, saved.voiceover.id);
      expect(screen.initialEpisodeOrdinal, 64);
      final current = find.byWidgetPredicate(
        (w) => w is EpisodeCard && w.current,
      );
      expect(tester.getCenter(current).dy, closeTo(450, 1));
      expect(find.byTooltip('просмотрено').hitTestable(), findsOneWidget);
      expect(fixture.library.progressFor(anime.id)?.positionSeconds, 231);
      await _navigateBack(tester, 'system back');
      await tester.pumpAndSettle();
      expect(find.byType(VoiceoverScreen), findsOneWidget);
      bool selected(String key) =>
          tester.widget<AppInkWell>(find.byKey(ValueKey(key))).selected!;
      expect(selected('source-library-header-community'), isTrue);
      expect(
        find
            .byKey(const ValueKey('source-library-header-community'))
            .hitTestable(),
        findsOneWidget,
      );
      expect(selected('audio-filter-ja'), isTrue);
      expect(find.text('первая'), findsNothing);
      expect(find.text('дубляж'), findsNothing);
      expect(find.text('смотрели серию 64'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(saved.voiceover.title)).dy,
        lessThan(tester.getTopLeft(find.text('оригинал')).dy),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      final first = find.byKey(const ValueKey('source-library-header-test'));
      await tester.ensureVisible(first);
      await tester.pumpAndSettle();
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppInkWell, 'первая'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EpisodesScreen>(find.byType(EpisodesScreen)).voiceId,
        'первая',
      );
      expect(fixture.library.progressFor(anime.id)?.voice, saved.voiceover.id);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(VoiceoverScreen), findsOneWidget);
      expect(selected('source-library-header-test'), isTrue);
      await tester.tap(find.byTooltip('назад'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsScreen), findsOneWidget);
      expect(router.canPop(), isTrue);
      fixture.library.saveProgress(
        releaseId: anime.id,
        episode: 5,
        voice: 'unavailable',
      );
      await tester.pumpAndSettle();
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(find.byType(VoiceoverScreen), findsOneWidget);
      expect(selected('source-library-header-test'), isTrue);
      expect(fixture.library.progressFor(anime.id)?.voice, 'unavailable');
    },
  );

  testWidgets('playback back chain retains all voices and the anime page', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    final anime = _items.first.toDetailsPreview();
    final release = AnimeRelease.fromJson({
      'id': 42,
      'name': {'main': anime.displayTitle},
      'shikimori': {'id': anime.id},
      'episodes': [
        for (final ordinal in [1, 2])
          {
            'id': 'episode-$ordinal',
            'ordinal': ordinal,
            'resolver_source': 'test',
            'resolver_id': '$ordinal',
          },
      ],
    });
    final sources = [
      for (final title in ['первая студия', 'вторая студия'])
        AnimeSource(
          id: title,
          shikimoriAnime: anime,
          release: release,
          voiceover: GenericVoiceover(
            id: title,
            title: title,
            subtitle: 'тест',
            source: 'test',
          ),
          sourceType: 'test',
        ),
    ];
    fixture.repository.playbackSource = sources.first;
    fixture.repository.additionalSources = [sources.last];
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    await tester.tap(find.byType(AnimeCard).hitTestable().first);
    await tester.pumpAndSettle();
    final play = find.widgetWithText(GradientButton, 'воспроизвести');
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(find.byType(VoiceoverScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('source-library-header-test')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppInkWell, 'первая студия'));
    await tester.pumpAndSettle();
    expect(find.byType(EpisodesScreen), findsOneWidget);
    await tester.tap(find.byType(EpisodeCard).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(PlayerScreen), findsOneWidget);

    await _navigateBack(tester, 'back button');
    await tester.pumpAndSettle();
    expect(find.byType(EpisodesScreen), findsOneWidget);
    expect(find.byTooltip('просмотрено'), findsNothing);
    await tester.tap(find.byType(EpisodeCard).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await _navigateBack(tester, 'back button');
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(EpisodeCard).first,
        matching: find.text('просмотрено'),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<EpisodeCard>(find.byType(EpisodeCard).last).current,
      isTrue,
    );
    expect(fixture.library.progressFor(anime.id)?.watchedEpisodes, {1});
    await _navigateBack(tester, 'back button');
    await tester.pumpAndSettle();
    expect(find.byType(VoiceoverScreen), findsOneWidget);
    expect(find.text('первая студия'), findsOneWidget);
    expect(find.text('вторая студия'), findsOneWidget);
    await _navigateBack(tester, 'back button');
    await tester.pumpAndSettle();
    expect(find.byType(DetailsScreen), findsOneWidget);
    expect(router.state.uri.path, '/anime/shikimori/${anime.id}');
    await _navigateBack(tester, 'back button');
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalog fills a tall window without a preliminary scroll', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    tester.view.physicalSize = const Size(1280, 6000);
    fixture.repository.catalogPage = (page, limit) async =>
        page == 1 ? _items.take(limit).toList() : [_items[30]];
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    expect(fixture.repository.catalogPages, [1, 2]);
    expect(tester.takeException(), isNull);
  });

  for (final grid in [true, false]) {
    testWidgets('airing selection opens all ongoing anime, grid=$grid', (
      tester,
    ) async {
      final fixture = await _Fixture.create(tester, grid: grid);
      fixture.repository.ongoingPage = (page, limit) async =>
          _items.skip((page - 1) * limit).take(limit).toList();
      await tester.pumpWidget(fixture.app);
      await tester.pumpAndSettle();
      expect(find.text('онгоинги'), findsOneWidget);
      expect(fixture.repository.ongoingPages, [1]);
      expect(fixture.repository.catalogPages, [1]);
      final homeCatalog = find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(CustomScrollView),
      );
      final initialOffset = _position(tester, homeCatalog).pixels;
      await tester.scrollUntilVisible(
        find.text('каталог аниме'),
        400,
        scrollable: find
            .descendant(of: homeCatalog, matching: find.byType(Scrollable))
            .first,
      );
      expect(find.text('каталог аниме').hitTestable(), findsOneWidget);
      _position(tester, homeCatalog).jumpTo(initialOffset);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ongoing-see-all')));
      await tester.pumpAndSettle();
      expect(find.byType(OngoingScreen), findsOneWidget);
      expect(find.text('все аниме, которые выходят сейчас'), findsOneWidget);
      final ongoing = find.descendant(
        of: find.byType(OngoingScreen),
        matching: find.byType(CustomScrollView),
      );
      for (var page = 2; page <= 3; page++) {
        final position = _position(tester, ongoing);
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(fixture.repository.ongoingPages.last, page);
      }
      expect(fixture.repository.catalogPages, [1]);
      await tester.tap(find.byTooltip('назад'));
      await tester.pumpAndSettle();
      expect(find.byType(OngoingScreen), findsNothing);
      expect(_position(tester, homeCatalog).pixels, initialOffset);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'ongoing search pages remote results, preserves navigation and clears, grid=$grid',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: grid);
        fixture.repository.ongoingSearch = (query, page, limit) async =>
            query == 'нет' || page > 1
            ? []
            : _items.skip(30).take(limit).toList();
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('ongoing-see-all')));
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        await tester.enterText(field, 'аниме');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(
          fixture.repository.ongoingQueries.where((query) => query == 'аниме'),
          hasLength(1),
        );
        final cards = grid
            ? find.byType(AnimeCard)
            : find.byType(AnimeListTile);
        final first = grid
            ? tester.widget<AnimeCard>(cards.first).anime
            : tester.widget<AnimeListTile>(cards.first).anime;
        expect((first as ShikimoriAnime).id, 31);
        final scroll = find.descendant(
          of: find.byType(OngoingScreen),
          matching: find.byType(CustomScrollView),
        );
        final position = _position(tester, scroll);
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(fixture.repository.ongoingPages.last, 2);
        expect(fixture.repository.ongoingQueries.last, 'аниме');
        final offset = position.pixels;
        await tester.tap(cards.hitTestable().first);
        await tester.pumpAndSettle();
        expect(find.byType(DetailsScreen), findsOneWidget);
        await tester.tap(find.byTooltip('назад'));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(field).controller!.text, 'аниме');
        expect(_position(tester, scroll).pixels, closeTo(offset, 1));
        await tester.enterText(field, 'нет');
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(find.text('ничего не найдено'), findsOneWidget);
        expect(_position(tester, scroll).pixels, 0);
        await tester.tap(find.byTooltip('очистить'));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(field).controller!.text, isEmpty);
        expect(fixture.repository.ongoingQueries.last, '');
        expect(find.text('все аниме, которые выходят сейчас'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'refresh next to see all reloads only ongoing and blocks duplicate clicks',
    (tester) async {
      final fixture = await _Fixture.create(tester, grid: true);
      final refreshed = Completer<List<ShikimoriAnime>>();
      await tester.pumpWidget(fixture.app);
      await tester.pumpAndSettle();
      fixture.repository.ongoingPage = (_, _) => refreshed.future;
      final refresh = find.byKey(const ValueKey('ongoing-refresh'));
      await tester.tap(refresh);
      await tester.pump();
      await tester.tap(refresh);
      await tester.pump();
      expect(fixture.repository.ongoingPages, [1, 1]);
      expect(fixture.repository.catalogPages, [1]);
      final previewCards = find.descendant(
        of: find.byType(OngoingSection),
        matching: find.byType(AnimeCard),
      );
      expect(
        (tester.widget<AnimeCard>(previewCards.first).anime as ShikimoriAnime)
            .id,
        1,
      );
      refreshed.complete(_items.reversed.take(50).toList());
      await tester.pumpAndSettle();
      expect(
        (tester.widget<AnimeCard>(previewCards.first).anime as ShikimoriAnime)
            .id,
        60,
      );
      expect(fixture.repository.ongoingRefreshes, [false, true]);
      expect(fixture.repository.catalogRefreshes, [false]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('ongoing failure does not block the full catalog and can retry', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    var failed = true;
    fixture.repository.ongoingPage = (_, _) async {
      if (failed) throw StateError('offline');
      return _items.take(12).toList();
    };
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    expect(find.text('каталог аниме'), findsOneWidget);
    expect(find.byType(AnimeCard), findsWidgets);
    expect(fixture.repository.catalogPages, [1]);
    failed = false;
    final retry = find.descendant(
      of: find.byType(OngoingSection),
      matching: find.text('попробовать снова'),
    );
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(fixture.repository.ongoingPages, [1, 1]);
    expect(fixture.repository.catalogPages, [1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'catalog failure leaves ongoing selection and refresh reloads both',
    (tester) async {
      final fixture = await _Fixture.create(tester, grid: true);
      var failed = true;
      fixture.repository.catalogPage = (_, limit) async {
        if (failed) throw StateError('offline');
        return _items.take(limit).toList();
      };
      await tester.pumpWidget(fixture.app);
      await tester.pumpAndSettle();
      expect(find.text('онгоинги'), findsOneWidget);
      expect(find.byType(AnimeCard).hitTestable(), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('попробовать снова'),
        400,
        scrollable: find
            .descendant(
              of: find.byType(OngoingView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      failed = false;
      await tester.ensureVisible(find.byTooltip('обновить'));
      await tester.tap(find.byTooltip('обновить'));
      await tester.pumpAndSettle();
      expect(find.text('попробовать снова'), findsNothing);
      expect(fixture.repository.catalogPages, [1, 1]);
      expect(fixture.repository.ongoingPages, [1, 1]);
      expect(fixture.repository.catalogRefreshes, [false, true]);
      expect(fixture.repository.ongoingRefreshes, [false, true]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('catalog retries the failed page without clearing loaded anime', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    var failed = false;
    fixture.repository.catalogPage = (page, limit) async {
      if (page == 1) return _items.take(limit).toList();
      if (!failed) {
        failed = true;
        throw StateError('offline');
      }
      return _items.skip(30).take(2).toList();
    };
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final catalog = find.descendant(
      of: find.byType(OngoingView),
      matching: find.byType(CustomScrollView),
    );
    final position = _position(tester, catalog);
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(fixture.repository.catalogPages, [1, 2]);
    final retry = find.byKey(const ValueKey('catalog-load-more-retry'));
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    expect(retry.hitTestable(), findsOneWidget);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(fixture.repository.catalogPages, [1, 2, 2]);
    expect(retry, findsNothing);
    position.jumpTo(position.minScrollExtent);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('32 релиза'),
      400,
      scrollable: find
          .descendant(of: catalog, matching: find.byType(Scrollable))
          .first,
    );
    expect(find.textContaining('32 релиза'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final grid in [true, false]) {
    testWidgets('catalog loads successive pages on scroll, grid=$grid', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final fixture = await _Fixture.create(tester, grid: grid);
      fixture.repository.catalogPage = (page, limit) async => page <= 4
          ? List.generate(
              limit,
              (index) => ShikimoriAnime.fromJson({
                'id': (page - 1) * limit + index + 1,
                'name': 'anime ${(page - 1) * limit + index + 1}',
              }),
            )
          : [];
      await tester.pumpWidget(fixture.app);
      await tester.pumpAndSettle();
      final catalog = find.descendant(
        of: find.byType(OngoingView),
        matching: find.byType(CustomScrollView),
      );
      for (var page = 2; page <= 5; page++) {
        _position(
          tester,
          catalog,
        ).jumpTo(_position(tester, catalog).maxScrollExtent);
        await tester.pumpAndSettle();
        expect(fixture.repository.catalogPages.last, page);
        expect(_position(tester, catalog).pixels, greaterThan(0));
      }
      _position(
        tester,
        catalog,
      ).jumpTo(_position(tester, catalog).maxScrollExtent);
      await tester.pumpAndSettle();
      expect(fixture.repository.catalogPages, [1, 2, 3, 4, 5]);
      expect(
        fixture.repository.catalogStatuses.every((status) => status == null),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'search applies and resets filters without a title, grid=$grid',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: grid);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('открыть поиск'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('search-filters-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('search-filter-kind')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('фильм').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('search-filters-apply')));
        await tester.pumpAndSettle();

        expect(fixture.repository.searchRequests.last, (
          '',
          const AnimeSearchFilters(kind: 'movie'),
        ));
        expect(find.textContaining('по фильтрам'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SearchScreen),
            matching: find.byType(CustomScrollView),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('search-filters-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('search-filters-reset')));
        await tester.tap(find.byKey(const ValueKey('search-filters-apply')));
        await tester.pumpAndSettle();
        expect(fixture.repository.searchRequests, hasLength(1));
        expect(find.text('поиск по каталогу'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'home and search scrollbars drag before wheel input, grid=$grid',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final fixture = await _Fixture.create(tester, grid: grid);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();

        final catalog = find.descendant(
          of: find.byType(OngoingView),
          matching: find.byType(CustomScrollView),
        );
        await _dragInitialPageThumb(tester, catalog);

        await tester.tap(find.text('избранное'));
        await tester.pumpAndSettle();
        final library = find.descendant(
          of: find.byType(LibraryView),
          matching: find.byType(CustomScrollView),
        );
        await _dragInitialPageThumb(tester, library);

        await tester.tap(find.byTooltip('открыть поиск'));
        await tester.pumpAndSettle();
        for (final query in ['первый', 'второй']) {
          await tester.enterText(find.byType(TextField), query);
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pumpAndSettle();
          final results = find.descendant(
            of: find.byType(SearchScreen),
            matching: find.byType(CustomScrollView),
          );
          await _dragInitialPageThumb(tester, results);
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'catalog and library retain scroll after navigation, grid=$grid',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: grid);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();
        final catalog = find.descendant(
          of: find.byType(OngoingView),
          matching: find.byType(CustomScrollView),
        );
        await tester.drag(catalog, const Offset(0, -900));
        await tester.pumpAndSettle();
        final position = _position(tester, catalog);
        final offset = position.pixels;
        expect(offset, greaterThan(0));
        final card = grid ? find.byType(AnimeCard) : find.byType(AnimeListTile);
        await tester.tap(card.hitTestable().first);
        await tester.pumpAndSettle();
        expect(find.byType(DetailsScreen), findsOneWidget);
        await tester.tap(find.byTooltip('назад'));
        await tester.pumpAndSettle();
        expect(_position(tester, catalog).pixels, closeTo(offset, 1));

        await tester.tap(find.text('избранное'));
        await tester.pumpAndSettle();
        final library = find.descendant(
          of: find.byType(LibraryView),
          matching: find.byType(CustomScrollView),
        );
        await tester.drag(library, const Offset(0, -700));
        await tester.pumpAndSettle();
        final libraryOffset = _position(tester, library).pixels;
        expect(libraryOffset, greaterThan(0));
        await tester.tap(card.hitTestable().first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('назад'));
        await tester.pumpAndSettle();
        expect(_position(tester, library).pixels, closeTo(libraryOffset, 1));
        await tester.tap(find.text('каталог'));
        await tester.pumpAndSettle();
        expect(_position(tester, catalog).pixels, closeTo(offset, 1));
        await tester.tap(find.text('избранное'));
        await tester.pumpAndSettle();
        expect(_position(tester, library).pixels, closeTo(libraryOffset, 1));
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'search restores results position and opens new queries at top, grid=$grid',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: grid);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('открыть поиск'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'первый');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        final results = find.descendant(
          of: find.byType(SearchScreen),
          matching: find.byType(CustomScrollView),
        );
        await tester.drag(results, const Offset(0, -900));
        await tester.pumpAndSettle();
        final offset = _position(tester, results).pixels;
        expect(offset, greaterThan(0));
        final card = grid ? find.byType(AnimeCard) : find.byType(AnimeListTile);
        await tester.tap(card.hitTestable().first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('назад'));
        await tester.pumpAndSettle();
        expect(_position(tester, results).pixels, closeTo(offset, 1));
        await tester.enterText(find.byType(TextField), 'второй');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(_position(tester, results).pixels, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<void> _dragInitialPageThumb(
  WidgetTester tester,
  Finder scrollView,
) async {
  final position = _position(tester, scrollView);
  expect(position.pixels, 0);
  expect(position.maxScrollExtent, greaterThan(0));
  final thumb = find
      .byKey(const ValueKey('page-scrollbar-thumb'))
      .hitTestable();
  await tester.dragFrom(
    tester.getCenter(thumb),
    const Offset(0, 80),
    kind: PointerDeviceKind.mouse,
  );
  await tester.pumpAndSettle();
  expect(position.pixels, greaterThan(0));
}

Future<void> _navigateBack(WidgetTester tester, String action) async {
  switch (action) {
    case 'Escape':
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    case 'back button':
      await tester.tap(find.byTooltip('назад'), kind: PointerDeviceKind.mouse);
    case 'system back':
      await tester.binding.handlePopRoute();
  }
}

ScrollPosition _position(WidgetTester tester, Finder scrollView) => tester
    .state<ScrollableState>(
      find.descendant(of: scrollView, matching: find.byType(Scrollable)).first,
    )
    .position;

Future<Uint8List> _headerPixels(
  WidgetTester tester,
  GlobalKey capture,
  Rect region,
) async => (await tester.runAsync(() async {
  final boundary =
      capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final pixels = data!.buffer.asUint8List();
    final result = BytesBuilder(copy: false);
    for (var y = region.top.ceil(); y < region.bottom.floor(); y++) {
      result.add(
        pixels.sublist(
          (y * image.width + region.left.ceil()) * 4,
          (y * image.width + region.right.floor()) * 4,
        ),
      );
    }
    return result.takeBytes();
  } finally {
    image.dispose();
  }
}))!;

class _Fixture {
  _Fixture(this.app, this.library, this.repository);
  final Widget app;
  final LibraryStore library;
  final _Repository repository;

  static Future<_Fixture> create(
    WidgetTester tester, {
    required bool grid,
    bool firstLaunch = false,
  }) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final library = LibraryStore(prefs);
    final settings = AppSettingsStore(prefs)
      ..setHolidayDecorations(false)
      ..setViewMode(grid ? AnimeViewMode.grid : AnimeViewMode.list);
    final search = SearchStore(prefs);
    final playback = PlaybackSettingsStore(prefs);
    final services = _Services(prefs);
    final onboarding = firstLaunch ? OnboardingStore(prefs) : null;
    if (onboarding != null) addTearDown(onboarding.dispose);
    for (final anime in _items.take(45)) {
      library.toggleFavorite(
        AnimeRelease.fromShikimoriDetails(anime.toDetailsPreview()),
      );
    }
    addTearDown(library.dispose);
    addTearDown(settings.dispose);
    addTearDown(search.dispose);
    addTearDown(playback.dispose);
    addTearDown(services.dispose);
    return _Fixture(
      AnishkaApp(
        services: services,
        library: library,
        search: search,
        playback: playback,
        settings: settings,
        onboarding: onboarding,
      ),
      library,
      services._repository,
    );
  }
}

Future<void> _welcomeChoice(WidgetTester tester, String key) async {
  final choice = find.byKey(ValueKey(key));
  await tester.ensureVisible(choice);
  await tester.tap(choice);
  await _settleWelcome(tester);
}

Future<void> _settleWelcome(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
  if (find.byKey(const ValueKey('holiday-snow')).evaluate().isEmpty) {
    await tester.pumpAndSettle();
  }
}

void _expectAppPalette(WidgetTester tester, ThemePalette palette) {
  final background = find.byType(AppBackground);
  expect(
    Theme.of(tester.element(background)).colorScheme.surface,
    Color(palette['surface']),
  );
  expect(
    tester
        .widget<ColoredBox>(
          find
              .descendant(of: background, matching: find.byType(ColoredBox))
              .first,
        )
        .color,
    Color(palette['background']),
  );
}

final _items = List.generate(
  60,
  (index) => ShikimoriAnime(
    id: index + 1,
    name: 'anime $index',
    russian: 'аниме $index',
    kind: 'tv',
    score: '8.5',
    status: 'ongoing',
    episodes: 12,
    episodesAired: 6,
    image: const ShikimoriImage(),
    url: '/animes/${index + 1}',
  ),
);

class _Services extends AppServices {
  _Services(SharedPreferences prefs)
    : _repository = _Repository(),
      super(prefs: prefs);
  final _Repository _repository;
  @override
  UnifiedRepository get repository => _repository;
}

class _Repository extends UnifiedRepository {
  _Repository()
    : super(
        registry: ApiServiceRegistry(
          metadata: MetadataProviderRegistry.create(
            providers: const [],
            enabledIds: const {},
          ),
          sources: SourceProviderRegistry.create(
            providers: const [],
            enabledIds: const {},
          ),
        ),
        cache: UnifiedCache(),
      );

  // Render player controls without initializing native video or using the network.
  final stream = Completer<ResolvedStream?>();
  AnimeSource? playbackSource;
  List<AnimeSource> additionalSources = [];
  Future<List<ShikimoriAnime>> Function(int page, int limit)? catalogPage;
  Future<List<ShikimoriAnime>> Function(int page, int limit)? ongoingPage;
  final catalogPages = <int>[];
  final catalogStatuses = <String?>[];
  final ongoingPages = <int>[];
  final catalogRefreshes = <bool>[];
  final ongoingRefreshes = <bool>[];
  final ongoingQueries = <String>[];
  Future<List<ShikimoriAnime>> Function(String query, int page, int limit)?
  ongoingSearch;
  final searchRequests = <(String, AnimeSearchFilters)>[];

  @override
  Future<AnimeRelease> release(int id, {bool refresh = false}) async =>
      playbackSource!.release;

  @override
  Future<ResolvedStream?> resolveStreamDetailed(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) => stream.future;

  @override
  Future<List<ShikimoriAnime>> getPopular({
    bool refresh = false,
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
    String query = '',
  }) async {
    if (status == 'ongoing') {
      ongoingPages.add(page);
      ongoingRefreshes.add(refresh);
      ongoingQueries.add(query);
      if (query.isNotEmpty && ongoingSearch != null) {
        return ongoingSearch!(query, page, limit);
      }
      return ongoingPage?.call(page, limit) ??
          (page == 1 ? _items.take(limit).toList() : []);
    }
    catalogPages.add(page);
    catalogRefreshes.add(refresh);
    catalogStatuses.add(status);
    return catalogPage?.call(page, limit) ?? (page == 1 ? _items : []);
  }

  @override
  Future<List<ShikimoriAnime>> searchShikimori(
    String query, {
    bool refresh = false,
    AnimeSearchFilters filters = const AnimeSearchFilters(),
  }) async {
    searchRequests.add((query, filters));
    return _items;
  }

  @override
  Future<List<AnimeGenre>> getSearchGenres() async => const [
    AnimeGenre(id: 1, name: 'экшен'),
    AnimeGenre(id: 4, name: 'комедия'),
  ];

  @override
  Future<AnimeWithSources> getAnimeWithSources(
    int id, {
    bool refresh = false,
    String? titleHint,
    void Function(AnimeWithSources partial)? onPartial,
  }) async => AnimeWithSources(
    shikimoriAnime: _items
        .firstWhere((item) => item.id == id)
        .toDetailsPreview(),
    sources: [
      if (playbackSource case final source? when source.shikimoriAnime.id == id)
        source,
      ...additionalSources.where((source) => source.shikimoriAnime.id == id),
    ],
    related: const [],
  );
}
