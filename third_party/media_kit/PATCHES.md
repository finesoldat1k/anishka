# media_kit (vendored)

это копия [`media_kit` 1.2.6](https://pub.dev/packages/media_kit) (MIT).
пакет добавлен в репозиторий для исправлений linux и web,
которые нельзя передать через публичный `PlayerConfiguration`.

## изменения

`lib/src/player/native/player/real.dart`, `_create()`:

до `mpv_initialize()` выставляются опции:

```text
load-scripts=no
load-console=no
load-context-menu=no
load-commands=no
load-positioning=no
load-select=no
load-stats-overlay=no
load-auto-profiles=no
ytdl=no
```

## зачем

на некоторых сборках `libmpv` + `luajit` (например, arch linux, mpv 0.41)
встроенный `console.lua` падает с `SIGSEGV` в потоке `lua/console` при
открытии hls. приложению не нужны встроенные скрипты mpv: у него свои
контролы, очередь серий и переключение качества. поэтому скрипты
отключаются до инициализации libmpv.

`ytdl` выключен, потому что приложение открывает прямые hls-ссылки
anilibria и не использует youtube-dl.

## восстановление hls на web

`lib/src/player/web/player/real.dart` и `lib/src/player/web/utils/hls.dart`:

- `Media.start` передаётся в `HlsOptions.startPosition` с точностью до
  миллисекунд. раньше он учитывался только для обычного `<video src>`,
  а hls.js при retry и смене качества начинал видео с начала.
- активный экземпляр hls.js уничтожается при смене источника, `stop()` и
  `dispose()`. бесконечные retry больше не оставляют старые загрузчики
  со своими сетевыми запросами и обработчиками событий.

проверка: `flutter test --platform chrome test/web_hls_playback_test.dart`.

## аудиодорожки и субтитры на web

`lib/src/player/web/player/real.dart` и `lib/src/player/web/utils/hls.dart`:

- Списки аудио и субтитров из hls.js передаются в `Player.state.tracks` и
  `Player.stream.tracks`. Выбор дорожки меняет `audioTrack` / `subtitleTrack`
  активного загрузчика без повторного открытия видео.
- Субтитры, доступные через браузерный `TextTrackList`, также появляются
  в списке дорожек. Их выводом управляет сам `<video>`.
- Внешние WebVTT-дорожки заменяют предыдущий `<track>`; отключение субтитров
  удаляет его, освобождает object URL и выключает субтитры hls.js.
  Раньше `SubtitleTrack.no()` не отключал ранее выбранный текст.
- Смена источника, остановка и освобождение плеера убирают внешнюю дорожку
  вместе с загрузчиком hls.js.

Проверка включена в `test/web_hls_playback_test.dart`: обнаружение языков,
переключение аудио и субтитров, замена внешнего файла и отключение текста.

## обновление

при обновлении `media_kit` нужно скопировать новую версию пакета,
повторить патч в `_create()`, патчи web hls и дорожек, затем обновить версию
в `pubspec.yaml`.
