import 'dart:convert';

import 'package:anishka/utils/json_utils.dart';
import 'package:crypto/crypto.dart';

/// ABI understood by the external source-module bridge.
const sourceModuleAbi = 1;

enum SourceModuleTrust { bundled, allowed, denied, undecided }

/// A bundled or user-installed JavaScript source package.
///
/// The script is deliberately plain JavaScript. It is evaluated as a regular
/// script inside the restricted runtime and must assign `module.exports` (or
/// `globalThis.anishkaSource`) to an object containing source operations.
class SourceModule {
  SourceModule({
    required this.id,
    required this.displayName,
    required this.version,
    required List<String> hosts,
    required this.script,
    this.homepage,
    this.description,
    this.abi = sourceModuleAbi,
  }) : hosts = List.unmodifiable(
         hosts.map(
           (host) => host.trim().toLowerCase().replaceFirst(RegExp(r'\.$'), ''),
         ),
       ) {
    _validate();
  }

  factory SourceModule.fromJson(Object? value) {
    final json = asMap(value);
    if (json.isEmpty) {
      throw const FormatException(
        'манифест js-источника должен быть объектом.',
      );
    }
    return SourceModule(
      abi: asInt(json['abi']) ?? 0,
      id: asString(json['id']) ?? '',
      displayName: asString(json['displayName'] ?? json['name']) ?? '',
      version: asString(json['version']) ?? '1',
      hosts: asStringList(json['hosts'] ?? json['allowedHosts']),
      script: json['script'] is String ? json['script'] as String : '',
      homepage: asString(json['homepage']),
      description: asString(json['description']),
    );
  }

  final int abi;
  final String id;
  final String displayName;
  final String version;
  final List<String> hosts;
  final String script;
  final String? homepage;
  final String? description;

  /// Trust is tied to the exact code and its network policy, not just `id`.
  late final String fingerprint = sha256
      .convert(utf8.encode(jsonEncode(_canonicalFields)))
      .toString();

  Map<String, dynamic> toJson() => {
    'abi': abi,
    'id': id,
    'displayName': displayName,
    'version': version,
    'hosts': hosts,
    'script': script,
    if (homepage != null) 'homepage': homepage,
    if (description != null) 'description': description,
  };

  Map<String, dynamic> get _canonicalFields => {
    'abi': abi,
    'id': id,
    'displayName': displayName,
    'version': version,
    'hosts': [...hosts]..sort(),
    'script': script,
  };

  void _validate() {
    if (abi != sourceModuleAbi) {
      throw FormatException('abi js-источника $abi не поддерживается.');
    }
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$').hasMatch(id)) {
      throw const FormatException('id js-источника имеет неверный формат.');
    }
    if (displayName.trim().isEmpty || displayName.length > 120) {
      throw const FormatException(
        'название js-источника имеет неверный размер.',
      );
    }
    if (version.trim().isEmpty || version.length > 64) {
      throw const FormatException('версия js-источника имеет неверный размер.');
    }
    if (hosts.isEmpty || hosts.length > 32) {
      throw const FormatException('js-источник должен объявить 1–32 хоста.');
    }
    final normalizedHosts = <String>[];
    for (final raw in hosts) {
      final host = raw.trim().toLowerCase().replaceFirst(RegExp(r'\.$'), '');
      if (host.isEmpty ||
          host.length > 253 ||
          host.contains('/') ||
          host.contains(':') ||
          host.contains('*') ||
          host.contains(' ') ||
          Uri.tryParse('https://$host')?.host != host) {
        throw FormatException('недопустимый https-хост js-источника: $raw');
      }
      normalizedHosts.add(host);
    }
    if (normalizedHosts.toSet().length != normalizedHosts.length) {
      throw const FormatException('список https-хостов содержит дубликаты.');
    }
    if (script.trim().isEmpty || utf8.encode(script).length > 256 * 1024) {
      throw const FormatException(
        'скрипт js-источника должен быть размером 1–256 кб.',
      );
    }
    final site = homepage?.trim();
    if (site != null && site.isNotEmpty) {
      final uri = Uri.tryParse(site);
      if (site.length > 512 ||
          uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw const FormatException(
          'сайт js-источника должен быть https-ссылкой.',
        );
      }
    }
    if ((description?.length ?? 0) > 240) {
      throw const FormatException('описание js-источника слишком длинное.');
    }

    // This is only an installation-time diagnostic. The important protection
    // is that execution never enters JavaScript module mode and no module
    // loader/fetch binding is installed in the runtime.
    if (RegExp(r'\b(?:import|export)\s').hasMatch(script)) {
      throw const FormatException(
        'js-источники не могут содержать import или export.',
      );
    }
  }
}

class SourceModuleTrustDecision {
  const SourceModuleTrustDecision({
    required this.fingerprint,
    required this.allowed,
  });

  final String fingerprint;
  final bool allowed;

  factory SourceModuleTrustDecision.fromJson(Object? value) {
    final json = asMap(value);
    final fingerprint = asString(json['fingerprint']) ?? '';
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(fingerprint) ||
        json['allowed'] is! bool) {
      throw const FormatException('решение о доверии js-источнику повреждено.');
    }
    return SourceModuleTrustDecision(
      fingerprint: fingerprint,
      allowed: json['allowed'] as bool,
    );
  }

  Map<String, dynamic> toJson() => {
    'fingerprint': fingerprint,
    'allowed': allowed,
  };
}
