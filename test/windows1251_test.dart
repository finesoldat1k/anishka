import 'package:anishka/utils/windows1251.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('encodes and decodes Cyrillic Windows-1251 text', () {
    const codec = Windows1251Codec();
    final encoded = codec.encode('Привет, мир!');

    expect(encoded, [
      0xCF,
      0xF0,
      0xE8,
      0xE2,
      0xE5,
      0xF2,
      0x2C,
      0x20,
      0xEC,
      0xE8,
      0xF0,
      0x21,
    ]);
    expect(codec.decode(encoded), 'Привет, мир!');
  });

  test('replaces invalid characters when requested', () {
    expect(const Windows1251Codec(allowInvalid: true).decode([0x98]), '?');
    expect(const Windows1251Codec(allowInvalid: true).encode('🙂'), [0x3F]);
  });
}
