import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/utils/directory_opener.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// A compact disclosure with an explicit surface and content-sized expansion.
class SettingsDisclosure extends StatefulWidget {
  const SettingsDisclosure({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
    this.warning = false,
  });

  final String title, subtitle;
  final IconData icon;
  final Widget child;
  final bool warning;

  @override
  State<SettingsDisclosure> createState() => _SettingsDisclosureState();
}

class _SettingsDisclosureState extends State<SettingsDisclosure> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: _expanded,
          child: AppInkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  AppIcon(widget.icon, size: 20, color: AppColors.textMuted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.subtitle,
                          style: preferenceHintStyle.copyWith(
                            color: widget.warning
                                ? AppColors.danger
                                : AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AnimatedRotation(
                    turns: _expanded ? .5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: AppIcon(
                      AppIcons.caretDown,
                      size: 18,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _expanded
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Divider(height: 1, color: AppColors.border),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: widget.child,
                    ),
                  ],
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );
}

class SettingsFilePath extends StatefulWidget {
  const SettingsFilePath({
    super.key,
    required this.label,
    required this.path,
    this.isDirectory = false,
    this.isVirtual = false,
  });
  final String label, path;
  final bool isDirectory, isVirtual;

  @override
  State<SettingsFilePath> createState() => _SettingsFilePathState();
}

class _SettingsFilePathState extends State<SettingsFilePath> {
  bool _opening = false;

  Future<void> _open() async {
    setState(() => _opening = true);
    var opened = false;
    try {
      opened = await openAppDirectory(
        widget.isDirectory ? widget.path : p.dirname(widget.path),
      );
    } catch (_) {
      // A file manager might not be installed or support this folder.
    } finally {
      if (mounted) setState(() => _opening = false);
    }
    if (mounted && !opened) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('не удалось открыть папку')));
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
    decoration: BoxDecoration(
      color: AppColors.backgroundLift,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.label,
                style: preferenceHintStyle.copyWith(fontSize: 11),
              ),
              const SizedBox(height: 4),
              SelectableText(
                widget.path,
                style: preferenceHintStyle.copyWith(color: AppColors.textSoft),
              ),
            ],
          ),
        ),
        if (!widget.isVirtual) ...[
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'открыть папку: ${widget.label}',
            onPressed: _opening ? null : _open,
            icon: const AppIcon(AppIcons.arrowSquareOut, size: 17),
          ),
        ],
      ],
    ),
  );
}
