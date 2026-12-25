const apiBase = 'https://api.cdnlibs.org/api';
const videoBase = 'https://video1.cdnlibs.org/.%D0%B0s/';
const userAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36';
const sourceHeaders = { Referer: 'https://v3.animelib.org', 'User-Agent': userAgent };

function absolute(raw, base = apiBase) {
  const value = String(raw ?? '').trim();
  if (!value) return null;
  if (/^https?:\/\//i.test(value)) return value;
  if (value.startsWith('//')) return 'https:' + value;
  if (value.startsWith('/')) return base.replace(/\/$/, '') + value;
  return base.replace(/\/$/, '') + '/' + value;
}

function encodeQuery(entries) {
  return entries.map(([key, value]) => encodeURIComponent(key) + '=' + encodeURIComponent(String(value))).join('&');
}

async function getJson(path, query = null) {
  try {
    const response = await api.request({
      url: apiBase + path + (query ? '?' + encodeQuery(query) : ''),
      headers: { accept: 'application/json', origin: 'https://animelib.org', referer: 'https://animelib.org/', 'user-agent': userAgent },
    });
    if (response.status < 200 || response.status >= 300) return null;
    return JSON.parse(response.text);
  } catch (_) {
    return null;
  }
}

function title(item) {
  for (const key of ['rus_name', 'name', 'eng_name']) {
    const value = String(item?.[key] ?? '').trim();
    if (value) return value;
  }
  return '';
}

function score(a, b) {
  const norm = (value) => String(value).toLowerCase().replace(/ё/g, 'е')
    .replace(/\[[^\]]*\]|\([^)]*\)/g, ' ').replace(/[^a-zа-я0-9]+/g, ' ').replace(/\s+/g, ' ').trim();
  const left = norm(a), right = norm(b);
  if (!left || !right) return 0;
  if (left === right) return 100;
  if (left.includes(right) || right.includes(left)) return 60;
  return [...new Set(left.split(' '))].filter((word) => right.split(' ').includes(word)).length * 10;
}

function sourceId(slug, player = '', team = '') {
  return `anilibme::${encodeURIComponent(slug)}::${encodeURIComponent(player)}::${encodeURIComponent(team)}`;
}

function subtitleList(raw) {
  let value = raw;
  if (typeof value === 'string') {
    try { value = JSON.parse(value); } catch (_) { value = []; }
  }
  if (!Array.isArray(value)) value = value && typeof value === 'object' ? Object.entries(value).map(([label, url]) => ({ label, url })) : [];
  return value.slice(0, 20).flatMap((item) => {
    const url = absolute(item?.url ?? item?.src ?? item?.file, videoBase);
    if (!url) return [];
    return [{ url, title: item?.label ?? item?.title ?? item?.name ?? 'субтитры', language: item?.language ?? item?.lang ?? item?.srclang ?? '', headers: sourceHeaders }];
  });
}

function identity(player) {
  const video = player.video ?? {};
  const type = player.translation_type ?? video.translation_type ?? '';
  const audio = player.audio_language ?? video.audio_language ?? '';
  const subtitles = player.subtitle_language ?? video.subtitle_language ?? '';
  return type || audio || subtitles ? [type, audio, subtitles].join(':') : '';
}

async function search(input) {
  const query = String(input?.query ?? '').trim();
  if (!query) return [];
  const data = await getJson('/anime', [
    ['fields[]', 'rate'], ['fields[]', 'rate_avg'], ['fields[]', 'releaseDate'],
    ['site_id[]', 1], ['site_id[]', 3], ['q', query],
  ]);
  return (Array.isArray(data?.data) ? data.data : []).flatMap((item) => {
    const slug = String(item?.slug_url ?? '').trim();
    const name = title(item);
    if (!slug || !name) return [];
    return [{
      id: sourceId(slug), title: name, subtitle: 'anilibme',
      logoUrl: absolute(item?.cover?.default, 'https://animelib.org'),
    }];
  });
}

async function buildFromSlug(slug) {
  const list = await getJson('/episodes', [['anime_id', slug]]);
  const episodeItems = Array.isArray(list?.data) ? list.data.slice(0, 60) : [];
  if (!episodeItems.length) return [];
  const groups = new Map();
  for (let index = 0; index < episodeItems.length; index++) {
    const item = episodeItems[index];
    const id = String(item?.id ?? '');
    if (!id) continue;
    const detailData = await getJson('/episodes/' + encodeURIComponent(id));
    const players = Array.isArray(detailData?.data?.players) ? detailData.data.players : [];
    const ordinal = Number(item.number) || index + 1;
    const episodeTitle = String(item.name ?? '').trim() || `серия ${ordinal}`;
    for (const player of players) {
      const playerName = String(player?.player ?? '').toLowerCase();
      if (!['kodik', 'animelib'].includes(playerName)) continue;
      const team = String(player?.team?.name ?? '').trim();
      const video = player?.video && typeof player.video === 'object' ? player.video : {};
      const translation = identity(player);
      const key = `${playerName}::${team}${translation ? '::' + translation : ''}`;
      if (!groups.has(key)) groups.set(key, { player: playerName, team, translation: {
        translationType: player.translation_type ?? video.translation_type,
        audioLanguage: player.audio_language ?? video.audio_language,
        language: player.language ?? video.language,
        subtitleLanguage: player.subtitle_language ?? video.subtitle_language,
      }, identityKey: translation, episodes: [] });
      const group = groups.get(key);
      const subtitles = subtitleList(video.subtitles ?? player.subtitles);
      if (playerName === 'kodik') {
        const url = absolute(player.src, 'https://kodik.info');
        if (!url) continue;
        group.episodes.push({
          id: `anilibme:${slug}:${key}:${ordinal}`, ordinal, title: episodeTitle,
          embedUrl: url, embedLabel: team, resolverSource: 'kodik', resolverId: url,
          subtitles,
        });
      } else {
        const qualityItems = Array.isArray(video.quality) ? video.quality : [];
        const qualities = {};
        for (const quality of qualityItems) {
          const number = Number(quality.quality);
          const href = String(quality.href ?? '').trim();
          if (!Number.isFinite(number) || !href) continue;
          const url = /^https?:\/\//i.test(href) ? href : videoBase + href.replace(/^\//, '');
          qualities[number] = url;
        }
        if (!Object.keys(qualities).length) continue;
        group.episodes.push({
          id: `anilibme:${slug}:${key}:${ordinal}`, ordinal, title: episodeTitle,
          hls480: qualities[480] ?? qualities[360] ?? null,
          hls720: qualities[720] ?? null,
          hls1080: qualities[1080] ?? null,
          streamHeaders: sourceHeaders,
          subtitles,
        });
      }
    }
  }
  const sources = [];
  for (const group of groups.values()) {
    if (!group.episodes.length) continue;
    group.episodes.sort((a, b) => a.ordinal - b.ordinal);
    sources.push({
      id: sourceId(slug, group.player, `${group.team}${group.identityKey ? '::' + group.identityKey : ''}`),
      title: group.team || group.player,
      subtitle: `anilibme · ${group.player}`,
      episodeCount: group.episodes.length,
      episodes: group.episodes,
      hasDirectStreams: group.player === 'animelib',
      requiresResolution: group.player !== 'animelib',
      ...group.translation,
    });
  }
  sources.sort((a, b) => Number(b.hasDirectStreams) - Number(a.hasDirectStreams) || a.title.localeCompare(b.title));
  return sources;
}

module.exports = {
  search,
  async findByShikimoriId(input) {
    const query = String(input?.nameHint ?? '').trim();
    if (!query) return [];
    const candidates = await search({ query });
    candidates.sort((a, b) => score(b.title, query) - score(a.title, query));
    for (const candidate of candidates.slice(0, 3)) {
      if (score(candidate.title, query) <= 0) continue;
      const slug = decodeURIComponent(candidate.id.split('::')[1] ?? '');
      const sources = await buildFromSlug(slug);
      if (sources.length) return sources;
    }
    return [];
  },
  async getSource(input) {
    const parts = String(input?.sourceId ?? '').split('::');
    const slug = parts.length > 1 ? decodeURIComponent(parts[1]) : '';
    if (!slug) return null;
    const sources = await buildFromSlug(slug);
    return sources.find((source) => source.id === input.sourceId) ?? sources[0] ?? null;
  },
};
