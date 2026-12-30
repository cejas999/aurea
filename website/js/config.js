/* ==========================================================================
   AUREA Hi-Fi — Configuración centralizada del sitio (aureahifi.com)
   Edita aquí los enlaces de donación cuando tengas tus cuentas listas.
   ========================================================================== */
window.AUREA_SITE_CONFIG = {
  domain: "https://aureahifi.com",
  githubRepo: "cejas999/aurea",
  githubUrl: "https://github.com/cejas999/aurea",
  githubReleasesUrl: "https://github.com/cejas999/aurea/releases/latest",
  githubIssuesUrl: "https://github.com/cejas999/aurea/issues",

  // Valores de respaldo mientras carga la API de GitHub Releases en vivo
  fallbackRelease: {
    version: "v1.6.0",
    date: "2026-12-30",
    fileName: "AUREA-v1.6.0-x86_64.img.xz",
    sizeLabel: "544 MB",
    rawSizeLabel: "2.77 GiB",
    sha256: "17be94897fcf2dcf9177112b3c956651abcef1f3cc19c417ab46b0b30c80a084",
    downloadUrl: "https://github.com/cejas999/aurea/releases/download/v1.6.0/AUREA-v1.6.0-x86_64.img.xz",
    releaseUrl: "https://github.com/cejas999/aurea/releases/tag/v1.6.0"
  },

  // Enlaces de apoyo / donaciones
  donations: {
    buyMeACoffee: "https://buymeacoffee.com/aureahifi",
    paypal: "https://www.paypal.com/donate/?business=mauricioramirezvallejo%40gmail.com&no_recurring=0&item_name=AUREA+OS+Hi-Fi+Open-Source+Support&currency_code=USD",
    githubSponsors: "https://github.com/sponsors/cejas999"
  }
};
