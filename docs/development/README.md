# Разработка анишки

[Вся документация](../README.md) · [Архитектура](architecture.md) · [Проверки](testing.md) · [Выпуск](releasing.md) · [Интерфейс](interface.md)

Анишка — приложение для удобного поиска и просмотра аниме из открытых
источников. При изменениях сохраняйте короткий путь пользователя:
название → подходящий перевод → серия → продолжение просмотра.

## Окружение

Ограничения [`pubspec.yaml`](../../pubspec.yaml): Dart `^3.14.2`, Flutter
`>=3.50.3`. Версия `3.50.3` указана в [`.fvmrc`](../../.fvmrc), CI и
`PKGBUILD` как базовая. Установленный Flutter этой версии или новее принимается;
кэшируется только базовая версия, если совместимый SDK не найден.
Это требования данного проекта, а не утверждение о последнем доступном SDK.

| Платформа | Дополнительное окружение |
| --- | --- |
| Linux | Clang, CMake 3.18+, Ninja, pkg-config, GTK 3, libmpv |
| Android | JDK 17, Android SDK, CMake 3.22.1 и NDK из конфигурации Flutter/Gradle |
| Windows | Windows, Visual Studio 2022 или новее с инструментами C/C++ и CMake |
| Web | Chromium для запуска и браузерных тестов |

Пример зависимостей Ubuntu/Debian:

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev libmpv-dev
```

Для упаковки нужны дополнительные инструменты; см. [сборку и выпуск](releasing.md).

## Первый запуск

```bash
git clone https://github.com/finesoldat1k/anishka.git
cd anishka
flutter --version
python3 tool/check_flutter_version.py
flutter doctor
flutter pub get
flutter devices
flutter run -d linux
```

Другие цели:

```bash
flutter run -d chrome
flutter run -d windows
flutter run -d <android-device-id>
```

`flutter --version` должна показывать Flutter `3.50.3` или новее и Dart `3.14.2`
или новее до версии 4.0.0.
Обычная команда `flutter` использует SDK из PATH: файл `.fvmrc` сам по себе
его не переключает. Если команда показывает Dart `3.14.0`, выбран старый
Flutter SDK; обновите или переключите именно его.

Для управления SDK можно использовать FVM с версией из `.fvmrc`:

```bash
fvm install
fvm flutter --version
python3 tool/check_flutter_version.py --flutter .fvm/flutter_sdk/bin/flutter
fvm flutter pub get --enforce-lockfile
fvm flutter run -d linux
```

В этом случае все Flutter-команды выполняются через `fvm flutter`.
При выборе SDK вручную добавьте его `bin/` в PATH или передайте путь проверке:
`python3 tool/check_flutter_version.py --flutter /путь/к/flutter/bin/flutter`.
Параметр `--flutter` выбирает SDK только для проверки, а для сборки используется
SDK, выбранный самой командой сборки.
Проверка сравнивает версию SDK с минимальной `3.50.3`. Все задания CI выполняют
её перед установкой зависимостей, чтобы сразу сообщить о слишком старом SDK.

Windows запускается и собирается на Windows. Для свежего профиля приложение
покажет мастер настройки. Не меняйте рабочие пользовательские данные ради
ручной проверки: используйте отдельный профиль или изолированное окружение.

## Дерево проекта

```text
lib/
├── main.dart
├── app/                 # приложение и маршруты
├── config/              # адреса сервисов и прокси
├── data/
│   ├── api/             # метаданные, источники, embed
│   ├── cache/
│   ├── mappers/
│   ├── models/
│   ├── repositories/
│   ├── services/
│   └── storage/
├── ui/
│   ├── core/
│   ├── home/            # каталог, онгоинги, библиотека
│   ├── onboarding/
│   ├── search/
│   ├── details/
│   ├── voices/
│   ├── episodes/
│   ├── player/
│   ├── related/
│   └── settings/
└── utils/
test/                    # модели, данные, виджеты, архитектура
tool/                    # диагностика, упаковка, визуальные проверки
docs/                    # пользовательские и технические руководства
third_party/             # локальные копии media_kit с патчами
```

## Как внести изменение

1. Найдите существующий экран, модель и контракт. Следуйте
   [границам архитектуры](architecture.md).
2. Используйте общие компоненты, палитру и сохранённые настройки.
3. Покройте существенное поведение подходящим тестом: данные, модель,
   навигация или геометрия. Не делайте тесты зависимыми от внешнего сервиса.
4. Выполните форматирование, анализ и нужные тесты.
5. Обновите относящиеся руководства и скриншоты при изменении интерфейса.

```bash
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test
git diff --check
python3 tool/check_docs.py
```

Команды работают из корня репозитория. Браузерные, сетевые и нативные
проверки запускаются отдельно — [как и когда](testing.md).

## Что читать по задаче

| Задача | Документ и код |
| --- | --- |
| Добавить адаптер источника | [Архитектура](architecture.md#контракты-данных-и-автоматизация-источников), [проект внешних модулей](source-modules.md), `lib/data/api/sources/`, `AppServices` |
| Изменить каталог или поиск | `OngoingViewModel`, `SearchViewModel`, контракт каталога и ключи кэша |
| Изменить плеер | [Архитектура плеера](architecture.md#плеер), [проверки](testing.md#нативный-плеер-linux) |
| Изменить настройки | `config_schema.dart`, stores, [формат данных](../data-and-backups.md) |
| Изменить оформление | [Общие правила](interface.md), [формат CSS](../themes.md) |
| Выпустить сборку | [Сборка и выпуск](releasing.md) |
| Переснять документацию | [Скриншоты](interface.md#скриншоты-документации) |

Правила сообщений об ошибках и вкладов: [CONTRIBUTING.md](../../CONTRIBUTING.md).

## Обновление зависимостей

Проверяйте новые стабильные версии вместе с транзитивными зависимостями:

```bash
flutter pub outdated
flutter pub upgrade --major-versions
flutter pub get --enforce-lockfile
```

После обновления поднимите нижние границы прямых зависимостей в `pubspec.yaml`,
сохраните `pubspec.lock` и выполните [проверки](testing.md). CI и `PKGBUILD`
собирают зависимости по lockfile. `cross_file` ограничивается совместимостью
`file_picker`, а `material_color_utilities` и `test_api` закреплены Flutter SDK.
Эти транзитивные пакеты обновляются вместе с требованиями родительских
пакетов и SDK.

Локальные `media_kit` и `media_kit_video` обновляйте с переносом патчей,
описанных в [архитектуре](architecture.md#локальные-зависимости).
Версия встроенного hls.js задаётся в
[`HLS.kHLSVersion`](../../third_party/media_kit/lib/src/player/web/utils/hls.dart),
сам файл и лицензия находятся в `third_party/media_kit/assets/web/`.
