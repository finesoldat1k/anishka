import 'package:anishka/config/image_proxy.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_data_files_web.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/app_storage.dart';
import 'package:anishka/data/storage/service_settings_store.dart';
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
    settings.setHolidayDecorations(true);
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
    expect(restored.holidayDecorations, isTrue);
    expect(restored.proxyEnabled, isFalse);
    expect(restored.preferredProxy, 'images.weserv.nl');
    expect(ImageProxyConfig.enabled, isFalse);
    expect(ImageProxyConfig.preferredProxy?.id, 'images.weserv.nl');
  });

  for (final clearBackup in [false, true]) {
    test(
      clearBackup
          ? 'clearing image settings from a listener does not interrupt restore'
          : 'image restore snapshots values before notifying listeners',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final settings = AppSettingsStore(prefs);
        addTearDown(settings.dispose);
        final backup = <String, dynamic>{
          'preferredProxy': 'images.weserv.nl',
          'proxyEnabled': false,
        };
        final expected = Map<String, dynamic>.of(backup);
        var changed = false;
        settings.addListener(() {
          if (changed) return;
          changed = true;
          if (clearBackup) {
            backup.clear();
          } else {
            backup['proxyEnabled'] = true;
          }
        });

        settings.restoreImageSettings(backup);

        expect(changed, isTrue);
        expect(settings.toImageSettingsJson(), expected);
        expect(ImageProxyConfig.enabled, isFalse);
        expect(ImageProxyConfig.preferredProxy?.id, 'images.weserv.nl');
        final restored = AppSettingsStore(prefs);
        addTearDown(restored.dispose);
        expect(restored.toImageSettingsJson(), expected);
        expect(ImageProxyConfig.enabled, isFalse);
        expect(ImageProxyConfig.preferredProxy?.id, 'images.weserv.nl');
      },
    );
  }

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
    expect(settings.holidayDecorations, isFalse);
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
      ..setDensity(InterfaceDensity.compact)
      ..setHolidayDecorations(true);

    settings.resetAppearance();

    expect(settings.isAppearanceDefault, isTrue);
    final restored = AppSettingsStore(await SharedPreferences.getInstance());
    addTearDown(restored.dispose);
    expect(restored.isAppearanceDefault, isTrue);
    expect(restored.holidayDecorations, isFalse);
  });

  test(
    'holiday preference restores from backups and accepts older backups',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettingsStore(prefs)..setHolidayDecorations(true);
      addTearDown(settings.dispose);
      final backup = settings.toAppearanceJson();
      final restored = AppSettingsStore(prefs)..setHolidayDecorations(false);
      addTearDown(restored.dispose);

      await restored.restoreAppearance(backup);
      expect(restored.holidayDecorations, isTrue);
      backup.remove('holidayDecorations');
      await restored.restoreAppearance(backup);
      expect(restored.holidayDecorations, isFalse);
      backup['holidayDecorations'] = 'false';
      expect(
        () => AppSettingsStore.validateAppearanceBackup(backup),
        throwsFormatException,
      );
    },
  );

  test(
    'legacy disabled metadata provider cannot disable the catalog',
    () async {
      SharedPreferences.setMockInitialValues({
        'enabled_metadata_providers': <String>[],
      });
      final prefs = await SharedPreferences.getInstance();
      final store = ServiceSettingsStore(prefs);
      expect(store.getEnabledMetadata(), contains('shikimori'));
      expect(ServiceSettingsStore.defaultSources, contains('anilibria'));
      expect(ServiceSettingsStore.defaultMetadata, contains('shikimori'));
      await store.reset();
      expect(store.getEnabledSources(), contains('anilibria'));
    },
  );

  test(
    'bundled video libraries keep their order and obey the runtime gate',
    () async {
      SharedPreferences.setMockInitialValues({
        'enabled_metadata_providers': <String>[],
        'enabled_source_providers': <String>[],
        'enabled_source_providers_version': 2,
        'anishka.sources.video.order.v1': ['yani', 'anilibria'],
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = await AppStorage.open(
        prefs,
        files: BrowserAppDataFiles(prefs),
      );
      addTearDown(storage.config.dispose);
      addTearDown(storage.themes.dispose);
      final services = AppServices(
        prefs: prefs,
        config: storage.config,
        sourceModules: storage.sourceModules,
      );
      addTearDown(services.dispose);
      expect(services.enabledMetadata.map((provider) => provider.id), [
        'shikimori',
      ]);
      expect(services.enabledSources.map((provider) => provider.id), [
        if (services.canRunSourceModules) ...[
          'anilibria',
          'yani',
          'kodik',
          'hdrezka',
          'animevost',
          'sameband',
          'anilibme',
          'sibnet',
        ],
      ]);
      expect(
        services.preferredSourceOrder.take(3).toList(),
        services.canRunSourceModules ? ['anilibria', 'yani', 'kodik'] : isEmpty,
      );
    },
  );

  test(
    'voiceover choices update and persist source preference order',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final storage = await AppStorage.open(
        prefs,
        files: BrowserAppDataFiles(prefs),
      );
      addTearDown(storage.config.dispose);
      addTearDown(storage.themes.dispose);
      final services = AppServices(
        prefs: prefs,
        config: storage.config,
        sourceModules: storage.sourceModules,
      );
      if (!services.canRunSourceModules) {
        expect(services.preferredSourceOrder, isEmpty);
        services.dispose();
        return;
      }
      expect(services.preferredSourceOrder.take(3).toList(), [
        'anilibria',
        'yani',
        'kodik',
      ]);
      await services.recordSourceSelection('kodik');
      await services.recordSourceSelection('kodik');
      await services.recordSourceSelection('yani');
      expect(services.preferredSourceOrder.take(3).toList(), [
        'kodik',
        'yani',
        'anilibria',
      ]);
      services.dispose();

      final restoredStorage = await AppStorage.open(
        prefs,
        files: BrowserAppDataFiles(prefs),
      );
      addTearDown(restoredStorage.config.dispose);
      addTearDown(restoredStorage.themes.dispose);
      final restored = AppServices(
        prefs: prefs,
        config: restoredStorage.config,
        sourceModules: restoredStorage.sourceModules,
      );
      addTearDown(restored.dispose);
      expect(restored.preferredSourceOrder.take(3).toList(), [
        'kodik',
        'yani',
        'anilibria',
      ]);
      expect(
        restored.enabledSources.map((provider) => provider.id),
        hasLength(restored.canRunSourceModules ? 8 : 0),
      );
    },
  );
}
