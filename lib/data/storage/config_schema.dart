import 'package:anishka/config/image_proxy.dart';

const configFormat = 'anishka-config';
const configVersion = 2;

class ConfigField {
  const ConfigField(
    this.section,
    this.name,
    this.defaultValue,
    this.isValid, {
    this.required = true,
  });
  final String section;
  final String name;
  final Object? defaultValue;
  final bool Function(Object?) isValid;
  final bool required;
}

bool _view(Object? value) => const {'grid', 'list'}.contains(value);
bool _size(Object? value) =>
    const {'small', 'standard', 'large'}.contains(value);
bool _card(Object? value) =>
    const {'compact', 'standard', 'large'}.contains(value);
bool _density(Object? value) =>
    const {'compact', 'standard', 'comfortable'}.contains(value);
bool _theme(Object? value) =>
    value is String &&
    RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_-]{0,99}$').hasMatch(value);
bool _bool(Object? value) => value is bool;
bool _proxy(Object? value) =>
    value == null || ImageProxyConfig.proxies.any((proxy) => proxy.id == value);
const _videoSources = <String>[
  'anilibria',
  'yani',
  'kodik',
  'hdrezka',
  'animevost',
  'sameband',
  'anilibme',
  'sibnet',
];
bool _decoder(Object? value) =>
    const {'auto', 'safe', 'copy', 'software'}.contains(value);
bool _buffer(Object? value) =>
    const {'standard', 'increased', 'maximum'}.contains(value);
bool _quality(Object? value) =>
    const {'auto', 'q1080', 'q720', 'q480'}.contains(value);
bool _volume(Object? value) =>
    value is num && value.isFinite && value >= 0 && value <= 100;
bool _skip(Object? value) => value is int && value >= 1 && value <= 600;
bool _lead(Object? value) => value is int && (value == 0 || value == 120);
bool _audio(Object? value) =>
    const {'auto', 'russian', 'english', 'japanese'}.contains(value);
bool _voiceLanguage(Object? value) => value == 'russian' || value == 'japanese';
bool _subtitles(Object? value) =>
    const {'auto', 'off', 'russian', 'english', 'japanese'}.contains(value);
bool _ids(Object? value) =>
    value is List &&
    value.length <= 100 &&
    value.every((id) => id is String && id.isNotEmpty && id.length <= 100) &&
    value.toSet().length == value.length;

bool validSourceUsage(Object? value) =>
    value is Map &&
    value.length <= 100 &&
    value.entries.every(
      (entry) =>
          entry.key is String &&
          (entry.key as String).isNotEmpty &&
          (entry.key as String).length <= 100 &&
          entry.value is int &&
          (entry.value as int) >= 0 &&
          (entry.value as int) <= 1000000000,
    );

/// Legacy keys are used only by the preference adapter and one-time migration.
final configFields = <String, ConfigField>{
  'anishka.appearance.view.v1': const ConfigField(
    'appearance',
    'view',
    'grid',
    _view,
  ),
  'anishka.appearance.text.v1': const ConfigField(
    'appearance',
    'textSize',
    'standard',
    _size,
  ),
  'anishka.appearance.icons.v1': const ConfigField(
    'appearance',
    'iconSize',
    'standard',
    _size,
  ),
  'anishka.appearance.cards.v1': const ConfigField(
    'appearance',
    'cardSize',
    'standard',
    _card,
  ),
  'anishka.appearance.density.v1': const ConfigField(
    'appearance',
    'density',
    'standard',
    _density,
  ),
  'anishka.appearance.holiday.v1': const ConfigField(
    'appearance',
    'holidayDecorations',
    false,
    _bool,
    required: false,
  ),
  'anishka.appearance.theme.v1': const ConfigField(
    'appearance',
    'themeId',
    'graphite',
    _theme,
  ),
  'anishka.images.proxy.enabled.v1': const ConfigField(
    'images',
    'proxyEnabled',
    true,
    _bool,
  ),
  'anishka.images.proxy.preferred.v1': const ConfigField(
    'images',
    'preferredProxy',
    null,
    _proxy,
  ),
  'anishka.playback.decoder.v1': const ConfigField(
    'playback',
    'decoder',
    'auto',
    _decoder,
  ),
  'anishka.playback.buffer.v1': const ConfigField(
    'playback',
    'buffer',
    'standard',
    _buffer,
  ),
  'anishka.playback.quality.v1': const ConfigField(
    'playback',
    'quality',
    'auto',
    _quality,
  ),
  'anishka.playback.volume.v1': const ConfigField(
    'playback',
    'volume',
    100.0,
    _volume,
  ),
  'anishka.playback.skip.seconds.v1': const ConfigField(
    'playback',
    'skipSeconds',
    90,
    _skip,
  ),
  'anishka.playback.auto.next.episode.v1': const ConfigField(
    'playback',
    'autoNextEpisode',
    false,
    _bool,
  ),
  'anishka.playback.episode.action.lead.seconds.v1': const ConfigField(
    'playback',
    'episodeActionLeadSeconds',
    120,
    _lead,
  ),
  'anishka.playback.audio.language.v1': const ConfigField(
    'playback',
    'audioLanguage',
    'auto',
    _audio,
  ),
  'anishka.playback.voice.language.v1': const ConfigField(
    'playback',
    'voiceLanguage',
    'russian',
    _voiceLanguage,
    required: false,
  ),
  'anishka.playback.subtitles.v1': const ConfigField(
    'playback',
    'subtitles',
    'auto',
    _subtitles,
  ),
  'enabled_metadata_providers': const ConfigField(
    'sources',
    'metadataEnabled',
    ['shikimori'],
    _ids,
  ),
  'enabled_source_providers': const ConfigField(
    'sources',
    'videoEnabled',
    _videoSources,
    _ids,
  ),
  'anishka.sources.metadata.order.v1': const ConfigField(
    'sources',
    'metadataOrder',
    [],
    _ids,
  ),
  'anishka.sources.video.order.v1': const ConfigField(
    'sources',
    'videoOrder',
    [],
    _ids,
  ),
  'anishka.sources.video.usage.v1': const ConfigField(
    'sources',
    'videoUsage',
    <String, int>{},
    validSourceUsage,
    required: false,
  ),
};

Map<String, dynamic> normalizeConfigSettings(
  Object? raw, {
  bool strict = false,
  Set<String>? themeIds,
  List<String>? repairs,
}) {
  final source = raw is Map ? raw : const {};
  final result = <String, dynamic>{};
  for (final field in configFields.values) {
    final section = source[field.section];
    final present = section is Map && section.containsKey(field.name);
    final value = section is Map ? section[field.name] : null;
    final valid =
        (!present && !field.required) ||
        (present &&
            field.isValid(value) &&
            (field.name != 'themeId' ||
                themeIds == null ||
                themeIds.contains(value)));
    if (!valid) {
      if (strict) {
        throw FormatException(
          'Неверное или отсутствующее значение «${field.section}.${field.name}».',
        );
      }
      if (present || field.required) {
        repairs?.add('${field.section}.${field.name}');
      }
    }
    final normalizedValue = !present && !field.required
        ? field.defaultValue
        : valid
        ? value
        : field.defaultValue;
    (result.putIfAbsent(field.section, () => <String, dynamic>{})
        as Map)[field.name] = switch (field.name) {
      'metadataEnabled' ||
      'videoEnabled' ||
      'metadataOrder' ||
      'videoOrder' => field.defaultValue,
      _ => normalizedValue,
    };
  }
  return result;
}
