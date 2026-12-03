import 'package:anishka/data/api/exceptions.dart';

/// Bounded retries shared by repository loaders and cached operations.
class RepositoryRequestPolicy {
  const RepositoryRequestPolicy();

  Future<T> run<T>(
    Future<T> Function() action, {
    int attempts = 2,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    assert(attempts > 0);
    Exception? last;
    for (var i = 0; i < attempts; i++) {
      try {
        return await action().timeout(timeout);
      } catch (error) {
        // Authorization, missing records, rate limits and invalid payloads
        // cannot be fixed by immediately repeating the same request.
        if (error is ApiException &&
            error.statusCode != null &&
            error.statusCode! >= 400 &&
            error.statusCode! < 500 &&
            error.statusCode != 408) {
          rethrow;
        }
        if (error is FormatException) rethrow;
        last = error is Exception ? error : Exception(error.toString());
      }
    }
    throw last!;
  }
}
