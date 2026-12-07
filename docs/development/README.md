# Разработка анишки

[Вся документация](../README.md) · [Архитектура](architecture.md) · [Проверки](testing.md) · [Выпуск](releasing.md) · [Интерфейс](interface.md)

Анишка — приложение для удобного поиска и просмотра аниме из открытых
источников. При изменениях сохраняйте короткий путь пользователя:
название → подходящий перевод → серия → продолжение просмотра.

## Окружение

Ограничения [`pubspec.yaml`](../../pubspec.yaml): Dart `^3.14.0`,
Flutter `>=3.50.1`. CI использует Flutter `3.50.1`. `PKGBUILD` переиспользует
совместимый установленный SDK или один раз кэширует Flutter `3.50.1`.
Это требования данного проекта, а не утверждение о последнем доступном SDK.

| Платформа | Дополнительное окружение |
| --- | --- |
| Linux | Clang, CMake, Ninja, pkg-config, GTK 3, libmpv |
| Android | JDK 17, Android SDK и NDK из конфигурации Flutter/Gradle |
| Windows | Windows и инструменты сборки Flutter Desktop / Visual Studio |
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
| Добавить адаптер источника | [Архитектура](architecture.md#контракты-данных-и-автоматизация-источников), `lib/data/api/sources/`, `AppServices` |
| Изменить каталог или поиск | `OngoingViewModel`, `SearchViewModel`, контракт каталога и ключи кэша |
| Изменить плеер | [Архитектура плеера](architecture.md#плеер), [проверки](testing.md#нативный-плеер-linux) |
| Изменить настройки | `config_schema.dart`, stores, [формат данных](../data-and-backups.md) |
| Изменить оформление | [Общие правила](interface.md), [формат CSS](../themes.md) |
| Выпустить сборку | [Сборка и выпуск](releasing.md) |
| Переснять документацию | [Скриншоты](interface.md#скриншоты-документации) |

Правила сообщений об ошибках и вкладов: [CONTRIBUTING.md](../../CONTRIBUTING.md).
