import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsSourceGrid extends StatelessWidget {
  const SettingsSourceGrid({super.key, required this.sources});

  final List<({String name, String role, String url})> sources;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = ((constraints.maxWidth + 10) / (250 * scale + 10))
          .floor()
          .clamp(1, 3);
      final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          for (final source in sources)
            SizedBox(
              width: width,
              child: _SourceRow(
                name: source.name,
                role: source.role,
                url: source.url,
              ),
            ),
        ],
      );
    },
  );
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({required this.name, required this.role, required this.url});

  final String name;
  final String role;
  final String url;

  Future<void> _open() async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // External links are optional.
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.backgroundLift.withValues(alpha: .5),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: AppInkWell(
      onTap: _open,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.planned.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                name.characters.first.toLowerCase(),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.planned,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.toLowerCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    role.toLowerCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: preferenceHintStyle.copyWith(fontSize: 10.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppIcon(
              AppIcons.arrowSquareOut,
              size: 15,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    ),
  );
}
