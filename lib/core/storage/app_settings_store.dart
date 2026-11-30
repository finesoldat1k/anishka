import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/image_proxy.dart';

enum AnimeViewMode { grid, list }

enum AppTextSize {
  small('мелкий', 0.9),
  standard('обычный', 1),
  large('крупный', 1.15);

  const AppTextSize(this.label, this.scale);
  final String label;
  final double scale;
}

/// Device preferences, loaded before the first frame and shared by all pages.
class AppSettingsStore extends ChangeNotifier {
  AppSettingsStore(this._prefs) {
    _viewMode = AnimeViewMode.values.firstWhere(
      (value) => value.name == _prefs.getString(_viewKey),
      orElse: () => AnimeViewMode.grid,
    );
    _textSize = AppTextSize.values.firstWhere(
      (value) => value.name == _prefs.getString(_textKey),
      orElse: () => AppTextSize.standard,
    );
    _proxyEnabled = _prefs.getBool(_proxyKey) ?? true;
    final savedProxy = _prefs.getString(_preferredProxyKey);
    _preferredProxy = ImageProxyConfig.proxies
        .where((proxy) => proxy.id == savedProxy)
        .firstOrNull
        ?.id;
    _applyProxy();
  }

  static const _viewKey = 'anishka.appearance.view.v1';
  static const _textKey = 'anishka.appearance.text.v1';
  static const _proxyKey = 'anishka.images.proxy.enabled.v1';
  static const _preferredProxyKey = 'anishka.images.proxy.preferred.v1';

  final SharedPreferences _prefs;
  late AnimeViewMode _viewMode;
  late AppTextSize _textSize;
  late bool _proxyEnabled;
  String? _preferredProxy;

  AnimeViewMode get viewMode => _viewMode;
  AppTextSize get textSize => _textSize;
  bool get proxyEnabled => _proxyEnabled;
  String? get preferredProxy => _preferredProxy;

  void setViewMode(AnimeViewMode value) {
    if (_viewMode == value) return;
    _viewMode = value;
    unawaited(_prefs.setString(_viewKey, value.name));
    notifyListeners();
  }

  void setTextSize(AppTextSize value) {
    if (_textSize == value) return;
    _textSize = value;
    unawaited(_prefs.setString(_textKey, value.name));
    notifyListeners();
  }

  void setProxyEnabled(bool value) {
    if (_proxyEnabled == value) return;
    _proxyEnabled = value;
    _applyProxy();
    unawaited(_prefs.setBool(_proxyKey, value));
    notifyListeners();
  }

  void setPreferredProxy(String? value) {
    if (value != null &&
        !ImageProxyConfig.proxies.any((proxy) => proxy.id == value)) {
      return;
    }
    if (_preferredProxy == value) return;
    _preferredProxy = value;
    _applyProxy();
    unawaited(
      value == null
          ? _prefs.remove(_preferredProxyKey)
          : _prefs.setString(_preferredProxyKey, value),
    );
    notifyListeners();
  }

  void _applyProxy() {
    ImageProxyConfig.enabled = _proxyEnabled;
    ImageProxyConfig.preferredProxy = ImageProxyConfig.proxies
        .where((proxy) => proxy.id == _preferredProxy)
        .firstOrNull;
  }
}
