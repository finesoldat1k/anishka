const apiBase = 'https://kodik-api.com';
const tokens = [
  '56a768d08f43091901c44b54fe970049',
  '41dd95f84c21719b09d6c71182237a25',
  '77b567ec164db6ca9162d2f3dc4948c3',
  '447d179e875efe44217f20d1ee2146be',
];
const playerHeaders = {
  'user-agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36',
};

function decodeBase64Ascii(value) {
  const text = String(value ?? '').replace(/[^A-Za-z0-9+/=]/g, '');
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  let output = '';
  let buffer = 0;
  let bits = 0;
  for (const character of text) {
    if (character === '=') break;
    const digit = alphabet.indexOf(character);
    if (digit < 0) continue;
    buffer = (buffer << 6) | digit;
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      output += String.fromCharCode((buffer >> bits) & 0xff);
    }
  }
  return output;
}

function rot18(value) {
  return String(value).replace(/[a-z]/gi, (letter) => {
    const base = letter <= 'Z' ? 65 : 97;
    return String.fromCharCode(((letter.charCodeAt(0) - base + 18) % 26) + base);
  });
}

function decodeStreamUrl(raw) {
  const value = String(raw ?? '').trim();
  if (/^https?:\/\//i.test(value) && /\.m3u8(?:[?#]|$)/i.test(value)) return value;
  const decoded = decodeBase64Ascii(rot18(value));
  if (/^\/\//.test(decoded)) return 'https:' + decoded;
  return /^https?:\/\//i.test(decoded) ? decoded : null;
}

function absolute(value, baseUrl) {
  const text = String(value ?? '').trim();
  if (!text) return null;
  if (/^https?:\/\//i.test(text)) return text;
  if (text.startsWith('//')) return 'https:' + text;
  const root = /^https?:\/\/[^/]+/i.exec(baseUrl)?.[0];
  if (!root) return null;
  if (text.startsWith('/')) return root + text;
  const directory = String(baseUrl).replace(/[?#].*$/, '').replace(/[^/]*$/, '');
  return directory + text;
}

function matchValue(pattern, text) {
  return pattern.exec(text)?.[1] ?? '';
}

function requestUrl(url, method = 'GET', headers = {}, body = null) {
  return api.request({ url, method, headers: { ...playerHeaders, ...headers }, ...(body == null ? {} : { body }) });
}

function qualityRank(value) {
  return Number(/(\d{3,4})/.exec(String(value))?.[1] ?? 0);
}

function pickQuality(keys, requested) {
  if (!keys.length) return null;
  if (requested === 'auto') return [...keys].sort((a, b) => qualityRank(b) - qualityRank(a))[0];
  const wanted = qualityRank(requested);
  return [...keys].sort((a, b) =>
    Math.abs(qualityRank(a) - wanted) - Math.abs(qualityRank(b) - wanted)
    || qualityRank(b) - qualityRank(a))[0];
}

async function resolveEmbed(input) {
  const url = String(input?.sourceId ?? '').trim();
  const uri = /^https:\/\/([^/?#]+)([^?#]*)(?:\?[^#]*)?(?:#.*)?$/i.exec(url);
  if (!uri) return null;
  const host = uri[1].toLowerCase();
  const pageResponse = await requestUrl(url, 'GET', { referer: 'https://kodik.info/' });
  if (pageResponse.status < 200 || pageResponse.status >= 300) return null;
  const page = pageResponse.text;
  if (/Видео не найдено|Видео запрещено к просмотру/i.test(page)) return null;

  const payload = {
    d: matchValue(/var\s*domain\s*=\s*['"](.*?)['"]/i, page),
    d_sign: matchValue(/var\s*d_sign\s*=\s*['"](.*?)['"]/i, page),
    pd: matchValue(/var\s*pd\s*=\s*['"](.*?)['"]/i, page),
    pd_sign: matchValue(/var\s*pd_sign\s*=\s*['"](.*?)['"]/i, page),
    ref: matchValue(/var\s*ref\s*=\s*['"](.*?)['"]/i, page),
    ref_sign: matchValue(/var\s*ref_sign\s*=\s*['"](.*?)['"]/i, page),
    type: matchValue(/vInfo\.type\s*=\s*['"](.*?)['"]/i, page),
    hash: matchValue(/vInfo\.hash\s*=\s*['"](.*?)['"]/i, page),
    id: matchValue(/vInfo\.id\s*=\s*['"](.*?)['"]/i, page),
  };
  if (!payload.type || !payload.hash || !payload.id) return null;

  const scriptPath = matchValue(/<script[^>]+src=['"]([^'"]*assets\/js[^'"]*)['"]/i, page);
  let apiPath = '/ftor';
  if (scriptPath) {
    const scriptUrl = absolute(scriptPath, url);
    if (scriptUrl) {
      const scriptResponse = await requestUrl(scriptUrl);
      if (scriptResponse.status >= 200 && scriptResponse.status < 300) {
        const encoded = matchValue(/\$\.ajax[^)]*atob\(["'](\w+={0,2})["']\)/, scriptResponse.text);
        if (encoded) apiPath = decodeBase64Ascii(encoded).trim() || apiPath;
      }
    }
  }
  if (!apiPath.startsWith('/')) apiPath = '/' + apiPath;

  const fields = { ...payload, bad_user: 'false', info: '{}', cdn_is_working: 'true' };
  const body = Object.entries(fields).map(([key, value]) =>
    encodeURIComponent(key) + '=' + encodeURIComponent(String(value))).join('&');
  const response = await requestUrl(`https://${host}${apiPath}`, 'POST', {
    origin: `https://${host}`,
    referer: url,
    accept: 'application/json, text/javascript, */*; q=0.01',
    'x-requested-with': 'XMLHttpRequest',
    'content-type': 'application/x-www-form-urlencoded',
  }, body);
  if (response.status < 200 || response.status >= 300) return null;
  let data;
  try { data = JSON.parse(response.text); } catch (_) { return null; }
  if (!data?.links || typeof data.links !== 'object') return null;
  const variants = {};
  for (const [quality, values] of Object.entries(data.links)) {
    const raw = Array.isArray(values) ? values[0]?.src : null;
    const streamUrl = decodeStreamUrl(raw);
    if (!streamUrl) continue;
    const fixed = quality === '720' ? streamUrl.replace('/480.mp4:', '/720.mp4:') : streamUrl;
    variants[quality] = {
      url: fixed,
      kind: /\.m3u8(?:[?#]|$)/i.test(fixed) ? 'hls' : 'mp4',
      quality,
      headers: { Referer: url, Origin: `https://${host}` },
    };
  }
  const selected = pickQuality(Object.keys(variants), String(input?.quality ?? 'auto'));
  if (!selected) return null;
  return { ...variants[selected], variants };
}

async function searchApi(filters) {
  for (const token of tokens) {
    try {
      const body = Object.entries({ token, ...filters, limit: 50, with_material_data: true })
        .map(([key, value]) => encodeURIComponent(key) + '=' + encodeURIComponent(String(value)))
        .join('&');
      const response = await api.request({
        url: apiBase + '/search', method: 'POST',
        headers: { 'content-type': 'application/x-www-form-urlencoded', accept: 'application/json, text/javascript, */*; q=0.01' },
        body,
      });
      if (response.status < 200 || response.status >= 300) continue;
      const data = JSON.parse(response.text);
      if (typeof data?.error === 'string' && data.error) continue;
      if (Array.isArray(data?.results)) return data.results.filter((item) => item && typeof item === 'object');
    } catch (_) {}
  }
  throw new Error('invalid kodik response');
}

function absoluteLink(value) {
  const link = String(value ?? '').trim();
  if (!link) return null;
  if (link.startsWith('//')) return 'https:' + link;
  if (/^https?:\/\//i.test(link)) return link;
  return 'https://' + link;
}

function episodeLink(link, season, ordinal) {
  const hashAt = link.indexOf('#');
  const hash = hashAt < 0 ? '' : link.slice(hashAt);
  const withoutHash = hashAt < 0 ? link : link.slice(0, hashAt);
  const separator = withoutHash.includes('?') ? '&' : '?';
  return `${withoutHash}${separator}season=${encodeURIComponent(season)}&episode=${encodeURIComponent(ordinal)}${hash}`;
}

function mapResult(result) {
  const mediaId = String(result?.id ?? '').trim();
  const link = absoluteLink(result?.link);
  const translation = result?.translation && typeof result.translation === 'object' ? result.translation : {};
  const translationId = String(translation.id ?? '0');
  const translationTitle = String(translation.title ?? 'kodik').trim() || 'kodik';
  const title = String(result?.title ?? '').trim();
  if (!mediaId || !link) return null;
  const type = String(result?.type ?? '');
  const isSerial = type.includes('serial') || type.includes('season');
  const poster = Array.isArray(result?.screenshots) ? absoluteLink(result.screenshots[0]) : null;
  let episodes;
  if (!isSerial) {
    episodes = [{
      id: `kodik:${mediaId}:${translationId}:1`, ordinal: 1, title: 'фильм', posterUrl: poster,
      embedUrl: link, embedLabel: translationTitle, resolverSource: 'kodik', resolverId: link,
    }];
  } else {
    const season = Math.max(1, Number(result.last_season) || 1);
    const count = Number(result.episodes_count) || Number(result.last_episode) || 1;
    const last = Number(result.last_episode) || count;
    const first = Math.max(1, last - count + 1);
    const end = last > 0 ? last : 1;
    episodes = [];
    for (let ordinal = first; ordinal <= end && episodes.length < 500; ordinal++) {
      const url = episodeLink(link, season, ordinal);
      episodes.push({
        id: `kodik:${mediaId}:${translationId}:${season}:${ordinal}`,
        ordinal, title: `серия ${ordinal}`, posterUrl: poster,
        embedUrl: url, embedLabel: translationTitle, resolverSource: 'kodik', resolverId: url,
      });
    }
  }
  return {
    id: `kodik::${mediaId}::${translationId}::${encodeURIComponent(translationTitle)}`,
    title: translationTitle,
    subtitle: `kodik · ${title}`.trim(),
    episodeCount: episodes.length,
    episodes,
    requiresResolution: true,
    translationType: translation.type,
    audioLanguage: translation.audio_language,
    language: translation.language,
    subtitleLanguage: translation.subtitle_language,
  };
}

function mapResults(results) {
  const result = [];
  const seen = new Set();
  for (const item of results) {
    const source = mapResult(item);
    if (source && !seen.has(source.id)) {
      seen.add(source.id);
      result.push(source);
    }
  }
  return result;
}

async function findSources({ shikimoriId, queries = [] }) {
  const id = Number(shikimoriId);
  const byId = Number.isInteger(id) && id > 0;
  // Query the canonical ID once per lookup, not once for every title alias.
  if (byId) {
    const rows = await searchApi({ shikimori_id: id });
    const sources = mapResults(rows.filter((row) => !row.shikimori_id || Number(row.shikimori_id) === id));
    if (sources.length) return sources;
  }
  const normalize = (text) => String(text ?? '').toLowerCase().replace(/ё/g, 'е').replace(/[\s:.-]+/g, ' ').trim();
  const aliases = queries.map(normalize).filter(Boolean);
  for (const query of queries.slice(0, 3)) {
    if (!query) continue;
    const rows = await searchApi({ title: query });
    const sources = mapResults(rows.filter((row) => byId && row.shikimori_id
      ? Number(row.shikimori_id) === id
      : [row.title, row.title_orig, row.other_title].some((name) => aliases.includes(normalize(name)))));
    if (sources.length) return sources;
  }
  return [];
}

module.exports = {
  findSources,
  async search(input) {
    const query = String(input?.query ?? '').trim();
    return query ? mapResults(await searchApi({ title: query })) : [];
  },
  async findByShikimoriId(input) {
    return findSources({ shikimoriId: input?.shikimoriId, queries: [String(input?.nameHint ?? '').trim()] });
  },
  async getSource(input) {
    const sourceId = String(input?.sourceId ?? '');
    const parts = sourceId.split('::');
    if (parts.length < 3 || parts[0] !== 'kodik') return null;
    const sources = mapResults(await searchApi({ id: parts[1] }));
    let title = '';
    try { title = decodeURIComponent(parts[3] ?? ''); } catch (_) {}
    return sources.find((source) => source.id === sourceId) ?? sources.find((source) => source.title === title) ?? sources[0] ?? null;
  },
  resolveStream: resolveEmbed,
};
