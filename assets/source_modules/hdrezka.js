const base = 'https://hdrezka-home.tv';
const streamReferer = base + '/';
const userAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

function decodeHtml(value) {
  return String(value ?? '').replace(/&(#x[0-9a-f]+|#\d+|amp|quot|apos|lt|gt|nbsp);/gi, (all, token) => {
    const key = token.toLowerCase();
    if (key === 'amp') return '&';
    if (key === 'quot') return '"';
    if (key === 'apos') return "'";
    if (key === 'lt') return '<';
    if (key === 'gt') return '>';
    if (key === 'nbsp') return ' ';
    const code = key.startsWith('#x') ? parseInt(key.slice(2), 16) : parseInt(key.slice(1), 10);
    return Number.isFinite(code) ? String.fromCodePoint(code) : all;
  });
}

function textOf(html) {
  return decodeHtml(String(html ?? '').replace(/<script\b[^>]*>[\s\S]*?<\/script\s*>/gi, ' ')
    .replace(/<style\b[^>]*>[\s\S]*?<\/style\s*>/gi, ' ')
    .replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim());
}

function attr(html, name) {
  const re = new RegExp('(?:^|\\s)' + name + '\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s>]+))', 'i');
  const match = re.exec(html);
  return match ? decodeHtml(match[1] ?? match[2] ?? match[3] ?? '') : '';
}

function absolute(value, baseUrl = base) {
  const text = String(value ?? '').trim();
  if (!text) return null;
  if (/^https?:\/\//i.test(text)) return text;
  if (text.startsWith('//')) return 'https:' + text;
  const root = /^(https?:\/\/[^/]+)/i.exec(String(baseUrl))?.[1] ?? base;
  if (text.startsWith('/')) return root + text;
  const cleanBase = String(baseUrl).split(/[?#]/)[0];
  const slash = cleanBase.lastIndexOf('/');
  const directory = cleanBase.endsWith('/') ? cleanBase : cleanBase.slice(0, slash + 1);
  return directory + text;
}

async function request(path, options = {}) {
  try {
    const response = await api.request({
      url: path.startsWith('http') ? path : base + path,
      method: options.method ?? 'GET',
      headers: {
        'user-agent': userAgent,
        accept: options.accept ?? 'text/html,application/xhtml+xml,application/json,*/*;q=0.8',
        ...(options.headers ?? {}),
      },
      ...(options.body == null ? {} : { body: options.body }),
    });
    return response.status >= 200 && response.status < 300 ? response : null;
  } catch (_) {
    return null;
  }
}

function titleScore(title, query) {
  const norm = (value) => String(value).toLowerCase().replace(/ё/g, 'е')
    .replace(/\[[^\]]*\]|\([^)]*\)/g, ' ').replace(/[^a-zа-я0-9]+/g, ' ')
    .replace(/\s+/g, ' ').trim();
  const a = norm(title), b = norm(query);
  if (!a || !b) return 0;
  if (a === b) return 100;
  if (a.includes(b) || b.includes(a)) return 60;
  return [...new Set(a.split(' '))].filter((part) => b.split(' ').includes(part)).length * 10;
}

async function search(input) {
  const query = String(input?.query ?? '').trim();
  if (!query) return [];
  const response = await request('/search/?do=search&subaction=search&q=' + encodeURIComponent(query));
  if (!response) return [];
  const html = response.text;
  const starts = [...html.matchAll(/<div\b[^>]*class=["'][^"']*\bb-content__inline_item(?=[\s"'])[^"']*["'][^>]*>/gi)];
  const results = [];
  for (let i = 0; i < starts.length; i++) {
    const start = starts[i].index;
    const end = starts[i + 1]?.index ?? Math.min(html.length, start + 12000);
    const card = html.slice(start, end);
    const opening = starts[i][0];
    const titleContainer = /<div\b[^>]*class=["'][^"']*\bb-content__inline_item-link\b[^"']*["'][^>]*>([\s\S]*?)<\/div>/i.exec(card);
    const titleArea = titleContainer?.[1] ?? card;
    const anchor = /<a\b[^>]*href=["'][^"']+["'][^>]*>([\s\S]*?)<\/a>/i.exec(titleArea);
    const linkTag = anchor ? /^<a\b[^>]*>/i.exec(anchor[0])?.[0] : '';
    const url = absolute(attr(opening, 'data-url') || attr(linkTag ?? '', 'href'));
    const title = textOf(anchor?.[1] ?? '');
    if (!url || !title) continue;
    const imageTag = /<img\b[^>]*>/i.exec(card)?.[0] ?? '';
    const info = textOf(/<span\b[^>]*class=["'][^"']*\binfo\b[^"']*["'][^>]*>([\s\S]*?)<\/span>/i.exec(card)?.[1] ?? '');
    results.push({
      id: `hdrezka::${encodeURIComponent(url)}::0`,
      title,
      subtitle: info ? `hdrezka · ${info}` : 'hdrezka',
      logoUrl: absolute(attr(imageTag, 'src')),
      requiresResolution: true,
    });
  }
  return results;
}

function parsePage(html, pageUrl) {
  const title = textOf(/<div\b[^>]*class=["'][^"']*b-post__title[^"']*["'][^>]*>[\s\S]*?<h1\b[^>]*>([\s\S]*?)<\/h1>/i.exec(html)?.[1] ?? '');
  const description = textOf(/<div\b[^>]*class=["'][^"']*b-post__description_text[^"']*["'][^>]*>([\s\S]*?)<\/div>/i.exec(html)?.[1] ?? '');
  const image = /<img\b[^>]*data-caption-title[^>]*>/i.exec(html)?.[0] ?? '';
  const favs = attr(/<input\b[^>]*id=["']ctrl_favs["'][^>]*>/i.exec(html)?.[0] ?? '', 'value');
  const translations = [];
  const listRe = /<li\b[^>]*class=["'][^"']*b-translator__item[^"']*["'][^>]*>([\s\S]*?)<\/li>/gi;
  for (const match of html.matchAll(listRe)) {
    const opening = /^<li\b[^>]*>/i.exec(match[0])?.[0] ?? '';
    translations.push({ title: attr(opening, 'title') || textOf(match[1]), id: attr(opening, 'data-translator_id') });
  }
  let mediaId = 0, defaultTranslatorId = '';
  for (const script of html.matchAll(/<script\b[^>]*>([\s\S]*?)<\/script\s*>/gi)) {
    if (!/initCDN(?:Series|Movies)Events/.test(script[1])) continue;
    const args = /initCDN(?:Series|Movies)Events\(\s*(\d+)\s*,\s*(\d+)/.exec(script[1]);
    if (args) { mediaId = Number(args[1]); defaultTranslatorId = args[2]; }
    break;
  }
  const episodes = [];
  const episodeRe = /<[^>]+class=["'][^"']*b-simple_episode__item[^"']*["'][^>]*>/gi;
  for (const match of html.matchAll(episodeRe)) {
    episodes.push({
      title: textOf(match[0]),
      seasonId: Number(attr(match[0], 'data-season_id')) || 0,
      episodeId: Number(attr(match[0], 'data-episode_id')) || 0,
      mediaId: Number(attr(match[0], 'data-id')) || 0,
    });
  }
  if (!mediaId) mediaId = episodes.find((episode) => episode.mediaId)?.mediaId ?? 0;
  return { title, description, thumbnail: absolute(attr(image, 'src')), favs, id: mediaId, defaultTranslatorId, translations, episodes, isSerial: episodes.length > 0, pageUrl };
}

function resolverPayload(page, translation, episode, isMovie) {
  return [
    'hdrezka', encodeURIComponent(page.pageUrl), encodeURIComponent(translation.id || page.defaultTranslatorId),
    encodeURIComponent(page.favs), encodeURIComponent(String(page.id)),
    encodeURIComponent(String(episode?.seasonId ?? 0)), encodeURIComponent(String(episode?.episodeId ?? 0)),
    isMovie ? '1' : '0',
  ].join('|');
}

function mapPage(page) {
  const translations = page.translations.length ? page.translations : [{ title: 'hdrezka', id: page.defaultTranslatorId }];
  return translations.map((translation) => {
    const episodes = page.isSerial
      ? page.episodes.map((episode, index) => ({
          id: `hdrezka:${page.id}:${translation.id}:${episode.seasonId}:${episode.episodeId}`,
          ordinal: episode.episodeId > 0 ? episode.episodeId : index + 1,
          title: episode.title || `серия ${index + 1}`,
          posterUrl: page.thumbnail,
          resolverId: resolverPayload(page, translation, episode, false),
        }))
      : [{
          id: `hdrezka:${page.id}:${translation.id}:movie`, ordinal: 1, title: 'фильм',
          posterUrl: page.thumbnail, resolverId: resolverPayload(page, translation, null, true),
        }];
    const title = translation.title || 'hdrezka';
    return {
      id: `hdrezka::${encodeURIComponent(page.pageUrl)}::${translation.id}`,
      title,
      subtitle: `hdrezka · ${page.title}`,
      episodeCount: episodes.length,
      episodes,
      requiresResolution: true,
    };
  });
}

async function loadPage(url) {
  const response = await request(url);
  if (!response) return null;
  const page = parsePage(response.text, response.url || url);
  // A browser check can be HTTP 200, but it isn't a release with no tracks.
  if (!page.id) throw new Error('invalid release page');
  return page;
}

function subtitles(raw, pageUrl) {
  let values = raw;
  if (typeof values === 'string') {
    const text = values.trim();
    try { values = JSON.parse(text); } catch (_) {
      const matches = [...text.matchAll(/\[([^\]]+)\]([^\[]+)/g)];
      values = matches.map((match) => ({ label: match[1], url: match[2].replace(/,\s*$/, '') }));
    }
  }
  if (!Array.isArray(values)) values = values && typeof values === 'object' ? Object.entries(values).map(([label, url]) => ({ label, url })) : [];
  return values.slice(0, 20).flatMap((item) => {
    const url = String(item?.url ?? item?.src ?? item?.file ?? '').trim();
    if (!url) return [];
    const resolved = absolute(url, pageUrl) ?? url;
    return [{
      url: resolved,
      title: item?.label ?? item?.title ?? item?.name ?? 'субтитры',
      language: item?.language ?? item?.lang ?? item?.srclang ?? '',
      headers: { Referer: streamReferer },
    }];
  });
}

function parseStreams(raw, pageUrl) {
  const streams = {};
  for (const part of String(raw ?? '').split(',')) {
    const match = /\[.*?(\d+).*?\]([\s\S]*)/.exec(part.trim());
    if (!match) continue;
    const quality = match[1];
    for (const url of match[2].split(' or ').map((value) => value.trim()).filter(Boolean)) {
      const kind = /\.m3u8(?:[?#]|$)/i.test(url) ? 'hls' : /\.mpd(?:[?#]|$)/i.test(url) ? 'dash' : /\.mp4(?:[?#]|$)/i.test(url) ? 'mp4' : 'auto';
      const value = { url, headers: { Referer: streamReferer }, kind, quality };
      if (!streams[quality] || kind === 'hls') streams[quality] = value;
    }
  }
  return streams;
}

module.exports = {
  search,
  async findByShikimoriId(input) {
    const hint = String(input?.nameHint ?? '').trim();
    if (!hint) return [];
    const candidates = await search({ query: hint });
    candidates.sort((a, b) => titleScore(b.title, hint) - titleScore(a.title, hint));
    for (const item of candidates.slice(0, 3)) {
      if (titleScore(item.title, hint) <= 0) continue;
      const url = decodeURIComponent(item.id.split('::')[1]);
      const page = await loadPage(url);
      const sources = page ? mapPage(page) : [];
      if (sources.length) return sources;
    }
    return [];
  },
  async getSource(input) {
    const parts = String(input?.sourceId ?? '').split('::');
    if (parts.length < 2) return null;
    const url = decodeURIComponent(parts[1]);
    const page = await loadPage(url);
    if (!page) return null;
    const sources = mapPage(page);
    return sources.find((source) => source.id === input.sourceId) ?? sources[0] ?? null;
  },
  async resolveStream(input) {
    const parts = String(input?.sourceId ?? '').split('|');
    if (parts.length < 8 || parts[0] !== 'hdrezka') return null;
    const decode = (index) => decodeURIComponent(parts[index]);
    const pageUrl = decode(1);
    const isMovie = parts[7] === '1';
    const body = isMovie
      ? { id: decode(4), translator_id: decode(2), favs: decode(3), action: 'get_movie' }
      : { id: decode(4), translator_id: decode(2), season: decode(5), episode: decode(6), favs: decode(3), action: 'get_stream' };
    const form = Object.entries(body).map(([key, value]) => encodeURIComponent(key) + '=' + encodeURIComponent(String(value))).join('&');
    const response = await request('/ajax/get_cdn_series/?t=' + (Date.now() - 40000), {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded', 'x-requested-with': 'XMLHttpRequest', origin: base, referer: pageUrl, accept: 'application/json, text/javascript, */*; q=0.01' },
      body: form,
    });
    if (!response) return null;
    let data;
    try { data = JSON.parse(response.text); } catch (_) { return null; }
    if (data?.success === false) return null;
    const tracks = subtitles(data?.subtitle ?? data?.subtitles, pageUrl);
    const variants = parseStreams(data?.url, pageUrl);
    const keys = Object.keys(variants);
    if (!keys.length) return null;
    const requested = String(input?.quality ?? 'auto');
    const selected = requested !== 'auto' && variants[requested] ? requested : keys.sort((a, b) => Number(b) - Number(a))[0];
    for (const variant of Object.values(variants)) variant.subtitles = tracks;
    return { ...variants[selected], variants, subtitles: tracks };
  },
};
