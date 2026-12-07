import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/catalog_search_field.dart';
import 'package:anishka/ui/core/widgets/catalog_search_header.dart';
import 'package:anishka/ui/core/widgets/view_toggle.dart';
import 'package:material_ui/material_ui.dart';

/// Search controls and result summary; state and query actions stay in page.
class SearchHeader extends StatelessWidget {
  const SearchHeader({
    super.key,
    required this.padding,
    required this.short,
    required this.status,
    required this.mode,
    required this.controller,
    required this.focusNode,
    required this.loading,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onModeChanged,
    required this.filtersCount,
    required this.onFilters,
    required this.onSettings,
    this.onBack,
  });

  final double padding;
  final bool short;
  final String status;
  final AnimeViewMode mode;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool loading;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final ValueChanged<AnimeViewMode> onModeChanged;
  final int filtersCount;
  final VoidCallback onFilters;
  final VoidCallback onSettings;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      TextFieldTapRegion(
        child: CatalogSearchHeader(
          reserveBackButtonSpace: false,
          field: CatalogSearchField(
            controller: controller,
            focusNode: focusNode,
            loading: loading,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            onClear: onClear,
          ),
          action: CatalogSettingsButton(onPressed: onSettings),
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(padding, 0, padding, short ? 8 : 14),
        child: Row(
          children: [
            if (onBack != null) ...[
              FocusTraversalOrder(
                order: const NumericFocusOrder(0),
                child: AppBackButton(onPressed: onBack),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              key: const ValueKey('search-filters-button'),
              tooltip: 'фильтры поиска',
              onPressed: onFilters,
              icon: Badge.count(
                count: filtersCount,
                isLabelVisible: filtersCount > 0,
                child: const AppIcon(AppIcons.funnel, size: 20),
              ),
            ),
            if (!short) ...[
              const SizedBox(width: 8),
              ViewToggle(mode: mode, onChanged: onModeChanged),
            ],
          ],
        ),
      ),
    ],
  );
}
