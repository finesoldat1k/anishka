const base = 'https://anilibria.top/api/v1';

async function get(path) {
  try {
    const response = await api.request({
      url: base + path,
      headers: { accept: 'application/json', 'accept-language': 'ru' },
    });
    if (response.status < 200 || response.status >= 300) return null;
    return JSON.parse(response.text);
  } catch (_) {
    return null;
  }
}

function mediaUrl(value) {
  const path = typeof value === 'string' ? value.trim() : '';
  if (!path) return null;
  if (/^https?:\/\//i.test(path)) return path;
  if (path.startsWith('//')) return 'https:' + path;
  return base.replace(/\/api\/v1$/, '') + (path.startsWith('/') ? path : '/' + path);
}

function mapRelease(release) {
  const id = Number(release && release.id);
  if (!Number.isInteger(id) || id <= 0) return null;
  const members = Array.isArray(release.members) ? release.members : [];
  const actors = members.filter((member) => member?.role?.value === 'voicing');
  const cast = (actors.length ? actors : members)
    .map((member) => member?.nickname)
    .filter((name) => typeof name === 'string' && name.trim());
  const episodes = (Array.isArray(release.episodes) ? release.episodes : [])
    .filter((episode) => Number(episode?.ordinal) > 0)
    .sort((a, b) => Number(a.sort_order ?? a.ordinal) - Number(b.sort_order ?? b.ordinal))
    .map((episode) => ({
      id: `anilibria:${id}:${episode.id ?? episode.ordinal}`,
      ordinal: Number(episode.ordinal),
      title: episode.name || `серия ${episode.ordinal}`,
      duration: Number.isFinite(Number(episode.duration)) ? Number(episode.duration) : null,
      posterUrl: mediaUrl(episode.preview?.preview ?? episode.preview?.src),
      hls480: episode.hls_480 || null,
      hls720: episode.hls_720 || null,
      hls1080: episode.hls_1080 || null,
      openingStart: Number.isFinite(Number(episode.opening?.start)) ? Number(episode.opening.start) : null,
      openingStop: Number.isFinite(Number(episode.opening?.stop)) ? Number(episode.opening.stop) : null,
      endingStart: Number.isFinite(Number(episode.ending?.start)) ? Number(episode.ending.start) : null,
      endingStop: Number.isFinite(Number(episode.ending?.stop)) ? Number(episode.ending.stop) : null,
    }));
  return {
    id: `anilibria:${id}`,
    title: 'anilibria',
    subtitle: cast.length ? `озвучка студии · ${cast.join(', ')}` : 'озвучка студии',
    logoUrl: 'https://anilibria.top/favicon.ico',
    episodeCount: episodes.length,
    episodes,
    hasDirectStreams: episodes.some((episode) => episode.hls480 || episode.hls720 || episode.hls1080),
  };
}

function releaseRows(value) {
  return Array.isArray(value) ? value : [];
}

module.exports = {
  async search(input) {
    const query = String(input?.query ?? '').trim();
    if (!query) return [];
    return releaseRows(await get('/app/search/releases?query=' + encodeURIComponent(query)))
      .map(mapRelease)
      .filter(Boolean);
  },

  async findByShikimoriId(input) {
    const query = String(input?.nameHint ?? '').trim();
    const wanted = Number(input?.shikimoriId);
    if (!query || !Number.isInteger(wanted) || wanted <= 0) return [];
    const data = await get('/anime/catalog/releases?f%5Bsearch%5D=' + encodeURIComponent(query) + '&limit=50');
    return releaseRows(data?.data)
      .filter((release) => Number(release?.shikimori?.id) === wanted)
      .map(mapRelease)
      .filter(Boolean);
  },

  async getSource(input) {
    const sourceId = String(input?.sourceId ?? '').trim();
    const match = /(\d+)\s*$/.exec(sourceId);
    if (!match) return null;
    return mapRelease(await get('/anime/releases/' + match[1]));
  },
};
