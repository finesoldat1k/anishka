import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/services/playback/subtitle_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('external subtitles keep the source headers', () async {
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.headers['Referer'], 'https://player.example/');
          handler.resolve(
            Response(
              requestOptions: options,
              data: 'WEBVTT\n\n00:00.000 --> 00:01.000\nтекст',
            ),
          );
        },
      ),
    );
    final service = SubtitleService(dio: dio);
    final result = await service.load(
      const SubtitleSource(
        url: 'https://cdn.example/sub.vtt',
        title: 'русский',
        headers: {'Referer': 'https://player.example/'},
      ),
    );
    expect(result, contains('текст'));
    service.dispose();
  });

  test('an empty subtitle file is rejected before track activation', () async {
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) =>
            handler.resolve(Response(requestOptions: options, data: '  ')),
      ),
    );
    final service = SubtitleService(dio: dio);
    addTearDown(service.dispose);
    await expectLater(
      service.load(
        const SubtitleSource(
          url: 'https://cdn.example/sub.vtt',
          title: 'русский',
        ),
      ),
      throwsFormatException,
    );
  });
}
