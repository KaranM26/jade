// Finly minimal service worker — network-first, no offline data caching.
// Exists mainly to make the app installable; financial data should always be fresh.
const SHELL = 'finly-shell-v1';
self.addEventListener('install', (e) => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(clients.claim()));
self.addEventListener('fetch', (e) => {
  if (e.request.method !== 'GET') return;
  e.respondWith(
    fetch(e.request).catch(() =>
      caches.match(e.request).then((r) => r || new Response('Offline', { status: 503 }))
    )
  );
});
