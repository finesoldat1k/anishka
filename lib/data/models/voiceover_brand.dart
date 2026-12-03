/// Stable studio identities shared by every video provider and player surface.
class VoiceoverBrand {
  const VoiceoverBrand(this.id, this.name, this.aliases);

  final String id;
  final String name;
  final List<String> aliases;

  String get assetPath => 'assets/voiceovers/$id.png';
}

abstract final class VoiceoverBrands {
  static const all = [
    VoiceoverBrand('anilibria', 'AniLibria', [
      'anilibria',
      'ani libria',
      'anilibria.tv',
      'anilibria.top',
      'aniliberty',
      'ani liberty',
      'aniliberty.top',
      'анилибрия',
      'анилиберти',
    ]),
    VoiceoverBrand('anidub', 'AniDub', [
      'anidub',
      'ani dub',
      'anidub.com',
      'anidub.tv',
      'анидуб',
    ]),
    VoiceoverBrand('animevost', 'AnimeVost', [
      'animevost',
      'anime vost',
      'animevost.org',
      'анимевост',
    ]),
    VoiceoverBrand('anistar', 'AniStar', [
      'anistar',
      'ani star',
      'anistar.org',
      'анистар',
    ]),
    VoiceoverBrand('animedia', 'AniMedia', [
      'animedia',
      'ani media',
      'animedia.online',
      'анимедиа',
    ]),
    VoiceoverBrand('anibaza', 'AniBaza', [
      'anibaza',
      'ani baza',
      'anibaza.ru',
      'анибаза',
    ]),
    VoiceoverBrand('dreamcast', 'Dream Cast', [
      'dreamcast',
      'dream cast',
      'dreamers cast',
      'dreamerscast',
      'dreamerscast.com',
      'дрим каст',
      'дримкаст',
    ]),
    VoiceoverBrand('shiza', 'SHIZA Project', [
      'shiza',
      'shiza project',
      'shiza-project.com',
      'шиза',
      'шиза проджект',
    ]),
    VoiceoverBrand('sameband', 'SameBand', [
      'sameband',
      'same band',
      'sameband.studio',
      'сеймбэнд',
    ]),
  ];

  static final _byAlias = {
    for (final brand in all)
      for (final alias in brand.aliases) normalize(alias): brand,
  };

  // These providers are also studios. Aggregators must never lend their brand
  // to an otherwise unknown voiceover supplied by another team.
  static const _studioProviders = {'anilibria', 'animevost', 'sameband'};

  static final _translationSuffix = RegExp(
    r'\s*[\[(](?:dub|rus|russian|russian dub|озвучка|русская озвучка|дубляж|субтитры|суб|сабы|sub|subs|subtitles)[\])]\s*$',
    caseSensitive: false,
  );

  static VoiceoverBrand? find(String title, {String? source}) {
    var name = title.trim();
    while (_translationSuffix.hasMatch(name)) {
      name = name.replaceFirst(_translationSuffix, '').trim();
    }
    final brand = _byAlias[normalize(name)];
    if (brand != null) return brand;
    final provider = normalize(source ?? '');
    return _studioProviders.contains(provider) ? _byAlias[provider] : null;
  }

  /// Case and punctuation do not give the same team different avatar colours.
  static String normalize(String value) => value.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]', unicode: true),
    '',
  );
}
