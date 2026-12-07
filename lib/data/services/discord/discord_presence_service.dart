import 'dart:async';

import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/services/discord/discord_rpc_client.dart';
import 'package:anishka/data/services/discord/discord_rpc_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DiscordPresenceStatus {
  unsupported,
  disabled,
  connecting,
  waiting,
  connected,
  error,
}

/// Owns the optional desktop IPC session, retry, coalescing and local preference.
/// Pages supply public presentation data; no account or OAuth token is needed.
class DiscordPresenceService extends ChangeNotifier {
  DiscordPresenceService(
    this._preferences, {
    bool? supported,
    DiscordRpcClient Function()? clientFactory,
    DateTime Function()? now,
    this.retryDelay = const Duration(seconds: 15),
    this.updateInterval = const Duration(seconds: 5),
    this.connectionTimeout = const Duration(seconds: 8),
  }) : supported = supported ?? discordRpcSupported,
       _clientFactory = clientFactory ?? createDiscordRpcClient,
       _now = now ?? DateTime.now {
    startedAt = _now();
    _enabled = _preferences.getBool(preferenceKey) ?? true;
    _status = !this.supported
        ? DiscordPresenceStatus.unsupported
        : _enabled
        ? DiscordPresenceStatus.waiting
        : DiscordPresenceStatus.disabled;
  }

  static const preferenceKey = 'anishka.discord.presence.enabled.v1';
  final SharedPreferences _preferences;
  final bool supported;
  final DiscordRpcClient Function() _clientFactory;
  final DateTime Function() _now;
  final Duration retryDelay;
  final Duration updateInterval;
  final Duration connectionTimeout;
  late final DateTime startedAt;
  late bool _enabled;
  late DiscordPresenceStatus _status;
  DiscordActivity _activity = DiscordActivity.catalog();
  DiscordActivity? _published;
  DiscordRpcClient? _client;
  StreamSubscription<DiscordRpcEvent>? _events;
  Timer? _retry;
  Timer? _update;
  DateTime? _lastUpdate;
  Future<void>? _publishing;
  Future<void> _cleanup = Future.value();
  bool _started = false;
  bool _disposed = false;
  bool _shuttingDown = false;

  bool get enabled => _enabled;
  DiscordPresenceStatus get status => _status;
  DiscordActivity get activity => _activity;
  bool get _active =>
      _started && _enabled && supported && !_disposed && !_shuttingDown;

  void start() {
    if (_started || _disposed || _shuttingDown) return;
    _started = true;
    if (_active) unawaited(_connect());
  }

  void setActivity(DiscordActivity activity) {
    if (_disposed || _shuttingDown || _activity == activity) return;
    _activity = activity;
    _scheduleUpdate();
  }

  Future<void> setEnabled(bool value) async {
    if (_disposed || _shuttingDown || _enabled == value) return;
    _enabled = value;
    if (value) {
      _setStatus(
        supported
            ? DiscordPresenceStatus.waiting
            : DiscordPresenceStatus.unsupported,
      );
      if (_active) unawaited(_connect());
    } else {
      _disconnect(clear: true);
      _setStatus(
        supported
            ? DiscordPresenceStatus.disabled
            : DiscordPresenceStatus.unsupported,
      );
    }
    try {
      final saved = await _preferences.setBool(preferenceKey, value);
      if (!saved) throw StateError('Could not save Discord preference.');
    } catch (_) {
      // Stop sharing if a preference cannot be saved reliably.
      if (!_disposed && _enabled) {
        _enabled = false;
        _disconnect(clear: true);
      }
      _setStatus(DiscordPresenceStatus.error);
    }
  }

  void _setStatus(DiscordPresenceStatus value) {
    if (_disposed || _status == value) return;
    _status = value;
    notifyListeners();
  }

  Future<void> _connect() async {
    if (!_active || _client != null) return;
    _retry?.cancel();
    await _cleanup;
    if (!_active || _client != null) return;
    final DiscordRpcClient client;
    try {
      client = _clientFactory();
    } catch (_) {
      _setStatus(DiscordPresenceStatus.error);
      _scheduleRetry();
      return;
    }
    _client = client;
    _setStatus(DiscordPresenceStatus.connecting);
    _events = client.events.listen(
      (event) {
        if (!identical(_client, client) || !_active) return;
        _disconnect();
        _setStatus(
          event == DiscordRpcEvent.error
              ? DiscordPresenceStatus.error
              : DiscordPresenceStatus.waiting,
        );
        _scheduleRetry();
      },
      onError: (Object _) {
        if (!identical(_client, client) || !_active) return;
        _disconnect();
        _setStatus(DiscordPresenceStatus.error);
        _scheduleRetry();
      },
    );
    try {
      await client.connect().timeout(connectionTimeout);
      if (!identical(_client, client) || !_active) return;
      _setStatus(DiscordPresenceStatus.connected);
      _scheduleUpdate();
    } catch (_) {
      if (!identical(_client, client) || !_active) return;
      _disconnect();
      _setStatus(DiscordPresenceStatus.waiting);
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    _retry?.cancel();
    if (_active) _retry = Timer(retryDelay, () => unawaited(_connect()));
  }

  void _scheduleUpdate() {
    _update?.cancel();
    _update = null;
    if (!_active ||
        _status != DiscordPresenceStatus.connected ||
        _client == null ||
        _publishing != null ||
        _published == _activity) {
      return;
    }
    final elapsed = _lastUpdate == null
        ? updateInterval
        : _now().difference(_lastUpdate!);
    final delay = updateInterval - elapsed;
    _update = Timer(delay.isNegative ? Duration.zero : delay, () {
      _publishing = _publish();
      unawaited(
        _publishing!.whenComplete(() {
          _publishing = null;
          _scheduleUpdate();
        }),
      );
    });
  }

  Future<void> _publish() async {
    final client = _client;
    if (client == null || !_active) return;
    final snapshot = _activity;
    try {
      await client
          .publish(snapshot, startedAt)
          .timeout(const Duration(seconds: 3));
      if (!identical(_client, client) || !_active) return;
      _published = snapshot;
      _lastUpdate = _now();
    } catch (_) {
      if (!identical(_client, client) || !_active) return;
      _disconnect();
      _setStatus(DiscordPresenceStatus.error);
      _scheduleRetry();
    }
  }

  void _disconnect({bool clear = false}) {
    _retry?.cancel();
    _update?.cancel();
    final client = _client;
    final subscription = _events;
    final publishing = _publishing;
    _client = null;
    _events = null;
    _published = null;
    _lastUpdate = null;
    if (client == null) return;
    _cleanup = _cleanup.then((_) async {
      try {
        await subscription?.cancel();
        await publishing;
        if (clear) await client.clear().timeout(const Duration(seconds: 1));
      } catch (_) {
        // Disconnecting Discord must not prevent closing the application.
      } finally {
        try {
          await client.close().timeout(const Duration(seconds: 1));
        } catch (_) {
          /* Optional integration. */
        }
      }
    });
  }

  Future<void> shutdown() async {
    if (!_shuttingDown) {
      _shuttingDown = true;
      _disconnect(clear: true);
    }
    await _cleanup;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(shutdown());
    super.dispose();
  }
}
