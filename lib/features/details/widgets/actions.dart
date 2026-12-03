import 'package:material_ui/material_ui.dart';

import '../../../core/storage/library_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/icons/app_icons.dart';
import '../../../ui/widgets/gradient_button.dart';
import 'bookmark.dart';

class DetailsActions extends StatelessWidget {
  const DetailsActions({
    super.key,
    required this.compact,
    required this.hasEpisodes,
    required this.favorite,
    required this.status,
    required this.note,
    required this.onPlay,
    required this.onToggleFavorite,
    required this.onSelectStatus,
    required this.onRemoveStatus,
  });

  final bool compact;
  final bool hasEpisodes;
  final bool favorite;
  final CollectionStatus? status;
  final String? note;
  final VoidCallback onPlay;
  final VoidCallback onToggleFavorite;
  final ValueChanged<CollectionStatus> onSelectStatus;
  final VoidCallback onRemoveStatus;

  @override
  Widget build(BuildContext context) {
    final play = GradientButton(
      label: 'воспроизвести',
      icon: AppIcons.play,
      primary: true,
      expand: compact,
      onTap: hasEpisodes ? onPlay : null,
      height: 49,
      tone: GradientButtonTone.play,
    );
    final bookmark = DetailsBookmarkButton(
      status: status,
      onSelected: onSelectStatus,
      onRemoved: onRemoveStatus,
    );
    final favoriteButton = GradientButton(
      label: favorite ? 'в избранном' : 'в избранное',
      icon: AppIcons.heart,
      onTap: onToggleFavorite,
      tone: GradientButtonTone.favorite,
      active: favorite,
      expand: compact,
      height: 49,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            if (!compact) {
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [play, bookmark, favoriteButton],
              );
            }
            final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                play,
                const SizedBox(height: 9),
                if (constraints.maxWidth >= 320 * textScale)
                  Row(
                    children: [
                      Expanded(child: bookmark),
                      const SizedBox(width: 9),
                      Expanded(child: favoriteButton),
                    ],
                  )
                else ...[
                  bookmark,
                  const SizedBox(height: 9),
                  favoriteButton,
                ],
              ],
            );
          },
        ),
        if (note != null) ...[
          const SizedBox(height: 11),
          Text(
            note!,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 11,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}
