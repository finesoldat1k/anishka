# media_kit_video (vendored)

это копия [`media_kit_video` 2.0.1](https://pub.dev/packages/media_kit_video) (MIT).
пакет добавлен в репозиторий, потому что для linux нужен патч рендера,
который нельзя передать через публичный `VideoControllerConfiguration`.

## изменения

`linux/video_output.cc`:

- `video_output_new()` больше не создаёт egl-контекст на platform-потоке.
  он только регистрирует `TextureGL` и запускает таймер, который просит
  flutter вызвать `populate`, пока не появятся настоящие размеры видео.
- новый `video_output_ensure_render_context()` вызывается из
  `TextureGL::populate` на raster-потоке. там egl-контекст flutter уже
  current, поэтому создаётся **общий** с flutter контекст:
  `eglCreateContext(..., flutter_context, ...)`. в нём же создаётся
  `mpv_render_context`.
- больше нет отдельного `EGLImage`-моста: mpv рендерит в fbo, а текстура
  этого fbo сразу видна flutter, потому что контексты sharing-группы.

`linux/texture_gl.cc`:

- `populate` делает общий egl-контекст current, создаёт/ресайзит fbo и
  текстуру, вызывает `mpv_render_context_render()` и возвращает текстуру
  flutter.
- пока mpv не знает размеров кадра, рендер идёт в поверхность 1×1.
  первый `render()` заставляет mpv сконфигурировать video output и начать
  декодирование; после этого приходят реальные `dw`/`dh`.
- нулевые размеры в `VideoOutput.Resize` не отправляются: flutter
  размонтирует `Texture` при rect 0×0, а размонтированная текстура на
  linux перестаёт получать `populate`, и рендер зависает навсегда.

`lib/src/video/video_texture.dart`:

- на linux `Texture` монтируется, как только известен `rect`, даже если
  `player.state.width/height` ещё `null`. это нужно, чтобы первый
  `populate` вообще случился и создал `mpv_render_context`. текстура 1×1
  скрыта штатной чёрной подложкой до первого кадра.

При освобождении видеоповерхности `video_output_dispose()` восстанавливает
предыдущий EGL-контекст и его поверхности перед удалением контекста mpv.
Иначе GTK/Flutter может продолжить рисовать интерфейс в уже удалённый контекст,
а повторное открытие плеера — остаться без кадров. Если предыдущего контекста
не было, текущий отвязывается с действительным `EGLDisplay`; то же исправлено
в `texture_gl_dispose()`.
Для GTK с GLX на X11 отдельно восстанавливается сохранённый `GdkGLContext`,
который не виден через `eglGetCurrentContext()`.
Перед привязкой EGL этот GLX-контекст обязательно отвязывается: иначе
`eglMakeCurrent()` возвращает `EGL_BAD_ACCESS` даже после окончания `populate`.

`populate` и освобождение ресурсов используют общий mutex текстуры. Перед
удалением mpv и GL-объектов освобождение ждёт завершения текущего `populate`,
запрещает новые callbacks и отсоединяет текстуру от `VideoOutput`.
Сама текстура удерживает ссылку на время `populate`, а её mutex удаляется
только в `finalize`.
Переменные `g_autoptr`, которые нужны только для автоматического освобождения
ссылки и блокировки при выходе из функции, помечены `[[maybe_unused]]`.
Clang 14 в Ubuntu 22.04 иначе выдаёт `-Wunused-variable`, и сборка с `-Werror`
в GitHub Actions завершается ошибкой. Атрибут сохраняет автоматическую очистку
и порядок освобождения ресурсов; общие предупреждения компилятора остаются включены.

Размеры берутся из `VideoOutputManager.SetSize`, который уже получает
`videoParams` на стороне Dart, и передаются между потоками атомарно.
Синхронных `mpv_get_property()` в raster-потоке больше нет: render API mpv
запрещает такие вызовы, поскольку при остановке core может сам ждать рендера.

`VideoOutput.Resize` дополнительно передаёт `ready`: первый ID текстуры
разрешает её монтирование, но ещё не гарантирует создание render context.
После его создания отправляется отдельное обновление с `ready: true`.
`VideoController.waitUntilInitialized` ждёт этот сигнал на linux; приложение
дожидается его перед `Player.open()`. Это устраняет гонку, при которой mpv
отклонял повторно открываемое видео с `No render context set`.

## зачем

в 2.0.1 `video_output_new()` вызывается на platform-потоке gtk, где
egl-контекст flutter не current. `eglGetCurrentContext()` возвращает
`EGL_NO_CONTEXT`, и пакет молча уходит в software rendering:

```text
media_kit: VideoOutput: EGL display or context is invalid.
media_kit: VideoOutput: S/W rendering.
```

при этом `hwdec-current=vaapi-copy`, видео декодируется на gpu, но каждый
кадр копируется в память и рисуется программно. на 1080p это даёт
регулярные подфризы почти каждый кадр, и настройки декодера в приложении
ни на что не влияют.

отдельный egl-контекст без sharing тоже не подходит: mpv рисует в свою
текстуру, а flutter её не видит. попытка импортировать её через
`EGLImage` даёт чёрный экран или искажённые цвета. рабочий вариант —
только общий контекст, созданный на raster-потоке.

`eglGetPlatformDisplay` здесь не используется: epoxy на arch linux не
экспортирует эту функцию, и вызов падает с
`No provider of eglGetPlatformDisplay found`.

## проверка

после запуска видео в stderr должно быть:

```text
media_kit: VideoOutput: H/W rendering.
```

а в свойствах mpv — `hwdec-current=vaapi` (не `vaapi-copy`),
`vo-drop-frame-count` и `mistimed-frame-count` пустые или `0`.
предупреждений `Failed to create fence` быть не должно, картинка должна
быть цветной и не вверх ногами.

После выхода из плеера проверьте клики и клавиатурную навигацию на странице
аниме, затем снова откройте видео. Интерфейс должен продолжать обновляться,
а повторное воспроизведение — выводить кадры. Проверку нужно выполнять после
полной пересборки и перезапуска: hot reload не обновляет нативный плагин.

Воспроизводимая нативная проверка с локальным видео:

```sh
ffmpeg -f lavfi -i testsrc2=size=640x360:rate=24 -t 30 -c:v libx264 -pix_fmt yuv420p /tmp/player-exit.mp4
flutter build linux --debug --target tool/player_exit_smoke.dart
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a dbus-run-session -- python3 tool/check_linux_player_exit.py build/linux/x64/debug/bundle/anishka /tmp/player-exit.mp4
flutter build linux --debug --target lib/main.dart
```

Нужны ffmpeg, Xvfb, libX11 и libXtst. Проверка запускает настоящий
`PlayerScreen`, чередует Escape и кнопку назад, отправляет мышь и клавиатуру
через XTest и читает пиксели окна после каждого действия. Повторное видео
должно действительно начать воспроизведение; отдельно проверяется ввод после
отложенного уничтожения mpv. SharedPreferences и видеосервер изолированы от
обычного приложения. Последняя команда возвращает обычную debug-сборку.
Для проверки программного видеовывода добавьте переменную
`ANISHKA_PLAYER_EXIT_SOFTWARE=1` к команде проверки.

## обновление

при обновлении `media_kit_video` нужно скопировать новую версию пакета,
повторить патчи в `linux/video_output.cc`, `linux/texture_gl.cc`, их заголовках,
`linux/media_kit_video_plugin.cc`, `lib/src/video/video_texture.dart` и
`lib/src/video_controller/`, затем обновить версию в `pubspec.yaml`.
