const base = 'https://api.animevost.org';

async function post(path, values) {
  const body = Object.entries(values)
    .map(([key, value]) => encodeURIComponent(key) + '=' + encodeURIComponent(String(value)))
    .join('&');
  // These POSTs only read the catalog. Retry one transient failure with the
  // same release ID rather than silently falling through to another season.
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const response = await api.request({
        url: base + path, method: 'POST', timeoutMs: 4000,
        headers: { 'content-type': 'application/x-www-form-urlencoded', accept: 'application/json' },
        body,
      });
      if (response.status >= 400 && response.status < 500) return null;
      if (response.status !== 200) throw new Error('animevost unavailable');
      return JSON.parse(response.text);
    } catch (error) {
      if (attempt) throw error;
    }
  }
}

function absolute(value) {
  const text = typeof value === 'string' ? value.trim() : '';
  if (/^https?:\/\//i.test(text)) return text;
  if (text.startsWith('//')) return 'https:' + text;
  return null;
}

function titleScore(title, query) {
  const norm = (text) => String(text).toLowerCase().replace(/ё/g, 'е')
    .replace(/\[[^\]]*\]|\([^)]*\)/g, ' ')
    .replace(/[^a-zа-я0-9]+/g, ' ').replace(/\s+/g, ' ').trim();
  const right = norm(query);
  if (!right) return 0;
  const titles = String(title).split(/\s+\/\s+/).map(norm);
  if (titles.includes(right)) return 100;
  return titles.some((left) => left.includes(right)) ? 60 : 0;
}

async function search(input) {
  const query = String(input?.query ?? '').trim();
  if (!query) return [];
  const response = await post('/v1/search', { name: query });
  if (!response || response.error != null) return [];
  if (!Array.isArray(response.data)) throw new Error('invalid animevost search');
  return response.data.flatMap((item) => {
    const id = Number(item?.id);
    const title = String(item?.title ?? '').trim();
    if (!Number.isInteger(id) || id <= 0 || !title) return [];
    return [{
      id: `animevost::${id}`,
      title,
      subtitle: 'animevost',
      logoUrl: absolute(item.urlImagePreview),
    }];
  });
}

async function loadRelease(id, title) {
  const data = await post('/v1/playlist', { id });
  if (!data) return null;
  const rows = Array.isArray(data) ? data : data.data;
  if (!Array.isArray(rows)) throw new Error('invalid animevost playlist');
  const episodes = rows.flatMap((item, index) => {
    const ordinal = Number(/^(\d+)\s*(?:серия|эпизод)/i.exec(item?.name ?? '')?.[1]) || index + 1;
    const hls720 = absolute(item?.hd);
    const hls480 = absolute(item?.std);
    if (!hls720 && !hls480) return [];
    return [{
      id: `animevost:${id}:${ordinal}`,
      ordinal,
      title: String(item?.name ?? '').trim() || `серия ${ordinal}`,
      posterUrl: absolute(item?.preview),
      hls480,
      hls720,
    }];
  });
  if (!episodes.length) return null;
  return {
    id: `animevost::${id}`,
    title: String(title ?? '').trim() || 'animevost',
    subtitle: 'animevost',
    episodeCount: episodes.length,
    episodes,
    hasDirectStreams: true,
  };
}

module.exports = {
  search,
  async findByShikimoriId(input) {
    const hint = String(input?.nameHint ?? '').trim();
    if (!hint) return [];
    const candidates = await search({ query: hint });
    candidates.sort((a, b) => titleScore(b.title, hint) - titleScore(a.title, hint));
    for (const candidate of candidates.slice(0, 3)) {
      if (titleScore(candidate.title, hint) <= 0) continue;
      const id = candidate.id.split('::')[1];
      const source = await loadRelease(id, candidate.title);
      if (source?.episodes.length) return [source];
    }
    return [];
  },
  async getSource(input) {
    const id = String(input?.sourceId ?? '').split('::')[1];
    return /^\d+$/.test(id ?? '') ? loadRelease(id) : null;
  },
};
