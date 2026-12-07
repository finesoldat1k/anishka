import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers completion on this installation, independently of imported configs.
class OnboardingStore extends ChangeNotifier {
  OnboardingStore(this._preferences)
    : _completed = _preferences.getBool(completedKey) ?? false;

  static const completedKey = 'anishka.onboarding.completed.v1';
  final SharedPreferences _preferences;
  bool _completed;
  bool _disposed = false;
  Future<void>? _pending;

  bool get completed => _completed;

  /// Marks setup complete only after the preference has been saved successfully.
  /// Concurrent calls share the write; a failed write can be retried.
  Future<void> complete() {
    if (_completed) return Future.value();
    return _pending ??= _save();
  }

  Future<void> _save() async {
    try {
      if (!await _preferences.setBool(completedKey, true)) {
        throw StateError('Не удалось сохранить завершение настройки.');
      }
      _completed = true;
      if (!_disposed) notifyListeners();
    } finally {
      _pending = null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
