import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:material_ui/material_ui.dart';

class DetailsBackdrop extends StatelessWidget {
  const DetailsBackdrop({
    super.key,
    required this.background,
    required this.poster,
  });

  final String? background;
  final String? poster;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      if (background != null && background!.isNotEmpty)
        AppImage(
          url: background,
          alignment: Alignment.topCenter,
          memCacheWidth: 1900,
        )
      else if (poster != null && poster!.isNotEmpty)
        AppImage(
          url: poster,
          alignment: Alignment.topCenter,
          memCacheWidth: 1200,
        )
      else
        ColoredBox(color: AppColors.backgroundLift),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x880B0A09),
              Color(0xAA12100D),
              Color(0xCC171410),
              Color(0xFF1F1B16),
            ],
            stops: [0, 0.3, 0.7, 1],
          ),
        ),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0x99171410), Color(0x00171410)],
            stops: [0, 0.62],
          ),
        ),
      ),
    ],
  );
}

class DetailsPoster extends StatelessWidget {
  const DetailsPoster({
    super.key,
    required this.url,
    required this.title,
    required this.width,
  });

  final String? url;
  final String title;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: AspectRatio(
      aspectRatio: 2 / 3,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 38,
              offset: const Offset(0, 18),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: AppImage(url: url, fallbackLabel: title, memCacheWidth: 520),
        ),
      ),
    ),
  );
}
