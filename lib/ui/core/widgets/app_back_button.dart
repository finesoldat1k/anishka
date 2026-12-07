import 'dart:async';
import 'dart:ui' as ui;

import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/utils/keyboard.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Navigation stays in window coordinates, outside centered and scrolling pages.
class AppBackScope extends StatelessWidget {
  const AppBackScope({
    super.key,
    required this.onBack,
    required this.child,
    this.showBackButton = true,
  });

  final VoidCallback onBack;
  final Widget child;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) => Focus(
    skipTraversal: true,
    child: FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          FocusTraversalOrder(order: const NumericFocusOrder(1), child: child),
          if (showBackButton)
            Positioned(
              top: 0,
              left: 0,
              child: SafeArea(
                right: false,
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.only(left: 16, top: 12),
                  child: FocusTraversalOrder(
                    order: const NumericFocusOrder(0),
                    child: AppBackButton(onPressed: onBack),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
    child: SizedBox.square(
      dimension: 48,
      child: Material(
        color: AppColors.backgroundLift.withValues(alpha: 0.94),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderStrong),
          ),
          child: IconButton(
            tooltip: 'назад',
            onPressed: onPressed,
            style: IconButton.styleFrom(
              fixedSize: const Size(48, 48),
              minimumSize: const Size(48, 48),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.standard,
              foregroundColor: AppColors.text,
              focusColor: AppColors.accentBright.withValues(alpha: 0.24),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const AppIcon(AppIcons.arrowLeft, size: 22),
          ),
        ),
      ),
    ),
  );
}

/// Handles Escape before the currently focused widget gets the event.
/// Focus is cleared first, then modal routes are closed, and only then is the
/// current page popped. The root route shows the exit confirmation instead.
class AppKeyboardScope extends StatefulWidget {
  const AppKeyboardScope({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<AppKeyboardScope> createState() => _AppKeyboardScopeState();
}

class _AppKeyboardScopeState extends State<AppKeyboardScope> {
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_handleKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handleKey);
    super.dispose();
  }

  KeyEventResult _handleKey(KeyEvent event) {
    if (event is KeyUpEvent || hasShortcutModifier) {
      return KeyEventResult.ignored;
    }
    if (_dialogOpen &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      unawaited(widget.navigatorKey.currentState?.maybePop(true).then((_) {}));
      return KeyEventResult.handled;
    }
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (event is KeyRepeatEvent) return KeyEventResult.handled;

    if (clearKeyboardNavigationFocus() || isEditingText) {
      FocusManager.instance.primaryFocus?.unfocus();
      return KeyEventResult.handled;
    }

    final navigator = widget.navigatorKey.currentState;
    if (navigator != null) {
      unawaited(
        navigator.maybePop().then((handled) {
          if (!handled) _showExitDialog();
        }),
      );
      return KeyEventResult.handled;
    }

    _showExitDialog();
    return KeyEventResult.handled;
  }

  void _showExitDialog() {
    if (_dialogOpen || !mounted) return;
    final context = widget.navigatorKey.currentContext;
    if (context == null) return;
    _dialogOpen = true;
    unawaited(
      showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (_) => const _ExitDialog(),
      ).then((shouldExit) {
        _dialogOpen = false;
        if (shouldExit == true) {
          unawaited(
            WidgetsBinding.instance.exitApplication(ui.AppExitType.required),
          );
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) =>
      Focus(autofocus: true, skipTraversal: true, child: widget.child);
}

class _ExitDialog extends StatelessWidget {
  const _ExitDialog();

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (_, event) {
      if (event is KeyUpEvent || event is KeyRepeatEvent) {
        return KeyEventResult.ignored;
      }
      if (event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.numpadEnter) {
        Navigator.of(context).pop(true);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: AlertDialog(
      title: const Text('хочешь выйти?'),
      content: const Text('приложение будет закрыто.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('нет'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('да'),
        ),
      ],
    ),
  );
}
