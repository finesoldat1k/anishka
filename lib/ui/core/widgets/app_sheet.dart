import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/utils/keyboard.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  IconData? icon,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  isDismissible: true,
  enableDrag: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black.withValues(alpha: 0.7),
  builder: (context) => AppSheet(
    title: title,
    subtitle: subtitle,
    icon: icon,
    child: builder(context),
  ),
);

class AppSheet extends StatefulWidget {
  const AppSheet({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.leading,
    this.scrollable = true,
    required this.child,
  });
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? leading;
  final bool scrollable;
  final Widget child;

  @override
  State<AppSheet> createState() => _AppSheetState();
}

class _AppSheetState extends State<AppSheet> {
  final _focusNode = FocusNode(debugLabel: 'app sheet', skipTraversal: true);

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape || event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    if (clearKeyboardNavigationFocus()) {
      _focusNode.requestFocus();
      return KeyEventResult.handled;
    }
    Navigator.of(context).maybePop();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focusNode,
    autofocus: true,
    onKeyEvent: _onKeyEvent,
    child: LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        width: constraints.maxWidth,
        height: constraints.maxHeight,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).pop(),
                child: const SizedBox.expand(),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  12,
                  12,
                  12,
                  12 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 640,
                    maxHeight: constraints.maxHeight * 0.92,
                  ),
                  child: Material(
                    color: AppColors.backgroundLift,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                      side: BorderSide(color: AppColors.borderStrong),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 36,
                            height: 4,
                            margin: const EdgeInsets.only(top: 10),
                            decoration: BoxDecoration(
                              color: AppColors.borderStrong,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 8, 12),
                            child: Row(
                              children: [
                                if (widget.leading != null ||
                                    widget.icon != null) ...[
                                  widget.leading ??
                                      PreferenceIcon(icon: widget.icon!),
                                  const SizedBox(width: 12),
                                ],
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.title,
                                        style: TextStyle(
                                          fontFamily: AppFonts.display,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.text,
                                        ),
                                      ),
                                      if (widget.subtitle != null) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          widget.subtitle!,
                                          style: TextStyle(
                                            fontFamily: AppFonts.body,
                                            fontSize: 11.5,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'закрыть',
                                  onPressed: () => Navigator.of(context).pop(),
                                  icon: const AppIcon(AppIcons.x, size: 20),
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(),
                          Flexible(
                            child: widget.scrollable
                                ? AppWheelScroll(
                                    child: SingleChildScrollView(
                                      padding: const EdgeInsets.all(20),
                                      child: widget.child,
                                    ),
                                  )
                                : widget.child,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
