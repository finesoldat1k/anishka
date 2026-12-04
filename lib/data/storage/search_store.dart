import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/models/anime_card_adapter.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/utils/json_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owns bounded search history and visits, newest first in immutable snapshots.
///
/// Query identity ignores case. Visit identity includes its catalog/release
/// route, since different providers can use the same numeric ID.
class SearchStore extends ChangeNotifier {
  SearchStore(this._prefs) {
    _load();
  }

  static const _historyKey = 'anishka.search.history.v1';
  static const _visitedKey = 'anishka.search.visited.v1';
  static const _maxHistory = 20;
  static const _maxVisited = 20;

  final SharedPreferences _prefs;
  List<String> _history = const [];
  List<VisitedAnime> _visited = const [];

  /// Latest twenty distinct queries; reused until history changes.
  List<String> get history => _history;

  /// Latest twenty distinct routes; unrelated history edits preserve the snapshot.
  List<VisitedAnime> get visited => _visited;

  /// Restores valid unique records in their stored order without rewriting them.
  void _load() {
    _history = _readList<String>(
      _historyKey,
      limit: _maxHistory,
      decode: _nonEmptyText,
      identity: (query) => query.toLowerCase(),
    );
    _visited = _readList<VisitedAnime>(
      _visitedKey,
      limit: _maxVisited,
      decode: (value) =>
          value is Map ? VisitedAnime.fromJson(asMap(value)) : null,
      identity: (item) => item._identity,
    );
  }

  /// Shares tolerant JSON loading, deduplication, and limits for both collections.
  /// Invalid preference types, payloads, and records never become visible items.
  List<T> _readList<T>(
    String key, {
    required int limit,
    required T? Function(Object?) decode,
    required Object Function(T) identity,
  }) {
    final raw = _prefs.get(key);
    if (raw is! String || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final seen = <Object>{};
      final result = <T>[];
      for (final value in decoded) {
        final item = decode(value);
        if (item == null || !seen.add(identity(item))) continue;
        result.add(item);
        if (result.length == limit) break;
      }
      return List<T>.unmodifiable(result);
    } on FormatException {
      return const [];
    }
  }

  /// Moves a trimmed query to the front, preserving its latest spelling.
  /// Blank input and an unchanged first query do not write or notify.
  void addToHistory(String query) {
    final trimmed = _nonEmptyText(query);
    if (trimmed == null || (_history.isNotEmpty && _history.first == trimmed)) {
      return;
    }
    final identity = trimmed.toLowerCase();
    _history = List.unmodifiable([
      trimmed,
      ..._history
          .where((item) => item.toLowerCase() != identity)
          .take(_maxHistory - 1),
    ]);
    _persistHistory();
    notifyListeners();
  }

  /// Removes a query ignoring case and surrounding spaces; missing items are no-ops.
  void removeFromHistory(String query) {
    final identity = query.trim().toLowerCase();
    final remaining = _history
        .where((item) => item.toLowerCase() != identity)
        .toList();
    if (remaining.length == _history.length) return;
    _history = List.unmodifiable(remaining);
    _persistHistory();
    notifyListeners();
  }

  /// Records the latest metadata and time for one navigable catalog/release route.
  /// Invalid IDs or blank titles are ignored; unsupported model types are rejected.
  void addVisited(Object anime) {
    final adapter = AnimeCardAdapter(anime);
    final title = _nonEmptyText(adapter.displayTitle);
    if (adapter.id <= 0 || title == null) return;
    final item = VisitedAnime(
      id: adapter.id,
      title: title,
      posterUrl: adapter.posterUrl,
      year: adapter.year,
      score: _finiteDouble(adapter.score),
      episodeCount: adapter.episodeCount,
      isShikimori: anime is ShikimoriAnime || anime is ShikimoriAnimeDetails,
      visitedAt: DateTime.now(),
    );
    _visited = List.unmodifiable([
      item,
      ..._visited
          .where((previous) => previous._identity != item._identity)
          .take(_maxVisited - 1),
    ]);
    _persistVisited();
    notifyListeners();
  }

  /// Clears only queries, writing and notifying only when history was non-empty.
  void clearHistory() {
    if (_history.isEmpty) return;
    _history = const [];
    _persistHistory();
    notifyListeners();
  }

  /// Clears only visits, preserving the current query-history snapshot.
  void clearVisited() {
    if (_visited.isEmpty) return;
    _visited = const [];
    _persistVisited();
    notifyListeners();
  }

  /// Clears both collections with one notification and writes only changed lists.
  void clearAll() {
    if (_history.isEmpty && _visited.isEmpty) return;
    if (_history.isNotEmpty) {
      _history = const [];
      _persistHistory();
    }
    if (_visited.isNotEmpty) {
      _visited = const [];
      _persistVisited();
    }
    notifyListeners();
  }

  /// Schedules a write only after the history snapshot has actually changed.
  void _persistHistory() {
    unawaited(_prefs.setString(_historyKey, jsonEncode(_history)));
  }

  /// Stores the bounded visit snapshot using the existing preference format.
  void _persistVisited() {
    unawaited(
      _prefs.setString(
        _visitedKey,
        jsonEncode(_visited.map((v) => v.toJson()).toList()),
      ),
    );
  }
}

/// Immutable display and navigation data stored for one recent visit.
class VisitedAnime {
  const VisitedAnime({
    required this.id,
    required this.title,
    required this.posterUrl,
    this.year,
    this.score,
    this.episodeCount,
    this.isShikimori = false,
    required this.visitedAt,
  });

  final int id;
  final String title;
  final String? posterUrl;
  final int? year;
  final double? score;
  final int? episodeCount;
  final bool isShikimori;
  final DateTime visitedAt;

  /// Catalog and release IDs belong to separate navigation namespaces.
  (bool, int) get _identity => (isShikimori, id);

  /// Encodes the existing local-storage format, including navigation origin.
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'poster_url': posterUrl,
    'year': year,
    'score': score,
    'episode_count': episodeCount,
    'is_shikimori': isShikimori,
    'visited_at': visitedAt.toIso8601String(),
  };

  /// Restores a navigable record, dropping invalid identity or blank titles.
  /// Non-finite numeric metadata is discarded so later JSON saves remain valid.
  static VisitedAnime? fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final id = _finiteInt(rawId);
    final title = _nonEmptyText(json['title']);
    if (id == null ||
        id <= 0 ||
        title == null ||
        (rawId is num && rawId != id)) {
      return null;
    }
    return VisitedAnime(
      id: id,
      title: title,
      posterUrl: asString(json['poster_url']),
      year: _finiteInt(json['year']),
      score: _finiteDouble(json['score']),
      episodeCount: _finiteInt(json['episode_count']),
      isShikimori: asBool(json['is_shikimori']),
      visitedAt: asDate(json['visited_at']) ?? DateTime.now(),
    );
  }
}

String? _nonEmptyText(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

/// Avoids calling toInt on non-finite values from malformed numeric JSON.
int? _finiteInt(Object? value) =>
    value is num && !value.isFinite ? null : asInt(value);

/// Rejects NaN and infinities, which cannot be persisted as JSON numbers.
double? _finiteDouble(Object? value) {
  final number = asDouble(value);
  return number != null && number.isFinite ? number : null;
}
