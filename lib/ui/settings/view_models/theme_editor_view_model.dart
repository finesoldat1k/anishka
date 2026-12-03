import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';

class ThemeEditorViewModel extends ViewModel {
  ThemeEditorViewModel({
    required this.settings,
    required this.base,
    this.edit = false,
  }) : bases = List.unmodifiable(settings.themes),
       _palette = base.palette,
       _baseId = base.id;

  final AppSettingsStore settings;
  final AppThemeDefinition base;
  final bool edit;
  final List<AppThemeDefinition> bases;
  ThemePalette _palette;
  String _baseId;
  final Set<String> _invalid = {};
  String? _validation;
  String? _saveError;
  bool _saving = false;
  bool _previewEnabled = false;

  ThemePalette get palette => _palette;
  String get baseId => _baseId;
  ThemePalette get basePalette =>
      bases.firstWhere((theme) => theme.id == _baseId).palette;
  bool get saving => _saving;
  bool get previewEnabled => _previewEnabled;
  bool isInvalid(String token) => _invalid.contains(token);
  bool canSave(String name) =>
      !_saving &&
      _validation == null &&
      _invalid.isEmpty &&
      name.trim().isNotEmpty;
  String? get error =>
      _saveError?.toLowerCase() ??
      (_invalid.isNotEmpty
          ? 'введите цвет в формате #rrggbb или #rrggbbaa.'
          : _validation?.toLowerCase());

  void loadBase(String id) {
    if (isDisposed || _saving) return;
    _palette = bases.firstWhere((theme) => theme.id == id).palette;
    _baseId = id;
    _invalid.clear();
    _validation = null;
    _saveError = null;
    _applyPreview();
    notifyChanges();
  }

  void changeColor(String token, String text) {
    if (isDisposed || _saving) return;
    final hex = text.trim().replaceFirst('#', '');
    _saveError = null;
    if (!RegExp(r'^(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(hex)) {
      _invalid.add(token);
    } else {
      _invalid.remove(token);
      final value = int.parse(hex, radix: 16);
      final argb = hex.length == 6
          ? 0xff000000 | value
          : ((value & 0xff) << 24) | (value >> 8);
      _palette = _palette.withColors({token: argb});
      try {
        ThemePalette.parseCss(_palette.toCss());
        _validation = null;
      } on FormatException catch (error) {
        _validation = error.message;
      }
    }
    _applyPreview();
    notifyChanges();
  }

  void setPreviewEnabled(bool value) {
    if (isDisposed || _saving) return;
    _previewEnabled = value;
    _applyPreview();
    notifyChanges();
  }

  void _applyPreview() => settings.previewTheme(
    _previewEnabled && _validation == null && _invalid.isEmpty
        ? _palette
        : null,
  );

  Future<AppThemeDefinition?> save(String name) async {
    if (isDisposed || !canSave(name)) return null;
    _saving = true;
    _saveError = null;
    notifyChanges();
    try {
      final theme = await settings.saveCustomTheme(
        name: name,
        palette: _palette,
        id: edit ? base.id : null,
      );
      return isDisposed ? null : theme;
    } catch (error) {
      if (!isDisposed) {
        _saveError = error is FormatException
            ? error.message
            : 'не удалось сохранить тему: $error';
      }
      return null;
    } finally {
      _saving = false;
      notifyChanges();
    }
  }
}
