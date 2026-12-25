const apiBase = 'https://api.yani.tv';

async function get(path, timeoutMs = 6000) {
  const response = await api.request({
    url: apiBase + path, timeoutMs,
    headers: { accept: 'application/json', 'user-agent': 'anishka/1.0' },
  });
  if (response.status === 404) return [];
  if (response.status < 200 || response.status >= 300) throw new Error('yani unavailable');
  return JSON.parse(response.text);
}

function asList(value) {
  const list = value?.response ?? value;
  if (!Array.isArray(list)) throw new Error('invalid yani response');
  return list.filter((item) => item && typeof item === 'object');
}

function number(value, fallback = 0) {
  const parsed = Number(value);
  return Number.isFinite(parsed) ? Math.trunc(parsed) : fallback;
}

function normalizeUrl(value) {
  const url = typeof value === 'string' ? value.trim() : '';
  if (!url) return null;
  if (url.startsWith('//')) return 'https:' + url;
  return /^https?:\/\//i.test(url) ? url : null;
}

function translation(video) {
  const data = video?.data && typeof video.data === 'object' ? video.data : {};
  return {
    translationType: data.translation_type ?? null,
    audioLanguage: data.audio_language ?? null,
    language: data.language ?? null,
    subtitleLanguage: data.subtitle_language ?? null,
  };
}

function translationKey(video) {
  const value = translation(video);
  if (!value.translationType && !value.audioLanguage && !value.language && !value.subtitleLanguage) return '';
  return [value.translationType, value.audioLanguage, value.language, value.subtitleLanguage].join(':');
}

function stableId(value) {
  let hash = 0x811c9dc5;
  for (const unit of String(value).toLowerCase()) {
    hash ^= unit.codePointAt(0);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash.toString(16).padStart(8, '0');
}

function resolverKind(url) {
  const host = String(url).replace(/^https?:\/\//i, '').split(/[/:?#]/)[0].toLowerCase();
  if (/kodik|anivod|aniqit/.test(host)) return 'kodik';
  if (host.includes('aniboom')) return 'aniboom';
  if (host.includes('sibnet')) return 'sibnet';
  if (/cdnvideohub|animego/.test(host) || isYaniCvh(url)) return 'cdnvideohub';
  if (host.includes('aksor')) return 'aksor';
  return null;
}

function playerRank(player) {
  const value = String(player ?? '').toLowerCase();
  if (value.includes('kodik')) return 0;
  if (value.includes('aksor')) return 2;
  if (value.includes('cvh') || value.includes('cdnvideohub')) return 3;
  return 5;
}

function studioName(raw) {
  let value = String(raw ?? '').trim();
  for (const prefix of ['озвучка ', 'озвучка:', 'дубляж ']) {
    if (value.toLowerCase().startsWith(prefix)) {
      value = value.slice(prefix.length).trim();
      break;
    }
  }
  return value;
}

function studioPriority(studio) {
  const order = [
    'aniliberty', 'anilibria', 'animevost', 'anidub', 'onwave', 'dreamcast',
    'комната диди', 'jam', 'shiza', 'anistar', 'anibaza', 'studioband',
    'дублированный', 'animedia', '2x2', 'anirise', 'anifilm',
  ];
  const text = String(studio).toLowerCase();
  const index = order.findIndex((item) => text.includes(item));
  return index < 0 ? order.length : index;
}

function decodeHtml(value) {
  return String(value ?? '').replace(/&quot;/g, '"').replace(/&#0*39;/g, "'")
    .replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>');
}

function absolute(value, baseUrl) {
  const text = String(value ?? '').trim();
  if (!text) return null;
  if (/^https?:\/\//i.test(text)) return text;
  if (text.startsWith('//')) return 'https:' + text;
  const root = /^https?:\/\/[^/]+/i.exec(String(baseUrl))?.[0];
  if (!root) return null;
  if (text.startsWith('/')) return root + text;
  return String(baseUrl).replace(/[?#].*$/, '').replace(/[^/]*$/, '') + text;
}

async function request(url, options = {}) {
  try {
    const response = await api.request({
      url,
      method: options.method ?? 'GET',
      headers: { accept: options.accept ?? 'text/html,application/json,*/*;q=0.8', ...(options.headers ?? {}) },
      ...(options.body == null ? {} : { body: options.body }),
    });
    return response.status >= 200 && response.status < 300 ? response : null;
  } catch (_) { return null; }
}

function qualityRank(value) {
  return Number(/(\d{3,4})/.exec(String(value))?.[1] ?? 0);
}

function chooseQuality(keys, requested) {
  if (!keys.length) return null;
  if (requested === 'auto') return [...keys].sort((a, b) => qualityRank(b) - qualityRank(a))[0];
  const wanted = qualityRank(requested);
  return [...keys].sort((a, b) =>
    Math.abs(qualityRank(a) - wanted) - Math.abs(qualityRank(b) - wanted)
    || qualityRank(b) - qualityRank(a))[0];
}

function playerResult(url, kind, headers = {}, quality = null, variants = {}) {
  return { url, kind, headers, ...(quality ? { quality } : {}), ...(Object.keys(variants).length ? { variants } : {}) };
}

async function resolveAniboom(url) {
  const page = await request(url, { headers: { referer: 'https://animego.me/' } });
  if (!page) return null;
  const raw = /<[^>]+id=["']video["'][^>]+data-parameters=["']([^"']*)["']/i.exec(page.text)?.[1]
    ?? /<[^>]+data-parameters=["']([^"']*)["'][^>]+id=["']video["']/i.exec(page.text)?.[1];
  if (!raw) return null;
  let params;
  try { params = JSON.parse(decodeHtml(raw)); } catch (_) {
    try { params = JSON.parse(decodeHtml(raw).replace(/\\"/g, '"')); } catch (_) { return null; }
  }
  const nested = (value) => {
    if (value && typeof value === 'object') return value.src;
    if (typeof value !== 'string') return null;
    const text = decodeHtml(value.replace(/\\\//g, '/'));
    try { const parsed = JSON.parse(text); if (parsed && typeof parsed === 'object') return parsed.src; } catch (_) {}
    return /https?:\/\/[^"'\s]+/.exec(text)?.[0] ?? null;
  };
  const streamUrl = absolute(nested(params?.hls) ?? nested(params?.dash), url);
  return streamUrl ? playerResult(streamUrl, /\.mpd(?:[?#]|$)/i.test(streamUrl) ? 'dash' : 'hls', {
    Referer: 'https://aniboom.one/', Origin: 'https://aniboom.one',
  }, params?.qualityVideo == null ? null : String(params.qualityVideo)) : null;
}

function attribute(tag, name) {
  const match = new RegExp('(?:^|\\s)' + name + '=["\\\']([^"\\\']*)["\\\']', 'i').exec(tag);
  return match?.[1] ?? '';
}

function isYaniCvh(url) {
  return /^https:\/\/(?:ru\.)?yummyani\.me\/iframeCVH\.html\?/i.test(url);
}

function cvhParam(url, key) {
  const value = new RegExp('[?&]' + key + '=([^&#]*)').exec(url)?.[1] ?? '';
  try { return decodeURIComponent(value.replace(/\+/g, ' ')); } catch (_) { return ''; }
}

async function resolveCdnVideoHub(url, quality) {
  let vkId = /\/video\/([^/?#]+)/.exec(url)?.[1] ?? '';
  if (!vkId) {
    let titleId, publisherId, aggregator, studio, season, episode;
    if (isYaniCvh(url)) {
      // Yani's wrapper supplies a MAL title ID and voice code, no season.
      // Read the CVH playlist directly; the wrapper itself is a JS-only page.
      publisherId = '745';
      aggregator = 'mali';
      titleId = cvhParam(url, 'anime_id');
      studio = cvhParam(url, 'dubbing_code');
      episode = Number(cvhParam(url, 'episode'));
      if (!/^\d+$/.test(titleId)) return null;
    } else {
      const parts = /cdn-iframe\/([^/?#]+)\/([^/?#]+)\/(\d+)\/(\d+)/i.exec(url);
      if (!parts) return null;
      const page = await request(url, { headers: { referer: 'https://animego.me/' } });
      if (!page) return null;
      const tag = /<video-player\b[^>]*>/i.exec(page.text)?.[0] ?? '';
      titleId = attribute(tag, 'data-title-id');
      publisherId = attribute(tag, 'data-publisher-id');
      aggregator = attribute(tag, 'data-aggregator') || attribute(tag, 'ident');
      studio = decodeURIComponent(parts[2].replace(/\+/g, ' '));
      season = Number(parts[3]);
      episode = Number(parts[4]);
    }
    if (!titleId || !publisherId || !studio || !(episode > 0)) return null;
    const playlistUrl = 'https://plapi.cdnvideohub.com/api/v1/player/sv/playlist?' +
      `pub=${encodeURIComponent(publisherId)}&aggr=${encodeURIComponent(aggregator)}&id=${encodeURIComponent(titleId)}`;
    const playlistResponse = await request(playlistUrl, { accept: 'application/json, text/plain, */*' });
    if (!playlistResponse) return null;
    let playlist;
    try { playlist = JSON.parse(playlistResponse.text); } catch (_) { return null; }
    if (!Array.isArray(playlist?.items)) return null;
    const matches = playlist.items.filter((item) => item?.vkId && Number(item.episode) === episode
      && (season == null || Number(item.season) === season)
      && String(item.voiceStudio ?? '').toLowerCase() === studio.toLowerCase());
    if (new Set(matches.map((item) => Number(item.season))).size !== 1) return null;
    vkId = String(matches[0].vkId);
  }
  if (!vkId) return null;
  const response = await request(`https://plapi.cdnvideohub.com/api/v1/player/sv/video/${encodeURIComponent(vkId)}`, {
    accept: 'application/json, text/plain, */*',
  });
  if (!response) return null;
  let data;
  try { data = JSON.parse(response.text); } catch (_) { return null; }
  const sources = data?.sources;
  if (!sources || typeof sources !== 'object') return null;
  const qualityFields = {
    mpegTinyUrl: 144, mpegLowestUrl: 240, mpegLowUrl: 360, mpegMediumUrl: 480,
    mpegHighUrl: 720, mpegFullHdUrl: 1080, mpegQhdUrl: 1440, mpeg2kUrl: 2048, mpeg4kUrl: 4096,
  };
  const variants = {};
  for (const [field, rank] of Object.entries(qualityFields)) {
    if (typeof sources[field] !== 'string' || !sources[field]) continue;
    variants[String(rank)] = playerResult(sources[field], 'mp4', {
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36',
      Referer: 'https://animego.me/',
    }, String(rank));
  }
  const hls = String(sources.hlsUrl ?? '');
  const dash = String(sources.dashUrl ?? '');
  if (quality === 'auto' && hls) return playerResult(hls, 'hls', { Referer: 'https://animego.me/' }, null, variants);
  const selected = chooseQuality(Object.keys(variants), quality);
  if (selected) return { ...variants[selected], variants };
  if (hls) return playerResult(hls, 'hls', { Referer: 'https://animego.me/' }, null, variants);
  return dash ? playerResult(dash, 'dash', { Referer: 'https://animego.me/' }, null, variants) : null;
}

async function resolveAksor(url, quality) {
  const id = /\/(?:video\/)?(\d+)(?:[/?#]|$)/i.exec(url)?.[1];
  if (!id) return null;
  const response = await request(`https://player.aksor.tv/api/video/${id}`, { accept: 'application/json' });
  if (!response) return null;
  let data;
  try { data = JSON.parse(response.text); } catch (_) { return null; }
  const ranks = { q1080: 1080, q720: 720, q480: 480, q360: 360, q2k: 2048, q4k: 4096 };
  const variants = {};
  for (const [key, rank] of Object.entries(ranks)) {
    const value = data?.qualities?.[key];
    if (typeof value !== 'string' || !value) continue;
    variants[String(rank)] = playerResult(value, 'mp4', { Referer: 'https://old.yummyani.me/' }, String(rank));
  }
  const selected = chooseQuality(Object.keys(variants), quality);
  return selected ? { ...variants[selected], variants } : null;
}

async function resolveStream(input) {
  const url = String(input?.sourceId ?? '').trim();
  const kind = resolverKind(url);
  const quality = String(input?.quality ?? 'auto');
  if (kind === 'aniboom') return resolveAniboom(url);
  if (kind === 'cdnvideohub') return resolveCdnVideoHub(url, quality);
  if (kind === 'aksor') return resolveAksor(url, quality);
  if (kind === 'sibnet') {
    const page = await request(url, { headers: { referer: url } });
    if (!page) return null;
    const html = String(page.text ?? '').replace(/\\\//g, '/');
    const path = /["'](\/v\/[^"']+)["']/.exec(html)?.[1]
      ?? /(?:src|file)\s*[:=]\s*["']((?:https?:)?\/\/[^"']+?\.mp4(?:\?[^"']*)?)["']/i.exec(html)?.[1];
    const streamUrl = absolute(path, 'https://video.sibnet.ru/');
    return streamUrl ? playerResult(streamUrl, 'mp4', { Referer: url }) : null;
  }
  return null;
}

async function fetchAnime(query, shikimoriId) {
  const response = await get('/anime?q=' + encodeURIComponent(query) + '&limit=24');
  const items = asList(response);
  for (const item of items) {
    const id = number(item.anime_id ?? item.id);
    const remoteId = number(item.remote_ids?.shikimori_id);
    if (id > 0 && (shikimoriId == null || remoteId === shikimoriId)) return item;
  }
  return null;
}

async function buildSources(animeId, withPreviews = false) {
  const videos = asList(await get('/anime/' + animeId + '/videos'))
    .map((video) => ({
      ...video,
      ordinal: number(video.number),
      iframeUrl: normalizeUrl(video.iframe_url),
      player: String(video.data?.player ?? '').trim(),
      studio: studioName(video.data?.dubbing),
    }))
    .filter((video) => video.ordinal > 0 && video.iframeUrl && video.studio);
  const grouped = new Map();
  for (const video of videos) {
    const extra = translationKey(video);
    const key = extra ? `${video.studio}::${extra}` : video.studio;
    if (!grouped.has(key)) grouped.set(key, { studio: video.studio, translation: translation(video), byOrdinal: new Map(), players: new Set() });
    const group = grouped.get(key);
    if (!group.byOrdinal.has(video.ordinal)) group.byOrdinal.set(video.ordinal, []);
    group.byOrdinal.get(video.ordinal).push(video);
  }
  if (!grouped.size) return [];
  const screenshots = new Map();
  const details = withPreviews ? await get('/anime/' + animeId, 1200).catch(() => null) : null;
  const shots = (details?.response ?? details)?.random_screenshots;
  for (const shot of Array.isArray(shots) ? shots : []) {
    const ordinal = number(shot?.episode);
    const url = normalizeUrl(shot?.sizes?.full ?? shot?.sizes?.small);
    if (ordinal > 0 && url && !screenshots.has(ordinal)) screenshots.set(ordinal, url);
  }
  const result = [];
  for (const [key, group] of grouped) {
    const episodes = [];
    for (const [ordinal, options] of group.byOrdinal) {
      options.sort((a, b) => {
        const rank = (video) => resolverKind(video.iframeUrl) == null ? 10 : 0;
        return rank(a) - rank(b) || playerRank(a.player) - playerRank(b.player);
      });
      const embed = options[0];
      const kind = resolverKind(embed.iframeUrl);
      if (!kind) continue;
      const player = embed.player.replace(/^(?:плеер|player)\s+/i, '').trim();
      if (player) group.players.add(player);
      episodes.push({
        id: `yani:${animeId}:${stableId(key)}:${ordinal}`,
        ordinal,
        title: `серия ${ordinal}`,
        duration: number(embed.duration) || null,
        posterUrl: screenshots.get(ordinal) ?? null,
        openingStart: number(embed.skips?.opening?.time) || null,
        openingStop: number(embed.skips?.opening?.time) + number(embed.skips?.opening?.length) || null,
        endingStart: number(embed.skips?.ending?.time) || null,
        endingStop: number(embed.skips?.ending?.time) + number(embed.skips?.ending?.length) || null,
        embedUrl: embed.iframeUrl,
        embedLabel: player || kind,
        resolverSource: kind === 'sibnet' || kind === 'kodik' ? kind : 'yani',
        resolverId: embed.iframeUrl,
        ...group.translation,
      });
    }
    episodes.sort((a, b) => a.ordinal - b.ordinal);
    if (!episodes.length) continue;
    result.push({
      id: `yani:${animeId}:${stableId(key)}`,
      title: group.studio,
      subtitle: `yani · ${[...group.players].join(', ')}`,
      episodeCount: episodes.length,
      episodes,
      requiresResolution: true,
      ...group.translation,
    });
  }
  result.sort((a, b) => studioPriority(a.title) - studioPriority(b.title) || a.title.localeCompare(b.title));
  return result;
}

module.exports = {
  async search(input) {
    const query = String(input?.query ?? '').trim();
    if (!query) return [];
    const anime = await fetchAnime(query, null);
    if (!anime) return [];
    const id = number(anime.anime_id ?? anime.id);
    return id > 0 ? buildSources(id) : [];
  },
  async findByShikimoriId() { return []; },
  async findSources(input) {
    const shikimoriId = number(input?.shikimoriId);
    const queries = Array.isArray(input?.queries) ? input.queries.slice(0, 8) : [];
    for (const raw of queries) {
      const query = String(raw ?? '').trim();
      if (!query) continue;
      const anime = await fetchAnime(query, shikimoriId);
      if (!anime) continue;
      const id = number(anime.anime_id ?? anime.id);
      if (id > 0) return buildSources(id);
    }
    return null;
  },
  async getSource(input) {
    const match = /^yani:(\d+):([a-f0-9]{8})$/.exec(String(input?.sourceId ?? ''));
    if (!match) return null;
    const id = Number(match[1]);
    return (await buildSources(id, true)).find((source) => source.id === input.sourceId) ?? null;
  },
  resolveStream,
};
