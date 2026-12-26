'use strict';

const CACHE_VERSION = 'alt-app-shell-v5';
const PRECACHE_URLS = [
  './',
  './index.html',
  './sw_register.js',
  './flutter_bootstrap.js',
  './flutter.js',
  './main.dart.js',
  './manifest.json',
  './favicon.png',
  './sqlite3.wasm',
  './drift_worker.js',
  './version.json',
  './icons/Icon-192.png',
  './icons/Icon-512.png',
  './icons/Icon-maskable-192.png',
  './icons/Icon-maskable-512.png',
  './canvaskit/canvaskit.js',
  './canvaskit/canvaskit.wasm',
  './canvaskit/chromium/canvaskit.js',
  './canvaskit/chromium/canvaskit.wasm',
  './assets/AssetManifest.bin',
  './assets/AssetManifest.bin.json',
  './assets/FontManifest.json',
  './assets/fonts/MaterialIcons-Regular.otf',
  './assets/assets/fonts/roboto-regular.ttf',
  './assets/assets/fonts/roboto-italic.ttf',
  './assets/assets/fonts/roboto-medium.ttf',
  './assets/assets/fonts/roboto-bold.ttf',
  './assets/assets/audio/focus_chime.wav',
  './assets/packages/cupertino_icons/assets/CupertinoIcons.ttf',
  './assets/packages/material_ui/shaders/ink_sparkle.frag',
  './assets/shaders/ink_sparkle.frag',
  './assets/shaders/stretch_effect.frag',
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE_VERSION)
      .then((cache) => cache.addAll(PRECACHE_URLS))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter((key) => key !== CACHE_VERSION)
            .map((oldKey) => caches.delete(oldKey)),
        ),
      )
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (event) => {
  if (event.request.method !== 'GET') return;
  const url = new URL(event.request.url);
  if (url.origin !== self.location.origin) return;

  if (event.request.mode === 'navigate') {
    event.respondWith(
      fetch(event.request)
        .then((resp) => {
          if (resp.ok) {
            const copy = resp.clone();
            caches
              .open(CACHE_VERSION)
              .then((c) => c.put('./index.html', copy))
              .catch(() => {});
          }
          return resp;
        })
        .catch(() =>
          caches
            .match('./index.html')
            .then((cached) => cached || new Response('Offline', { status: 503 })),
        ),
    );
    return;
  }

  event.respondWith(
    caches.match(event.request, { ignoreSearch: true }).then((cached) => {
      if (cached) return cached;
      return fetch(event.request)
        .then((resp) => {
          if (resp.ok) {
            const copy = resp.clone();
            caches
              .open(CACHE_VERSION)
              .then((c) => c.put(event.request, copy))
              .catch(() => {});
          }
          return resp;
        })
        .catch(() => new Response('Offline asset unavailable', { status: 503 }));
    }),
  );
});
