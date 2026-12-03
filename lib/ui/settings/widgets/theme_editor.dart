import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/view_models/theme_editor_view_model.dart';
import 'package:anishka/ui/settings/widgets/theme_color_field.dart';
import 'package:anishka/ui/settings/widgets/theme_color_picker.dart';
import 'package:anishka/ui/settings/widgets/theme_editor_actions.dart';
import 'package:anishka/ui/settings/widgets/theme_editor_form.dart';
import 'package:anishka/ui/settings/widgets/theme_editor_layout.dart';
import 'package:anishka/ui/settings/widgets/theme_preview.dart';
import 'package:material_ui/material_ui.dart';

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
  late final _model = ThemeEditorViewModel(
    settings: widget.settings,
    base: widget.base,
    edit: widget.edit,
  );
  final _formScroll = AppWheelScrollController();
  final _previewScroll = AppWheelScrollController();
  int _group = 0;

  @override
  void dispose() {
    _model.dispose();
    _name.dispose();
    _formScroll.dispose();
    _previewScroll.dispose();
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  void _loadBase(String id) {
    _model.loadBase(id);
    for (final token in ThemePalette.tokens) {
      _fields[token]!.text = ThemePalette.cssColor(_model.palette[token])
          .toLowerCase();
    }
  }

  Future<void> _pickColor(String token) async {
    final color = await showDialog<Color>(
      context: context,
      builder: (context) => ThemeColorPicker(
        color: Color(_model.palette[token]),
        name: themeColorLabels[token]!,
      ),
    );
    if (!mounted || color == null) return;
    final text = ThemePalette.cssColor(color.toARGB32()).toLowerCase();
    _fields[token]!.text = text;
    _model.changeColor(token, text);
  }

  Future<void> _save() async {
    final theme = await _model.save(_name.text);
    if (mounted && theme != null) Navigator.pop(context, theme);
  }

  Widget _colorField(String token) {
    final baseColor = _model.bases
        .firstWhere((theme) => theme.id == _model.baseId)
        .palette[token];
    return ThemeColorField(
      token: token,
      label: themeColorLabels[token]!,
      color: _model.palette[token],
      baseColor: baseColor,
      controller: _fields[token]!,
      enabled: !_model.saving,
      invalid: _model.isInvalid(token),
      changed: _model.palette[token] != baseColor || _model.isInvalid(token),
      onChanged: (text) => _model.changeColor(token, text),
      onPick: () => _pickColor(token),
      onReset: () {
        final text = ThemePalette.cssColor(baseColor).toLowerCase();
        _fields[token]!.text = text;
        _model.changeColor(token, text);
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) => _buildEditor(context),
  );

  Widget _buildEditor(BuildContext context) => PopScope(
    canPop: !_model.saving,
    child: Dialog.fullscreen(
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          toolbarHeight: 68,
          leadingWidth: 80,
          leading: Center(
            child: AppBackButton(
              onPressed: _model.saving ? null : () => Navigator.pop(context),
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
                  palette: _model.palette,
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
                  value: _model.previewEnabled,
                  onChanged: _model.saving ? null : _model.setPreviewEnabled,
                ),
              ],
            ),
            editor: ThemeEditorForm(
              name: _name,
              bases: _model.bases,
              baseId: _model.baseId,
              group: _group,
              enabled: !_model.saving,
              onNameChanged: (_) => setState(() {}),
              onBaseChanged: _loadBase,
              onGroupChanged: (index) => setState(() => _group = index),
              colorFieldBuilder: _colorField,
              onReset: () => _loadBase(_model.baseId),
            ),
          ),
        ),
        bottomNavigationBar: ThemeEditorActions(
          error: _model.error,
          saving: _model.saving,
          canSave: _model.canSave(_name.text),
          onCancel: () => Navigator.pop(context),
          onSave: _save,
        ),
      ),
    ),
  );
}
