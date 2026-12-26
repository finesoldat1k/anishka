import 'package:anishka/app/anishka_app.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/services/discord/discord_presence_service.dart';
import 'package:anishka/data/services/source_modules/source_module_executor.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/app_storage.dart';
import 'package:anishka/data/storage/onboarding_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await initializeSourceModuleRuntime();

  final preferences = await SharedPreferences.getInstance();
  final storage = await AppStorage.open(preferences);
  final services = AppServices(
    prefs: preferences,
    config: storage.config,
    sourceModules: storage.sourceModules,
  );
  final search = SearchStore(preferences);
  final playback = PlaybackSettingsStore(preferences, config: storage.config);
  final settings = AppSettingsStore(
    preferences,
    config: storage.config,
    themeRepository: storage.themes,
  );

  runApp(
    AnishkaApp(
      services: services,
      library: storage.library,
      search: search,
      playback: playback,
      settings: settings,
      onboarding: OnboardingStore(preferences),
      discord: DiscordPresenceService(preferences),
    ),
  );
}
