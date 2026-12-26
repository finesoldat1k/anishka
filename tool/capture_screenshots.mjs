// Capture the actual Web application in an isolated Chromium profile.
// Usage and the temporary CORS exception are documented in docs/development/interface.md.
import { createServer } from 'node:http';
import { readFile, mkdir, writeFile, copyFile } from 'node:fs/promises';
import { extname, resolve, relative, dirname, isAbsolute } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const output = resolve(process.env.ANISHKA_SCREENSHOTS ?? `${root}/docs/screenshots`);
const diagnostics = resolve(output, '.capture');
const playerTime = Number(process.env.ANISHKA_PLAYER_TIME ?? 60);
if (!Number.isFinite(playerTime) || playerTime < 0) throw new Error('ANISHKA_PLAYER_TIME must be a nonnegative number of seconds.');
const sections = ['setup', 'catalog', 'ongoing', 'search', 'details', 'settings', 'voices', 'player', 'library'];
const requested = new Set((process.env.ANISHKA_CAPTURE_SECTIONS ?? '').split(',').map(value => value.trim()).filter(Boolean));
for (const name of requested) {
  if (!sections.includes(name)) throw new Error(`Unknown capture section: ${name}. Choose from ${sections.join(', ')}.`);
}
const moduleName = process.env.ANISHKA_PLAYWRIGHT ?? 'playwright-core';
const { chromium } = await import(isAbsolute(moduleName) ? pathToFileURL(moduleName).href : moduleName);
const build = resolve(root, 'build/web');
// Fail before starting a server if the Web application has not been built.
await readFile(resolve(build, 'index.html'));
const mime = { '.js': 'text/javascript', '.json': 'application/json', '.html': 'text/html', '.wasm': 'application/wasm', '.png': 'image/png', '.ttf': 'font/ttf', '.css': 'text/css' };
const server = createServer(async (request, response) => {
  try {
    const pathname = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
    const path = resolve(build, `.${pathname === '/' ? '/index.html' : pathname}`);
    if (relative(build, path).startsWith('..')) {
      response.writeHead(403).end();
      return;
    }
    const bytes = await readFile(path);
    response.writeHead(200, { 'Content-Type': mime[extname(path)] ?? 'application/octet-stream' });
    response.end(bytes);
  } catch {
    response.writeHead(404).end('Not found');
  }
});
await mkdir(diagnostics, { recursive: true });
await new Promise(done => server.listen(0, '127.0.0.1', done));
const origin = `http://127.0.0.1:${server.address().port}`;
const browser = await chromium.launch({
  executablePath: process.env.CHROME_EXECUTABLE ?? '/usr/bin/chromium',
  headless: true,
  args: ['--no-sandbox', '--disable-dev-shm-usage', '--disable-web-security', '--ignore-certificate-errors'],
}).catch(async error => {
  await new Promise(done => server.close(done));
  throw error;
});
const page = await browser.newPage({ viewport: { width: 1440, height: 960 }, deviceScaleFactor: 1 });
page.setDefaultTimeout(15000);
const captures = [];
const failures = [];
let activeSection;
if (requested.size && !requested.has('setup')) {
  await page.addInitScript(() => {
    localStorage.setItem('flutter.anishka.onboarding.completed.v1', 'true');
  });
}

// Preserve individual records; select illustrated records for documentation.
await page.route(/^https:\/\/shikimori\.(?:io|one)\/api\/animes\?/, async route => {
  const response = await route.fetch();
  const records = await response.json();
  const illustrated = records.filter(record => record.image?.original && !record.image.original.includes('missing'));
  await route.fulfill({ response, json: illustrated });
});

// Forward media bytes without changing them. The isolated capture transport
// supplies the source's referer, which browser JavaScript cannot always set.
await page.route(/\.(?:m3u8|ts|m4s)(?:\?|$)/, async route => {
  try {
    const response = await route.fetch({
      headers: { ...route.request().headers(), referer: 'https://anilibria.top/' },
      timeout: 25000,
    });
    if (response.status() >= 400) console.error(`Media HTTP ${response.status()} from ${new URL(route.request().url()).hostname}`);
    await route.fulfill({ response, headers: { ...response.headers(), 'access-control-allow-origin': '*' } });
  } catch (error) {
    if (browser.isConnected()) console.error(`Media transport failed: ${error.name}`);
    await route.abort().catch(() => {});
  }
});

async function accessible() {
  await page.waitForSelector('flutter-view', { timeout: 45000 });
  const placeholder = page.locator('flt-semantics-placeholder');
  if (await placeholder.count()) await placeholder.evaluate(element => element.click());
  await page.waitForSelector('flt-semantics-host [role="button"]', { timeout: 20000 });
}

async function go(path) {
  await page.goto(`${origin}/#${path}`, { waitUntil: 'load' });
  await accessible();
  await page.waitForTimeout(2200);
}

async function screenshot(name) {
  const { width, height } = page.viewportSize();
  await page.mouse.move(width - 5, height - 5);
  await page.waitForTimeout(900);
  const filename = `${name}.png`;
  await page.screenshot({ path: resolve(activeSection.directory, filename) });
  activeSection.captures.push({ name: filename, width, height });
}

async function section(name, action) {
  if (requested.size && !requested.has(name)) return;
  activeSection = { directory: resolve(diagnostics, 'pending', name), captures: [] };
  await mkdir(activeSection.directory, { recursive: true });
  try {
    await action();
    // Only install completed sections. A failed live request or player action
    // must not replace reviewed images with partial or loading-state captures.
    for (const capture of activeSection.captures) {
      await copyFile(resolve(activeSection.directory, capture.name), resolve(output, capture.name));
      captures.push({ section: name, ...capture });
      console.log(`Captured ${capture.name}`);
    }
  }
  catch (error) {
    failures.push({ section: name, error: error.message.split('\n')[0] });
    await page.screenshot({ path: resolve(diagnostics, `${name}.png`) });
    await writeFile(resolve(diagnostics, `${name}.txt`), await page.locator('body').innerText());
    await writeFile(resolve(diagnostics, `${name}.html`), await page.locator('flt-semantics-host').innerHTML());
    const media = await page.locator('video').evaluateAll(elements => elements.map(element => ({
      time: element.currentTime, duration: element.duration, readyState: element.readyState,
      seeking: element.seeking, paused: element.paused, errorCode: element.error?.code,
    })));
    await writeFile(resolve(diagnostics, `${name}-media.json`), JSON.stringify(media, null, 2));
    console.error(`Failed ${name}: ${error.message}`);
  } finally {
    activeSection = undefined;
    await page.setViewportSize({ width: 1440, height: 960 });
  }
}

async function button(name) {
  const locator = page.getByRole('button', { name, exact: false }).filter({ visible: true }).first();
  await locator.click();
  await page.waitForTimeout(600);
}

async function openVoiceCatalog() {
  await go('/anime/shikimori/52991/voices');
  await page.getByRole('button', { name: /^anilibria,/i }).first().waitFor({ timeout: 45000 });
  // The catalog can appear before its poster finishes loading through a proxy.
  await page.waitForLoadState('networkidle', { timeout: 45000 });
}

async function chooseAniLibria() {
  await button(/^anilibria,/i);
  await button(/^AniLibria\s+anilibria\s+озвучка студии/i);
  await page.getByRole('button', { name: /серия 1\b/ }).first().waitFor();
}

try {
  await go('/');
  await section('setup', async () => {
    await screenshot('setup-theme');
    for (const name of ['setup-interface', 'setup-playback', 'setup-review']) {
      await page.keyboard.press('Enter');
      await page.waitForTimeout(600);
      await screenshot(name);
    }
    await page.keyboard.press('Enter');
    await page.waitForTimeout(1800);
  });

  await section('catalog', async () => {
    // Reload after setup so the illustrated overview is fetched afresh.
    await go('/');
    await page.waitForTimeout(6000);
    await screenshot('catalog-desktop');
    await page.setViewportSize({ width: 390, height: 844 });
    await page.waitForTimeout(1000);
    await screenshot('catalog-mobile');
    await page.setViewportSize({ width: 1440, height: 960 });
    await button('список');
    await page.waitForTimeout(1200);
    await screenshot('catalog-list');
    await button('сетка');
    await page.mouse.move(1100, 700);
    await page.mouse.wheel(0, 1540);
    await page.waitForTimeout(1400);
    await screenshot('catalog-all');
  });

  await section('ongoing', async () => {
    await go('/ongoing');
    await page.waitForTimeout(2500);
    await screenshot('ongoing-desktop');
    await page.getByRole('textbox').last().fill('ван');
    await page.keyboard.press('Enter');
    await page.waitForTimeout(3000);
    await screenshot('ongoing-search');
  });

  await section('search', async () => {
    await go('/search');
    await page.getByRole('textbox').last().fill('магическая битва');
    await page.keyboard.press('Enter');
    await page.waitForTimeout(4000);
    await screenshot('search-desktop');
    await button('фильтры поиска');
    await page.waitForFunction(() => {
      const host = document.querySelector('flt-semantics-host');
      return host?.textContent.includes('все жанры') ||
        [...(host?.querySelectorAll('[aria-label]') ?? [])].some(element =>
          element.getAttribute('aria-label').includes('все жанры'));
    }, undefined, { timeout: 25000 });
    await screenshot('search-filters');
  });

  await section('details', async () => {
    await page.setViewportSize({ width: 1440, height: 780 });
    await go('/anime/shikimori/52991');
    await page.waitForTimeout(14000);
    await screenshot('anime-details');
    await writeFile(resolve(diagnostics, 'details.txt'), await page.locator('body').innerText());
    await page.setViewportSize({ width: 1440, height: 960 });
  });

  await section('settings', async () => {
    await go('/settings');
    await screenshot('settings-appearance');
    for (const [label, name] of [
      ['темы', 'settings-themes'], ['видео', 'settings-video'], ['аудио', 'settings-audio'],
      ['субтитры', 'settings-subtitles'], ['воспроизведение', 'settings-playback'],
      ['библиотека', 'settings-library'], ['источники', 'settings-sources'],
      ['данные', 'settings-data'], ['о приложении', 'about'],
    ]) {
      await page.getByRole('button', { name: label, exact: true }).first().evaluate(element => element.click());
      await page.waitForTimeout(500);
      await screenshot(name);
    }
    await page.getByRole('button', { name: 'темы', exact: true }).first().evaluate(element => element.click());
    await button('создать тему');
    await screenshot('theme-editor');
  });

  await section('voices', async () => {
    await openVoiceCatalog();
    await writeFile(resolve(diagnostics, 'voices.txt'), await page.locator('body').innerText());
    await screenshot('voiceovers');
    await button(/^anilibria,/i);
    await screenshot('voiceovers-expanded');
    await writeFile(resolve(diagnostics, 'voices-open.txt'), await page.locator('body').innerText());
    await button(/^AniLibria\s+anilibria\s+озвучка студии/i);
    await page.waitForTimeout(1800);
    await screenshot('episodes');
    await writeFile(resolve(diagnostics, 'episodes.txt'), await page.locator('body').innerText());
  });

  await section('player', async () => {
    if (!page.url().includes('/episodes')) {
      await openVoiceCatalog();
      await chooseAniLibria();
    }
    await page.getByRole('button', { name: /серия 1\b/ }).first().click();
    await page.waitForTimeout(12000);
    await page.mouse.move(720, 480);
    await writeFile(resolve(diagnostics, 'player.txt'), await page.locator('body').innerText());
    const video = page.locator('video').first();
    await video.waitFor({ state: 'attached', timeout: 10000 });
    await page.waitForFunction(() => [...document.querySelectorAll('video')].some(element => element.readyState >= 2), undefined, { timeout: 30000 });
    await video.evaluate(element => element.pause());
    await video.evaluate((element, time) => { element.currentTime = time; }, playerTime);
    await page.waitForFunction(time => [...document.querySelectorAll('video')].some(element =>
      !element.seeking && element.readyState >= 2 && Math.abs(element.currentTime - time) < 3), playerTime, { timeout: 45000 });
    await page.waitForTimeout(1200);
    await screenshot('player');
    // Icon-only player actions have tooltip text but no distinct DOM name;
    // click their fixed 1440x960 capture positions and verify each sheet title.
    for (const [at, title, name] of [
      [[1210, 36], 'качество видео', 'player-quality'],
      [[1385, 924], 'скорость воспроизведения', 'player-speed'],
      [[1344, 36], 'настройки плеера', 'player-settings'],
      [[1400, 36], 'серии', 'player-episodes'],
    ]) {
      await page.mouse.move(700, 450);
      await page.mouse.click(...at);
      await page.waitForTimeout(600);
      // Flutter exposes static sheet titles as aria-labels in the semantics DOM.
      await page.getByLabel(title, { exact: false }).first().waitFor();
      await screenshot(name);
      // Dispatch the real semantics action: Flutter's transient full-screen
      // semantics layers can intercept Playwright's physical pointer click.
      await page.getByRole('button', { name: 'закрыть', exact: true }).first()
        .evaluate(element => element.click());
      await page.waitForTimeout(400);
    }
  });

  await section('library', async () => {
    const response = await page.request.get('https://shikimori.io/api/animes?limit=12&order=popularity');
    const records = await response.json();
    const entries = records.filter(record => record.image?.original && !record.image.original.includes('missing')).slice(0, 10).map((record, index) => ({
      anime: {
        id: record.id, shikimori_id: record.id,
        alias: record.url, name: record.russian || record.name,
        english: record.name, year: Number((record.aired_on ?? '').slice(0, 4)) || null,
        type: record.kind, score: Number(record.score),
        poster: `https://shikimori.io${record.image.original}`,
        is_ongoing: record.status === 'ongoing', episodes_total: record.episodes,
      },
      status: ['watching', 'planned', 'completed'][index % 3],
      favorite: true, updated_at: '2026-12-07T12:00:00.000Z',
    }));
    await page.evaluate(items => {
      const write = (name, value) => localStorage.setItem(
        `flutter.anishka.files.library/${name}.json`, JSON.stringify(JSON.stringify(value)),
      );
      for (const status of ['watching', 'planned', 'completed', 'favorites']) {
        const selected = items.filter(item => status === 'favorites' ? item.favorite : item.status === status);
        write(status, selected.map(item => item.anime.shikimori_id));
      }
      for (const { anime, updated_at } of items) {
        write(`anime/${anime.shikimori_id}`, {
          shikimori_id: anime.shikimori_id, anime, collection_updated_at: updated_at,
          watched_episodes: [], episode: null, position_seconds: 0, voice: null,
        });
      }
    }, entries);
    await go('/');
    await page.reload({ waitUntil: 'load' });
    await accessible();
    await page.waitForTimeout(1500);
    await button('избранное');
    await page.waitForTimeout(3000);
    await screenshot('library-desktop');
  });
} finally {
  await writeFile(resolve(diagnostics, 'result.json'), JSON.stringify({ captures, failures }, null, 2));
  await browser.close();
  await new Promise(done => server.close(done));
}
if (failures.length) process.exitCode = 1;
