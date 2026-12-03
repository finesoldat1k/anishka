import 'package:material_ui/material_ui.dart';

import 'package:anishka/ui/icons/app_icons.dart';

import '../../../core/storage/search_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_scroll_behavior.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/widgets/anime_card.dart';
import '../../../ui/widgets/anime_list_tile.dart';
import '../../../ui/widgets/app_image.dart';
import '../../../ui/widgets/app_ink_well.dart';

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
                    _SuggestionChip(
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
                      _HistoryChip(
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
                      _VisitedChip(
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

class _HistoryChip extends StatelessWidget {
  const _HistoryChip({
    required this.label,
    required this.onTap,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface.withValues(alpha: 0.8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: AppColors.border),
      ),
      child: AppInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.only(left: 14, right: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: 12,
                    color: AppColors.textSoft,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              AppInkWell(
                label: 'удалить «$label» из истории',
                onTap: onRemove,
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  width: 44,
                  height: 48,
                  child: AppIcon(
                    AppIcons.x,
                    size: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VisitedChip extends StatelessWidget {
  const _VisitedChip({required this.anime, required this.onTap});

  final VisitedAnime anime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppInkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 120,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (anime.posterUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: AppImage(
                  url: anime.posterUrl!,
                  width: 100,
                  height: 150,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                width: 100,
                height: 150,
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: AppIcon(AppIcons.filmStrip, color: AppColors.textMuted),
              ),
            const SizedBox(height: 6),
            Text(
              anime.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontWeight: FontWeight.w500,
                fontSize: 11,
                color: AppColors.text,
              ),
            ),
            if (anime.year != null) ...[
              const SizedBox(height: 2),
              Text(
                '${anime.year}',
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface.withValues(alpha: 0.8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: AppColors.border),
      ),
      child: AppInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 12,
              color: AppColors.textSoft,
            ),
          ),
        ),
      ),
    );
  }
}

class SearchGridSkeleton extends StatelessWidget {
  const SearchGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const CustomScrollView(
      physics: NeverScrollableScrollPhysics(),
      slivers: [SliverAnimeGridSkeleton()],
    );
  }
}

class SearchListSkeleton extends StatelessWidget {
  const SearchListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const CustomScrollView(
      physics: NeverScrollableScrollPhysics(),
      slivers: [SliverAnimeListSkeleton()],
    );
  }
}
