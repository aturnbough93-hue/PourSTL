'use strict';

const cachePrefix = 'pourstl-web-';
const cacheName = cachePrefix + '__POURSTL_BUILD__';
const appPage = '/try';
const appAssets = [
  appPage, '/try.css', '/catalog-license.txt', '/recipe-catalog.js', '/ingredient-names.js', '/demo-core.js', '/bar-assistant.js', '/bar-agent-tools.js', '/bar-agent.js', '/feature-analytics.js', '/try.js', '/app.webmanifest',
  '/assets/brand-icon.png', '/assets/apple-touch-icon.png', '/assets/app-icon-192.png', '/assets/app-icon-512.png',
  '/assets/boulevardier.webp', '/assets/daiquiri.webp', '/assets/negroni.webp', '/assets/old-fashioned.webp',
];

self.addEventListener('install', event => {
  event.waitUntil(caches.open(cacheName).then(cache =>
    cache.addAll(appAssets.map(path => new Request(path, { cache: 'reload' })))));
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    const names = await caches.keys();
    await Promise.all(names.filter(name => name.startsWith(cachePrefix) && name !== cacheName)
      .map(name => caches.delete(name)));
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', event => {
  const url = new URL(event.request.url);
  if (event.request.method !== 'GET' || url.origin !== self.location.origin) return;
  if (event.request.mode === 'navigate' && url.pathname === appPage + '/') {
    url.pathname = appPage;
    event.respondWith(Response.redirect(url, 308));
    return;
  }
  const navigation = event.request.mode === 'navigate' && ['/try', '/try.html'].includes(url.pathname);
  const asset = (event.request.mode !== 'navigate' || url.pathname === '/catalog-license.txt') && appAssets.includes(url.pathname);
  // Cache reviewed per-recipe photos on demand instead of preloading hundreds.
  // Only same-origin static WebP asset requests can reach this branch.
  const recipePhoto = event.request.mode !== 'navigate' && !url.search
    && /^\/assets\/recipes\/[a-z0-9]+(?:-[a-z0-9]+)*\.webp$/.test(url.pathname);
  if (!navigation && !asset && !recipePhoto) return;

  event.respondWith((async () => {
    const cache = await caches.open(cacheName);
    if (navigation) {
      return await cache.match(appPage) || fetch(event.request);
    }
    const cached = await cache.match(url.pathname);
    if (cached) return cached;
    const response = await fetch(event.request);
    if (recipePhoto && response.ok && !response.redirected
        && (response.headers.get('Content-Type') || '').split(';')[0].trim().toLowerCase() === 'image/webp') {
      try { await cache.put(url.pathname, response.clone()); } catch (_) { /* quota or cache unavailable */ }
    }
    return response;
  })());
});
