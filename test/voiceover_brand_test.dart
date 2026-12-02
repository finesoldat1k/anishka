import 'dart:ui' as ui;

import 'package:anishka/core/models/voiceover_brand.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every studio alias resolves to one bundled identity', () {
    final aliases = <String, String>{};
    expect(
      VoiceoverBrands.all.map((brand) => brand.id).toSet().length,
      VoiceoverBrands.all.length,
    );
    for (final brand in VoiceoverBrands.all) {
      for (final alias in brand.aliases) {
        final normalized = VoiceoverBrands.normalize(alias);
        expect(aliases[normalized], anyOf(isNull, brand.id));
        aliases[normalized] = brand.id;
        expect(
          VoiceoverBrands.find(alias.toUpperCase())?.assetPath,
          brand.assetPath,
        );
      }
    }
  });

  test('punctuation and translation tags do not change a known studio', () {
    for (final title in [
      '  ANI DUB  ',
      'Ani-Dub',
      'AniDub (dub)',
      'AniDub [RUS]',
      'AniDub (русская озвучка) [subtitles]',
      'АниДуб',
    ]) {
      expect(VoiceoverBrands.find(title)?.id, 'anidub', reason: title);
    }
    expect(VoiceoverBrands.find('AniLiberty (озвучка)')?.id, 'anilibria');
  });

  test('short brand names never match unrelated teams or collaborations', () {
    for (final title in [
      'Not AniDub',
      'AniDubber',
      'AniDub & SHIZA Project',
      'Dream Cast + AniStar',
      'новая студия',
      '',
      '!!!',
    ]) {
      expect(VoiceoverBrands.find(title), isNull, reason: title);
    }
  });

  test('an aggregator never supplies the studio logo for an unknown team', () {
    for (final source in ['kodik', 'yani', 'hdrezka', 'anilibme', 'sibnet']) {
      expect(VoiceoverBrands.find('новая студия', source: source), isNull);
      expect(VoiceoverBrands.find('AniDub', source: source)?.id, 'anidub');
    }
    expect(
      VoiceoverBrands.find('название аниме', source: 'SameBand')?.id,
      'sameband',
    );
  });

  test(
    'every bundled logo decodes as a square PNG without network access',
    () async {
      for (final brand in VoiceoverBrands.all) {
        final bytes = await rootBundle.load(brand.assetPath);
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        final frame = await codec.getNextFrame();
        expect(frame.image.width, 128, reason: brand.id);
        expect(frame.image.height, 128, reason: brand.id);
        frame.image.dispose();
        codec.dispose();
      }
    },
  );
}
