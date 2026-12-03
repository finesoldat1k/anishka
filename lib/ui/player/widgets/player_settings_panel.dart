import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/language_preferences.dart';
import 'package:anishka/ui/core/widgets/playback_preferences.dart';
import 'package:anishka/ui/core/widgets/playback_settings_footer.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/video_preferences.dart';
import 'package:material_ui/material_ui.dart';

class PlayerSettingsPanel extends StatelessWidget {
  const PlayerSettingsPanel({
    super.key,
    required this.settings,
    required this.onChanged,
    this.tracksPanel,
  });
  final PlaybackSettingsStore settings;
  final VoidCallback onChanged;
  final Widget? tracksPanel;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Builder(
      builder: (context) {
        final tabs = DefaultTabController.of(context);
        return ListenableBuilder(
          listenable: Listenable.merge([settings, tabs]),
          builder: (context, _) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 540 * scale;
                    return Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: TabBar(
                        isScrollable: compact,
                        tabAlignment: compact ? TabAlignment.start : null,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicatorPadding: const EdgeInsets.all(4),
                        indicator: BoxDecoration(
                          color: AppColors.planned.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.planned.withValues(alpha: 0.3),
                          ),
                        ),
                        dividerColor: Colors.transparent,
                        labelColor: AppColors.text,
                        unselectedLabelColor: AppColors.textMuted,
                        labelStyle: const TextStyle(
                          fontFamily: AppFonts.body,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        tabs: [
                          for (final (icon, label) in const [
                            (AppIcons.speakerHigh, 'звук и перемотка'),
                            (AppIcons.video, 'декодер и буфер'),
                            (AppIcons.subtitles, 'аудио и субтитры'),
                          ])
                            Tab(
                              height: 32 + 24 * scale,
                              icon: AppIcon(icon, size: 16),
                              text: label,
                            ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                if (tabs.index == 2) ...[
                  if (tracksPanel != null) ...[
                    tracksPanel!,
                    const SizedBox(height: 20),
                    Text(
                      'предпочтения для следующих серий',
                      style: preferenceHintStyle,
                    ),
                    const SizedBox(height: 12),
                  ],
                  LanguagePreferences(settings: settings),
                ] else if (tabs.index == 1)
                  VideoPreferences(
                    settings: settings,
                    onChanged: onChanged,
                    showQuality: false,
                  )
                else
                  PlaybackPreferences(settings: settings, showLanguages: false),
                const SizedBox(height: 16),
                PlaybackSettingsFooter(
                  onReset: () {
                    settings.reset();
                    onChanged();
                  },
                ),
              ],
            );
          },
        );
      },
    ),
  );
}
