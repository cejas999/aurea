/* AUREA OS minimal pass-through Service Worker (enables clean PWA install without stale cache) */
self.addEventListener("install", function () {
  self.skipWaiting();
});

self.addEventListener("activate", function (event) {
  event.waitUntil(self.clients.claim());
});

self.addEventListener("fetch", function () {
  /* Intentionally pass-through to network so audio/UI stay 100% live */
});
