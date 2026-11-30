<div align="center">

<img src="assets/branding/logo.png" alt="Логотип анишки" width="112" height="112">

# анишка

**аниме без лишнего**

Каталог, любимые тайтлы и удобный плеер в одном приложении.
Без регистрации, с локальной библиотекой и спокойным тёмным интерфейсом.

[![build](https://github.com/finesoldat1k/anishka/actions/workflows/build.yml/badge.svg)](https://github.com/finesoldat1k/anishka/actions/workflows/build.yml)
[![Flutter](https://img.shields.io/badge/Flutter-3.50.1+-a78bfa?style=flat-square&logo=flutter&logoColor=white&labelColor=17131f)](https://flutter.dev)
[![Platforms](https://img.shields.io/badge/Android_·_Linux_·_Windows_·_Web-17131f?style=flat-square)](#платформы)
[![License: MIT](https://img.shields.io/badge/license-MIT-a78bfa?style=flat-square&labelColor=17131f)](LICENSE)

[Скачать](https://github.com/finesoldat1k/anishka/releases) · [Скриншоты](#скриншоты) · [Запустить](#запуск) · [Разработка](docs/DEVELOPMENT.md)

<img src="docs/screenshots/home.png" alt="Главный экран анишки: пример библиотеки с избранными аниме" width="1280">

</div>

## Всё для просмотра

- **Каталог и поиск.** Онгоинги, русские названия и описания, рейтинги, жанры, связанные релизы и кадры. Основной каталог — Shikimori; AniList помогает с недостающими постерами.
- **Своя библиотека.** Избранное, «смотрю», «в планах» и «просмотрено», последняя серия и позиция воспроизведения. Всё сохраняется на устройстве.
- **Выбор озвучки.** AniLibria, Yani, Kodik, HDRezka, AnimeVost, SameBand, AnimeLib и Sibnet. Доступные серии и качества зависят от источника.
- **Удобный плеер.** HLS и MP4, выбор качества, скорость 0,25–2×, список серий, превью при перемотке и восстановление соединения с сохранением позиции.
- **Настройки под себя.** Сетка или список, размер текста, громкость, интервал пропуска заставки, декодер, буфер, качество и приоритет источников. Единые карточки в настройках и прямо в плеере; изменения сохраняются автоматически.
- **Телефон и большой экран.** Адаптивная раскладка, управление жестами и клавиатурой. Чёрный фон, фиолетовые акценты, шрифты Onest и Unbounded.
- **Загрузка без пустых зон.** Скелетоны заполняют доступный экран в сетке и списке, повторяют структуру страниц и учитывают увеличенный текст и отключение анимаций.

## Скриншоты

Нажмите на изображение, чтобы открыть его в полном размере. На главном экране
показан пример локальной библиотеки.

| Поиск | Страница аниме |
| :---: | :---: |
| [![Поиск аниме](docs/screenshots/search.png)](docs/screenshots/search.png) | [![Описание и действия на странице аниме](docs/screenshots/details.png)](docs/screenshots/details.png) |

| Настройки приложения | Настройки в плеере |
| :---: | :---: |
| [![Карточки настроек приложения](docs/screenshots/settings.png)](docs/screenshots/settings.png) | [![Громкость и перемотка в плеере](docs/screenshots/player-settings.png)](docs/screenshots/player-settings.png) |

<details>
<summary>Все панели плеера, источники и мобильный интерфейс</summary>

| Скорость воспроизведения | Качество видео |
| :---: | :---: |
| [![Регулятор скорости](docs/screenshots/player-speed.png)](docs/screenshots/player-speed.png) | [![Выбор качества](docs/screenshots/player-quality.png)](docs/screenshots/player-quality.png) |

| Декодер и буфер в плеере | Выбор серии |
| :---: | :---: |
| [![Настройки декодера и буфера](docs/screenshots/player-decoder.png)](docs/screenshots/player-decoder.png) | [![Список серий](docs/screenshots/player-episodes.png)](docs/screenshots/player-episodes.png) |

| Источники видео | Изображения и кэш |
| :---: | :---: |
| [![Настройки источников](docs/screenshots/sources.png)](docs/screenshots/sources.png) | [![Настройки данных](docs/screenshots/data.png)](docs/screenshots/data.png) |

[Декодер, буфер и качество в настройках приложения](docs/screenshots/settings-player.png) · [О приложении](docs/screenshots/about.png) · [Загрузка каталога](docs/screenshots/loading.png)

<p align="center">
  <img src="docs/screenshots/mobile.png" alt="Анишка на узком экране" width="320">
</p>

</details>

![Плеер с панелью управления](docs/screenshots/player.png)

## Платформы

| Платформа | Запуск и особенности |
| --- | --- |
| **Android** | APK и AAB. Аппаратные кодеки устройства и полноэкранный режим. |
| **Linux** | Один AppImage с GTK, libmpv и кодеками либо пакет `anishka-git` для Arch. |
| **Windows** | Один установочный EXE с Flutter, mpv, Visual C++ runtime и ярлыком в меню. |
| **Web** | Современный браузер с поддержкой H.264/AAC. HLS через `hls.js`; доступность источников ограничена CORS. Декодером и буфером управляет браузер. |

Готовые сборки публикуются в [Releases](https://github.com/finesoldat1k/anishka/releases).
Последний успешный коммит `main` автоматически обновляет [предварительную сборку](https://github.com/finesoldat1k/anishka/releases/tag/continuous).
APK, AppImage и Windows EXE скачиваются оттуда напрямую. GitHub упаковывает
артефакты на вкладке Actions в ZIP; для запуска без распаковки используйте Releases.
Артефакты отдельных запусков доступны в [GitHub Actions](https://github.com/finesoldat1k/anishka/actions/workflows/build.yml).

### Linux AppImage

Скачайте `anishka-linux-x86_64.AppImage` из Releases, разрешите запуск и откройте файл:

```bash
chmod +x anishka-linux-x86_64.AppImage
./anishka-linux-x86_64.AppImage
```

Если FUSE недоступен, запустите с `APPIMAGE_EXTRACT_AND_RUN=1`.
GTK, libmpv и кодеки включены в файл; графические драйверы и glibc используются
из системы. Для Arch рекомендуется обычная установка пакета:

```bash
git clone https://github.com/finesoldat1k/anishka.git
cd anishka
makepkg -si
```

`PKGBUILD` сам скачивает текущую ветку `main` и закреплённый Flutter SDK,
собирает приложение и устанавливает команду `anishka`, иконку и ярлык в меню.
Системные зависимости устанавливаются через pacman. Пакет подготовлен для
публикации в AUR под именем `anishka-git`; пока он устанавливается из репозитория.

## Запуск

Нужны **Flutter 3.50.1+** и **Dart 3.14+**. В CI закреплён Flutter 3.50.1.
Версия 3.50.0 содержит [ошибку Linux-отрисовки](https://github.com/flutter/flutter/issues/195885):
на NVIDIA и других GPU без доступного framebuffer blit содержимое смещается
и видно только в четверти окна. Для исправления нужна пересборка на 3.50.1+.
Для Android установите Android SDK/NDK, для Linux — инструменты сборки GTK и `libmpv`.

```bash
git clone https://github.com/finesoldat1k/anishka.git
cd anishka
flutter pub get
```

Выберите устройство через `flutter devices`, затем запустите приложение:

```bash
flutter run -d linux
flutter run -d chrome
flutter run -d windows       # на Windows
flutter run -d <device-id>   # Android: идентификатор из flutter devices
```

Зависимости для Linux, пример для Ubuntu/Debian:

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev libmpv-dev
```

## Управление плеером

| Действие | Управление |
| --- | --- |
| Воспроизведение / пауза | Касание видео, `Space` или `K` |
| Назад / вперёд на 10 секунд | Двойное касание края видео, `←` / `→` |
| Точная перемотка | Шкала времени или удержание с горизонтальным движением |
| Пропуск заставки | Кнопка `»` или `O`; интервал по умолчанию — 1:30 |
| Громкость | Ползунок или `↑` / `↓`; `M` — выключить звук |
| Скорость, качество, серии | Отдельные панели в плеере |

Громкость и интервал пропуска сохраняются между сериями и запусками.
Настройки декодера и буфера доступны и на странице настроек, и в плеере.
Кнопка возврата в плеере скрывается вместе с управлением и появляется при
движении мыши или касании. Над горизонтальными списками, вкладками и кадрами
колесо мыши прокручивает выбранную ленту, сохраняя положение страницы.

## Сборка и проверка

```bash
flutter analyze
flutter test

flutter build apk --release --split-per-abi
flutter build appbundle --release
flutter build linux --release
flutter build windows --release     # на Windows
flutter build web --release
```

GitHub Actions запускает анализ и тесты, собирает четыре платформы на каждом push
и публикует готовые файлы при обновлении `main` и выпуске релиза. Web остаётся
набором файлов для размещения на сервере. Подпись Android, структура проекта,
проверки плеера и локальные патчи описаны в [руководстве по разработке](docs/DEVELOPMENT.md).

## Источники и приватность

Приложение получает каталог и видео от сторонних сервисов и не размещает видео у себя.
Доступность озвучек, качество и ограничения воспроизведения определяются источником.
Серии Sibnet находятся через собственный поиск видеохостинга и дополнительно через индекс Yani.
Используйте материалы с учётом правил сервиса и прав авторов.

Анишка не добавляет рекламу и не собирает аналитику. Библиотека и настройки хранятся
локально; запросы каталога, изображений и видео отправляются выбранным сервисам.
При включённом прокси изображения проходят через выбранный прокси-сервис.
Реклама, встроенная источником в поток, может присутствовать.

Код распространяется под [лицензией MIT](LICENSE).
Лицензии шрифтов находятся в [assets/fonts](assets/fonts), а локальных копий
`media_kit` — в [third_party](third_party).
