const site = 'https://video.sibnet.ru';
const yaniApi = 'https://api.yani.tv';

function decodeHtml(value) {
  return String(value ?? '').replace(/&amp;/g, '&').replace(/&quot;/g, '"')
    .replace(/&#0*39;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&nbsp;/g, ' ');
}

function textOf(value) {
  return decodeHtml(String(value ?? '').replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim());
}

function attr(html, name) {
  const re = new RegExp('(?:^|\\s)' + name + '\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s>]+))', 'i');
  const match = re.exec(html);
  return match ? decodeHtml(match[1] ?? match[2] ?? match[3] ?? '') : '';
}

function absolute(value) {
  const text = String(value ?? '').trim();
  if (!text) return null;
  if (/^https?:\/\//i.test(text)) return text;
  if (text.startsWith('//')) return 'https:' + text;
  return site + (text.startsWith('/') ? text : '/' + text);
}

function cp1251Query(value) {
  const bytes = [];
  for (const character of String(value)) {
    const code = character.codePointAt(0);
    if (code < 0x80) bytes.push(code);
    else if (code >= 0x0410 && code <= 0x044f) bytes.push(code - 0x0350);
    else if (code === 0x0401) bytes.push(0xa8);
    else if (code === 0x0451) bytes.push(0xb8);
    else bytes.push(0x3f);
  }
  return bytes.map((byte) => {
    if (byte === 0x20) return '+';
    const char = String.fromCharCode(byte);
    return /[A-Za-z0-9_.~-]/.test(char) ? char : '%' + byte.toString(16).padStart(2, '0').toUpperCase();
  }).join('');
}

async function get(url, headers = {}) {
  try {
    const response = await api.request({
      url,
      headers: { accept: 'text/html,application/json,*/*;q=0.8', referer: site + '/', ...headers },
    });
    return response.status >= 200 && response.status < 300 ? response : null;
  } catch (_) {
    return null;
  }
}

async function resolveEmbed(input) {
  const url = String(input?.sourceId ?? '').trim();
  if (!/^https:\/\/(?:[a-z0-9-]+\.)*sibnet\.ru\//i.test(url)) return null;
  const response = await get(url, { referer: url });
  if (!response) return null;
  const body = String(response.text ?? '').replace(/\\\//g, '/');
  const path = /["'](\/v\/[^"']+)["']/.exec(body)?.[1]
    ?? /(?:src|file)\s*[:=]\s*["']((?:https?:)?\/\/[^"']+?\.mp4(?:\?[^"']*)?)["']/i.exec(body)?.[1];
  if (!path) return null;
  const streamUrl = /^https?:\/\//i.test(path)
    ? path
    : path.startsWith('//') ? 'https:' + path : site + (path.startsWith('/') ? path : '/' + path);
  return {
    url: streamUrl,
    kind: 'mp4',
    headers: { Referer: url, 'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36' },
  };
}

function videoId(url) {
  const match = /(?:^|\/)video(\d+)(?:[-/]|$)/i.exec(url);
  if (match) return match[1];
  const query = /[?&]videoid=(\d+)/i.exec(url);
  return query?.[1] ?? null;
}

function parseVideos(html) {
  const seen = new Set();
  const result = [];
  const re = /<a\b[^>]*href=["'][^"']+["'][^>]*>[\s\S]*?<\/a>/gi;
  for (const match of html.matchAll(re)) {
    const opening = /^<a\b[^>]*>/i.exec(match[0])?.[0] ?? '';
    const url = absolute(attr(opening, 'href'));
    const id = videoId(url ?? '');
    if (!id || seen.has(id)) continue;
    const image = /<img\b[^>]*>/i.exec(match[0])?.[0] ?? '';
    const title = attr(opening, 'title') || attr(image, 'alt') || textOf(match[0]);
    if (!title) continue;
    seen.add(id);
    result.push({ id, title, poster: absolute(attr(image, 'data-src') || attr(image, 'src')) });
  }
  return result;
}

function titleScore(title, query) {
  const norm = (value) => String(value).toLowerCase().replace(/ё/g, 'е')
    .replace(/\[[^\]]*\]|\([^)]*\)/g, ' ').replace(/[^a-zа-я0-9]+/g, ' ')
    .replace(/\s+/g, ' ').trim();
  const a = norm(title), b = norm(query);
  if (!a || !b) return 0;
  if (a === b) return 100;
  if (a.includes(b) || b.includes(a)) return 60;
  return [...new Set(a.split(' '))].filter((word) => b.split(' ').includes(word)).length * 10;
}

function parseMatch(video, query) {
  const title = video.title;
  if (/трейлер|тизер|превью|анонс|обзор|реакци|нарезк|опенинг|эндинг|\b(?:trailer|teaser|preview|amv|opening|ending)\b/i.test(title)) return null;
  const episodeMatch = /(?:серия|серии|сер\.?|эпизод|episode|ep\.?)\s*[№#]?\s*(\d+)|\bs\d+\s*e(\d+)\b/i.exec(title)
    ?? /(?:^|\s)(\d+)\s*(?:серия|серии|сер\.?|эпизод|episode)(?=$|\s)/i.exec(title);
  const ordinal = Number(episodeMatch?.[1] ?? episodeMatch?.[2] ?? 0);
  if (!ordinal) return null;
  const seasonPattern = /(?:сезон|season)\s*(\d+)|(\d+)\s*(?:сезон|season)|\bs(\d+)\s*e\d+/i;
  const seasonMatch = seasonPattern.exec(title);
  const requestedSeason = seasonPattern.exec(query);
  const season = Number(
    seasonMatch?.[1] ?? seasonMatch?.[2] ?? seasonMatch?.[3]
      ?? requestedSeason?.[1] ?? requestedSeason?.[2] ?? requestedSeason?.[3] ?? 1,
  );
  const clean = title.replace(/\[[^\]]*\]|\([^)]*\)/g, ' ')
    .replace(/(?:серия|серии|сер\.?|эпизод|episode|ep\.?)\s*[№#]?\s*\d+|\bs\d+\s*e\d+\b/ig, ' ')
    .replace(/\s+/g, ' ').trim();
  if (titleScore(clean, query) <= 0) return null;
  const groups = [...title.matchAll(/\[([^\]]+)\]|\(([^)]+)\)/g)];
  const studio = groups.map((item) => item[1] ?? item[2] ?? '')
    .map((value) => value.trim())
    .find((value) => value && !/^\d{3,4}p?$|^(?:hd|full hd|fhd|uhd|4k|rus|ru|sub|tv|рус|субтитры|озвучка|дубляж|фильм|movie)$/i.test(value)
      && !/(?:сезон|season|серия|сер\.?|эпизод|episode|\bs\d+\s*e\d+)/i.test(value))
    ?? /(?:озвучка|дубляж)\s*[:\-]?\s*(.+)$/i.exec(title)?.[1]?.trim()
    ?? 'sibnet';
  return { track: studio, ordinal, season, video };
}

function sourceId(queries, track) {
  return 'sibnet:direct:' + encodeURIComponent(JSON.stringify({ queries, track }));
}

async function directSources(queries) {
  const titles = [...new Set(queries.map((item) => String(item ?? '').trim()).filter(Boolean))].slice(0, 3);
  const tracks = new Map();
  for (const query of titles) {
    const encoded = cp1251Query(query);
    const response = await get(`${site}/search.php?text=${encoded}&panel=open&inname=1&intext=1&inkeyw=1&inalbom=0`);
    if (!response) continue;
    for (const video of parseVideos(response.text)) {
      const match = parseMatch(video, query);
      if (!match) continue;
      const trackKey = `${match.season}:${match.track}`;
      if (!tracks.has(trackKey)) tracks.set(trackKey, new Map());
      const byOrdinal = tracks.get(trackKey);
      if (!byOrdinal.has(match.ordinal)) byOrdinal.set(match.ordinal, match);
    }
  }
  return [...tracks.entries()].map(([trackKey, byOrdinal]) => {
    const matches = [...byOrdinal.values()].sort((a, b) => a.ordinal - b.ordinal);
    return {
      id: sourceId(titles, trackKey),
      title: matches[0]?.track ?? trackKey,
      subtitle: 'sibnet',
      episodeCount: matches.length,
      episodes: matches.map((match) => ({
        id: `sibnet:video:${match.video.id}`,
        ordinal: match.ordinal,
        title: `серия ${match.ordinal}`,
        posterUrl: match.video.poster,
        embedUrl: `${site}/shell.php?videoid=${match.video.id}`,
        embedLabel: 'sibnet',
        resolverSource: 'sibnet',
        resolverId: `${site}/shell.php?videoid=${match.video.id}`,
      })),
      requiresResolution: true,
    };
  });
}

async function yaniAnime(query, shikimoriId) {
  try {
    const response = await api.request({ url: `${yaniApi}/anime?q=${encodeURIComponent(query)}&limit=24`, headers: { accept: 'application/json' } });
    if (response.status < 200 || response.status >= 300) return null;
    const data = JSON.parse(response.text);
    const items = Array.isArray(data?.response) ? data.response : Array.isArray(data) ? data : [];
    return items.find((item) => Number(item?.remote_ids?.shikimori_id) === shikimoriId && Number(item?.anime_id ?? item?.id) > 0) ?? null;
  } catch (_) { return null; }
}

function resolverKind(url) {
  const host = String(url).replace(/^https?:\/\//i, '').split(/[/:?#]/)[0].toLowerCase();
  if (/kodik|anivod|aniqit/.test(host)) return 'kodik';
  if (host.includes('aniboom')) return 'aniboom';
  if (host.includes('sibnet')) return 'sibnet';
  if (/cdnvideohub|animego/.test(host)) return 'cdnvideohub';
  if (host.includes('aksor')) return 'aksor';
  if (host.includes('alloha')) return 'alloha';
  return null;
}

async function yaniSources(anime) {
  const id = Number(anime?.anime_id ?? anime?.id);
  if (!id) return [];
  let details, videos;
  try {
    const [detailResponse, videoResponse] = await Promise.all([
      api.request({ url: `${yaniApi}/anime/${id}`, headers: { accept: 'application/json' } }),
      api.request({ url: `${yaniApi}/anime/${id}/videos`, headers: { accept: 'application/json' } }),
    ]);
    details = JSON.parse(detailResponse.text);
    const body = JSON.parse(videoResponse.text);
    videos = Array.isArray(body?.response) ? body.response : Array.isArray(body) ? body : [];
  } catch (_) { return []; }
  const groups = new Map();
  for (const item of videos) {
    const url = String(item?.iframe_url ?? '');
    const kind = resolverKind(url);
    const studio = String(item?.data?.dubbing ?? '').trim().replace(/^(?:озвучка\s*:?|дубляж)\s*/i, '').trim();
    const ordinal = Number(item?.number);
    if (kind !== 'sibnet' || !studio || !ordinal) continue;
    const data = item?.data && typeof item.data === 'object' ? item.data : {};
    const translation = {
      translationType: data.translation_type ?? null,
      audioLanguage: data.audio_language ?? null,
      language: data.language ?? null,
      subtitleLanguage: data.subtitle_language ?? null,
    };
    const translationKey = [translation.translationType, translation.audioLanguage, translation.language, translation.subtitleLanguage]
      .some(Boolean) ? [translation.translationType, translation.audioLanguage, translation.language, translation.subtitleLanguage].join(':') : '';
    const key = translationKey ? `${studio}::${translationKey}` : studio;
    if (!groups.has(key)) groups.set(key, { studio, translation, episodes: [] });
    groups.get(key).episodes.push({
      id: `sibnet:yani:${id}:${ordinal}`, ordinal, title: `серия ${ordinal}`,
      embedUrl: url, embedLabel: item?.data?.player ?? kind,
      resolverSource: kind, resolverId: url,
      duration: Number(item.duration) || null,
    });
  }
  return [...groups.values()].map((group) => ({
    id: `sibnet:yani:${id}:${encodeURIComponent(group.studio + (group.translation.translationType || group.translation.audioLanguage || group.translation.language || group.translation.subtitleLanguage ? '::' + [group.translation.translationType, group.translation.audioLanguage, group.translation.language, group.translation.subtitleLanguage].join(':') : ''))}`,
    title: group.studio,
    subtitle: 'sibnet · зеркала yani',
    episodeCount: group.episodes.length,
    episodes: group.episodes,
    requiresResolution: true,
    ...group.translation,
  }));
}

async function allSources(queries, shikimoriId) {
  const indexed = [];
  for (const query of queries.slice(0, 3)) {
    const anime = await yaniAnime(query, shikimoriId);
    if (anime) { indexed.push(...await yaniSources(anime)); break; }
  }
  const direct = await directSources(queries);
  const known = new Set(indexed.flatMap((source) => source.episodes.map((episode) => /videoid=(\d+)/.exec(episode.embedUrl ?? '')?.[1]).filter(Boolean)));
  for (const source of direct) {
    const episodes = source.episodes.filter((episode) => !known.has(/[?&]videoid=(\d+)/.exec(episode.embedUrl ?? '')?.[1]));
    if (episodes.length) indexed.push({ ...source, episodes, episodeCount: episodes.length });
  }
  return indexed;
}

module.exports = {
  async search(input) {
    const query = String(input?.query ?? '').trim();
    return query ? directSources([query]) : [];
  },
  async findByShikimoriId(input) {
    const query = String(input?.nameHint ?? '').trim();
    return query ? allSources([query], Number(input?.shikimoriId)) : [];
  },
  async findSources(input) {
    const queries = Array.isArray(input?.queries) ? input.queries.map(String).slice(0, 3) : [];
    return allSources(queries, Number(input?.shikimoriId));
  },
  async getSource(input) {
    const sourceId = String(input?.sourceId ?? '');
    if (sourceId.startsWith('sibnet:direct:')) {
      try {
        const payload = JSON.parse(decodeURIComponent(sourceId.slice('sibnet:direct:'.length)));
        const sources = await directSources(Array.isArray(payload.queries) ? payload.queries : []);
        return sources.find((source) => source.id === sourceId) ?? null;
      } catch (_) { return null; }
    }
    const match = /^sibnet:yani:(\d+):(.+)$/.exec(sourceId);
    if (match) {
      const anime = { anime_id: Number(match[1]) };
      return (await yaniSources(anime)).find((source) => source.id === sourceId) ?? null;
    }
    return null;
  },
  resolveStream: resolveEmbed,
};
