import 'package:flutter/foundation.dart';

/// Source-library preferences needed when choosing a translation.
abstract interface class SourcePreferences implements Listenable {
  /// Changes when the providers themselves change, independent of usage order.
  int get sourceRevision;

  /// Registered sources ordered by usage, with provider order as a tie-breaker.
  List<String> get preferredSourceOrder;

  /// Records a choice of a registered source without excluding other sources.
  Future<void> recordSourceSelection(String id);
}
