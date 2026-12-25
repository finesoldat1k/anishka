import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<PlaybackSettingsStore> createStore([
    Map<String, Object>? values,
  ]) async {
    SharedPreferences.setMockInitialValues(values ?? {});
    final prefs = await SharedPreferences.getInstance();
    return PlaybackSettingsStore(prefs);
  }

  test('starts with safe defaults', () async {
    final store = await createStore();
    addTearDown(store.dispose);

    expect(store.decoder, VideoDecoderPreset.auto);
    expect(store.buffer, VideoBufferPreset.standard);
    expect(store.quality, VideoQualityPreference.auto);
    expect(store.hwdec, 'auto');
    expect(store.hardwareAcceleration, isTrue);
    expect(store.bufferBytes, 32 * 1024 * 1024);
    expect(store.cacheSeconds, 10);
    expect(store.volume, 100);
    expect(store.skipDuration, const Duration(seconds: 90));
    expect(store.autoNextEpisode, isFalse);
    expect(store.episodeActionLeadDuration, const Duration(minutes: 2));
    expect(store.audioLanguage, AudioLanguagePreference.auto);
    expect(store.voiceLanguage, MediaLanguage.russian);
    expect(store.subtitles, SubtitlePreference.auto);
  });

  test('default-state flags follow each settings reset group', () async {
    final store = await createStore();
    addTearDown(store.dispose);

    expect(store.isVideoDefault, isTrue);
    expect(store.isAudioDefault, isTrue);
    expect(store.isSubtitlesDefault, isTrue);
    expect(store.isPlaybackDefault, isTrue);

    store.setDecoder(VideoDecoderPreset.software);
    expect(store.isVideoDefault, isFalse);
    store.resetVideo();
    expect(store.isVideoDefault, isTrue);

    store.setVolume(45);
    expect(store.isAudioDefault, isFalse);
    store.resetAudio();
    expect(store.isAudioDefault, isTrue);
    store.setVoiceLanguage(MediaLanguage.japanese);
    expect(store.isAudioDefault, isFalse);
    expect(PlaybackSettingsStore(await SharedPreferences.getInstance()).voiceLanguage,
        MediaLanguage.japanese);
    store.resetAudio();
    expect(store.voiceLanguage, MediaLanguage.russian);

    store.setSubtitles(SubtitlePreference.off);
    expect(store.isSubtitlesDefault, isFalse);
    store.resetSubtitles();
    expect(store.isSubtitlesDefault, isTrue);

    store.setSkipSeconds(30);
    expect(store.isPlaybackDefault, isFalse);
    store.resetPlayback();
    expect(store.isPlaybackDefault, isTrue);
  });

  test(
    'language preferences survive restarts, sort translations and reset',
    () async {
      final store = await createStore();
      store.setAudioLanguage(AudioLanguagePreference.japanese);
      store.setSubtitles(SubtitlePreference.english);
      final prefs = await SharedPreferences.getInstance();
      final restored = PlaybackSettingsStore(prefs);
      expect(restored.audioLanguage, AudioLanguagePreference.japanese);
      expect(restored.subtitles, SubtitlePreference.english);
      final original = TranslationInfo.fromProvider(title: 'English subtitles');
      expect(
        restored.translationPriority(original),
        lessThan(restored.translationPriority(const TranslationInfo())),
      );
      restored.reset();
      expect(
        PlaybackSettingsStore(prefs).audioLanguage,
        AudioLanguagePreference.auto,
      );
      expect(PlaybackSettingsStore(prefs).subtitles, SubtitlePreference.auto);
    },
  );

  test('persists every preset and restores it', () async {
    final store = await createStore();
    store.setDecoder(VideoDecoderPreset.software);
    store.setBuffer(VideoBufferPreset.maximum);
    store.setQuality(VideoQualityPreference.q720);

    final restored = await createStore({
      'anishka.playback.decoder.v1': VideoDecoderPreset.software.name,
      'anishka.playback.buffer.v1': VideoBufferPreset.maximum.name,
      'anishka.playback.quality.v1': VideoQualityPreference.q720.name,
    });

    expect(restored.decoder, VideoDecoderPreset.software);
    expect(restored.buffer, VideoBufferPreset.maximum);
    expect(restored.quality, VideoQualityPreference.q720);
    expect(restored.hwdec, 'no');
    expect(restored.hardwareAcceleration, isFalse);
    expect(restored.bufferBytes, 128 * 1024 * 1024);
    expect(restored.cacheSeconds, 60);
  });

  for (final clearBackup in [false, true]) {
    test(
      clearBackup
          ? 'clearing a backup from a listener does not interrupt restore'
          : 'restore snapshots playback fields before notifying listeners',
      () async {
        final store = await createStore();
        addTearDown(store.dispose);
        final defaults = store.toBackupJson();
        final backup = <String, dynamic>{
          'decoder': 'software',
          'buffer': 'maximum',
          'quality': 'q720',
          'volume': 37.0,
          'skipSeconds': 105,
          'autoNextEpisode': true,
          'episodeActionLeadSeconds': 0,
          'audioLanguage': 'japanese',
          'voiceLanguage': 'russian',
          'subtitles': 'english',
        };
        final expected = Map<String, dynamic>.of(backup);
        var changed = false;
        store.addListener(() {
          if (changed) return;
          changed = true;
          backup.clear();
          if (!clearBackup) backup.addAll(defaults);
        });

        store.restoreBackup(backup);

        expect(changed, isTrue);
        expect(store.toBackupJson(), expected);
        final prefs = await SharedPreferences.getInstance();
        final restored = PlaybackSettingsStore(prefs);
        addTearDown(restored.dispose);
        expect(restored.toBackupJson(), expected);
      },
    );
  }

  test('preferredQuality follows the preset and falls back sensibly', () async {
    final store = await createStore();

    expect(store.preferredQuality(['1080', '720', '480']), '1080');
    expect(store.preferredQuality(const []), '');

    store.setQuality(VideoQualityPreference.q720);
    expect(store.preferredQuality(['1080', '720', '480']), '720');
    expect(store.preferredQuality(['1080', '480']), '480');
    expect(store.preferredQuality(['480']), '480');

    store.setQuality(VideoQualityPreference.q1080);
    expect(store.preferredQuality(['720', '480']), '720');

    store.setQuality(VideoQualityPreference.q480);
    expect(store.preferredQuality(['1080', '720']), '720');
  });

  test('maps source quality labels to presets', () {
    expect(
      VideoQualityPreference.fromQuality('1080'),
      VideoQualityPreference.q1080,
    );
    expect(
      VideoQualityPreference.fromQuality('720'),
      VideoQualityPreference.q720,
    );
    expect(
      VideoQualityPreference.fromQuality('480'),
      VideoQualityPreference.q480,
    );
    expect(VideoQualityPreference.fromQuality('auto'), isNull);
  });

  test('unknown track languages fall back to automatic preferences', () {
    expect(
      AudioLanguagePreference.forLanguage(MediaLanguage.unknown),
      AudioLanguagePreference.auto,
    );
    expect(
      SubtitlePreference.forLanguage(MediaLanguage.unknown),
      SubtitlePreference.auto,
    );
  });

  test('reset returns to defaults and notifies listeners', () async {
    final store = await createStore();
    var notifications = 0;
    store.addListener(() => notifications++);

    store.setDecoder(VideoDecoderPreset.safe);
    store.setBuffer(VideoBufferPreset.increased);
    store.setQuality(VideoQualityPreference.q480);
    expect(notifications, 3);

    store.reset();
    expect(store.decoder, VideoDecoderPreset.auto);
    expect(store.buffer, VideoBufferPreset.standard);
    expect(store.quality, VideoQualityPreference.auto);
    expect(notifications, 4);
  });

  test('setting the same value does not notify', () async {
    final store = await createStore();
    var notifications = 0;
    store.addListener(() => notifications++);

    store.setDecoder(VideoDecoderPreset.auto);
    store.setBuffer(VideoBufferPreset.standard);
    store.setQuality(VideoQualityPreference.auto);

    expect(notifications, 0);
  });

  test(
    'volume and a custom skip interval survive a restart and reset',
    () async {
      final store = await createStore();
      store.setVolume(37);
      store.setSkipSeconds(105);
      store.setAutoNextEpisode(true);
      store.setEpisodeActionLeadSeconds(0);
      final prefs = await SharedPreferences.getInstance();
      final restored = PlaybackSettingsStore(prefs);
      expect(restored.volume, 37);
      expect(restored.skipDuration, const Duration(seconds: 105));
      expect(restored.autoNextEpisode, isTrue);
      expect(restored.episodeActionLeadDuration, Duration.zero);
      restored.reset();
      final defaults = PlaybackSettingsStore(prefs);
      expect(defaults.volume, 100);
      expect(defaults.skipSeconds, 90);
      expect(defaults.autoNextEpisode, isFalse);
      expect(defaults.episodeActionLeadDuration, const Duration(minutes: 2));
    },
  );

  test(
    'invalid saved values and settings stay within supported ranges',
    () async {
      final store = await createStore({
        'anishka.playback.volume.v1': 500.0,
        'anishka.playback.skip.seconds.v1': -30,
      });
      expect(store.volume, 100);
      expect(store.skipSeconds, 1);
      store.setVolume(-20);
      store.setSkipSeconds(5000);
      expect(store.volume, 0);
      expect(store.skipSeconds, 600);
      store.setVolume(double.nan);
      expect(store.volume, 0);
    },
  );
}
