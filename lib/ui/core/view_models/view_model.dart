import 'package:flutter/foundation.dart';

/// Lifecycle and request ownership shared by screen view models.
///
/// A newer request (or disposal) invalidates every older asynchronous result.
abstract class ViewModel extends ChangeNotifier {
  bool _disposed = false;
  int _requestGeneration = 0;
  String? _notice;

  @protected
  bool get isDisposed => _disposed;

  @protected
  int get requestGeneration => _requestGeneration;

  @protected
  int beginRequest() => ++_requestGeneration;

  @protected
  bool isCurrentRequest(int generation) =>
      !_disposed && generation == _requestGeneration;

  @protected
  void notifyChanges() {
    if (!_disposed) notifyListeners();
  }

  @protected
  void publishNotice(String message) {
    if (_disposed) return;
    _notice = message;
    notifyListeners();
  }

  /// Consumed by the view, which owns presentation of transient messages.
  String? takeNotice() {
    final message = _notice;
    _notice = null;
    return message;
  }

  @override
  void dispose() {
    _disposed = true;
    _requestGeneration++;
    super.dispose();
  }
}
