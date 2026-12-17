'use strict';
// Service worker de Finanzas (generado por tool/construir_web.dart).
//
// Guarda la app completa al instalarla y la sirve desde el teléfono: abre al
// instante y sin internet. Cada publicación trae otra VERSION; el navegador
// la descarga en segundo plano y se usa desde la siguiente apertura.

const VERSION = '__VERSION__';
const CACHE = `finanzas-${VERSION}`;
const ARCHIVOS = __ARCHIVOS__;

const inicio = new URL('index.html', self.registration.scope).href;

self.addEventListener('install', (event) => {
  event.waitUntil(
    (async () => {
      const cache = await caches.open(CACHE);
      // 'reload': siempre del servidor, nunca de la caché HTTP del navegador.
      await cache.addAll(ARCHIVOS.map((url) => new Request(url, { cache: 'reload' })));
      await self.skipWaiting();
    })(),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      for (const nombre of await caches.keys()) {
        if (nombre.startsWith('finanzas-') && nombre !== CACHE) {
          await caches.delete(nombre);
        }
      }
      await self.clients.claim();
    })(),
  );
});

self.addEventListener('fetch', (event) => {
  const peticion = event.request;
  if (peticion.method !== 'GET') return;
  const url = new URL(peticion.url);
  if (url.origin !== self.location.origin) return;

  if (peticion.mode === 'navigate') {
    event.respondWith(
      (async () => (await caches.match(inicio, { cacheName: CACHE })) ?? fetch(peticion))(),
    );
    return;
  }
  event.respondWith(desdeCache(peticion));
});

// La página avisa qué descargó antes de que este service worker la controlara.
self.addEventListener('message', (event) => {
  if (event.data?.tipo !== 'guardar' || !Array.isArray(event.data.urls)) return;
  event.waitUntil(
    (async () => {
      const cache = await caches.open(CACHE);
      for (const url of event.data.urls) {
        if (new URL(url).origin !== self.location.origin) continue;
        if (await cache.match(url)) continue;
        try {
          await cache.add(url);
        } catch (_) {
          // Sin conexión o ya no existe: se intentará en la próxima visita.
        }
      }
    })(),
  );
});

async function desdeCache(peticion) {
  const cache = await caches.open(CACHE);
  const guardada = await cache.match(peticion);
  if (guardada) return guardada;
  const respuesta = await fetch(peticion);
  if (respuesta.ok && respuesta.type === 'basic') {
    await cache.put(peticion, respuesta.clone());
  }
  return respuesta;
}
