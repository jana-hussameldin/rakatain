{{flutter_js}}
{{flutter_build_config}}

// The engine is served from this site rather than a CDN so the offline copy
// holds everything the app needs to start.
_flutter.loader.load({
  config: { canvasKitBaseUrl: new URL('canvaskit/', document.baseURI).href },
});

if ('serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('sw.js').catch(() => {});
  });
}
