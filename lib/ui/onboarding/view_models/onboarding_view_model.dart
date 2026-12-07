import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/onboarding_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';
import 'package:flutter/foundation.dart';

/// Holds a small setup draft, with a live theme preview across the app. Closing
/// discards the draft; finishing saves it before completing first launch.
class OnboardingViewModel extends ViewModel {
  OnboardingViewModel({
    required AppSettingsStore settings,
    required PlaybackSettingsStore playback,
    this.onboarding,
  }) : _settings = settings,
       _playback = playback,
       _themeId = settings.themeId,
       _viewMode = settings.viewMode,
       _textSize = settings.textSize,
       _holidayDecorations = settings.holidayDecorations,
       _quality = playback.quality,
       _audioLanguage = playback.audioLanguage,
       _subtitles = playback.subtitles;

  static const stepCount = 4;
  final AppSettingsStore _settings;
  final PlaybackSettingsStore _playback;
  final OnboardingStore? onboarding;
  int _step = 0;
  bool _saving = false;
  String? _error;
  String _themeId;
  AnimeViewMode _viewMode;
  AppTextSize _textSize;
  bool _holidayDecorations;
  VideoQualityPreference _quality;
  AudioLanguagePreference _audioLanguage;
  SubtitlePreference _subtitles;
  ThemePalette? _themePreview;

  int get step => _step;
  bool get saving => _saving;
  String? get error => _error;
  String get themeId => _themeId;
  List<AppThemeDefinition> get themes => _settings.themes;
  AppThemeDefinition get selectedTheme => themes.firstWhere(
    (theme) => theme.id == _themeId,
    orElse: () => _settings.selectedTheme,
  );
  AnimeViewMode get viewMode => _viewMode;
  AppTextSize get textSize => _textSize;
  bool get holidayDecorations => _holidayDecorations;

  /// The app already applies the saved size to MediaQuery. Preview only the
  /// difference, preserving the operating system's accessibility text scaler.
  double get previewTextScale => _textSize.scale / _settings.textSize.scale;
  VideoQualityPreference get quality => _quality;
  AudioLanguagePreference get audioLanguage => _audioLanguage;
  SubtitlePreference get subtitles => _subtitles;

  void _change(VoidCallback change) {
    if (isDisposed || _saving) return;
    change();
    _error = null;
    notifyChanges();
  }

  /// Advances within the wizard; navigation out of it belongs to the screen.
  void next() => goToStep(_step + 1);

  void previous() => goToStep(_step - 1);

  void goToStep(int step) {
    if (step < 0 || step >= stepCount || step == _step) return;
    _change(() => _step = step);
  }

  void setTheme(String value) {
    if (themes.any((theme) => theme.id == value)) {
      _change(() {
        _themeId = value;
        _themePreview = selectedTheme.palette;
        _settings.previewTheme(_themePreview);
      });
    }
  }

  /// Restores the saved palette when leaving setup without applying its draft.
  void discardThemePreview({bool deferNotification = false}) {
    final preview = _themePreview;
    _themePreview = null;
    if (preview != null && identical(_settings.themePalette, preview)) {
      _settings.previewTheme(null, deferNotification: deferNotification);
    }
  }

  void setViewMode(AnimeViewMode value) => _change(() => _viewMode = value);
  void setTextSize(AppTextSize value) => _change(() => _textSize = value);
  void setHolidayDecorations(bool value) =>
      _change(() => _holidayDecorations = value);
  void setQuality(VideoQualityPreference value) =>
      _change(() => _quality = value);
  void setAudioLanguage(AudioLanguagePreference value) =>
      _change(() => _audioLanguage = value);
  void setSubtitles(SubtitlePreference value) =>
      _change(() => _subtitles = value);

  /// Persists the selected preferences before marking setup complete. Passing
  /// false keeps the current preferences for the quick-start action. Failures
  /// remain on this screen, leave first launch incomplete and permit retry.
  Future<bool> finish({bool applyChanges = true}) async {
    if (isDisposed || _saving) return false;
    final request = beginRequest();
    _saving = true;
    _error = null;
    notifyChanges();
    try {
      if (!isCurrentRequest(request)) return false;
      if (!applyChanges) discardThemePreview();
      if (applyChanges) {
        if (!_settings.selectTheme(_themeId)) {
          throw StateError('Выбранная тема больше недоступна.');
        }
        _settings
          ..setViewMode(_viewMode)
          ..setTextSize(_textSize)
          ..setHolidayDecorations(_holidayDecorations);
        _playback
          ..setQuality(_quality)
          ..setAudioLanguage(_audioLanguage)
          ..setSubtitles(_subtitles);
      }
      final configs = {
        if (_settings.config != null) _settings.config!,
        if (_playback.config != null) _playback.config!,
      };
      for (final config in configs) {
        if (!isCurrentRequest(request)) return false;
        try {
          await config.flush();
        } catch (_) {
          if (!isCurrentRequest(request)) return false;
          await config.retrySave();
        }
      }
      if (!isCurrentRequest(request)) return false;
      await onboarding?.complete();
      if (isCurrentRequest(request)) discardThemePreview();
      return isCurrentRequest(request);
    } catch (_) {
      if (isCurrentRequest(request)) {
        _error = 'не удалось сохранить настройки. попробуйте ещё раз.';
      }
      return false;
    } finally {
      if (isCurrentRequest(request)) {
        _saving = false;
        notifyChanges();
      }
    }
  }

  @override
  void dispose() {
    discardThemePreview(deferNotification: true);
    super.dispose();
  }
}
