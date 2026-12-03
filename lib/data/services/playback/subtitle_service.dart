import 'package:anishka/data/models/translation.dart';
import 'package:dio/dio.dart';

/// Downloads external subtitles; track selection stays in the player model.
class SubtitleService {
  SubtitleService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          ),
      _ownsClient = dio == null;

  final Dio _dio;
  final bool _ownsClient;

  Future<String> load(SubtitleSource subtitle) async {
    final response = await _dio.get<String>(
      subtitle.url,
      options: Options(
        responseType: ResponseType.plain,
        headers: subtitle.headers,
      ),
    );
    final data = response.data ?? '';
    if (data.trim().isEmpty) throw const FormatException('Empty subtitles');
    return data;
  }

  void dispose() {
    if (_ownsClient) _dio.close(force: true);
  }
}
