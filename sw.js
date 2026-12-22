const MOKI_SHELL_CACHE = 'moki-shell-v1';
const MOKI_SHELL_URLS = [
  new URL('./', self.registration.scope).toString(),
  new URL('./manifest.webmanifest', self.registration.scope).toString()
];

self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(MOKI_SHELL_CACHE);
    await cache.addAll(MOKI_SHELL_URLS);
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    const names = await caches.keys();
    await Promise.all(names
      .filter(name => name.startsWith('moki-shell-') && name !== MOKI_SHELL_CACHE)
      .map(name => caches.delete(name)));
    await self.clients.claim();
  })());
});

// Cache only the app shell. Supabase/API/media requests remain network-only so
// private account data is never written into the service-worker cache.
self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);
  const scope = new URL(self.registration.scope);
  if (url.origin !== scope.origin) return;

  if (request.mode === 'navigate') {
    event.respondWith((async () => {
      try {
        const response = await fetch(request);
        if (response && response.ok) {
          const cache = await caches.open(MOKI_SHELL_CACHE);
          await cache.put(MOKI_SHELL_URLS[0], response.clone());
        }
        return response;
      } catch (_) {
        return (await caches.match(MOKI_SHELL_URLS[0])) ||
          new Response('Moki ကို Offline ဖြင့် ဖွင့်မရသေးပါ။ အင်တာနက်ချိတ်ဆက်ပြီး ထပ်ကြိုးစားပါ။', {
            status: 503,
            headers: { 'Content-Type': 'text/plain; charset=utf-8' }
          });
      }
    })());
    return;
  }

  if (url.href === MOKI_SHELL_URLS[1]) {
    event.respondWith((async () => {
      const cached = await caches.match(request);
      const update = fetch(request).then(async response => {
        if (response && response.ok) {
          const cache = await caches.open(MOKI_SHELL_CACHE);
          await cache.put(request, response.clone());
        }
        return response;
      }).catch(() => null);
      return cached || await update || new Response('', { status: 503 });
    })());
  }
});

self.addEventListener('push', event => {
  let payload = {};
  try { payload = event.data ? event.data.json() : {}; }
  catch (_) { payload = { body: event.data ? event.data.text() : 'Notification အသစ်ရရှိသည်။' }; }
  const title = payload.title || 'Moki';
  const options = {
    body: String(payload.body || payload.message || 'Notification အသစ်ရရှိသည်။').slice(0, 180),
    tag: payload.tag || 'moki-push',
    data: { url: payload.url || './#alerts' }
  };
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener('notificationclick', event => {
  event.notification.close();
  const target = new URL(event.notification.data?.url || './#alerts', self.registration.scope).href;
  event.waitUntil((async () => {
    const windows = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const client of windows) {
      if (client.url.startsWith(self.registration.scope) && 'focus' in client) {
        await client.focus();
        if ('navigate' in client && client.url !== target) await client.navigate(target);
        return;
      }
    }
    if (clients.openWindow) await clients.openWindow(target);
  })());
});
