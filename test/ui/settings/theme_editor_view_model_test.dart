import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/settings/view_models/theme_editor_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'invalid color input blocks saving and cannot reach the app preview',
    () async {
      SharedPreferences.setMockInitialValues({});
      final settings = AppSettingsStore(await SharedPreferences.getInstance());
      final model = ThemeEditorViewModel(
        settings: settings,
        base: AppThemeDefinition.graphite,
      );
      addTearDown(settings.dispose);
      addTearDown(model.dispose);
      model.setPreviewEnabled(true);
      model.changeColor('accent', '#not-a-color');
      expect(model.isInvalid('accent'), isTrue);
      expect(model.canSave('моя тема'), isFalse);
      expect(model.error, isNotNull);
      expect(await model.save('моя тема'), isNull);
      expect(settings.themePalette, ThemePalette.defaultPalette);
      model.loadBase(AppThemeDefinition.violet.id);
      expect(model.isInvalid('accent'), isFalse);
      expect(model.canSave('моя тема'), isTrue);
      expect(settings.themePalette, AppThemeDefinition.violet.palette);
    },
  );
}
