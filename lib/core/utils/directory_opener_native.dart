import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a folder using the operating system's selected file manager.
Future<bool> openAppDirectory(String path) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return await const MethodChannel('anishka/directories')
            .invokeMethod<bool>('openDirectory', {'path': path}) ??
        false;
  }
  return launchUrl(
    Uri.directory(
      path,
      windows: defaultTargetPlatform == TargetPlatform.windows,
    ),
    mode: LaunchMode.externalApplication,
  );
}
