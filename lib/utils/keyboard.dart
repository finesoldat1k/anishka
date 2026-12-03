import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

bool get isEditingText {
  final context = FocusManager.instance.primaryFocus?.context;
  return context?.widget is EditableText ||
      context?.findAncestorStateOfType<EditableTextState>() != null;
}

/// Whether a control currently has keyboard-navigation focus (and can show a
/// traversal highlight) rather than only the app's keyboard-event sink.
bool get hasKeyboardNavigationFocus {
  if (isEditingText ||
      FocusManager.instance.highlightMode != FocusHighlightMode.traditional) {
    return false;
  }
  final focus = FocusManager.instance.primaryFocus;
  return focus != null &&
      focus is! FocusScopeNode &&
      focus != FocusManager.instance.rootScope &&
      !focus.skipTraversal &&
      focus.context != null;
}

/// Clear the current traversal highlight without navigating away.
bool clearKeyboardNavigationFocus() {
  if (!hasKeyboardNavigationFocus) return false;
  FocusManager.instance.primaryFocus?.unfocus(
    disposition: UnfocusDisposition.scope,
  );
  return true;
}

bool get hasShortcutModifier =>
    HardwareKeyboard.instance.isAltPressed ||
    HardwareKeyboard.instance.isControlPressed ||
    HardwareKeyboard.instance.isMetaPressed;
