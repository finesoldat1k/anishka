import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/search/widgets/search_chips.dart';
import 'package:anishka/ui/search/widgets/search_visited_card.dart';
import 'package:material_ui/material_ui.dart';

/// Empty-query content: suggestions, recent searches, and visited anime.
class SearchStart extends StatelessWidget {
  const SearchStart({
    super.key,
    required this.suggestions,
    required this.history,
    required this.visited,
    required this.onSuggestion,
    required this.onHistoryTap,
    required this.onHistoryRemove,
    required this.onVisitedTap,
    this.onClearHistory,
    this.onClearVisited,
  });

  final List<String> suggestions;
  final List<String> history;
  final List<VisitedAnime> visited;
  final ValueChanged<String> onSuggestion;
  final ValueChanged<String> onHistoryTap;
  final ValueChanged<String> onHistoryRemove;
  final ValueChanged<VisitedAnime> onVisitedTap;
  final VoidCallback? onClearHistory;
  final VoidCallback? onClearVisited;

  @override
  Widget build(BuildContext context) {
    return AppWheelScroll(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(label: 'попробуйте'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final suggestion in suggestions)
                    SearchSuggestionChip(
                      label: suggestion,
                      onTap: () => onSuggestion(suggestion),
                    ),
                ],
              ),
              if (history.isNotEmpty) ...[
                const SizedBox(height: 28),
                _SectionHeader(
                  label: 'история поиска',
                  onClear: onClearHistory,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in history)
                      SearchHistoryChip(
                        label: item,
                        onTap: () => onHistoryTap(item),
                        onRemove: () => onHistoryRemove(item),
                      ),
                  ],
                ),
              ],
              if (visited.isNotEmpty) ...[
                const SizedBox(height: 28),
                _SectionHeader(
                  label: 'недавно посещённые',
                  onClear: onClearVisited,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in visited)
                      SearchVisitedCard(
                        anime: item,
                        onTap: () => onVisitedTap(item),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label, this.onClear});

  final String label;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontWeight: FontWeight.w600,
              fontSize: 11,
              letterSpacing: 0.6,
              color: AppColors.textFaint,
            ),
          ),
        ),
        if (onClear != null)
          TextButton(
            onPressed: onClear,
            child: Text(
              'очистить',
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: 11,
                color: AppColors.planned,
              ),
            ),
          ),
      ],
    );
  }
}
