import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/source_module_http_test.dart' as http;
import '../test/source_module_playback_test.dart' as playback;
import '../test/source_module_runtime_test.dart' as runtime;
import '../test/source_package_test.dart' as packages;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('Android QuickJS', runtime.main);
  group('Android HTTP policy', http.main);
  group('Android source packages', packages.main);
  group('Android playback', playback.main);
}
