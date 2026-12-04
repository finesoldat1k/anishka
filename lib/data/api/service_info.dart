/// Common identity for providers shown in the service settings UI.
///
/// Metadata and source providers have different capabilities, but both expose
/// an id and a display name.
abstract interface class ServiceInfo {
  String get id;
  String get displayName;
}

/// Optional capability for providers with a dedicated, reliable health probe.
abstract interface class ServiceHealthCheck {
  Future<bool> checkHealth();
}
