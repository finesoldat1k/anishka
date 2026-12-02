import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// A safe, portable color palette shared by bundled and imported CSS themes.
@immutable
class ThemePalette {
  const ThemePalette._(this.colors);

  static const tokens = <String>[
    'background',
    'background-lift',
    'surface',
    'surface-high',
    'surface-soft',
    'accent',
    'accent-bright',
    'accent-deep',
    'accent-glow',
    'text',
    'text-soft',
    'text-muted',
    'text-faint',
    'border',
    'border-strong',
    'favorite',
    'planned',
    'watching',
    'completed',
    'trailer',
    'danger',
    'success',
    'gold',
    'info',
  ];

  static const _defaultValues = <String, int>{
    'background': 0xFF0B0A09,
    'background-lift': 0xFF12100D,
    'surface': 0xFF171410,
    'surface-high': 0xFF1F1B16,
    'surface-soft': 0xFF2B2620,
    'accent': 0xFFE4E4E7,
    'accent-bright': 0xFFFFFFFF,
    'accent-deep': 0xFFA1A1AA,
    'accent-glow': 0x26FFFFFF,
    'text': 0xFFF4F4F5,
    'text-soft': 0xFFC4C4C8,
    'text-muted': 0xFF8A8A91,
    'text-faint': 0xFF5F5F66,
    'border': 0x14FFFFFF,
    'border-strong': 0x24FFFFFF,
    'favorite': 0xFFF5C84C,
    'planned': 0xFFA855F7,
    'watching': 0xFF6EE7A8,
    'completed': 0xFF60A5FA,
    'trailer': 0xFFF87171,
    'danger': 0xFFF87171,
    'success': 0xFF6EE7A8,
    'gold': 0xFFF5C84C,
    'info': 0xFFA855F7,
  };

  static const defaultPalette = ThemePalette._(_defaultValues);

  static final violet = ThemePalette._(
    Map.unmodifiable({
      ..._defaultValues,
      'background': 0xFF0F0B15,
      'background-lift': 0xFF171020,
      'surface': 0xFF1B1426,
      'surface-high': 0xFF261B35,
      'surface-soft': 0xFF352644,
      'planned': 0xFFBC8AF4,
      'info': 0xFFBC8AF4,
    }),
  );

  static final ocean = ThemePalette._(
    Map.unmodifiable({
      ..._defaultValues,
      'background': 0xFF091019,
      'background-lift': 0xFF0E1924,
      'surface': 0xFF121E2B,
      'surface-high': 0xFF1B2A39,
      'surface-soft': 0xFF263849,
      'accent': 0xFFB7DFFF,
      'planned': 0xFF70B6EE,
      'info': 0xFF70B6EE,
    }),
  );

  final Map<String, int> colors;

  static ThemePalette parseCss(String css) {
    if (css.length > 64 * 1024) {
      throw const FormatException('Файл темы превышает 64 КБ.');
    }
    final withoutComments = css.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
    final root = RegExp(r'^\s*:root\s*\{([\s\S]*)\}\s*$')
        .firstMatch(withoutComments);
    if (root == null) {
      throw const FormatException(
        'Тема должна содержать блок :root с CSS-переменными.',
      );
    }

    final declarations = root.group(1)!;
    final expression = RegExp(
      r'--([a-z][a-z0-9-]*)\s*:\s*(#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?)\s*;',
    );
    final values = <String, int>{};
    final matches = expression.allMatches(declarations).toList();
    for (final match in matches) {
      final name = match.group(1)!;
      if (!tokens.contains(name)) {
        throw FormatException('Неизвестное свойство цвета: --$name.');
      }
      if (values.containsKey(name)) {
        throw FormatException('Свойство --$name указано несколько раз.');
      }
      final hex = match.group(2)!.substring(1);
      final parsed = int.parse(hex, radix: 16);
      // CSS writes an eight-digit hexadecimal alpha last; Flutter stores it
      // first. Six-digit CSS values remain opaque.
      values[name] = hex.length == 8
          ? ((parsed & 0xff) << 24) | (parsed >> 8)
          : 0xFF000000 | parsed;
    }
    // Remove matched declarations from the end so earlier offsets stay valid.
    var remainder = declarations;
    for (final match in matches.reversed) {
      remainder = remainder.replaceRange(match.start, match.end, '');
    }
    if (remainder.trim().isNotEmpty) {
      throw const FormatException(
        'Поддерживаются только CSS-свойства цветов вида --название: #RRGGBB;.',
      );
    }

    final missing = tokens.where((token) => !values.containsKey(token));
    if (missing.isNotEmpty) {
      throw FormatException(
        'В теме отсутствуют цвета: ${missing.map((name) => '--$name').join(', ')}.',
      );
    }

    for (final token in const [
      'background',
      'background-lift',
      'surface',
      'surface-high',
      'surface-soft',
      'text',
      'text-soft',
      'text-muted',
      'text-faint',
      'planned',
    ]) {
      if ((values[token]! >> 24) != 0xff) {
        throw FormatException(
          '--$token должен быть непрозрачным цветом #RRGGBB.',
        );
      }
    }

    if (_contrast(values['text']!, values['background']!) < 4.5) {
      throw const FormatException(
        'Цвет --text недостаточно контрастен с --background; минимум — 4,5:1.',
      );
    }
    if (_contrast(values['text-soft']!, values['background']!) < 3) {
      throw const FormatException(
        'Цвет --text-soft недостаточно контрастен с --background; минимум — 3:1.',
      );
    }

    return ThemePalette._(Map.unmodifiable(values));
  }

  String toCss({String? name}) {
    final title = name?.replaceAll(RegExp(r'[\r\n*/]'), '').trim();
    final lines = <String>[
      if (title != null && title.isNotEmpty) '/* $title */',
      ':root {',
      for (final token in tokens) '  --$token: ${_cssColor(colors[token]!)};',
      '}',
    ];
    return '${lines.join('\n')}\n';
  }

  int operator [](String token) => colors[token]!;

  static String _cssColor(int value) {
    final rgb = value & 0x00ffffff;
    final alpha = (value >> 24) & 0xff;
    final hex = rgb.toRadixString(16).padLeft(6, '0').toUpperCase();
    if (alpha == 0xff) return '#$hex';
    return '#$hex${alpha.toRadixString(16).padLeft(2, '0').toUpperCase()}';
  }

  static double _contrast(int foreground, int background) {
    final first = _luminance(foreground);
    final second = _luminance(background);
    final light = first > second ? first : second;
    final dark = first > second ? second : first;
    return (light + 0.05) / (dark + 0.05);
  }

  static double _luminance(int color) {
    double linear(int shift) {
      final channel = ((color >> shift) & 0xff) / 255;
      return channel <= 0.04045
          ? channel / 12.92
          : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0);
  }
}

@immutable
class AppThemeDefinition {
  const AppThemeDefinition({
    required this.id,
    required this.name,
    required this.palette,
    this.css,
    this.builtIn = true,
  });

  final String id;
  final String name;
  final ThemePalette palette;
  final String? css;
  final bool builtIn;

  static const graphite = AppThemeDefinition(
    id: 'graphite',
    name: 'графит',
    palette: ThemePalette.defaultPalette,
  );

  static final violet = AppThemeDefinition(
    id: 'violet',
    name: 'аметист',
    palette: ThemePalette.violet,
  );

  static final ocean = AppThemeDefinition(
    id: 'ocean',
    name: 'океан',
    palette: ThemePalette.ocean,
  );

  static final builtIns = <AppThemeDefinition>[graphite, violet, ocean];
}
