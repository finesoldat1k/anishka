import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/player/view_models/playback_tracks_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _audio = [
  AudioTrack('1', 'Russian', 'rus'),
  AudioTrack('2', 'Original', 'jpn'),
  AudioTrack('3', 'English dub', 'eng'),
];
const _subtitles = [
  SubtitleTrack('4', 'Русские', 'rus'),
  SubtitleTrack('5', 'English', 'eng'),
  SubtitleTrack('6', 'English SDH', 'eng'),
];
const _unknownAudio = AudioTrack('7', 'Commentary', null);
const _unknownSubtitle = SubtitleTrack('8', 'Unknown', null);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('language matching uses ISO aliases and has explicit fallbacks', () {
    expect(preferredAudioTrack(_audio, MediaLanguage.japanese)!.id, '2');
    expect(
      preferredAudioTrack(_audio.take(1).toList(), MediaLanguage.english),
      isNull,
    );
    expect(
      preferredSubtitleTrack(_subtitles, SubtitlePreference.english).id,
      '5',
    );
    expect(
      preferredSubtitleTrack(_subtitles, SubtitlePreference.japanese).id,
      'no',
    );
    expect(preferredSubtitleTrack(_subtitles, SubtitlePreference.off).id, 'no');
    expect(
      preferredSubtitleTrack(
        _subtitles,
        SubtitlePreference.auto,
        sourceLanguage: MediaLanguage.english,
      ).id,
      '5',
    );
  });

  test('player remembers languages and reapplies them when tracks arrive late', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = PlaybackSettingsStore(prefs)
      ..setAudioLanguage(AudioLanguagePreference.japanese)
      ..setSubtitles(SubtitlePreference.english);
    final backend = _Backend();
    final player = Player(platformPlayer: backend);
    final controller = PlaybackTracksController(player, settings);
    addTearDown(player.dispose);
    addTearDown(settings.dispose);
    addTearDown(controller.dispose);
    controller.prepare(const TranslationInfo(), const []);
    controller.activate();
    await pumpEventQueue();
    backend.discover();
    await pumpEventQueue();
    expect(backend.state.track.audio.id, '2');
    expect(backend.state.track.subtitle.id, '5');
    controller.selectSubtitle(_subtitles.last);
    await pumpEventQueue();
    expect(backend.state.track.subtitle.id, '6');
    // A track-list refresh must keep an explicit choice with the same language.
    backend.discover();
    await pumpEventQueue();
    expect(backend.state.track.subtitle.id, '6');
    controller.selectSubtitle(SubtitleTrack.no());
    await pumpEventQueue();
    expect(backend.state.track.subtitle.id, 'no');
    final restored = PlaybackSettingsStore(prefs);
    addTearDown(restored.dispose);
    expect(restored.audioLanguage, AudioLanguagePreference.japanese);
    expect(restored.subtitles, SubtitlePreference.off);
    controller.prepare(const TranslationInfo(), const []);
    backend.discover();
    controller.activate();
    await pumpEventQueue();
    expect(backend.state.track.subtitle.id, 'no');
    expect(controller.error, isNull);
  });

  test(
    'selecting tracks without a known language falls back to auto',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = PlaybackSettingsStore(prefs);
      final backend = _Backend();
      final player = Player(platformPlayer: backend);
      final controller = PlaybackTracksController(player, settings);
      addTearDown(player.dispose);
      addTearDown(settings.dispose);
      addTearDown(controller.dispose);

      controller.prepare(const TranslationInfo(), const []);
      controller.activate();
      await pumpEventQueue();
      backend.discover();
      await pumpEventQueue();

      controller.selectAudio(_unknownAudio);
      controller.selectSubtitle(_unknownSubtitle);
      await pumpEventQueue();

      expect(settings.audioLanguage, AudioLanguagePreference.auto);
      expect(settings.subtitles, SubtitlePreference.auto);
      expect(backend.state.track.audio.id, _unknownAudio.id);
      expect(backend.state.track.subtitle.id, _unknownSubtitle.id);
      expect(controller.error, isNull);
    },
  );
}

class _Backend extends PlatformPlayer {
  _Backend() : super(configuration: const PlayerConfiguration());

  void discover() {
    state = state.copyWith(
      tracks: const Tracks(audio: _audio, subtitle: _subtitles),
    );
    tracksController.add(state.tracks);
  }

  @override
  Future<void> setAudioTrack(AudioTrack track) async {
    state = state.copyWith(track: state.track.copyWith(audio: track));
    trackController.add(state.track);
  }

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    state = state.copyWith(track: state.track.copyWith(subtitle: track));
    trackController.add(state.track);
  }
}
