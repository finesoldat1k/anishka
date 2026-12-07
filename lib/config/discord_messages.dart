/// Все тексты Discord — здесь. После правки пересоберите приложение.
///
/// Шаблоны: {title} — аниме, {episode} — номер серии, {voice} — озвучка,
/// {list} — список библиотеки, {section} — раздел настроек,
/// {playback} — серия, состояние плеера и озвучка, соединённые separator.
/// Подстановки и готовый статус автоматически приводятся к нижнему регистру.
typedef DiscordActivityTemplate = ({String details, String state});

abstract final class DiscordMessages {
  // Разделы приложения: details — первая строка, state — вторая.
  static const catalog = (
    details: 'выбирает аниме для уютного вечера',
    state: 'каталог · портал в новые миры',
  );
  static const library = (
    details: 'перебирает свою аниме-полочку',
    state: '{list} · личная коллекция',
  );
  static const search = (
    details: 'ловит то самое аниме',
    state: 'поиск · в ожидании новой истории',
  );
  static const ongoing = (
    details: 'высматривает свежую серию',
    state: 'онгоинги · на одной волне с сезоном',
  );
  static const welcome = (
    details: 'обустраивает свой аниме-уголок',
    state: 'первые шаги с анишкой',
  );
  static const settings = (
    details: 'наводит уют в анишке',
    state: 'настройки · {section}',
  );
  static const anime = (
    details: 'осматривает аниме-страничку',
    state: '{title}',
  );
  static const voices = (
    details: 'выбирает озвучку',
    state: '{title}',
  );
  static const episodes = (
    details: 'выбирает серию',
    state: '{title}',
  );
  static const related = (
    details: 'исследует связанные релизы',
    state: '{title}',
  );
  static const openingPlayer = (
    details: 'занимает место в первом ряду',
    state: 'плеер · аниме вот-вот начнётся',
  );
  static const idle = (
    details: 'анишка — аниме без лишнего',
    state: 'в своём аниме-мире',
  );

  // Плеер: состояние идёт перед озвучкой, чтобы длинное имя студии
  // не вытеснило паузу или загрузку из ограниченной строки Discord.
  static const playback = (details: '{title}', state: '{playback}');
  static const episode = 'серия {episode}';
  static const voice = 'озвучка {voice}';
  static const playing = 'ещё одна серия ♡';
  static const paused = 'пауза на чай';
  static const buffering = 'призывает кадры';
  static const completed = 'серия в сердечке ♡';
  static const embed = 'смотрит в плеере источника';
  static const separator = ' · ';
  static const unknownTitle = 'новая аниме-история';
  static const settingsSection = 'свой уголок';
  static const appTooltip = 'анишка — аниме без лишнего';
  static const communityButton = 'в дискорд анишки ♡';

  // Карточка в «о приложении» и сообщения о подключении.
  static const communityTitle = 'официальный discord';
  static const communitySubtitle = 'свой уголок для любителей аниме';
  static const communityDescription =
      'залетайте обсуждать любимые тайтлы, делиться находками и ждать новые '
      'серии вместе. здесь же — новости анишки, ваши идеи и помощь с приложением.';
  static const joinButton = 'зайти на сервер';
  static const copyButton = 'скопировать приглашение';
  static const openFailed =
      'не удалось открыть discord. скопируйте ссылку и откройте её в браузере.';
  static const inviteCopied = 'приглашение скопировано';
  static const copyFailed = 'не удалось скопировать приглашение';
  static const activityLabel = 'активность в discord';
  static const activityDescription =
      'делиться своим аниме-настроением, текущим разделом и временем в приложении';
  static const supportedPlatforms =
      'доступна в приложении для linux и windows с запущенным discord';
  static const connected = 'на связи с discord · делимся аниме-настроением';
  static const connecting = 'знакомим анишку с discord…';
  static const waiting = 'ждём discord · подключимся, как только он проснётся';
  static const disabled = 'активность скрыта';
  static const updateFailed =
      'связь с discord потерялась · скоро попробуем снова';
  static const saveFailed =
      'активность скрыта · не удалось сохранить настройку';
  static const unsupported = 'discord недоступен на этой платформе';

  /// Одна подстановка за проход: фигурные скобки в названии аниме
  /// остаются частью названия, даже если совпали с именем шаблона.
  static String format(String template, Map<String, Object> values) =>
      template.replaceAllMapped(
        RegExp(r'\{([a-z]+)\}'),
        (match) => values[match[1]]?.toString() ?? match[0]!,
      );
}
