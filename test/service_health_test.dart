import 'package:anishka/data/api/service_info.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'uses an optional dedicated health check instead of source search',
    () async {
      final provider = _HealthSource('probe', healthy: true);
      final services = await _services([provider]);
      addTearDown(services.dispose);

      final result = await services.healthCheck();

      expect(result.sources.single.id, 'probe');
      expect(result.sources.single.ok, isTrue);
      expect(provider.healthChecks, 1);
      expect(provider.searches, 0);
    },
  );

  test(
    'reports an unhealthy dedicated probe without falling back to search',
    () async {
      final provider = _HealthSource('probe', healthy: false);
      final services = await _services([provider]);
      addTearDown(services.dispose);

      final result = await services.healthCheck();

      expect(result.sources.single.ok, isFalse);
      expect(result.sources.single.error, contains('проверочные данные'));
      expect(provider.healthChecks, 1);
      expect(provider.searches, 0);
    },
  );

  test(
    'providers without the health-check capability keep the search probe',
    () async {
      final provider = _SearchSource();
      final services = await _services([provider]);
      addTearDown(services.dispose);

      final result = await services.healthCheck();

      expect(result.sources.single.id, 'search');
      expect(result.sources.single.ok, isTrue);
      expect(provider.searches, ['Naruto']);
    },
  );

  test(
    'a failed optional probe is isolated as a service health result',
    () async {
      final provider = _HealthSource('probe', failure: StateError('offline'));
      final services = await _services([provider]);
      addTearDown(services.dispose);

      final result = await services.healthCheck();

      expect(result.sources.single.ok, isFalse);
      expect(result.sources.single.error, isNotEmpty);
      expect(provider.searches, 0);
    },
  );
}

Future<AppServices> _services(List<SourceProvider> providers) async =>
    AppServices(
      prefs: await SharedPreferences.getInstance(),
      metadataProviders: const [],
      sourceProviders: providers,
    );

UnifiedSource _source(String id) => UnifiedSource(
  id: id,
  providerId: id,
  title: id,
  episodes: const [UnifiedEpisode(id: 'episode', ordinal: 1, title: '1')],
);

class _HealthSource implements SourceProvider, ServiceHealthCheck {
  _HealthSource(this.id, {this.healthy = true, this.failure});

  @override
  final String id;
  final bool healthy;
  final Object? failure;
  int healthChecks = 0;
  int searches = 0;

  @override
  String get displayName => id;

  @override
  Future<bool> checkHealth() async {
    healthChecks++;
    if (failure case final error?) throw error;
    return healthy;
  }

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async => const [];

  @override
  Future<UnifiedSource?> getSource(String sourceId) async => null;

  @override
  Future<List<UnifiedSource>> search(String query) async {
    searches++;
    return const [];
  }
}

class _SearchSource implements SourceProvider {
  final searches = <String>[];

  @override
  String get id => 'search';
  @override
  String get displayName => id;

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async => const [];

  @override
  Future<UnifiedSource?> getSource(String sourceId) async => null;

  @override
  Future<List<UnifiedSource>> search(String query) async {
    searches.add(query);
    return [_source(id)];
  }
}
