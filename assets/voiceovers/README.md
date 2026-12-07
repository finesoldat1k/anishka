# Логотипы озвучек

Небольшие растровые копии логотипов используются только для обозначения студий
и команд озвучивания. Права на названия и изображения принадлежат их владельцам;
наличие логотипа не означает сотрудничество с анишкой.

Изображения добавлены 2 декабря 2026 года. Они приведены к PNG 128 × 128:
исходное соотношение сторон сохранено, вокруг знака оставлен одинаковый прозрачный
отступ. Белая подложка удалена, светлые детали самих логотипов сохранены.
Монохромный знак SameBand при показе использует цвет текста текущей темы.
SVG и ICO преобразованы в PNG, чтобы не зависеть
от поддержки этих форматов декодером на конкретной платформе.

| Файл | Сайт команды | Источник изображения |
| --- | --- | --- |
| `anilibria.png` | `https://anilibria.top/` | `https://anilibria.top/favicon.ico` |
| `anidub.png` | `https://anidub.com/` | `https://www.google.com/s2/favicons?domain=anidub.com&sz=128` |
| `animevost.png` | `https://animevost.org/` | `https://www.google.com/s2/favicons?domain=animevost.org&sz=128` |
| `anistar.png` | `https://anistar.org/` | `https://www.google.com/s2/favicons?domain=anistar.org&sz=128` |
| `animedia.png` | `https://animedia.online/` | `https://animedia.online/templates/Animedia1/images/favicon.svg` |
| `anibaza.png` | `https://anibaza.ru/` | `https://anibaza.ru/static/core/images/brand/icon-192.8467af89664c.png` |
| `dreamcast.png` | `https://dreamerscast.com/` | `https://dreamerscast.com/favicon.ico` |
| `shiza.png` | `https://shiza-project.com/` | `https://www.google.com/s2/favicons?domain=shiza-project.com&sz=128` |
| `sameband.png` | `https://sameband.studio/` | `https://www.google.com/s2/favicons?domain=sameband.studio&sz=128` |

Для недоступных напрямую сайтов использованы сохранённые публичные значки сайтов.
Все изображения поставляются с приложением: сетевые обращения к этим адресам
во время показа встроенных логотипов не выполняются.

Сопоставление названий и вариантов написания находится в
[`lib/data/models/voiceover_brand.dart`](../../lib/data/models/voiceover_brand.dart). Новая команда добавляется отдельной
записью с точными псевдонимами и PNG-файлом; совпадение только по части слова
не используется. Совместная озвучка нескольких команд остаётся самостоятельным
вариантом, если в каталоге нет отдельной записи для неё.
