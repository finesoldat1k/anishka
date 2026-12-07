import 'package:anishka/config/discord_messages.dart';
import 'package:anishka/data/models/discord_activity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all routes use lowercase public messages without URL parameters', () {
    for (final path in [
      '/',
      '/welcome',
      '/search',
      '/ongoing',
      '/settings',
      '/anime/shikimori/52991',
      '/anime/shikimori/52991/voices',
      '/anime/shikimori/52991/voices/studio/episodes',
      '/anime/shikimori/52991/related',
      '/watch/123/2',
      '/unknown',
    ]) {
      final activity = DiscordActivity.forRoute(
        Uri.parse('$path?q=private-query&token=secret#local-path'),
      );
      for (final text in [activity.details, activity.state]) {
        expect(text, text.toLowerCase(), reason: path);
        expect(text.runes.length, inInclusiveRange(2, 128), reason: path);
        expect(text, isNot(contains('private-query')));
        expect(text, isNot(contains('secret')));
        expect(text, isNot(contains('local-path')));
        expect(text, isNot(matches(RegExp(r'\{[a-z]+\}'))), reason: path);
      }
    }
  });

  test(
    'anime actions share title formatting and retain their distinct mood',
    () {
      final actions = DiscordAnimeAction.values.map(
        (action) => DiscordActivity.anime(
          title: '  Провожающая\nФРИРЕН  ',
          action: action,
          posterUrl: 'https://example.com/frieren.png',
        ),
      );
      expect(actions.map((activity) => activity.details).toSet(), hasLength(4));
      for (final activity in actions) {
        expect(activity.state, 'провожающая фрирен');
        expect(activity.imageUrl, 'https://example.com/frieren.png');
        expect(activity.watching, isFalse);
      }
      expect(DiscordActivity.library('В ПЛАНАХ').state, contains('в планах'));
      expect(DiscordActivity.settings('Темы').state, contains('темы'));
      expect(DiscordActivity.anime(title: '\n\x00').state, isNot(isEmpty));
    },
  );

  test('templates replace once and leave braces inside titles intact', () {
    expect(
      DiscordMessages.format('{title} / {episode} / {title}', {
        'title': 'аниме {episode}',
        'episode': 7,
      }),
      'аниме {episode} / 7 / аниме {episode}',
    );
  });

  test('long translations cannot hide the player state or break Unicode', () {
    final activity = DiscordActivity.playback(
      title: List.filled(140, '猫').join(),
      episode: 12,
      voice: List.filled(150, '🌸').join(),
      paused: true,
      buffering: true,
    );
    expect(activity.details.runes.length, 128);
    expect(activity.state.length, lessThanOrEqualTo(128));
    final pause = DiscordActivity.text(DiscordMessages.paused);
    expect(activity.state, contains('12'));
    expect(activity.state, contains(pause));
    expect(
      activity.state.indexOf(pause),
      lessThan(activity.state.indexOf('🌸')),
    );
    expect(activity.state.endsWith('…'), isTrue);
    expect(activity.state, isNot(contains('\ufffd')));
    final button = DiscordActivity.text(
      List.filled(40, '🌸').join(),
      maxLength: 32,
    );
    expect(button.length, lessThanOrEqualTo(32));
    expect(button.runes.last, '…'.runes.single);
    expect(
      button.runes.any((rune) => rune >= 0xd800 && rune <= 0xdfff),
      isFalse,
    );
    expect(DiscordActivity.text('AB', maxLength: 1), '…');
  });

  test('completion wins over pause; embed does not invent playback state', () {
    expect(
      DiscordActivity.playback(
        title: 'Фрирен',
        completed: true,
        paused: true,
        buffering: true,
      ).state,
      DiscordActivity.text(DiscordMessages.completed),
    );
    expect(
      DiscordActivity.playback(
        title: 'Фрирен',
        embed: true,
        paused: true,
        buffering: true,
      ).state,
      DiscordActivity.text(DiscordMessages.embed),
    );
    expect(
      DiscordActivity.playback(title: '', episode: 0, voice: '\t  ').state,
      DiscordActivity.text(DiscordMessages.playing),
    );
  });
}
