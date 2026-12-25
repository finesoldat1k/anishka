const base = 'https://sameband.studio';
const userAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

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

function absolute(raw, origin = base) {
  const value = String(raw ?? '').trim();
  if (!value) return null;
  if (/^https?:\/\//i.test(value)) return value;
  if (value.startsWith('//')) return 'https:' + value;
  if (value.startsWith('/')) return origin + value;
  return origin + '/' + value;
}

async function request(url, options = {}) {
  try {
    const response = await api.request({
      url,
      method: options.method ?? 'GET',
      headers: {
        'user-agent': userAgent,
        accept: options.accept ?? 'text/html,application/xhtml+xml,*/*;q=0.8',
        'accept-language': 'ru-RU,ru;q=0.9,en-US;q=0.8,en;q=0.7',
        ...(options.headers ?? {}),
      },
      ...(options.body == null ? {} : { body: options.body }),
    });
    return response.status >= 200 && response.status < 300 ? response.text : null;
  } catch (_) {
    return null;
  }
}

function sourceId(url) {
  return 'sameband::' + encodeURIComponent(url);
}

function titleScore(title, query) {
  const normalize = (value) => String(value).toLowerCase().replace(/ё/g, 'е')
    .replace(/\[[^\]]*\]|\([^)]*\)/g, ' ').replace(/[^a-zа-я0-9]+/g, ' ')
    .replace(/\s+/g, ' ').trim();
  const a = normalize(title), b = normalize(query);
  if (!a || !b) return 0;
  if (a === b) return 100;
  // A franchise hit alone is not evidence for the requested arc or season.
  if (query.includes(':') && !a.includes(normalize(query.split(':').slice(1).join(' ')))) return 0;
  const season = /(?:сезон|season) (\d+)|(\d+) (?:сезон|season)/;
  const part = (text) => { const match = season.exec(text); return match?.[1] ?? match?.[2]; };
  if (part(a) !== part(b)) return 0;
  return a.includes(b) ? 60 : 0;
}

async function search(input) {
  const query = String(input?.query ?? '').trim();
  if (!query) return [];
  const body = Object.entries({
    do: 'search', subaction: 'search', search_start: '0', full_search: '0',
    result_from: '1', story: query,
  }).map(([key, value]) => encodeURIComponent(key) + '=' + encodeURIComponent(value)).join('&');
  const html = await request(base + '/index.php?do=search', {
    method: 'POST', body,
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
  });
  if (!html) return [];
  const starts = [...html.matchAll(/<[^>]+class=["'][^"']*\bcol-auto\b[^"']*["'][^>]*>/gi)];
  const result = [];
  for (let i = 0; i < starts.length; i++) {
    const start = starts[i].index;
    const end = starts[i + 1]?.index ?? Math.min(html.length, start + 8000);
    const block = html.slice(start, end);
    const link = /<a\b[^>]*href=["'][^"']+["'][^>]*>/i.exec(block)?.[0] ?? '';
    const url = absolute(attr(link, 'href'));
    const poster = /<[^>]+class=["'][^"']*poster[^"']*["'][^>]*>/i.exec(block)?.[0] ?? '';
    const title = attr(poster, 'title') || textOf(poster);
    if (!url || !title) continue;
    const image = /<img\b[^>]*>/i.exec(block)?.[0] ?? '';
    result.push({
      id: sourceId(url), title, subtitle: 'sameband',
      logoUrl: absolute(attr(image, 'src') || attr(image, 'data-src')),
    });
  }
  return result;
}

function parsePlaylist(body) {
  let items;
  try { items = JSON.parse(String(body ?? '').trim()); } catch (_) { return []; }
  if (!Array.isArray(items)) return [];
  const episodes = [];
  for (const item of items) {
    const file = String(item?.file ?? '');
    if (!file) continue;
    const qualities = {};
    for (const part of file.split(',')) {
      const match = /^\[(\d+)p\](.+)$/.exec(part.trim());
      if (match) qualities[match[1]] = absolute(match[2]);
    }
    if (!Object.keys(qualities).length) continue;
    const ordinal = episodes.length + 1;
    episodes.push({
      id: `sameband:${ordinal}`, ordinal, title: `серия ${ordinal}`,
      hls480: qualities['480'] ?? null,
      hls720: qualities['720'] ?? null,
      hls1080: qualities['1080'] ?? null,
    });
  }
  return episodes;
}

async function getSource(url) {
  const html = await request(url);
  if (!html) return null;
  const title = textOf(/<h1\b[^>]*>([\s\S]*?)<\/h1>/i.exec(html)?.[1] ?? '');
  if (!title) return null;
  const image = /<[^>]*class=["'][^"']*image[^"']*["'][^>]*>[\s\S]*?<img\b[^>]*>/i.exec(html)?.[0] ?? '';
  const iframe = /<iframe\b[^>]*src=["'][^"']+["'][^>]*>/i.exec(html)?.[0] ?? '';
  const playerUrl = absolute(attr(iframe, 'src'));
  let episodes = [];
  if (playerUrl) {
    const player = await request(playerUrl);
    const file = player ? /Playerjs[^>]+file\s*:\s*["']([^"']+)["']/i.exec(player)?.[1] : null;
    const playlistUrl = absolute(file);
    if (playlistUrl) episodes = parsePlaylist(await request(playlistUrl));
  }
  const description = textOf([...html.matchAll(/<p\b[^>]*>([\s\S]*?)<\/p>/gi)]
    .map((match) => match[1]).join(' '));
  return {
    id: sourceId(url), title,
    subtitle: description ? `sameband · ${description}` : 'sameband',
    logoUrl: absolute(attr(image, 'src')),
    episodeCount: episodes.length,
    episodes,
    hasDirectStreams: episodes.length > 0,
  };
}

module.exports = {
  search,
  async findByShikimoriId(input) {
    const query = String(input?.nameHint ?? '').trim();
    if (!query) return [];
    const candidates = await search({ query });
    candidates.sort((a, b) => titleScore(b.title, query) - titleScore(a.title, query));
    for (const item of candidates.slice(0, 3)) {
      if (titleScore(item.title, query) <= 0) continue;
      const source = await getSource(decodeURIComponent(item.id.split('::')[1] ?? ''));
      if (source?.episodes.length) return [source];
    }
    return [];
  },
  async getSource(input) {
    const parts = String(input?.sourceId ?? '').split('::');
    return parts.length > 1 ? getSource(decodeURIComponent(parts[1])) : null;
  },
};
