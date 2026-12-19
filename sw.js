// Ne Yesek? — küçük önbellek: sayfa ve menü önce internetten alınır, bağlantı yoksa son kaydedilen sürüm gösterilir.
// Sadece bu sitenin dosyaları önbelleğe girer; giriş ve puanlar (Supabase) her zaman doğrudan internetten gelir.
const ONBELLEK = "ne-yesek-v1";
const TEMEL = ["./", "index.html", "data/menu.json", "vendor/supabase.js", "manifest.json", "ikon/ikon-192.png", "ikon/apple-touch-icon.png"];

self.addEventListener("install", (olay) => {
  olay.waitUntil(caches.open(ONBELLEK).then((c) => c.addAll(TEMEL)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (olay) => {
  olay.waitUntil(
    caches.keys()
      .then((adlar) => Promise.all(adlar.filter((a) => a !== ONBELLEK).map((a) => caches.delete(a))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", (olay) => {
  const istek = olay.request;
  const adres = new URL(istek.url);
  if (istek.method !== "GET" || adres.origin !== location.origin) return;
  // menu.json?t=... gibi adresler tek bir kayıt altında tutulur.
  const anahtar = adres.pathname.endsWith("/data/menu.json") ? adres.origin + adres.pathname : istek;
  olay.respondWith(
    fetch(istek)
      .then((yanit) => {
        if (yanit.ok) {
          const kopya = yanit.clone();
          caches.open(ONBELLEK).then((c) => c.put(anahtar, kopya));
        }
        return yanit;
      })
      .catch(() => caches.match(anahtar, { ignoreSearch: true }).then((k) => k || caches.match("./")))
  );
});
