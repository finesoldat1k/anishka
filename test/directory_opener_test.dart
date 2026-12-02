import 'package:anishka/core/utils/directory_opener.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const desktop = MethodChannel('plugins.flutter.io/url_launcher');
  const android = MethodChannel('anishka/directories');

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(desktop, null);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(android, null);
  });

  for (final platform in [TargetPlatform.linux, TargetPlatform.windows]) {
    test(
      '$platform opens an encoded folder URI with the system handler',
      () async {
        debugDefaultTargetPlatformOverride = platform;
        MethodCall? launched;
        binding.defaultBinaryMessenger.setMockMethodCallHandler(desktop, (
          call,
        ) async {
          launched = call;
          return true;
        });
        final windows = platform == TargetPlatform.windows;
        final path = windows ? r'C:\Users\имя\темы #1' : '/home/имя/темы #1';
        expect(await openAppDirectory(path), isTrue);
        expect(launched!.method, 'launch');
        final arguments = launched!.arguments as Map;
        final uri = Uri.parse(arguments['url'] as String);
        expect(uri.scheme, 'file');
        expect(uri.fragment, isEmpty);
        expect(
          uri.toFilePath(windows: windows),
          '$path${windows ? '\\' : '/'}',
        );
        expect(arguments['useWebView'], isFalse);
        expect(arguments['useSafariVC'], isFalse);
      },
    );
  }

  test(
    'Android opens private app folders through the documents bridge',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      MethodCall? launched;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(android, (
        call,
      ) async {
        launched = call;
        return true;
      });
      const path = '/data/user/0/com.finesoldatik.anishka/files/themes';
      expect(await openAppDirectory(path), isTrue);
      expect(launched!.method, 'openDirectory');
      expect(launched!.arguments, {'path': path});
    },
  );

  test('Android reports when no folder handler is available', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      android,
      (_) async => false,
    );
    expect(await openAppDirectory('/app/files'), isFalse);
  });
}
