import 'package:material_ui/material_ui.dart';

import '../../../core/storage/app_settings_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_scroll_behavior.dart';
import '../../../core/theme/theme_palette.dart';
import '../../../ui/widgets/app_back_button.dart';
import '../../../ui/widgets/preference_card.dart';
import 'color_field.dart';
import 'color_picker.dart';
import 'editor_actions.dart';
import 'editor_form.dart';
import 'editor_layout.dart';
import 'palette_preview.dart';

class ThemeEditor extends StatefulWidget {
  const ThemeEditor({
    super.key,
    required this.settings,
    required this.base,
    this.edit = false,
  });

  final AppSettingsStore settings;
  final AppThemeDefinition base;
  final bool edit;

  @override
  State<ThemeEditor> createState() => _ThemeEditorState();
}

class _ThemeEditorState extends State<ThemeEditor> {
  late final _name = TextEditingController(
    text: widget.edit ? widget.base.name : '${widget.base.name} — копия',
  );
  late final Map<String, TextEditingController> _fields = {
    for (final token in ThemePalette.tokens)
      token: TextEditingController(
        text: ThemePalette.cssColor(widget.base.palette[token]).toLowerCase(),
      ),
  };
  late ThemePalette _palette = widget.base.palette;
  late String _baseId = widget.base.id;
  late final _bases = List<AppThemeDefinition>.of(widget.settings.themes);
  final _formScroll = AppWheelScrollController();
  final _previewScroll = AppWheelScrollController();
  final Set<String> _invalid = {};
  int _group = 0;
  bool _previewApp = false;
  bool _saving = false;
  String? _validation;
  String? _saveError;
  String? get _errorMessage =>
      _saveError?.toLowerCase() ??
      (_invalid.isNotEmpty
          ? 'введите цвет в формате #rrggbb или #rrggbbaa.'
          : _validation?.toLowerCase());

  @override
  void dispose() {
    _name.dispose();
    _formScroll.dispose();
    _previewScroll.dispose();
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  void _loadBase(String id) {
    final theme = _bases.firstWhere((theme) => theme.id == id);
    setState(() {
      _baseId = id;
      _palette = theme.palette;
      _invalid.clear();
      _validation = null;
      _saveError = null;
      for (final token in ThemePalette.tokens) {
        _fields[token]!.text = ThemePalette.cssColor(_palette[token])
            .toLowerCase();
      }
    });
    _applyPreview();
  }

  void _changeColor(String token, String text) {
    final hex = text.trim().replaceFirst('#', '');
    final valid = RegExp(r'^(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(hex);
    setState(() {
      _saveError = null;
      if (!valid) {
        _invalid.add(token);
        return;
      }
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
    });
    _applyPreview();
  }

  void _applyPreview() {
    widget.settings.previewTheme(
      _previewApp && _validation == null && _invalid.isEmpty ? _palette : null,
    );
  }

  Future<void> _pickColor(String token) async {
    final color = await showDialog<Color>(
      context: context,
      builder: (context) => ThemeColorPicker(
        color: Color(_palette[token]),
        name: themeColorLabels[token]!,
      ),
    );
    if (!mounted || color == null) return;
    final text = ThemePalette.cssColor(color.toARGB32()).toLowerCase();
    _fields[token]!.text = text;
    _changeColor(token, text);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final theme = await widget.settings.saveCustomTheme(
        name: _name.text,
        palette: _palette,
        id: widget.edit ? widget.base.id : null,
      );
      if (mounted) Navigator.pop(context, theme);
    } catch (error) {
      if (mounted) {
        setState(
          () => _saveError = error is FormatException
              ? error.message
              : 'не удалось сохранить тему: $error',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _colorField(String token) {
    final baseColor = _bases
        .firstWhere((theme) => theme.id == _baseId)
        .palette[token];
    return ThemeColorField(
      token: token,
      label: themeColorLabels[token]!,
      color: _palette[token],
      baseColor: baseColor,
      controller: _fields[token]!,
      enabled: !_saving,
      invalid: _invalid.contains(token),
      changed: _palette[token] != baseColor || _invalid.contains(token),
      onChanged: (text) => _changeColor(token, text),
      onPick: () => _pickColor(token),
      onReset: () {
        final text = ThemePalette.cssColor(baseColor).toLowerCase();
        _fields[token]!.text = text;
        _changeColor(token, text);
      },
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Dialog.fullscreen(
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          toolbarHeight: 68,
          leadingWidth: 80,
          leading: Center(
            child: AppBackButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
            ),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.edit ? 'редактор темы' : 'новая тема'),
              const SizedBox(height: 4),
              Text(
                'соберите оформление под себя',
                style: preferenceHintStyle.copyWith(fontSize: 11),
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: ThemeEditorLayout(
            formScroll: _formScroll,
            previewScroll: _previewScroll,
            preview: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ThemePreview(
                  palette: _palette,
                  name: _name.text.trim().isEmpty
                      ? 'моя тема'
                      : _name.text.trim(),
                ),
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('предпросмотр во всём приложении'),
                  subtitle: const Text(
                    'временно применить цвета до закрытия редактора',
                  ),
                  value: _previewApp,
                  onChanged: _saving
                      ? null
                      : (value) {
                          setState(() => _previewApp = value);
                          _applyPreview();
                        },
                ),
              ],
            ),
            editor: ThemeEditorForm(
              name: _name,
              bases: _bases,
              baseId: _baseId,
              group: _group,
              enabled: !_saving,
              onNameChanged: (_) => setState(() {}),
              onBaseChanged: _loadBase,
              onGroupChanged: (index) => setState(() => _group = index),
              colorFieldBuilder: _colorField,
              onReset: () => _loadBase(_baseId),
            ),
          ),
        ),
        bottomNavigationBar: ThemeEditorActions(
          error: _errorMessage,
          saving: _saving,
          canSave:
              _validation == null &&
              _invalid.isEmpty &&
              _name.text.trim().isNotEmpty,
          onCancel: () => Navigator.pop(context),
          onSave: _save,
        ),
      ),
    ),
  );
}
