import 'package:anishka/config/discord_messages.dart';
import 'package:flutter/foundation.dart';

enum DiscordAnimeAction { details, voices, episodes, related }

/// Public activity data. Stream URLs, search queries and local paths never enter
/// this model; elapsed time belongs to the application session, not a page.
@immutable
class DiscordActivity {
  const DiscordActivity({
    required this.details,
    required this.state,
    this.posterUrl,
    this.watching = false,
  });

  factory DiscordActivity.anime({
    required String title,
    DiscordAnimeAction action = DiscordAnimeAction.details,
    String? posterUrl,
  }) => DiscordActivity._fromTemplate(
    switch (action) {
      DiscordAnimeAction.details => DiscordMessages.anime,
      DiscordAnimeAction.voices => DiscordMessages.voices,
      DiscordAnimeAction.episodes => DiscordMessages.episodes,
      DiscordAnimeAction.related => DiscordMessages.related,
    },
    values: {'title': _title(title)},
    posterUrl: posterUrl,
  );

  factory DiscordActivity.catalog() =>
      DiscordActivity._fromTemplate(DiscordMessages.catalog);

  factory DiscordActivity.library(String list) => DiscordActivity._fromTemplate(
    DiscordMessages.library,
    values: {'list': list},
  );

  factory DiscordActivity.settings(String section) =>
      DiscordActivity._fromTemplate(
        DiscordMessages.settings,
        values: {'section': section},
      );

  factory DiscordActivity.playback({
    required String title,
    int? episode,
    String? voice,
    String? posterUrl,
    bool paused = false,
    bool buffering = false,
    bool completed = false,
    bool embed = false,
  }) => DiscordActivity._fromTemplate(
    DiscordMessages.playback,
    watching: true,
    values: {
      'title': _title(title),
      'playback': [
        if (episode != null && episode > 0)
          DiscordMessages.format(DiscordMessages.episode, {'episode': episode}),
        if (embed)
          DiscordMessages.embed
        else if (completed)
          DiscordMessages.completed
        else if (paused)
          DiscordMessages.paused
        else if (buffering)
          DiscordMessages.buffering
        else
          DiscordMessages.playing,
        if (voice != null && text(voice).isNotEmpty)
          DiscordMessages.format(DiscordMessages.voice, {'voice': voice}),
      ].join(DiscordMessages.separator),
    },
    posterUrl: posterUrl,
  );

  factory DiscordActivity.forRoute(Uri uri) {
    final path = uri.path;
    if (path == '/') return DiscordActivity.catalog();
    if (path == '/welcome') {
      return DiscordActivity._fromTemplate(DiscordMessages.welcome);
    }
    if (path == '/search') {
      return DiscordActivity._fromTemplate(DiscordMessages.search);
    }
    if (path == '/ongoing') {
      return DiscordActivity._fromTemplate(DiscordMessages.ongoing);
    }
    if (path == '/settings') {
      return DiscordActivity.settings(DiscordMessages.settingsSection);
    }
    if (path.startsWith('/watch/')) {
      return DiscordActivity._fromTemplate(
        DiscordMessages.openingPlayer,
        watching: true,
      );
    }
    if (path.endsWith('/episodes')) {
      return DiscordActivity.anime(
        title: '',
        action: DiscordAnimeAction.episodes,
      );
    }
    if (path.endsWith('/voices')) {
      return DiscordActivity.anime(
        title: '',
        action: DiscordAnimeAction.voices,
      );
    }
    if (path.endsWith('/related')) {
      return DiscordActivity.anime(
        title: '',
        action: DiscordAnimeAction.related,
      );
    }
    if (path.startsWith('/anime/shikimori/')) {
      return DiscordActivity.anime(title: '');
    }
    return DiscordActivity._fromTemplate(DiscordMessages.idle);
  }

  factory DiscordActivity._fromTemplate(
    DiscordActivityTemplate template, {
    Map<String, Object> values = const {},
    String? posterUrl,
    bool watching = false,
  }) => DiscordActivity(
    details: text(DiscordMessages.format(template.details, values)),
    state: text(DiscordMessages.format(template.state, values)),
    posterUrl: posterUrl,
    watching: watching,
  );

  static String _title(String value) =>
      text(value).isEmpty ? DiscordMessages.unknownTitle : value;

  final String details;
  final String state;
  final String? posterUrl;
  final bool watching;

  /// Keep the lowercase app style and strip controls. Discord's Dart client
  /// counts UTF-16 units for button labels; never leave half a surrogate pair
  /// when fitting text into the limits (128, or 32 for buttons).
  static String text(String value, {int maxLength = 128}) {
    assert(maxLength > 0);
    final clean = value
        .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
    if (clean.length <= maxLength) return clean;
    var end = maxLength - 1;
    if (end > 0) {
      final last = clean.codeUnitAt(end - 1);
      if (last >= 0xd800 && last <= 0xdbff) end--;
    }
    return '${clean.substring(0, end)}…';
  }

  String? get imageUrl {
    final uri = Uri.tryParse(posterUrl ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri.toString();
  }

  @override
  bool operator ==(Object other) =>
      other is DiscordActivity &&
      details == other.details &&
      state == other.state &&
      posterUrl == other.posterUrl &&
      watching == other.watching;

  @override
  int get hashCode => Object.hash(details, state, posterUrl, watching);
}
