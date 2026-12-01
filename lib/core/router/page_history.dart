/// One visited page: its location plus the extra object it was opened with.
class PageHistoryEntry {
  const PageHistoryEntry(this.location, [this.extra]);

  final String location;
  final Object? extra;

  /// The same page: same location and the very same extra instance.
  bool samePage(PageHistoryEntry other) =>
      location == other.location && identical(extra, other.extra);
}

/// In-memory back/forward stack of at most [maxEntries] pages, the current
/// one included. Never survives an app restart.
class PageHistory {
  static const maxEntries = 4;

  final List<PageHistoryEntry> _entries = [];
  int _index = 0;
  int _stackDepth = 0;

  int get length => _entries.length;
  int get index => _index;
  bool get canGoBack => _index > 0;
  bool get canGoForward => _index < _entries.length - 1;
  PageHistoryEntry? get current => _entries.isEmpty ? null : _entries[_index];
  PageHistoryEntry? get back => canGoBack ? _entries[_index - 1] : null;
  PageHistoryEntry? get forward => canGoForward ? _entries[_index + 1] : null;

  /// Record the page the router just settled on.
  ///
  /// [stackDepth] is the router's page stack length: it grows by one on a
  /// push and shrinks by one on a pop, which tells the two apart. A pop past
  /// the buffer restarts history from the opened page; a push after going
  /// back drops the forward branch.
  void record(PageHistoryEntry entry, {required int stackDepth}) {
    final delta = stackDepth - _stackDepth;
    _stackDepth = stackDepth;

    if (_entries.isNotEmpty && entry.samePage(_entries[_index])) return;

    final found = _entries.indexWhere(entry.samePage);
    // A push reusing the next entry is a forward step; every other reuse is
    // a pop or a go that lands on an already visited page.
    final forwardStep = delta > 0 && found == _index + 1;
    if (found >= 0 && (delta <= 0 || forwardStep)) {
      _index = found;
      return;
    }

    if (delta < 0) {
      _entries.clear();
      _index = 0;
    } else if (_index + 1 < _entries.length) {
      _entries.removeRange(_index + 1, _entries.length);
    }
    _entries.add(entry);
    if (_entries.length > maxEntries) _entries.removeAt(0);
    _index = _entries.length - 1;
  }
}
