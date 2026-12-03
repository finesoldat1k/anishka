import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

const themeColorLabels = {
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

class ThemeEditorForm extends StatelessWidget {
  const ThemeEditorForm({
    super.key,
    required this.name,
    required this.bases,
    required this.baseId,
    required this.group,
    required this.enabled,
    required this.onNameChanged,
    required this.onBaseChanged,
    required this.onGroupChanged,
    required this.colorFieldBuilder,
    required this.onReset,
  });

  final TextEditingController name;
  final List<AppThemeDefinition> bases;
  final String baseId;
  final int group;
  final bool enabled;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onBaseChanged;
  final ValueChanged<int> onGroupChanged;
  final Widget Function(String token) colorFieldBuilder;
  final VoidCallback onReset;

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

  @override
  Widget build(BuildContext context) => PreferenceCard(
    title: 'название и палитра',
    subtitle: 'выберите основу и настройте её цвета',
    icon: AppIcons.sparkle,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('theme-name-field'),
          controller: name,
          maxLength: 48,
          enabled: enabled,
          decoration: const InputDecoration(labelText: 'название темы'),
          onChanged: onNameChanged,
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
          initialValue: baseId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'взять палитру за основу',
          ),
          items: [
            for (final theme in bases)
              DropdownMenuItem(
                value: theme.id,
                child: Text(
                  theme.name.toLowerCase(),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: enabled
              ? (id) {
                  if (id != null) onBaseChanged(id);
                }
              : null,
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
                selected: group == index,
                onPressed: () => onGroupChanged(index),
              ),
          ],
        ),
        const SizedBox(height: 16),
        for (final token in _groups[group].$2) colorFieldBuilder(token),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: enabled ? onReset : null,
            icon: const AppIcon(AppIcons.arrowCounterClockwise, size: 15),
            label: const Text('вернуть палитру основы'),
          ),
        ),
      ],
    ),
  );
}
