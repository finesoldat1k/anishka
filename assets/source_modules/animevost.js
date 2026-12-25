const base = 'https://api.animevost.org';

async function post(path, values) {
  try {
    const body = Object.entries(values)
      .map(([key, value]) => encodeURIComponent(key) + '=' + encodeURIComponent(String(value)))
      .join('&');
    const response = await api.request({
      url: base + path,
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded', accept: 'application/json' },
      body,
    });
    if (response.status < 200 || response.status >= 300) return null;
    return JSON.parse(response.text);
  } catch (_) {
    return null;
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
  const left = norm(title), right = norm(query);
  if (!left || !right) return 0;
  if (left === right) return 100;
  if (left.includes(right) || right.includes(left)) return 60;
  return [...new Set(left.split(' '))].filter((word) => right.split(' ').includes(word)).length * 10;
}

async function search(input) {
  const query = String(input?.query ?? '').trim();
  if (!query) return [];
  const response = await post('/v1/search', { name: query });
  if (!response || response.error != null || !Array.isArray(response.data)) return [];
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
  const rows = Array.isArray(data) ? data : Array.isArray(data?.data) ? data.data : [];
  const episodes = rows.flatMap((item, index) => {
    const ordinal = index + 1;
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
