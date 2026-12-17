{{flutter_js}}
{{flutter_build_config}}

// Sin el service worker de Flutter (obsoleto): la app registra el suyo,
// sw.js, que la guarda completa en el teléfono para abrirla sin internet.
_flutter.loader.load();

if ('serviceWorker' in navigator) {
  window.addEventListener('load', async () => {
    try {
      const registro = await navigator.serviceWorker.register('sw.js');
      await navigator.serviceWorker.ready;
      // Lo que esta visita ya descargó (por ejemplo, la variante del motor de
      // dibujo que eligió el navegador) también queda guardado.
      const propios = performance
        .getEntriesByType('resource')
        .map((e) => e.name)
        .filter((url) => url.startsWith(location.origin));
      (registro.active || navigator.serviceWorker.controller)?.postMessage({
        tipo: 'guardar',
        urls: propios,
      });
    } catch (e) {
      console.warn('Sin modo sin conexión:', e);
    }
  });
}

// Pide que el navegador no borre los datos para liberar espacio.
navigator.storage?.persist?.();
