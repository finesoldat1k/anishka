import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

bool get isEditingText {
  final context = FocusManager.instance.primaryFocus?.context;
  return context?.widget is EditableText ||
      context?.findAncestorStateOfType<EditableTextState>() != null;
}

bool get hasShortcutModifier =>
    HardwareKeyboard.instance.isAltPressed ||
    HardwareKeyboard.instance.isControlPressed ||
    HardwareKeyboard.instance.isMetaPressed;
