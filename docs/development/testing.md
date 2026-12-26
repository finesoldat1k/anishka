# Проверки

[Документация](../README.md) · [Разработка](README.md) · [Сборки](releasing.md)

Обычные тесты не требуют работоспособности внешних аниме-сервисов.
Сетевые пробы, браузерный HLS и нативный видеовывод проверяются отдельно:
они отвечают на разные вопросы.

## Базовый набор

```bash
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test
git diff --check
python3 tool/check_docs.py
```

Количество тестов здесь не фиксируется: оно меняется вместе с проектом.
Для отчёта об изменении указывайте команду, результат и пропуски именно
своего прогона.

Проверка документации использует только стандартную библиотеку Python:
проверяет локальные ссылки и якоря, доступность всех руководств из README,
PNG-файлы и отсутствие неиспользуемых снимков в галерее. Сетевые ссылки
она не проверяет. Синтаксис сценария съёмки проверяется командой
`node --check tool/capture_screenshots.mjs`.

## Где искать тест

| Область | Файлы |
| --- | --- |
| Границы слоёв | `test/architecture/` |
| Логика экранов | `test/ui/` |
| Каталог и пагинация | `popular_pagination_test.dart`, `catalog_requests_test.dart`, `ongoing_view_model_test.dart` |
| Навигация и сохранение позиции | `navigation_test.dart`, `page_history_test.dart`, `page_navigation_test.dart` |
| Первый запуск | `onboarding_test.dart` |
| Адаптивность и загрузка | `responsive_layout_test.dart`, `anime_adaptive_layout_test.dart`, `loading_layout_test.dart`, `skeleton_shimmer_test.dart` |
| Мышь и клавиатура | `smooth_wheel_scroll_test.dart`, `horizontal_scroll_test.dart`, `keyboard_scroll_test.dart`, `scrollbar_test.dart` |
| Данные и темы | `config_storage_test.dart`, `backup_service_test.dart`, `theme_palette_test.dart`, `test/data/storage/` |
| Переводы и дорожки | `translation_*`, `playback_tracks_test.dart`, `subtitle_service_test.dart` |
| [JS-источники на Linux, Windows и Android](source-modules.md#проверка-исполнителя) | `source_module*_test.dart`, `integration_test/source_modules_test.dart` |
| Плеер и восстановление | `player_*`, `playback_recovery_test.dart`, `test/ui/player/` |
| Новогоднее оформление | `holiday_overlay_test.dart`, `holiday_preferences_test.dart`, `holiday_snow_texture_test.dart` |

Примеры точечных запусков:

```bash
flutter test test/onboarding_test.dart
flutter test test/ui/home/ongoing_view_model_test.dart test/popular_pagination_test.dart
flutter test test/navigation_test.dart --name 'ongoing search'
flutter test test/responsive_layout_test.dart
```

Адаптивные проверки охватывают ширины от 320 до 2560 px, крупный текст,
низкие окна и экранную клавиатуру. Это воспроизведение геометрии средствами
Flutter, а не результат испытаний на всех физических устройствах.

## HLS и дорожки в браузере

```bash
CHROME_EXECUTABLE=/usr/bin/chromium python3 tool/check_browser_hls.py
```

Проверка использует локальный стенд, проверяет восстановление позиции,
смену источника, обнаружение и выбор дорожек, внешние субтитры и освобождение
hls.js. Отдельный тест загружает настоящий встроенный hls.js и проверяет
версию и интерфейс дорожек, который использует плеер. Скрипт временно копирует
библиотеку в каталог, доступный браузерному серверу тестов, и удаляет копию
после завершения. Зависимости должны быть установлены через
`flutter pub get --enforce-lockfile`. Путь к браузеру укажите для своего
окружения; для FVM передайте `--flutter .fvm/flutter_sdk/bin/flutter`.
Настройки прокси и DNS браузера должны разрешать обращения к `localhost`.
На машине без дисплея можно запустить команду через `xvfb-run -a`.

## Живая диагностика источников

```bash
flutter test tool/api_probe_test.dart --reporter expanded
ANISHKA_PROBE_FRAMES=1 flutter test tool/api_probe_test.dart --reporter expanded
```

Результат зависит от IP, сети, доступности сервиса и найденного аниме.
Дополнительный режим проверяет извлечение кадра потока.
Проба не должна выводить подписанные URL и токены.
Не делайте её обязательным условием обычного `flutter test`.

Успешный запрос каталога не доказывает работоспособность видео;
полученный URL не доказывает вывод кадров; успешная сборка не доказывает
работу интерфейса после уничтожения видеоповерхности.

## Нативный плеер Linux

Стенд использует локальное видео и изолированные пользовательские данные:

```bash
probe_dir="$(mktemp -d)"
ffmpeg -f lavfi -i testsrc2=size=640x360:rate=24 -t 30 -c:v libx264 -pix_fmt yuv420p "$probe_dir/player-exit.mp4"
flutter build linux --debug --target tool/player_exit_smoke.dart
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a dbus-run-session -- python3 tool/check_linux_player_exit.py build/linux/x64/debug/bundle/anishka "$probe_dir/player-exit.mp4"
flutter build linux --debug --target lib/main.dart
```

Команды выполняются в Bash, видео создаётся во временной папке. Нужны ffmpeg, Xvfb,
D-Bus, libX11 и libXtst. Скрипт запускает настоящий `PlayerScreen`,
возвращается через Escape и кнопку, проверяет мышь, клавиатуру,
обновление пикселей и повторное воспроизведение после освобождения mpv.

`ANISHKA_PLAYER_EXIT_SOFTWARE=1` дополнительно выбирает программный
видеовывод стенда. Последняя команда возвращает обычную debug-цель.
Полноценную проверку аппаратного декодирования выполняйте в реальной
настольной сессии: Xvfb и software GL не эмулируют ваш GPU.

## Проверка упакованного Linux-приложения

После [создания AppImage](releasing.md#linux) выполните:

```bash
xvfb-run -a python3 tool/check_linux_bundle.py build/dist/anishka-linux-x86_64.AppImage
xvfb-run -a python3 tool/check_linux_bundle.py --force-shader build/dist/anishka-linux-x86_64.AppImage
```

Второй режим подменяет строку GL vendor для выбора шейдерного композитора.
Он проверяет этот путь движка через Mesa и не эмулирует физическую NVIDIA.
Временная библиотека проверки не попадает в пакет.

## Визуальная проверка

Откройте изменённые страницы с реальными шрифтами и постерами,
на узком и широком экране, с крупным текстом и открытой клавиатурой.
Проверьте переносы, фокус, подсказки, пустые/ошибочные состояния,
возврат и прокрутку. Обновите [галерею](../screenshots/README.md)
по [инструкции съёмки](interface.md#скриншоты-документации).

## Discord Rich Presence

Модели и виджеты проверяются без настоящего клиента Discord:

```bash
flutter test test/discord_presence_test.dart test/discord_messages_test.dart test/discord_activity_navigation_test.dart test/discord_settings_test.dart
```

Проверки охватывают восстановление статуса при возврате, обновления скрытых
страниц, паузу, таймер сессии, объединение частых событий, повтор подключения,
отключение во время отправки и очистку при выходе.
Отдельно проверяются шаблоны, строчные буквы, длинные названия и озвучки,
Unicode и отсутствие поисковых запросов в статусах.

В Linux настоящий IPC-транспорт можно проверить локальным сервером протокола:

```bash
discord_probe_dir="$(mktemp -d)"
ANISHKA_DISCORD_IPC_TEST=1 XDG_RUNTIME_DIR="$discord_probe_dir" flutter test tool/discord_ipc_probe_test.dart
```

Стенд проверяет handshake с Application ID, фрагментированные пакеты,
`SET_ACTIVITY`, постер и логотип, переход из плеера в каталог, единый timestamp,
строчные подписи, ping/pong, очистку и ошибочный ответ. Этот же стенд запускается в CI.
Отдельный runtime-каталог изолирует его от рабочего Discord пользователя.
Это проверка протокола; вид карточки и настройки отображения проверяйте
дополнительно в настоящем Discord. Windows использует именованные каналы
через `dart_discord_presence`; реальный Windows-клиент проверяется на Windows.
