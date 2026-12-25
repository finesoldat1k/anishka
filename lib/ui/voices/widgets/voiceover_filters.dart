import 'package:anishka/data/models/translation.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/voices/models/voice_catalog_data.dart';
import 'package:material_ui/material_ui.dart';

class VoiceSearchBar extends StatelessWidget {
  const VoiceSearchBar({
    super.key,
    required this.catalog,
    required this.searchController,
    required this.focusNode,
    required this.onSearch,
    required this.onLanguage,
  });
  final VoiceCatalogData catalog;
  final TextEditingController searchController;
  final FocusNode focusNode;
  final ValueChanged<String> onSearch;
  final ValueChanged<MediaLanguage> onLanguage;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final theme = Theme.of(context).textTheme;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final compact = constraints.maxWidth < 450 * scale;
      final languages = [
        MediaLanguage.russian,
        MediaLanguage.japanese,
        // Community libraries can supply other tracks. Keep these reachable
        // only where they actually exist.
        if (catalog.languages.contains(MediaLanguage.english))
          MediaLanguage.english,
        if (catalog.languages.contains(MediaLanguage.unknown))
          MediaLanguage.unknown,
      ];
      final stacked =
          constraints.maxWidth < (118 + languages.length * 52) * scale;
      final search = TextField(
        controller: searchController,
        focusNode: focusNode,
        onChanged: onSearch,
        textInputAction: TextInputAction.search,
        style: theme.bodyMedium?.copyWith(color: AppColors.text),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 13,
            horizontal: 12,
          ),
          hintText: compact ? 'поиск' : 'найти озвучку или субтитры',
          hintStyle: theme.bodyMedium?.copyWith(color: AppColors.textMuted),
          hintMaxLines: 1,
          prefixIcon: !stacked && constraints.maxWidth < 294 * scale
              ? null
              : const AppIcon(AppIcons.magnifyingGlass, size: 19),
          suffixIcon: searchController.text.isNotEmpty
              ? IconButton(
                  tooltip: 'очистить поиск',
                  onPressed: () {
                    searchController.clear();
                    onSearch('');
                  },
                  icon: const AppIcon(AppIcons.x, size: 17),
                )
              : constraints.maxWidth >= 610 * scale
              ? Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: Text(
                      'ctrl + f',
                      style: theme.labelMedium?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                )
              : null,
        ),
      );
      final buttons = Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(color: AppColors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final language in languages)
                Flexible(
                  child: _LanguageButton(
                    language: language,
                    compact: compact,
                    selected: catalog.language == language,
                    onPressed: catalog.languages.contains(language)
                        ? () => onLanguage(language)
                        : null,
                  ),
                ),
            ],
          ),
        ),
      );
      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            search,
            Align(alignment: Alignment.centerRight, child: buttons),
          ],
        );
      }
      return Row(
        spacing: compact ? 6 : 12,
        children: [
          Expanded(child: search),
          buttons,
        ],
      );
    },
  );
}

class _LanguageButton extends StatelessWidget {
  const _LanguageButton({
    required this.language,
    required this.compact,
    required this.selected,
    required this.onPressed,
  });
  final MediaLanguage language;
  final bool compact, selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    final text = switch (language) {
      MediaLanguage.russian => 'ру',
      MediaLanguage.japanese => '日本',
      MediaLanguage.english => 'en',
      MediaLanguage.unknown => '—',
    };
    return Material(
      color: selected
          ? AppColors.planned.withValues(alpha: .22)
          : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: selected
              ? AppColors.planned.withValues(alpha: .5)
              : Colors.transparent,
        ),
      ),
      child: AppInkWell(
        key: ValueKey('audio-filter-${language.code}'),
        selected: selected,
        tooltip: onPressed == null
            ? '${language.label} · нет в этом источнике'
            : language.label,
        onTap: onPressed,
        borderRadius: radius,
        child: Container(
          alignment: Alignment.center,
          constraints: BoxConstraints(
            minHeight: 42,
            minWidth: compact ? 46 : 68,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 7 : 14,
            vertical: 6,
          ),
          child: Text(
            text,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontFamily: language == MediaLanguage.japanese ? 'VoiceLabelJP' : null,
              fontSize: 14,
              color: selected
                  ? AppColors.text
                  : onPressed == null
                  ? AppColors.textFaint
                  : AppColors.textSoft,
            ),
          ),
        ),
      ),
    );
  }
}
