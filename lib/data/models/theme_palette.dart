import 'dart:convert';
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

  static final forest = ThemePalette._(
    Map.unmodifiable({
      ..._defaultValues,
      'background': 0xFF0A120E,
      'background-lift': 0xFF101A14,
      'surface': 0xFF142019,
      'surface-high': 0xFF1C2A22,
      'surface-soft': 0xFF273A2F,
      'accent': 0xFFCFE8D8,
      'accent-deep': 0xFF9DB8A7,
      'planned': 0xFF7DD3A7,
      'info': 0xFF7DD3A7,
    }),
  );

  static final sakura = ThemePalette._(
    Map.unmodifiable({
      ..._defaultValues,
      'background': 0xFF160D13,
      'background-lift': 0xFF21121B,
      'surface': 0xFF291722,
      'surface-high': 0xFF382131,
      'surface-soft': 0xFF4B2B40,
      'accent': 0xFFFFD7E8,
      'accent-deep': 0xFFD9A6BC,
      'planned': 0xFFF28AB2,
      'info': 0xFFF28AB2,
    }),
  );

  static final sunset = ThemePalette._(
    Map.unmodifiable({
      ..._defaultValues,
      'background': 0xFF17100E,
      'background-lift': 0xFF211612,
      'surface': 0xFF2A1B15,
      'surface-high': 0xFF3A251B,
      'surface-soft': 0xFF503326,
      'accent': 0xFFFFD7B5,
      'accent-deep': 0xFFD9A27D,
      'planned': 0xFFFF9A68,
      'info': 0xFFFF9A68,
    }),
  );

  static final nord = ThemePalette._(
    Map.unmodifiable({
      ..._defaultValues,
      'background': 0xFF101419,
      'background-lift': 0xFF171D24,
      'surface': 0xFF1C232B,
      'surface-high': 0xFF27313C,
      'surface-soft': 0xFF34414E,
      'accent': 0xFFD8DEE9,
      'accent-deep': 0xFFAAB6C5,
      'planned': 0xFF88C0D0,
      'completed': 0xFF81A1C1,
      'info': 0xFF88C0D0,
    }),
  );

  static final amber = ThemePalette._(
    Map.unmodifiable({
      ..._defaultValues,
      'background': 0xFF15110A,
      'background-lift': 0xFF1E180D,
      'surface': 0xFF261E11,
      'surface-high': 0xFF352A16,
      'surface-soft': 0xFF49391D,
      'accent': 0xFFFFE6A8,
      'accent-deep': 0xFFD7B96D,
      'planned': 0xFFE7B85C,
      'info': 0xFFE7B85C,
    }),
  );

  static final monochrome = ThemePalette._(
    Map.unmodifiable({
      ..._defaultValues,
      'background': 0xFF090A0B,
      'background-lift': 0xFF121416,
      'surface': 0xFF181A1D,
      'surface-high': 0xFF222529,
      'surface-soft': 0xFF30343A,
      'accent': 0xFFE2E5E9,
      'accent-deep': 0xFFAEB4BC,
      'planned': 0xFFB6C0CC,
      'watching': 0xFF91C6A5,
      'completed': 0xFF91ADD0,
      'info': 0xFFB6C0CC,
    }),
  );

  final Map<String, int> colors;

  /// Draft colors are allowed while editing; saving still validates the CSS.
  ThemePalette withColors(Map<String, int> changes) {
    if (changes.keys.any((token) => !tokens.contains(token)) ||
        changes.values.any((value) => value < 0 || value > 0xffffffff)) {
      throw const FormatException('Неизвестный цвет палитры.');
    }
    return ThemePalette._(Map.unmodifiable({...colors, ...changes}));
  }

  static String cssColor(int value) => _cssColor(value);

  static ThemePalette parseCss(String css) {
    const maxBytes = 64 * 1024;
    if (css.length > maxBytes || utf8.encode(css).length > maxBytes) {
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
    this.description = '',
    this.css,
    this.builtIn = true,
  });

  final String id;
  final String name;
  final ThemePalette palette;
  final String description;
  final String? css;
  final bool builtIn;

  static const graphite = AppThemeDefinition(
    id: 'graphite',
    name: 'графит',
    palette: ThemePalette.defaultPalette,
    description: 'нейтральная тёмная палитра',
  );

  static final violet = AppThemeDefinition(
    id: 'violet',
    name: 'аметист',
    palette: ThemePalette.violet,
    description: 'фиолетовые поверхности и мягкий акцент',
  );

  static final ocean = AppThemeDefinition(
    id: 'ocean',
    name: 'океан',
    palette: ThemePalette.ocean,
    description: 'холодные синие оттенки',
  );

  static final forest = AppThemeDefinition(
    id: 'forest',
    name: 'лес',
    palette: ThemePalette.forest,
    description: 'зелёная палитра лесной ночи',
  );

  static final sakura = AppThemeDefinition(
    id: 'sakura',
    name: 'сакура',
    palette: ThemePalette.sakura,
    description: 'тёплый розовый акцент',
  );

  static final sunset = AppThemeDefinition(
    id: 'sunset',
    name: 'закат',
    palette: ThemePalette.sunset,
    description: 'янтарный свет на тёплом фоне',
  );

  static final nord = AppThemeDefinition(
    id: 'nord',
    name: 'север',
    palette: ThemePalette.nord,
    description: 'приглушённые оттенки северного неба',
  );

  static final amber = AppThemeDefinition(
    id: 'amber',
    name: 'янтарь',
    palette: ThemePalette.amber,
    description: 'золотистые поверхности и акценты',
  );

  static final monochrome = AppThemeDefinition(
    id: 'monochrome',
    name: 'монохром',
    palette: ThemePalette.monochrome,
    description: 'сдержанная палитра без ярких цветов',
  );

  static final List<AppThemeDefinition> builtIns = List.unmodifiable([
    graphite,
    violet,
    ocean,
    forest,
    sakura,
    sunset,
    nord,
    amber,
    monochrome,
  ]);
}
