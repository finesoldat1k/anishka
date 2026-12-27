# Внешние JS-источники

> Встроенные и пользовательские JS-источники работают в Linux, Windows и Android.
> Каждая операция выполняется в отдельном процессе QuickJS-ng.

## Назначение

Все видеопровайдеры — встроенные и пользовательские — подключаются через
JavaScript-модули. Встроенные адаптеры (AniLibria, AnimeVost, Yani, Kodik,
HDRezka, SameBand, Sibnet и AniLibMe) входят в пакет `anishka`.
Общая инфраструктура воспроизведения, кэш качества и UI-плеер остаются частью
приложения, но разрешение embed-страниц выполняется JS-модулями. Dart-провайдеры
и embed-resolvers не используются как fallback для поиска или playback.

## Папка источников

Откройте **Настройки → Источники → Папка источников**. В Windows путь показан
в настройках, в Linux по умолчанию это `~/.local/share/com.finesoldatik.anishka/sources/`
(вместо `~/.local/share` может использоваться `XDG_DATA_HOME`). В Android
системный файловый менеджер открывает документы приложения. Если менеджер
не поддерживает работу с такими папками, используйте «Установить JSON-модуль».

```text
sources/
├── anishka/
│   ├── manifest.json
│   ├── anilibria.js
│   ├── animevost.js
│   ├── yani.js
│   ├── kodik.js
│   ├── hdrezka.js
│   ├── sameband.js
│   ├── anilibme.js
│   └── sibnet.js
└── community/
    ├── manifest.json
    └── example.js
```

При первом запуске приложение создаёт `sources` рядом с `themes` и копирует
туда [стандартный пакет](../../assets/source_modules/manifest.json) из ресурсов.
Уже существующая папка `anishka` не перезаписывается. Чтобы установить чистую
копию из текущей сборки, закройте приложение и переместите `anishka` за пределы
`sources` перед следующим запуском.

Для установки своего пакета скопируйте его папку в `sources`. Реестр читает
`manifest.json` каждой подпапки, затем только указанные в нём скрипты.
Порядок: `anishka`, затем остальные каталоги по имени, внутри — порядок
`modules`. Исправления, добавления и удаления подхватываются автоматически.
В настройках раскройте пакет, чтобы увидеть версии, имена скриптов, разрешённые
домены, решения о доверии и ошибки. Кнопка обновления перечитывает пакеты
с диска без запуска скриптов и запросов к серверам.

Пример `sources/community/manifest.json`:

```json
{
  "format": "anishka.source-package",
  "version": 1,
  "id": "community",
  "name": "community",
  "packageVersion": "1.0.0",
  "description": "дополнительные видеобиблиотеки",
  "author": "community",
  "modules": [
    {
      "abi": 1,
      "id": "example",
      "displayName": "example",
      "version": "1.0.0",
      "homepage": "https://example.org",
      "hosts": ["example.org"],
      "script": "example.js"
    }
  ]
}
```

`id` пакета совпадает с именем папки, `id` модуля уникален среди всех пакетов.
Оба — до 64 символов (`a-z`, цифры, `.`, `_`, `-`), начинаются с буквы или
цифры. Идентификаторы штатных модулей зарезервированы. `hosts` — список
HTTPS-хостов без схемы, порта и wildcard. `modules` содержит 1–64 записи.
`script` указывает имя соседнего файла `.js`. Подкаталоги, абсолютные пути
и символические ссылки не поддерживаются. Манифест и каждый скрипт — UTF-8,
до 256 КБ на файл. Ошибка в одном модуле не отключает исправные записи.

Для совместимости кнопка «установить json-модуль» принимает прежний JSON
одного модуля (до 1 МБ, поле `script` содержит код). Он сохраняется как
`sources/<id>/manifest.json` и `<id>.js`. Модули из прежнего
`source-modules/index.json` переносятся при запуске. Пакеты, установленные
копированием, можно удалить, переместив их папку за пределы `sources`.

## Контракт JavaScript

Скрипт не является ES-модулем: в нём запрещены `import` и `export`. Он
выполняется как обычный скрипт и должен присвоить `module.exports` или
`globalThis.anishkaSource` объект с операциями:

```js
module.exports = {
  async search(input) {
    const response = await api.request({
      url: 'https://example.org/api/search?q=' + encodeURIComponent(input.query),
      method: 'GET',
    });
    const rows = JSON.parse(response.text);
    return rows.map((row) => ({
      id: String(row.id),
      title: row.title,
      episodes: [],
    }));
  },

  async getSource({sourceId}) {
    const response = await api.request({
      url: 'https://example.org/api/releases/' + encodeURIComponent(sourceId),
    });
    return JSON.parse(response.text);
  },
};
```

Все операции необязательны. При открытии карточки приложение вызывает
`findSources`. Если модуль определил её, он сам выбирает релиз и возвращает
готовые серии; `null` и `[]` завершают поиск. Если функции нет, JS-обвязка
вызывает `findByShikimoriId` с вариантами названия (до трёх), а для модулей
без этой функции — `search`. Краткие записи без серий раскрываются через
`getSource`. Всё это выполняется в одном контексте с общим лимитом запросов
и времени. Остальные отсутствующие операции дают пустой результат.
Аргументы и результаты — обычные JSON-совместимые объекты:

| Операция | Вход | Результат |
| --- | --- | --- |
| `search` | `{query}` | массив источников |
| `findByShikimoriId` | `{shikimoriId, nameHint}` | массив источников |
| `findSources` | `{shikimoriId, queries}` | массив источников или `null` |
| `getSource` | `{sourceId}` | источник или `null` |
| `resolveStream` | `{sourceId, ordinal, quality}` | поток или `null` |

Источник содержит `id`, `title` и, при наличии, `episodes`. Эпизод может иметь
`ordinal`, `title`, `hls480`, `hls720`, `hls1080`, `resolverId`, `embedUrl`,
`streamHeaders` и `subtitles`. Модульный `resolverId` автоматически связывается
с самим модулем, поэтому `resolveStream` можно использовать для ленивых
подписанных URL и embed-страниц без Dart-resolver fallback. Результат
`resolveStream` содержит `url`, `headers`, `kind`
(`hls`, `dash`, `mp4` или `auto`), `quality`, `variants` и `subtitles`.

## Сеть и изоляция

В JavaScript нет `fetch`, `XMLHttpRequest`, WebSocket, `require`, `process`,
`Deno`, `Bun`, файловых API, platform channels или загрузчика модулей. Вызов
сети возможен только через переданный `api.request`. Проверки выполняются в
Dart, вне скрипта:

- разрешены только HTTPS URL объявленных хостов и их поддоменов;
- redirect проверяется после каждого перехода и не может выйти за allowlist;
- стандартная TLS-проверка выполняется обычным HTTP-клиентом приложения;
- разрешены только стандартные HTTP-методы, без `Cookie` и `Authorization`;
- пользовательский модуль ограничен 12 запросами на операцию, встроенный — 64;
  запросы сериализуются с межзапросной задержкой;
- тело запроса ограничено 512 КБ, ответ — 2 МБ; на запрос вместе с переходами
  и чтением тела отводится 8 секунд; `timeoutMs` позволяет сократить этот срок
  (250–8000 мс);
- на одну операцию создаётся отдельный процесс QuickJS с лимитом памяти движка
  64 МБ, стека 1 МБ и размера итогового сообщения 4 МБ. Через 20 секунд с
  учётом ожидания в очереди процесс принудительно завершается, сетевой клиент
  закрывается. Одновременно допускается восемь фоновых операций и ещё две для
  `resolveStream`.

Результаты дополнительно проверяются перед преобразованием в `UnifiedSource`,
`UnifiedEpisode` и `ResolvedStream`: ограничиваются размеры коллекций, номера
серий, URL, заголовки и варианты качества. Некорректный результат одного
модуля не отключает встроенные источники.

В [исполнитель](../../native/source_worker.c) статически включён движок
[QuickJS-ng](../../third_party/quickjs-ng/README.md). Он создаёт
`JS_NewRuntime` и `JS_NewContext` без расширений ввода-вывода и загрузчика
модулей. Скрипт передаёт запросы через очередь `api.request`; ответы приходят
как JSON-данные, а не исполняемый код. QuickJS и MuJS из `libmpv` используют
несовместимые функции `js_malloc` и `js_free`, поэтому их нельзя загружать в
одно адресное пространство. Аварийное завершение исполнителя означает ошибку
одной операции. Отсутствие исполнителя отключает видеомодули.

## Согласие пользователя

Автоматическое доверие получают только совпадающие с ресурсами сборки модули
базового пакета. Имя папки `anishka` само по себе не даёт привилегий.
Перед первым запуском
установленного пользователем модуля приложение показывает предупреждение с
названием, версией и allowlist хостов. Пользователь может разрешить или
запретить запуск; оба решения сохраняются и повторно не спрашиваются.

Решение хранится в `source-modules/trust.json` и привязано к SHA-256 отпечатку
точного текста скрипта, ABI, ID, версии и списка хостов. Если скрипт, версия или
сетевой allowlist изменились, старое решение не переносится — появляется новый
запрос согласия. Сбой сохранения решения блокирует запуск. На платформах без
проверенного runtime новые пакеты не устанавливаются; сохранённые ранее
метаданные могут отображаться, но провайдерами не становятся и не запускаются.

Согласие — это разрешение пользователя на запуск кода, а не доказательство
безопасности автора. Поэтому оно дополняется sandbox, лимитами runtime и
проверками сети; подпись сама по себе не считалась бы достаточной защитой.

## Платформы

| Платформа | Исполнитель |
| --- | --- |
| Linux | `bundle/lib/anishka_source_worker`, в AppImage — `usr/lib/anishka_source_worker` |
| Windows x64 | `anishka_source_worker.exe` рядом с `anishka.exe` |
| Android | `lib/<ABI>/libanishka_source_worker.so` из APK; система устанавливает его в `nativeLibraryDir` |

Android запускает файл как отдельную программу, а не загружает его через JNI.
До создания реестра `MainActivity` передаёт приложению путь к исполняемому файлу.
В Web, iOS и macOS `SourceModuleExecutor` недоступен и реестр видеопровайдеров пуст.

Перед включением новой платформы нужно проверить отдельной сборкой: deadline
бесконечного цикла и promise без результата, лимит памяти и результата,
отсутствие лишних host API, проверку redirect и получение playable
`UnifiedEpisode`.

## Проверка исполнителя

Linux:

```sh
flutter build linux --release -t lib/main.dart
ANISHKA_SOURCE_WORKER="$PWD/build/linux/x64/release/bundle/lib/anishka_source_worker" \
  flutter test --no-pub test/source_module*_test.dart test/source_package_test.dart
```

Windows (PowerShell):

```powershell
flutter build windows --release
$env:ANISHKA_SOURCE_WORKER = (Resolve-Path build/windows/x64/runner/Release/anishka_source_worker.exe).Path
python tool/ci_flutter_test.py --concurrency=1 test/source_module_runtime_test.dart test/source_module_playback_test.dart test/source_module_http_test.dart test/source_package_test.dart
```

Android (на отдельном тестовом эмуляторе, где можно переустанавливать приложение):

```sh
flutter test -d emulator-5554 integration_test/source_modules_test.dart
```

Проверки включают остановку процесса, лимиты, ограничения HTTP и путь от
предзагрузки карточки до потока для всех восьми плагинов на фиксированных
ответах. На Linux дополнительно проверяется конфликт символов с плеером.

В Actions на Windows и Android `tool/ci_flutter_test.py` сохраняет отчёт
`build/native-tests.jsonl` и выводит имя упавшего теста и ошибку в аннотациях
задания. Пропуск обязательного теста, пустой или незавершённый прогон
блокируют публикацию.

Для отдельной проверки на живых ответах после сборки (только поиск серий):

```sh
ANISHKA_PROBE_ID=59088 ANISHKA_PROBE_DISCOVERY_ONLY=1 \
  flutter test --no-pub tool/api_probe_test.dart --reporter expanded
```

Проверка использует временный каталог и сетевые настройки окружения. В отчёте
есть хосты, статусы, время ответа и число найденных вариантов, без полных URL.
