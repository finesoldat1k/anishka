# Сборка и выпуск

[Документация](../README.md) · [Разработка](README.md) · [Проверки](testing.md)

Команды выполняются из корня проекта после `flutter pub get`.
Проверьте SDK из `pubspec.yaml`, локальные патчи `media_kit` и
актуальную конфигурацию [workflow](../../.github/workflows/build.yml).

## Версия приложения

Версия задаётся только в поле `version` корневого [`pubspec.yaml`](../../pubspec.yaml):

```yaml
version: 1.2.0+3
```

Часть до `+` — версия приложения, после `+` — номер сборки. Для каждого
выпуска увеличивайте номер сборки, чтобы Android мог установить обновление.
Flutter передаёт версию в Android, ресурсы Windows, Linux и Web;
интерфейс показывает её через встроенный `appBuildName`. Установщик Windows
получает её из того же файла через `tool/package_windows.ps1`.

После изменения строки выполните из корня проекта:

```bash
python3 tool/sync_version.py
```

Команда работает на любой ОС без Flutter и Arch-инструментов. Она обновляет
статические метаданные `PKGBUILD` и `.SRCINFO`, сбрасывая `pkgrel` в `1`
при смене версии. При сборке `makepkg` сам добавляет к версии суффикс Git
вида `.r<число коммитов>.g<хэш>`. При повторной синхронизации в пределах
той же версии суффикс и `pkgrel` сохраняются. Другие файлы вручную менять
не требуется. CI проверяет синхронизацию через
`python3 tool/sync_version.py --check`.

## Команды платформ

```bash
flutter build apk --release --split-per-abi
flutter build appbundle --release
flutter build linux --release
flutter build windows --release
flutter build web --release
```

Windows собирается на Windows. Наличие команды в документации не означает,
что любая платформа была проверена в конкретном локальном изменении.

## Android: подпись и результаты

ID приложения — `com.finesoldatik.anishka`.
Для обычной сборки используйте команды выше. Если нужно собрать Android с
`--no-pub` после `flutter pub get` или тестов на эмуляторе, сначала выполните
`flutter build apk --config-only --release`. Так Flutter 3.50.3 подготовит
регистратор release-плагинов без отладочного `integration_test`.

Скопируйте `android/key.properties.example` в `android/key.properties`:

```properties
storePassword=<пароль-хранилища>
keyPassword=<пароль-ключа>
keyAlias=anishka
storeFile=/absolute/path/to/anishka-release.jks
```

Это шаблон: замените значения своими. Keystore и `key.properties`
исключены из Git. Без файла подписи локальная release-сборка использует
debug-ключ. Для обновления уже установленного APK ключ должен совпадать.

В CI используются секреты `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
Без секрета keystore workflow также оставляет debug-подпись.

Выходные каталоги:

- APK: `build/app/outputs/flutter-apk/`.
- AAB: `build/app/outputs/bundle/release/`.

В каждом APK и во всех трёх ABI основного модуля AAB нужен
`libanishka_source_worker.so`. Для обоих форматов включена распаковка
нативных файлов при установке: исполнитель запускается из `nativeLibraryDir`.

## Linux

Обычная сборка находится в `build/linux/x64/release/bundle/`.
Для запуска нужен весь комплект `anishka`, `data/`, `lib/`, а не один бинарник.
В `lib/` сохраняйте право запуска `anishka_source_worker`. Перед упаковкой запустите
[проверку JS-источников](source-modules.md#проверка-исполнителя) из собранного комплекта.

Упаковка в окружении Ubuntu 22.04:

```bash
flutter build linux --release
bash tool/package_linux.sh
```

Результат — `build/dist/anishka-linux-x86_64.AppImage`.
linuxdeploy и GTK plugin включают GTK, libmpv, кодеки, схемы и загрузчики
изображений; glibc и графические драйверы остаются системными.
Дополнительные инструменты: curl, file, patchelf, desktop-file-utils,
librsvg2 и gobject-introspection development files. Точный набор CI
смотрите в workflow. На Arch с другим стеком загрузчиков изображений
используйте рецепт пакета.

Linux runner показывает GTK-окно до ожидания кадров Flutter,
чтобы Wayland мог выдать необходимые callbacks.
Impeller для совместимости видеотекстур отключён.
Проект использует Flutter 3.50.3 или новее, включая исправление пути шейдерного
композитора 3.50.0. Базовая версия указана комментарием в workflow.
Обновление SDK у пользователя не меняет уже выпущенный движок:
необходима новая сборка.

Проверки AppImage и повторного открытия видео описаны в [тестировании](testing.md).

### Arch Linux

Корневые [`PKGBUILD`](../../PKGBUILD) и [`.SRCINFO`](../../.SRCINFO)
описывают `anishka-git` из `main`. Рецепт выбирает SDK из `ANISHKA_FLUTTER`,
затем проверяет PATH; принимается версия 3.50.3 или новее. При отсутствии
совместимого SDK рецепт создаёт кэш Flutter `3.50.3` с неглубокой копией
репозитория. SDK хранится вне `src/`,
в `${ANISHKA_BUILD_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/anishka-build}`.
Установленный пакет Flutter не является обязательной зависимостью.

`prepare()` подготавливает Linux-артефакты SDK и получает зависимости,
сначала из обычного pub-cache. `PUB_CACHE` пользователя сохраняется;
`--enforce-lockfile` проверяет версии и хэши из коммита. При несовместимости
установленного SDK с lockfile выберите Flutter 3.50.3 или новее через
`ANISHKA_FLUTTER`.
`build()` собирает релиз с `--no-pub`, `package()`
устанавливает файлы в `/usr/lib/anishka`, команду в `/usr/bin`, ярлык и иконку.
Используется системный mpv. Flutter сам удаляет лишние символы из AOT;
`!strip` и `!debug` отключают дополнительную обработку пакета со стороны makepkg.

Перед компиляцией рецепт добавляет в сгенерированный `package_config.json`
служебный пакет для регистратора плагинов. Так Dart использует стабильный
`package:` URI вместо абсолютного пути сборки. CMake также заменяет пути в
нативных сообщениях и задаёт плагинам относительный RPATH `$ORIGIN`.
Неиспользуемая цель mimalloc отключена: она не подключалась к приложению,
но скачивала и собирала отдельную библиотеку вместе с её тестами.

Очистка `src/` не удаляет SDK и pub-cache. Для использования промежуточных
файлов оставляйте дерево обычной повторной сборки: рецепт не вызывает
`flutter clean`. Для повторной сборки уже подготовленных исходников можно
выполнить `makepkg -ef`; выбор SDK выполняется и без вызова `prepare()`.

```bash
bash -n PKGBUILD
makepkg --printsrcinfo > .SRCINFO
python3 tool/check_pkgbuild.py
```

Проверка рецепта требует Arch-инструменты `makepkg` и `vercmp`. Она запускает
сценарии выбора SDK, повторной и параллельной подготовки кэша, получения
зависимостей и упаковки на локальных заглушках, без скачивания Flutter.

Публикация в AUR — отдельное действие. Не документируйте пакет
как опубликованный только на основании наличия рецепта.

## Windows

После сборки запустите PowerShell с установленным Inno Setup 6:

```powershell
flutter build windows --release
./tool/package_windows.ps1
```

Результат — `build/dist/anishka-windows-x64-setup.exe`.
Упаковщик проверяет наличие `anishka_source_worker.exe` рядом с `anishka.exe`
и добавляет Flutter-ресурсы, плагины, mpv и Visual C++ CRT
из Visual Studio. Установка производится для текущего пользователя;
дополнительный ярлык рабочего стола выбирается в установщике.

## Web

```bash
flutter build web --release
python3 -m http.server 8080 --bind 127.0.0.1 --directory build/web
```

Откройте `http://127.0.0.1:8080/`. Для размещения в подкаталоге задайте
`--base-href /имя-папки/` при сборке. Сервер и браузер должны отдавать
статические JS/WASM/ресурсы с подходящими MIME-типами.
Исходники не задают постоянный адрес опубликованного Web-сайта.

CORS, доступные кодеки, autoplay и ограничения embed остаются
свойствами браузера и внешних сервисов. Не переносите настройки
временного стенда со снятыми CORS-ограничениями в публичное размещение.

## CI и публикация

Workflow запускается на push, `release: published` и вручную.
Сначала проверяются документация, анализ и тесты, затем выполняются
сборки Android/Linux/Windows/Web.
Публикация нативных файлов ждёт все четыре сборки. Исполнитель проверяется
на эмуляторе Android, в Windows-комплекте, в Linux-сборке и после извлечения из AppImage.

- Успешный `main` обновляет тег и предварительный релиз `continuous`.
- Опубликованный релиз получает APK, AAB, AppImage и EXE.
- Web сохраняется каталогом в артефакте Actions.
- GitHub оборачивает скачиваемые артефакты Actions в ZIP;
  файлы Releases доступны отдельными assets.

Для выпуска проверьте версию, подпись, сборки, пользовательский сценарий,
ссылки документации и свежесть скриншотов. Не публикуйте секреты,
пользовательские профили и подписанные видеоссылки.
