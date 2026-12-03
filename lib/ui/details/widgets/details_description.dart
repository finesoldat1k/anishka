import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/utils/description.dart';
import 'package:material_ui/material_ui.dart';

class DetailsDescription extends StatefulWidget {
  const DetailsDescription({
    super.key,
    required this.text,
    required this.compact,
  });

  final String text;
  final bool compact;

  @override
  State<DetailsDescription> createState() => _DetailsDescriptionState();
}

class _DetailsDescriptionState extends State<DetailsDescription> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final cleaned = cleanAnimeDescription(widget.text);
    final text = cleaned.isEmpty ? 'описание пока не добавили.' : cleaned;
    final long = text.length > 460;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'описание: ',
                  style: TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: widget.compact ? 12 : 13,
                    height: 1.5,
                    color: AppColors.textMuted.withValues(alpha: 0.8),
                  ),
                ),
                TextSpan(
                  text: text,
                  style: TextStyle(
                    fontFamily: AppFonts.body,
                    fontWeight: FontWeight.w400,
                    fontSize: widget.compact ? 13.5 : 15,
                    height: 1.68,
                    color: AppColors.textSoft.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
            maxLines: long && !_expanded ? 6 : null,
            overflow: long && !_expanded
                ? TextOverflow.ellipsis
                : TextOverflow.visible,
          ),
        ),
        if (long)
          Material(
            color: Colors.transparent,
            child: AppInkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 4,
                  ),
                  child: Text(
                    _expanded ? 'свернуть' : 'читать дальше',
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontWeight: FontWeight.w500,
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
