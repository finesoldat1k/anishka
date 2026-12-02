import 'package:anishka/core/config/image_proxy.dart';
import 'package:anishka/core/services/app_services.dart';
import 'package:anishka/core/storage/app_settings_store.dart';
import 'package:anishka/core/storage/service_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('appearance and image preferences survive store recreation', () async {
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettingsStore(prefs);
    settings.setViewMode(AnimeViewMode.list);
    settings.setTextSize(AppTextSize.large);
    settings.setIconSize(AppIconSize.large);
    settings.setAnimeCardSize(AnimeCardSize.compact);
    settings.setDensity(InterfaceDensity.comfortable);
    settings.setPreferredProxy('images.weserv.nl');
    settings.setProxyEnabled(false);
    settings.dispose();

    final restored = AppSettingsStore(prefs);
    addTearDown(restored.dispose);
    expect(restored.viewMode, AnimeViewMode.list);
    expect(restored.textSize, AppTextSize.large);
    expect(restored.iconSize, AppIconSize.large);
    expect(restored.animeCardSize, AnimeCardSize.compact);
    expect(restored.density, InterfaceDensity.comfortable);
    expect(restored.proxyEnabled, isFalse);
    expect(restored.preferredProxy, 'images.weserv.nl');
    expect(ImageProxyConfig.enabled, isFalse);
    expect(ImageProxyConfig.preferredProxy?.id, 'images.weserv.nl');
  });

  test('unknown saved customizations use safe defaults', () async {
    SharedPreferences.setMockInitialValues({
      'anishka.appearance.view.v1': 'removed',
      'anishka.appearance.text.v1': 'removed',
      'anishka.appearance.icons.v1': 'removed',
      'anishka.appearance.cards.v1': 'removed',
      'anishka.appearance.density.v1': 'removed',
      'anishka.images.proxy.preferred.v1': 'removed',
    });
    final settings = AppSettingsStore(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    expect(settings.viewMode, AnimeViewMode.grid);
    expect(settings.textSize, AppTextSize.standard);
    expect(settings.iconSize, AppIconSize.standard);
    expect(settings.animeCardSize, AnimeCardSize.standard);
    expect(settings.density, InterfaceDensity.standard);
    expect(settings.preferredProxy, isNull);
    expect(ImageProxyConfig.preferredProxy, isNull);
  });

  test('appearance reset restores every default', () async {
    final settings = AppSettingsStore(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    settings
      ..setViewMode(AnimeViewMode.list)
      ..setTextSize(AppTextSize.large)
      ..setIconSize(AppIconSize.small)
      ..setAnimeCardSize(AnimeCardSize.large)
      ..setDensity(InterfaceDensity.compact);

    settings.resetAppearance();

    expect(settings.isAppearanceDefault, isTrue);
    final restored = AppSettingsStore(await SharedPreferences.getInstance());
    addTearDown(restored.dispose);
    expect(restored.isAppearanceDefault, isTrue);
  });

  test(
    'disabling a default provider never mutates process-wide defaults',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = ServiceSettingsStore(prefs);
      await store.toggleSource('anilibria', false);
      await store.toggleMetadata('shikimori', false);
      expect(ServiceSettingsStore.defaultSources, contains('anilibria'));
      expect(ServiceSettingsStore.defaultMetadata, contains('shikimori'));
      await store.reset();
      expect(store.getEnabledSources(), contains('anilibria'));
      expect(store.getEnabledMetadata(), contains('shikimori'));
    },
  );

  test(
    'adding Sibnet preserves disabled providers and saved ordering',
    () async {
      SharedPreferences.setMockInitialValues({
        'enabled_source_providers': ['anilibria', 'yani'],
        'enabled_source_providers_version': 2,
        'anishka.sources.video.order.v1': ['yani', 'anilibria'],
      });
      final prefs = await SharedPreferences.getInstance();
      final services = AppServices(prefs: prefs);
      addTearDown(services.dispose);
      expect(services.enabledSources.map((provider) => provider.id), [
        'yani',
        'anilibria',
        'sibnet',
      ]);
      expect(services.isSourceEnabled('kodik'), isFalse);
      expect(services.isSourceEnabled('hdrezka'), isFalse);
      expect(prefs.getInt('enabled_source_providers_version'), 3);
    },
  );

  test('adding Sibnet respects a fully disabled source list', () async {
    SharedPreferences.setMockInitialValues({
      'enabled_source_providers': <String>[],
      'enabled_source_providers_version': 2,
    });
    final services = AppServices(prefs: await SharedPreferences.getInstance());
    addTearDown(services.dispose);
    expect(services.enabledSources, isEmpty);
  });

  test(
    'provider priority survives toggles and a new app services instance',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final services = AppServices(prefs: prefs);
      final last = services.enabledSources.last.id;
      await services.reorderSources(services.enabledSources.length - 1, 0);
      expect(services.enabledSources.first.id, last);
      await services.toggleSource('yani', false);
      expect(services.enabledSources.first.id, last);
      services.dispose();

      final restored = AppServices(prefs: prefs);
      addTearDown(restored.dispose);
      expect(restored.enabledSources.first.id, last);
      expect(restored.isSourceEnabled('yani'), isFalse);
      await restored.toggleSource('yani', true);
      expect(restored.enabledSources.first.id, last);
    },
  );
}
