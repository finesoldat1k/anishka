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
    settings.setPreferredProxy('images.weserv.nl');
    settings.setProxyEnabled(false);
    settings.dispose();

    final restored = AppSettingsStore(prefs);
    addTearDown(restored.dispose);
    expect(restored.viewMode, AnimeViewMode.list);
    expect(restored.textSize, AppTextSize.large);
    expect(restored.proxyEnabled, isFalse);
    expect(restored.preferredProxy, 'images.weserv.nl');
    expect(ImageProxyConfig.enabled, isFalse);
    expect(ImageProxyConfig.preferredProxy?.id, 'images.weserv.nl');
  });

  test('unknown saved customizations use safe defaults', () async {
    SharedPreferences.setMockInitialValues({
      'anishka.appearance.view.v1': 'removed',
      'anishka.appearance.text.v1': 'removed',
      'anishka.images.proxy.preferred.v1': 'removed',
    });
    final settings = AppSettingsStore(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    expect(settings.viewMode, AnimeViewMode.grid);
    expect(settings.textSize, AppTextSize.standard);
    expect(settings.preferredProxy, isNull);
    expect(ImageProxyConfig.preferredProxy, isNull);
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
