import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Iterable<File> dartFiles(String directory) =>
    Directory(directory)
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));

Iterable<String> dependencies(File file) =>
    RegExp(r'''(?:import|export)\s+['"]([^'"]+)['"]''')
        .allMatches(file.readAsStringSync())
        .map((match) => match[1]!);

void main() {
  test('data layer does not depend on app composition or presentation', () {
    final violations = [
      for (final file in dartFiles('lib/data'))
        for (final uri in dependencies(file))
          if (uri.startsWith('package:anishka/ui/') ||
              uri.startsWith('package:anishka/app/'))
            '${file.path}: $uri',
    ];
    expect(violations, isEmpty);
  });

  test('shared UI does not depend on screens or app composition', () {
    final violations = [
      for (final file in dartFiles('lib/ui/core'))
        for (final uri in dependencies(file))
          if (uri.startsWith('package:anishka/app/') ||
              (uri.startsWith('package:anishka/ui/') &&
                  !uri.startsWith('package:anishka/ui/core/')))
            '${file.path}: $uri',
    ];
    expect(violations, isEmpty);
  });

  test('feature UI does not depend on another feature UI', () {
    final violations = <String>[];
    for (final file in dartFiles('lib/ui')) {
      final parts = file.path.split('/');
      final uiIndex = parts.lastIndexOf('ui');
      if (uiIndex < 0 || uiIndex + 1 >= parts.length) continue;
      final feature = parts[uiIndex + 1];
      if (feature == 'core') continue;
      for (final uri in dependencies(file)) {
        final match = RegExp(r'package:anishka/ui/([^/]+)/').firstMatch(uri);
        if (match != null &&
            match.group(1) != feature &&
            match.group(1) != 'core') {
          violations.add('${file.path}: $uri');
        }
      }
    }
    expect(violations, isEmpty);
  });

  test('view models do not import widgets, navigation or network clients', () {
    final violations = [
      for (final file in dartFiles(
        'lib/ui',
      ).where((file) => file.path.contains('/view_models/')))
        for (final uri in dependencies(file))
          if (uri.contains('/widgets/') ||
              uri.startsWith('package:material_ui/') ||
              uri.startsWith('package:flutter/widgets') ||
              uri.startsWith('package:flutter/material') ||
              uri.startsWith('package:go_router/') ||
              uri.startsWith('package:provider/') ||
              uri.startsWith('package:dio/') ||
              uri.startsWith('package:file_picker/'))
            '${file.path}: $uri',
    ];
    expect(violations, isEmpty);
  });

  test('all local imports resolve and use the canonical package path', () {
    final violations = <String>[];
    for (final file in dartFiles('lib')) {
      for (final uri in dependencies(file)) {
        if (!uri.contains(':')) {
          violations.add('${file.path}: relative import $uri');
        }
        if (uri.startsWith('package:anishka/')) {
          final target = File(
            'lib/${uri.substring('package:anishka/'.length)}',
          );
          if (!target.existsSync()) {
            violations.add('${file.path}: missing $uri');
          }
        }
      }
    }
    expect(violations, isEmpty);
  });
}
