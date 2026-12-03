import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/view_toggle.dart';
import 'package:anishka/ui/search/widgets/search_field.dart';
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

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: EdgeInsets.fromLTRB(padding, 12, padding, short ? 8 : 12),
        child: Row(
          children: [
            const SizedBox(width: 60),
            Expanded(
              child: SearchField(
                controller: controller,
                focusNode: focusNode,
                loading: loading,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
                onClear: onClear,
              ),
            ),
          ],
        ),
      ),
      if (!short)
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 4, padding, 0),
          child: Row(
            children: [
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
              ViewToggle(mode: mode, onChanged: onModeChanged),
            ],
          ),
        ),
      if (!short) const SizedBox(height: 14),
    ],
  );
}
