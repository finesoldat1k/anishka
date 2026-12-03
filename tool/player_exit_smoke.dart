// Build this entry point for tool/check_linux_player_exit.py. It uses the real
// PlayerScreen and native plugins with an isolated library and local video.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/player/player_screen.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Serve on another isolate: a blocked UI must not stall the media server too.
Future<void> _serveVideo(SendPort port) async {
  final file = File(Platform.environment['ANISHKA_PLAYER_EXIT_VIDEO']!);
  final bytes = await file.readAsBytes();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  port.send(server.port);
  await for (final request in server) {
    var start = 0;
    var end = bytes.length - 1;
    final range = request.headers.value(HttpHeaders.rangeHeader);
    if (range != null) {
      final match = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(range)!;
      start = int.parse(match[1]!);
      if (match[2]!.isNotEmpty) end = int.parse(match[2]!);
      end = end.clamp(start, bytes.length - 1);
      request.response.statusCode = HttpStatus.partialContent;
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-$end/${bytes.length}',
      );
    }
    request.response.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
    request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    request.response.contentLength = end - start + 1;
    request.response.add(bytes.sublist(start, end + 1));
    await request.response.close();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  // This is a native test entry point; keep the user's real library untouched.
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final playback = PlaybackSettingsStore(prefs);
  if (Platform.environment['ANISHKA_PLAYER_EXIT_SOFTWARE'] == '1') {
    playback.setDecoder(VideoDecoderPreset.software);
  }
  final port = ReceivePort();
  await Isolate.spawn(_serveVideo, port.sendPort);
  final serverPort = await port.first as int;
  port.close();
  final release = AnimeRelease.fromJson({
    'id': 42,
    'name': {'main': 'native player exit test'},
    'shikimori': {'id': 1},
    'episodes': [
      {
        'id': 'episode-1',
        'ordinal': 1,
        'duration': 30,
        'hls_1080': 'http://127.0.0.1:$serverPort/video.mp4',
      },
    ],
  });
  const anime = ShikimoriAnimeDetails(
    id: 1,
    name: 'native player exit test',
    russian: 'native player exit test',
    kind: 'tv',
    score: '8',
    status: 'ongoing',
    episodes: 1,
    episodesAired: 1,
    image: ShikimoriImage(),
    url: '/animes/1',
  );
  final source = AnimeSource(
    id: 'test',
    shikimoriAnime: anime,
    release: release,
    voiceover: const AniLibriaVoiceover(releaseId: 42, members: []),
    sourceType: 'test',
  );
  final probe = GlobalKey();
  final opener = GlobalKey();
  final taps = ValueNotifier(0);
  final probeFocus = FocusNode(debugLabel: 'probe');
  final openerFocus = FocusNode(debugLabel: 'opener');
  for (final node in [probeFocus, openerFocus]) {
    node.addListener(() {
      if (node.hasFocus) debugPrint('SMOKE FOCUS ${node.debugLabel}');
    });
  }
  late final GoRouter router;
  Widget homePage() => Scaffold(
    body: Stack(
      children: [
        Positioned(
          left: 80,
          top: 80,
          width: 80,
          height: 80,
          child: ValueListenableBuilder(
            valueListenable: taps,
            builder: (_, value, _) => ColoredBox(
              color: value.isEven
                  ? const Color(0xFF00FF00)
                  : const Color(0xFFFF0000),
            ),
          ),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ElevatedButton(
                key: probe,
                focusNode: probeFocus,
                onPressed: () {
                  taps.value++;
                  debugPrint('SMOKE TAP ${taps.value}');
                },
                child: const Text('probe input'),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                key: opener,
                focusNode: openerFocus,
                onPressed: () => unawaited(router.push('/watch')),
                child: const Text('open video'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  router = GoRouter(
    initialLocation: '/anime/shikimori/1',
    routes: [
      GoRoute(
        path: '/anime/shikimori/:id',
        builder: (context, state) => homePage(),
      ),
      GoRoute(
        path: '/anime/shikimori/:id/voices/:voiceId/episodes',
        builder: (context, state) => homePage(),
      ),
      GoRoute(
        path: '/watch',
        builder: (context, state) =>
            PlayerScreen(releaseId: 42, episodeOrdinal: 1, source: source),
      ),
    ],
  );
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: AppServices(prefs: prefs)),
        ChangeNotifierProvider.value(value: LibraryStore(prefs)),
        ChangeNotifierProvider.value(value: playback),
      ],
      child: MaterialApp.router(
        theme: buildAppTheme(),
        routerConfig: router,
        builder: (context, child) => AppKeyboardScope(
          navigatorKey: router.routerDelegate.navigatorKey,
          child: child!,
        ),
      ),
    ),
  );

  var homeTicks = 0;
  var announcedHome = false;
  var announcedPlayback = false;
  var ticks = 0;
  var lastKnownWatchRoute = false;
  Timer.periodic(const Duration(milliseconds: 500), (_) {
    final configuration = router.routerDelegate.currentConfiguration;
    if (configuration.matches.isNotEmpty) {
      lastKnownWatchRoute = configuration.matches.any(
        (match) =>
            match is ImperativeRouteMatch &&
            match.matches.uri.path.startsWith('/watch'),
      );
      if (!lastKnownWatchRoute) {
        lastKnownWatchRoute = configuration.uri.path.startsWith('/watch');
      }
    }
    final home = !lastKnownWatchRoute;
    homeTicks = home ? homeTicks + 1 : 0;
    if (home && homeTicks >= 4 && !announcedHome) {
      Offset center(GlobalKey key) {
        final box = key.currentContext!.findRenderObject()! as RenderBox;
        return box.localToGlobal(box.size.center(Offset.zero));
      }

      final at = center(probe);
      final launch = center(opener);
      debugPrint(
        'SMOKE HOME ${at.dx.round()} ${at.dy.round()} '
        '${launch.dx.round()} ${launch.dy.round()}',
      );
      announcedHome = true;
      announcedPlayback = false;
    }
    if (!home) {
      announcedHome = false;
      void visit(Element element) {
        if (element.widget case Video(:final controller)) {
          if (!announcedPlayback &&
              controller.player.state.position >
                  const Duration(milliseconds: 500)) {
            debugPrint('SMOKE PLAYING');
            announcedPlayback = true;
          }
        }
        element.visitChildren(visit);
      }

      WidgetsBinding.instance.rootElement!.visitChildren(visit);
    }
    if (++ticks % 4 == 0) debugPrint('SMOKE TICK');
  });
}
