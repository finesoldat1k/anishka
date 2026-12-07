import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:material_ui/material_ui.dart';

/// A compact palette illustration shared by settings and first-launch setup.
class ThemeArtwork extends StatelessWidget {
  const ThemeArtwork({
    super.key,
    required this.palette,
    this.viewMode = AnimeViewMode.grid,
  });
  final ThemePalette palette;
  final AnimeViewMode viewMode;

  @override
  Widget build(BuildContext context) {
    Color color(String token) => Color(palette[token]);
    return AspectRatio(
      aspectRatio: 2,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color('background'),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: [
            Container(
              width: 22,
              decoration: BoxDecoration(
                color: color('surface'),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 3; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      width: 10,
                      height: 3,
                      decoration: BoxDecoration(
                        color: i == 0 ? color('planned') : color('text-faint'),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 24,
                        height: 4,
                        decoration: BoxDecoration(
                          color: color('text'),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 10,
                        height: 4,
                        decoration: BoxDecoration(
                          color: color('planned'),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: viewMode == AnimeViewMode.list
                        ? Column(
                            children: [
                              for (var i = 0; i < 3; i++) ...[
                                if (i > 0) const SizedBox(height: 4),
                                Expanded(
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 16,
                                        decoration: BoxDecoration(
                                          color: i == 0
                                              ? color('planned')
                                                    .withValues(alpha: .6)
                                              : color('surface-soft'),
                                          borderRadius: BorderRadius.circular(
                                            3,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor: i == 1 ? .65 : .85,
                                          heightFactor: .2,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: color('text-faint'),
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          )
                        : Row(
                            children: [
                              for (var i = 0; i < 3; i++) ...[
                                if (i > 0) const SizedBox(width: 5),
                                Expanded(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          i == 0
                                              ? color('planned')
                                                    .withValues(alpha: .6)
                                              : color('surface-soft'),
                                          color('surface'),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
