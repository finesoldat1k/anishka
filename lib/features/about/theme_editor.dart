import 'package:material_ui/material_ui.dart';

import '../../core/storage/app_settings_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_scroll_behavior.dart';
import '../../core/theme/theme_palette.dart';
import '../../ui/icons/app_icons.dart';
import '../../ui/widgets/app_back_button.dart';
import '../../ui/widgets/preference_card.dart';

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

  static const _groups = [
    (
      'фон',
      [
        'background',
        'background-lift',
        'surface',
        'surface-high',
        'surface-soft',
      ],
    ),
    ('текст', ['text', 'text-soft', 'text-muted', 'text-faint']),
    (
      'акценты',
      ['accent', 'accent-bright', 'accent-deep', 'accent-glow', 'planned'],
    ),
    (
      'статусы',
      [
        'favorite',
        'watching',
        'completed',
        'trailer',
        'danger',
        'success',
        'gold',
        'info',
      ],
    ),
    ('границы', ['border', 'border-strong']),
  ];
  static const _labels = {
    'background': 'основной фон',
    'background-lift': 'приподнятый фон',
    'surface': 'панели и диалоги',
    'surface-high': 'верхний слой',
    'surface-soft': 'мягкий слой',
    'text': 'основной текст',
    'text-soft': 'вторичный текст',
    'text-muted': 'подписи',
    'text-faint': 'приглушённый текст',
    'accent': 'акцент',
    'accent-bright': 'яркий акцент',
    'accent-deep': 'глубокий акцент',
    'accent-glow': 'свечение',
    'planned': 'выбранные элементы и «в планах»',
    'favorite': 'избранное',
    'watching': 'смотрю',
    'completed': 'просмотрено',
    'trailer': 'трейлеры',
    'danger': 'ошибки',
    'success': 'успех',
    'gold': 'рейтинг',
    'info': 'информация',
    'border': 'тонкая граница',
    'border-strong': 'выраженная граница',
  };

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
      builder: (context) =>
          _ColorPicker(color: Color(_palette[token]), name: _labels[token]!),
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
    final changed = _palette[token] != baseColor || _invalid.contains(token);
    final input = Row(
      children: [
        Tooltip(
          message: 'выбрать цвет: ${_labels[token]}',
          child: InkWell(
            onTap: _saving ? null : () => _pickColor(token),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 44,
              height: 48,
              decoration: BoxDecoration(
                color: Color(_palette[token]),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderStrong),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            key: ValueKey('theme-color-$token'),
            controller: _fields[token],
            enabled: !_saving,
            style: const TextStyle(
              fontSize: 13,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              labelText: 'hex',
              isDense: true,
              errorText: _invalid.contains(token) ? 'неверный цвет' : null,
              errorMaxLines: 2,
            ),
            onChanged: (text) => _changeColor(token, text),
          ),
        ),
        SizedBox(
          width: 36,
          child: changed
              ? IconButton(
                  tooltip: 'вернуть исходный цвет',
                  onPressed: _saving
                      ? null
                      : () {
                          final text = ThemePalette.cssColor(baseColor)
                              .toLowerCase();
                          _fields[token]!.text = text;
                          _changeColor(token, text);
                        },
                  icon: const AppIcon(AppIcons.arrowCounterClockwise, size: 15),
                )
              : null,
        ),
      ],
    );
    final label = Tooltip(
      message: '--$token',
      child: Text(
        _labels[token]!,
        style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.textSoft),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth <
              500 * (MediaQuery.textScalerOf(context).scale(14) / 14)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [label, const SizedBox(height: 10), input],
            );
          }
          return Row(
            children: [
              Expanded(child: label),
              const SizedBox(width: 16),
              SizedBox(width: 232, child: input),
            ],
          );
        },
      ),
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
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide =
                  constraints.maxWidth >=
                  940 * (MediaQuery.textScalerOf(context).scale(14) / 14);
              final preview = Column(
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
              );
              final editor = PreferenceCard(
                title: 'название и палитра',
                subtitle: 'выберите основу и настройте её цвета',
                icon: AppIcons.sparkle,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('theme-name-field'),
                      controller: _name,
                      maxLength: 48,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                        labelText: 'название темы',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      icon: AppIcon(
                        AppIcons.caretDown,
                        size: 16,
                        color: AppColors.textMuted,
                      ),
                      style: TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 14,
                        color: AppColors.text,
                      ),
                      initialValue: _baseId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'взять палитру за основу',
                      ),
                      items: [
                        for (final theme in _bases)
                          DropdownMenuItem(
                            value: theme.id,
                            child: Text(
                              theme.name.toLowerCase(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (id) {
                              if (id != null) _loadBase(id);
                            },
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Divider(),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var index = 0; index < _groups.length; index++)
                          PreferenceChip(
                            label: _groups[index].$1,
                            selected: _group == index,
                            onPressed: () => setState(() => _group = index),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    for (final token in _groups[_group].$2) _colorField(token),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _saving ? null : () => _loadBase(_baseId),
                        icon: const AppIcon(
                          AppIcons.arrowCounterClockwise,
                          size: 15,
                        ),
                        label: const Text('вернуть палитру основы'),
                      ),
                    ),
                  ],
                ),
              );
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  wide ? 28 : 16,
                  16,
                  wide ? 28 : 16,
                  0,
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1140),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  controller: _formScroll,
                                  padding: const EdgeInsets.only(bottom: 24),
                                  child: editor,
                                ),
                              ),
                              const SizedBox(width: 28),
                              SizedBox(
                                width: (constraints.maxWidth * .36).clamp(
                                  320,
                                  420,
                                ),
                                child: SingleChildScrollView(
                                  controller: _previewScroll,
                                  padding: const EdgeInsets.only(bottom: 24),
                                  child: preview,
                                ),
                              ),
                            ],
                          )
                        : SingleChildScrollView(
                            controller: _formScroll,
                            padding: const EdgeInsets.only(bottom: 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ExpansionTile(
                                  tilePadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  childrenPadding: const EdgeInsets.only(
                                    bottom: 16,
                                  ),
                                  shape: const Border(),
                                  collapsedShape: const Border(),
                                  leading: const AppIcon(
                                    AppIcons.eye,
                                    size: 20,
                                  ),
                                  title: const Text('предпросмотр темы'),
                                  subtitle: Text(
                                    'текст, карточки и акценты',
                                    style: preferenceHintStyle,
                                  ),
                                  children: [preview],
                                ),
                                const SizedBox(height: 16),
                                editor,
                              ],
                            ),
                          ),
                  ),
                ),
              );
            },
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_errorMessage case final message?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        key: const ValueKey('theme-validation-error'),
                        style: TextStyle(color: AppColors.danger, fontSize: 12),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('отмена'),
                    ),
                    FilledButton.icon(
                      key: const ValueKey('save-theme-button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.text,
                        foregroundColor: AppColors.background,
                      ),
                      onPressed:
                          _saving ||
                              _validation != null ||
                              _invalid.isNotEmpty ||
                              _name.text.trim().isEmpty
                          ? null
                          : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const AppIcon(AppIcons.check, size: 18),
                      label: const Text('сохранить и применить'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class ThemePreview extends StatelessWidget {
  const ThemePreview({super.key, required this.palette, required this.name});
  final ThemePalette palette;
  final String name;

  @override
  Widget build(BuildContext context) {
    Color color(String token) => Color(palette[token]);
    return Container(
      key: const ValueKey('live-theme-preview'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color('background'),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color('border-strong')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'предпросмотр',
            style: TextStyle(
              fontSize: 10,
              letterSpacing: 2,
              color: color('text-muted'),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            name.toLowerCase(),
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 22,
              height: 1.3,
              color: color('text'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'вечер для любимой истории',
            style: TextStyle(color: color('text-soft'), fontSize: 13),
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color('surface'),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color('border')),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 64,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [color('planned'), color('surface-high')],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: AppIcon(AppIcons.play, color: color('text')),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'новая серия',
                            style: TextStyle(
                              color: color('text'),
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '12 серий · приключения',
                            style: TextStyle(
                              color: color('text-muted'),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: .64,
                    color: color('planned'),
                    backgroundColor: color('surface-soft'),
                    minHeight: 4,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color('surface-high'),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'продолжить просмотр',
                    style: TextStyle(
                      color: color('text'),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in const [
                ('watching', 'смотрю'),
                ('planned', 'в планах'),
                ('favorite', 'избранное'),
                ('completed', 'просмотрено'),
              ])
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: color(item.$1).withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.$2,
                    style: TextStyle(color: color(item.$1), fontSize: 11),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ColorPicker extends StatefulWidget {
  const _ColorPicker({required this.color, required this.name});
  final Color color;
  final String name;
  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late HSVColor _color = HSVColor.fromColor(widget.color);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.name),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 72,
              decoration: BoxDecoration(
                color: _color.toColor(),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderStrong),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                ThemePalette.cssColor(_color.toColor().toARGB32())
                    .toLowerCase(),
              ),
            ),
            for (final item in [
              (
                'оттенок',
                _color.hue / 360,
                (double value) => _color.withHue(value * 360),
              ),
              (
                'насыщенность',
                _color.saturation,
                (double value) => _color.withSaturation(value),
              ),
              (
                'яркость',
                _color.value,
                (double value) => _color.withValue(value),
              ),
              (
                'непрозрачность',
                _color.alpha,
                (double value) => _color.withAlpha(value),
              ),
            ]) ...[
              const SizedBox(height: 8),
              Text(item.$1, style: preferenceHintStyle),
              Slider(
                value: item.$2,
                onChanged: (value) => setState(() => _color = item.$3(value)),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('отмена'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _color.toColor()),
        child: const Text('выбрать цвет'),
      ),
    ],
  );
}
