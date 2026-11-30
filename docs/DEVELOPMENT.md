# Разработка анишки

## Окружение

Проект использует Flutter 3.50+ и Dart 3.14+. Версия Flutter в CI — 3.50.0;
ограничение Dart находится в `pubspec.yaml`. Поддерживаются Android, Linux, Windows и Web.

```bash
flutter pub get
flutter analyze
flutter test
```

На Linux для сборки нужны Clang, CMake, Ninja, pkg-config, GTK 3 и libmpv.
На Android — JDK 17, Android SDK и NDK. Windows собирается на Windows.

## Структура

```text
lib/
├── core/
│   ├── api/           # каталог, метаданные, видеоисточники и embed-resolver'ы
│   ├── cache/         # кэш ответов в памяти и на диске
│   ├── config/        # прокси изображений
│   ├── models/        # аниме, озвучки, серии и релизы
│   ├── repository/    # объединение каталога и источников воспроизведения
│   ├── router/        # маршруты go_router
│   ├── services/      # реестр сервисов, проверка доступности, кэш
│   ├── storage/       # библиотека, история поиска, настройки
│   └── theme/         # цвета и типографика
├── features/
│   ├── about/         # страница настроек с пятью вкладками
│   ├── details/       # описание, озвучки, серии и связанные релизы
│   ├── home/          # онгоинги и библиотека
│   ├── player/        # воспроизведение, жесты, превью и панели управления
│   └── search/        # поиск и история запросов
└── ui/
    ├── icons/         # встроенные иконки Phosphor
    └── widgets/       # общие карточки, настройки и модальные панели
```

Состояние передаётся через `provider` и `ChangeNotifier`. `AppServices` владеет
реестром источников и `UnifiedRepository`; настройки сохраняются через
`shared_preferences`. Библиотека использует общий идентификатор аниме, чтобы смена
озвучки не создавала отдельные записи прогресса.

Основные маршруты: `/`, `/search`, `/settings`, `/anime/shikimori/:id`,
страницы озвучек и серий внутри аниме, `/watch/:id/:episode`.
`/about` перенаправляется на `/settings`.

## Каталог и воспроизведение

Shikimori предоставляет каталог, поиск, описания, связи и кадры.
AniList дополняет недостающие постеры через MAL ID. Реестр дополнительных
провайдеров и их приоритеты доступны в настройках.

Видеоисточники находятся в `lib/core/api/sources`. Адаптер возвращает озвучки и
серии; подписанные MP4/HLS-ссылки извлекаются при начале просмотра. Код
`embed/` отвечает за раскрытие ссылок сторонних плееров.
На Web доступность провайдера зависит от CORS его API, страниц и потоков.

Плеер использует `media_kit` и собственные элементы управления.
`PlaybackRecovery` повторяет подключение с задержкой до 15 секунд, обновляет
устаревшие ссылки и сохраняет позицию. На Web HLS обслуживает встроенный `hls.js`.

Для настроек используйте общие `PreferenceCard`, `PreferenceChoices` и
`PreferenceChip`. `PlaybackPreferences` и `VideoPreferences` разделяют реальные
сохранённые настройки между страницей и плеером. Подсказка автосохранения и сброс
собраны в `PlaybackSettingsFooter`.

## Проверки

`flutter test` запускает обычные тесты без зависимости от доступности внешних сервисов.
В `responsive_layout_test.dart` проверяются экраны от 320 до 2560 px,
увеличенный текст, клавиатура и управление плеером.

Проверка восстановления HLS в браузере:

```bash
flutter test --platform chrome test/web_hls_playback_test.dart
```

Если Chromium установлен под другим именем, задайте `CHROME_EXECUTABLE`.
Для окружения без дисплея можно использовать `xvfb-run`.

Живая диагностика источников запускается отдельно:

```bash
flutter test tool/api_probe_test.dart --reporter expanded
ANISHKA_PROBE_FRAMES=1 flutter test tool/api_probe_test.dart --reporter expanded
```

Результат зависит от IP и состояния сторонних сервисов. Скрипт не выводит
подписанные URL и токены; режим `ANISHKA_PROBE_FRAMES` дополнительно проверяет
декодирование кадра из потока.

## Локальные патчи media_kit

`dependency_overrides` в `pubspec.yaml` подключают две локальные копии пакетов:

- [`media_kit` 1.2.6](../third_party/media_kit/PATCHES.md): отключение встроенных
  скриптов mpv, вызывавших падение Linux, и восстановление позиции HLS на Web.
- [`media_kit_video` 2.0.1](../third_party/media_kit_video/PATCHES.md): исправление
  EGL-контекста и аппаратного вывода видео на Linux.

При обновлении пакетов перенесите эти патчи и проверьте воспроизведение.
Лицензии и платформенные реализации локальных пакетов нужны для их сборки.
Файл `.metadata` в корне нужен инструментам миграции Flutter и хранится в Git.

## Сборки и подпись Android

Идентификатор приложения — `com.finesoldatik.anishka`.
Для локальной подписанной сборки скопируйте `android/key.properties.example`
в `android/key.properties` и укажите свой keystore:

```properties
storePassword=...
keyPassword=...
keyAlias=anishka
storeFile=/absolute/path/to/anishka-release.jks
```

`key.properties` и keystore исключены из Git. Без файла подписи локальная release-сборка
использует debug-ключ.

Workflow [build.yml](../.github/workflows/build.yml) запускает анализ и тесты,
собирает APK/AAB, Linux, Windows и Web. Событие `release: published` публикует
артефакты релиза. Для подписи Android в CI настройте секреты:

- `ANDROID_KEYSTORE_BASE64` — keystore в base64;
- `ANDROID_KEYSTORE_PASSWORD`;
- `ANDROID_KEY_ALIAS`;
- `ANDROID_KEY_PASSWORD`.

## Работа с интерфейсом

Тексты интерфейса пишутся строчными буквами. Для названий из API используйте
существующее расширение `.lc`. Используйте цвета из `AppColors`, шрифты из
`AppFonts` и общие компоненты; оставляйте элементы доступными при увеличении текста.

Скриншоты README лежат в `docs/screenshots`. Обновляйте их после визуальных изменений:
нужны кадры приложения с загруженными постерами, читаемым текстом и открытыми
панелями, которые соответствуют текущему коду.
