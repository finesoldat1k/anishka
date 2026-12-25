import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:material_ui/material_ui.dart';

/// Calm Cupertino-like header for details subpages
/// (voiceovers, episodes, related releases).
class SubpageHeader extends StatelessWidget {
  const SubpageHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.subtitleMaxLines = 1,
    this.leading,
    this.trailing,
    this.compact = false,
    this.padding,
    this.eyebrowColor,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final int subtitleMaxLines;
  final Widget? leading;
  final Widget? trailing;
  final bool compact;
  final EdgeInsets? padding;
  final Color? eyebrowColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          padding ??
          EdgeInsets.fromLTRB(compact ? 16 : 28, 76, compact ? 16 : 28, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final stacked = constraints.maxWidth < 640 * textScale;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (leading != null) ...[
                    leading!,
                    SizedBox(width: compact ? 12 : 16),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          eyebrow.toLowerCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.body,
                            fontWeight: FontWeight.w600,
                            fontSize: 9.5,
                            letterSpacing: 1.5,
                            color: eyebrowColor ?? AppColors.textFaint,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          title.toLowerCase(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.display,
                            fontWeight: FontWeight.w600,
                            fontSize: compact ? 19 : 24,
                            height: 1.12,
                            letterSpacing: -0.7,
                            color: AppColors.text,
                          ),
                        ),
                        if (subtitle != null &&
                            subtitle!.trim().isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            subtitle!.toLowerCase(),
                            maxLines: subtitleMaxLines,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.body,
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null && !stacked) ...[
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.5,
                      ),
                      child: trailing!,
                    ),
                  ],
                ],
              ),
              if (trailing != null && stacked) ...[
                const SizedBox(height: 12),
                Align(alignment: Alignment.centerRight, child: trailing),
              ],
            ],
          );
        },
      ),
    );
  }
}

class SubpageHeaderSkeleton extends StatelessWidget {
  const SubpageHeaderSkeleton({
    super.key,
    this.compact = false,
    this.leading = true,
    this.summary = false,
    this.padding,
    this.leadingWidth,
  });
  final bool compact;
  final bool leading;
  final bool summary;
  final EdgeInsets? padding;
  final double? leadingWidth;

  @override
  Widget build(BuildContext context) => SkeletonRegion(
    child: Padding(
      padding:
          padding ??
          EdgeInsets.fromLTRB(compact ? 16 : 28, 76, compact ? 16 : 28, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaler = MediaQuery.textScalerOf(context);
          final width = leadingWidth ?? (compact ? 42.0 : 50.0);
          final stacked = constraints.maxWidth < 640 * (scaler.scale(14) / 14);
          final summaryBox = ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: constraints.maxWidth * (stacked ? 0.8 : 0.4),
            ),
            child: SkeletonBox(
              width: 160,
              height: scaler.scale(11) * 1.5 + 16,
              borderRadius: 9,
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (leading) ...[
                    SkeletonBox(
                      width: width,
                      height: width * (summary ? 1.0 : 1.5),
                      borderRadius: 12,
                    ),
                    SizedBox(width: compact ? 12 : 16),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SkeletonLine(fraction: 0.4, height: 8),
                        const SizedBox(height: 7),
                        SkeletonLine(
                          fraction: 0.72,
                          height: MediaQuery.textScalerOf(context)
                              .scale(compact ? 19 : 24),
                        ),
                        const SizedBox(height: 8),
                        const SkeletonLine(fraction: 0.56, height: 10),
                      ],
                    ),
                  ),
                  if (summary && !stacked) ...[
                    const SizedBox(width: 18),
                    summaryBox,
                  ],
                ],
              ),
              if (summary && stacked) ...[
                const SizedBox(height: 12),
                Align(alignment: Alignment.centerRight, child: summaryBox),
              ],
            ],
          );
        },
      ),
    ),
  );
}
