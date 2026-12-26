<div align="center">

<img src="assets/branding/logo.png" alt="Логотип анишки" width="104" height="104">

# анишка

**анишка - аниме без лишнего**

Найдите аниме, выберите озвучку и включите серию — анишка найдёт варианты
просмотра в открытых источниках и запомнит, где вы остановились.

[![build](https://github.com/finesoldat1k/anishka/actions/workflows/build.yml/badge.svg)](https://github.com/finesoldat1k/anishka/actions/workflows/build.yml)
[![Платформы](https://img.shields.io/badge/Android_·_Linux_·_Windows_·_Web-171410)](docs/installation.md)
[![Лицензия GNU GPL v3](https://img.shields.io/badge/код-GNU_GPL_v3-a78bfa)](LICENSE)

<a href="https://github.com/finesoldat1k/anishka/releases"><img src="https://img.shields.io/badge/скачать-анишку-a78bfa?style=flat-square&logo=github&logoColor=white" alt="Скачать анишку" height="32"></a>
<a href="https://discord.com/invite/rnETzBpX"><img src="https://img.shields.io/badge/discord-вступить_на_сервер-5865F2?style=flat-square&logo=discord&logoColor=white" alt="Вступить в официальный Discord" height="32"></a>

[Быстрый старт](docs/getting-started.md) · [Установка](#установить) · [Документация](docs/README.md) · [Все скриншоты](docs/screenshots/README.md)

<img src="docs/screenshots/catalog-desktop.png" alt="Главная страница: онгоинги, поиск, библиотека и полный каталог ниже" width="1280">

</div>

## Начать смотреть

1. [Скачайте приложение](https://github.com/finesoldat1k/anishka/releases) для своей платформы.
2. Выберите оформление и предпочтения просмотра в мастере первого запуска.
3. Найдите аниме → откройте переводы → выберите озвучку и серию.

Библиотека и прогресс сохраняются на устройстве, аккаунт анишки не нужен.
Пошаговая инструкция — в [быстром старте](docs/getting-started.md).

Под открытыми источниками здесь понимаются общедоступные сторонние сервисы.
Анишка не размещает собственную коллекцию видео: доступность аниме, языков
и качества зависит от конкретного источника.

## Установить

Готовые файлы находятся в [Releases](https://github.com/finesoldat1k/anishka/releases).
Предварительная сборка [`continuous`](https://github.com/finesoldat1k/anishka/releases/tag/continuous)
автоматически обновляется из ветки `main`.

| Платформа | Что выбрать |
| --- | --- |
| Android | APK для архитектуры устройства; обычно `arm64-v8a` для современного телефона |
| Linux x86_64 | `anishka-linux-x86_64.AppImage`, [пакет для Arch Linux](docs/installation.md#linux-пакет-arch) или [Nix flake](docs/installation.md#linux-nix-и-nixos) |
| Windows x64 | `anishka-windows-x64-setup.exe` с библиотеками и ярлыком в меню |
| Web | Сборка для собственного HTTP-сервера; готовый публичный адрес проект не задаёт |

[JS-видеоисточники](docs/sources-and-privacy.md) работают в Android, Linux и Windows.
В Web доступны каталог и библиотека, но поиск видео через эти модули отключён.

Для Linux AppImage:

```bash
chmod +x anishka-linux-x86_64.AppImage
./anishka-linux-x86_64.AppImage
```

Для Arch Linux из исходников:

```bash
git clone https://github.com/finesoldat1k/anishka.git
cd anishka
makepkg -si
```

Рецепт использует совместимый Flutter 3.50.3 или новее из PATH, а при его
отсутствии один раз подготавливает базовый SDK в постоянном кэше. Повторная сборка использует этот SDK
и скачанные зависимости. [Выбор SDK, кэши и обновление →](docs/installation.md#linux-пакет-arch)

[Все способы установки, обновление и особенности платформ →](docs/installation.md)

## Что умеет приложение

- **Поиск и каталог.** Онгоинги, общий каталог с бесконечной прокруткой,
  фильтры по формату, статусу, году, оценке и жанру, история поиска и посещений.
- **Переводы в одном месте.** AniLibria, Yani, Kodik, HDRezka, AnimeVost,
  SameBand, AnimeLib и Sibnet. Поиск и переключатель языка работают внутри
  выбранной видеобиблиотеки. Часто выбираемые библиотеки поднимаются выше.
- **Плеер.** HLS и MP4, доступные качества и дорожки,
  субтитры, скорость 0,25–2×, список серий, перемотка с предпросмотром,
  настраиваемый пропуск заставки и восстановление соединения.
- **Библиотека и прогресс.** «Смотрю», «В планах», «Просмотрено», избранное,
  просмотренные серии и позиция. Продолжить просмотр можно и без закладки.
- **Оформление и управление.** Быстрая настройка при первом запуске, девять
  палитр, редактор CSS-тем, размеры текста, значков и карточек, плотность
  интерфейса. Мышь, клавиатура, сенсорный экран, адаптивные сетка и список.
- **Перенос данных.** Библиотека, прогресс, настройки и пользовательские
  темы переносятся резервной JSON-копией.
- **Discord Rich Presence.** В Linux и Windows — текущий раздел, аниме,
  серия и время в приложении. Активность включена по умолчанию и отключается
  в «О приложении». [Как работает и где менять фразы →](docs/discord.md)

Офлайн-загрузка серий и облачная синхронизация пока не реализованы.
Кэш изображений и метаданных не является офлайн-коллекцией видео.
Доступные направления развития перечислены в [плане](docs/roadmap.md).

## Посмотреть интерфейс

<p>
  <a href="docs/screenshots/search-desktop.png"><img src="docs/screenshots/search-desktop.png" alt="Поиск аниме" width="49%"></a>
  <a href="docs/screenshots/anime-details.png"><img src="docs/screenshots/anime-details.png" alt="Описание аниме и переход к просмотру" width="49%"></a>
</p>
<p>
  <a href="docs/screenshots/setup-theme.png"><img src="docs/screenshots/setup-theme.png" alt="Быстрая настройка и выбор темы" width="49%"></a>
  <a href="docs/screenshots/settings-themes.png"><img src="docs/screenshots/settings-themes.png" alt="Встроенные темы и редактор оформления" width="49%"></a>
</p>

![Плеер анишки](docs/screenshots/player.png)

[Полная галерея: онгоинги, библиотека, переводы, серии, плеер и телефон →](docs/screenshots/README.md)

## Сообщество

Заходите в [официальный Discord анишки](https://discord.com/invite/rnETzBpX):
обсуждать любимые тайтлы, делиться находками, следить за обновлениями
и предлагать идеи для приложения. Приглашение также доступно в
**Настройки → О приложении**.

Если нашли ошибку, [опишите её в Issues](https://github.com/finesoldat1k/anishka/issues)
по [инструкции](CONTRIBUTING.md#сообщить-об-ошибке), чтобы её было проще воспроизвести.

## Разобраться

| Хочу… | Куда перейти |
| --- | --- |
| Запустить приложение и начать просмотр | [Быстрый старт](docs/getting-started.md) |
| Понять каталог, поиск и библиотеку | [Поиск и библиотека](docs/catalog-and-library.md) |
| Выбрать озвучку, качество или субтитры | [Просмотр и плеер](docs/playback.md) |
| Настроить внешний вид и поведение | [Настройки](docs/settings.md) · [CSS-темы](docs/themes.md) |
| Перенести библиотеку на другое устройство | [Данные и резервные копии](docs/data-and-backups.md) |
| Вступить в сообщество или настроить активность | [Официальный Discord](https://discord.com/invite/rnETzBpX) · [Rich Presence](docs/discord.md) |
| Узнать, откуда берутся видео и куда идут запросы | [Источники и приватность](docs/sources-and-privacy.md) |
| Решить проблему | [Помощь](docs/troubleshooting.md) |
| Собрать приложение или помочь проекту | [Разработка](docs/development/README.md) · [Участие](CONTRIBUTING.md) |

## Собрать из исходников

Проект требует **Flutter 3.50.3 или новее** и Dart **3.14.2 или новее**
до версии 4.0.0. Версия 3.50.3 указана в `.fvmrc`, CI и рецепте Arch как
базовая. Более новые совместимые версии проходят проверку без изменения проекта.

```bash
git clone https://github.com/finesoldat1k/anishka.git
cd anishka
python3 tool/check_flutter_version.py
flutter pub get
flutter run -d linux
```

Linux требует инструменты сборки GTK и libmpv; Windows собирается на Windows,
Android — с Android SDK/NDK. Команды для каждой платформы, проверки и упаковка
описаны в [руководстве разработчика](docs/development/README.md).

## Данные, источники и лицензия

Библиотека, история и настройки хранятся локально. Приложение не добавляет
собственную рекламу и аналитику; обращения к каталогу, изображениям, видео
и субтитрам получают соответствующие сторонние сервисы. Прокси изображений
включён по умолчанию и настраивается в разделе «Данные».
Настольная версия также может [показывать активность в Discord](docs/discord.md#какие-сведения-передаются).

Общедоступность источника не означает свободную лицензию на его материалы.
Постеры, описания, видео и названия принадлежат соответствующим авторам
и правообладателям; реклама внутри потока может зависеть от источника.

Исходный код анишки распространяется под [GNU GPL v3](LICENSE). Отдельные сведения
о [шрифтах](assets/fonts), [логотипах озвучек](assets/voiceovers/README.md)
и [локальных зависимостях](docs/development/architecture.md#локальные-зависимости)
собраны в документации. [Подробнее об источниках и приватности →](docs/sources-and-privacy.md)
