import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/core/widgets/voice_avatar.dart';
import 'package:anishka/ui/voices/models/voice_catalog_data.dart';
import 'package:anishka/ui/voices/widgets/voice_filter_rail.dart';
import 'package:material_ui/material_ui.dart';

class VoiceLibraries extends StatelessWidget {
  const VoiceLibraries({
    super.key,
    required this.catalog,
    required this.compact,
    required this.loading,
    required this.failures,
    required this.onRefresh,
    required this.onChanged,
  });

  final VoiceCatalogData catalog;
  final bool compact, loading;
  final List<String> failures;
  final VoidCallback onRefresh;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final item in catalog.libraries)
        _LibraryButton(
          library: item,
          selected: item.id == catalog.selectedId,
          compact: compact,
          onPressed: () => onChanged(item.id),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (!compact) const SizedBox(width: 10),
            Expanded(
              child: Text(
                'источники',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              onPressed: loading ? null : onRefresh,
              tooltip: 'обновить источники',
              icon: loading
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const AppIcon(AppIcons.arrowClockwise, size: 19),
            ),
          ],
        ),
        SizedBox(height: compact ? 3 : 12),
        if (loading && items.isEmpty)
          if (compact)
            const SkeletonBox(height: 48, borderRadius: 14)
          else
            for (var i = 0; i < 4; i++)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: SkeletonBox(height: 44),
              )
        else if (compact)
          VoiceFilterRail(
            selectedIndex: items.indexWhere((item) => item.selected),
            spacing: 7,
            children: items,
          )
        else
          Column(
            spacing: 5,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: items,
          ),
        if (failures.isNotEmpty) ...[
          SizedBox(height: compact ? 8 : 18),
          _SourceStatus(failures: failures),
        ],
      ],
    );
  }
}

class _LibraryButton extends StatelessWidget {
  const _LibraryButton({
    required this.library,
    required this.selected,
    required this.compact,
    required this.onPressed,
  });

  final VoiceLibrary library;
  final bool compact, selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(14);
    final name = Text(
      library.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.labelLarge?.copyWith(
        color: selected ? AppColors.text : AppColors.textSoft,
      ),
    );
    return Material(
      color: selected
          ? AppColors.planned.withValues(alpha: .14)
          : compact
          ? AppColors.surface
          : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: selected
              ? AppColors.planned.withValues(alpha: .48)
              : compact
              ? AppColors.border
              : Colors.transparent,
        ),
      ),
      child: AppInkWell(
        key: ValueKey('source-library-header-${library.id}'),
        borderRadius: radius,
        selected: selected,
        label: '${library.name}, переводов: ${library.count}',
        onTap: onPressed,
        child: ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 12,
              vertical: compact ? 12 : 10,
            ),
            child: Row(
              children: [
                VoiceAvatar(
                  title: library.name,
                  source: library.id,
                  size: compact ? 24 : 30,
                  radius: 9,
                ),
                SizedBox(width: compact ? 8 : 12),
                if (compact)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: name,
                  )
                else
                  Expanded(child: name),
                const SizedBox(width: 8),
                Text(
                  '${library.count}',
                  style: theme.labelMedium?.copyWith(
                    color: selected ? AppColors.text : AppColors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SourceStatus extends StatefulWidget {
  const _SourceStatus({required this.failures});
  final List<String> failures;

  @override
  State<_SourceStatus> createState() => _SourceStatusState();
}

class _SourceStatusState extends State<_SourceStatus> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(14);
    return Material(
      color: AppColors.gold.withValues(alpha: .045),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: AppColors.gold.withValues(alpha: .16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: _expanded,
            child: AppInkWell(
              key: const ValueKey('source-failures'),
              borderRadius: radius,
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    AppIcon(
                      AppIcons.cloudSlash,
                      size: 18,
                      color: AppColors.gold,
                    ),
                    Expanded(
                      child: Text(
                        'недоступно: ${widget.failures.length}',
                        style: theme.labelLarge?.copyWith(
                          color: AppColors.textSoft,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: _expanded ? .5 : 0,
                      duration: const Duration(milliseconds: 150),
                      child: const AppIcon(AppIcons.caretDown, size: 15),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_expanded)
            for (final failure in widget.failures) ...[
              const Divider(indent: 12, endIndent: 12),
              _FailureReason(failure),
            ],
        ],
      ),
    );
  }
}

class _FailureReason extends StatelessWidget {
  const _FailureReason(this.failure);
  final String failure;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final split = failure.indexOf(': ');
    final name = split < 0 ? 'поиск переводов' : failure.substring(0, split);
    final message = split < 0 ? failure : failure.substring(split + 2);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (split >= 0) ...[
            ExcludeSemantics(
              child: VoiceAvatar(title: name, size: 26, radius: 8),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name.toLowerCase(), style: theme.labelLarge),
                const SizedBox(height: 4),
                Text(
                  message.toLowerCase(),
                  style: theme.bodySmall?.copyWith(
                    height: 1.35,
                    color: AppColors.textSoft,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
