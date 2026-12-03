import 'package:anishka/data/models/theme_palette.dart';
import 'package:material_ui/material_ui.dart';

/// A compact palette illustration shared by the current theme and choices.
class ThemeArtwork extends StatelessWidget {
  const ThemeArtwork({super.key, required this.palette});
  final ThemePalette palette;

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
                    child: Row(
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
                                        ? color('planned').withValues(alpha: .6)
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
