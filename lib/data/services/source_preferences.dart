import 'package:flutter/foundation.dart';

/// Source-library preferences needed when choosing a translation.
abstract interface class SourcePreferences implements Listenable {
  /// Registered sources ordered by usage, with provider order as a tie-breaker.
  List<String> get preferredSourceOrder;

  /// Records a choice of a registered source without excluding other sources.
  Future<void> recordSourceSelection(String id);
}
