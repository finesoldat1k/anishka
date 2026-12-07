import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

/// A short heading introduces the actual choices instead of a separate tour.
class OnboardingIntroduction extends StatelessWidget {
  const OnboardingIntroduction({
    super.key,
    required this.step,
    required this.revisiting,
  });

  final int step;
  final bool revisiting;

  static const titles = [
    'выберите тему',
    'как вам удобнее',
    'настройте просмотр',
    'проверьте выбор',
  ];
  static const descriptions = [
    'начните с палитры по вкусу. настройки всегда можно изменить позже.',
    'добавьте новогоднего настроения, подберите вид каталога и размер текста.',
    'выберите качество и языки. доступность зависит от источника видео.',
    'нажмите на раздел, если хотите что-то изменить. затем сохраните настройки.',
  ];

  static const compactTitles = ['тема', 'вид и текст', 'просмотр', 'ваш выбор'];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (step == 0 && !revisiting) ...[
        Text(
          'добро пожаловать',
          style: preferenceHintStyle.copyWith(color: AppColors.planned),
        ),
        const SizedBox(height: 8),
      ],
      Semantics(
        header: true,
        liveRegion: true,
        child: Text(
          MediaQuery.sizeOf(context).width /
                      (MediaQuery.textScalerOf(context).scale(14) / 14) <
                  240
              ? compactTitles[step]
              : titles[step],
          style: TextStyle(
            fontFamily: AppFonts.display,
            fontSize:
                MediaQuery.sizeOf(context).width /
                        (MediaQuery.textScalerOf(context).scale(14) / 14) <
                    240
                ? 14
                : 22,
            height: 1.3,
            fontWeight: FontWeight.w500,
            letterSpacing: -.6,
            color: AppColors.text,
          ),
        ),
      ),
      const SizedBox(height: 9),
      Text(
        descriptions[step],
        style: preferenceHintStyle.copyWith(fontSize: 12.5),
      ),
    ],
  );
}
