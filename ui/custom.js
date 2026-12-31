(function () {
  "use strict";

  var ACCENTS = {
    gold:    { hex: "#e5c07b", rgb: "229, 192, 123" },
    emerald: { hex: "#54c688", rgb: "84, 198, 136" },
    cyan:    { hex: "#38e8ff", rgb: "56, 232, 255" }
  };

  var SVG_CLOSE = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>';

  var state = {
    grade: "STANDBY",
    gradeLabel: "44.1 kHz LISTO",
    dacName: "AUREA",
    drawerOpen: false,
    overlayOpen: false,
    overlayMode: "signal", // "signal" | "lms" | "dsp"
    currentOverlayTab: "sources",
    appearance: { accent: "gold", backdrop: "vivid", show_badge: true }
  };

  function applyAureaBranding() {
    try {
      var fixTitle = function () {
        if (!document.title || /Lyrion|Logitech|Material/i.test(document.title)) {
          document.title = "AUREA · Bit-Perfect Audio";
        }
      };
      fixTitle();
      var titleEl = document.querySelector("title");
      if (titleEl && typeof MutationObserver !== "undefined") {
        new MutationObserver(fixTitle).observe(titleEl, { childList: true });
      }
      var icons = document.querySelectorAll('link[rel*="icon"]');
      icons.forEach(function (el) { el.href = "/signal/aurea-icon.svg"; });
      if (!icons.length) {
        var lnk = document.createElement("link");
        lnk.rel = "icon";
        lnk.type = "image/svg+xml";
        lnk.href = "/signal/aurea-icon.svg";
        document.head.appendChild(lnk);
      }
      // PWA manifest & PNG touch icons for reliable Android/iOS home screen installation
      var mf = document.querySelector('link[rel="manifest"]');
      if (mf) {
        mf.href = "/signal/manifest.json";
      } else {
        mf = document.createElement("link");
        mf.rel = "manifest";
        mf.href = "/signal/manifest.json";
        document.head.appendChild(mf);
      }
      var touch = document.querySelector('link[rel="apple-touch-icon"]');
      if (touch) touch.href = "/signal/aurea-icon-192.png";
      else {
        var ti = document.createElement("link");
        ti.rel = "apple-touch-icon";
        ti.href = "/signal/aurea-icon-192.png";
        document.head.appendChild(ti);
      }
      var tc = document.querySelector('meta[name="theme-color"]');
      if (tc) tc.content = "#0b0d12";
      if (typeof navigator !== "undefined" && navigator.serviceWorker && location.protocol === "https:") {
        navigator.serviceWorker.register("/sw.js", { scope: "/" }).catch(function () {});
      }
    } catch (e) {}
  }

  var lastFavMode = "";
  function updateDynamicFavicon(mode) {
    if (mode === lastFavMode) return;
    lastFavMode = mode;
    var href = "/signal/aurea-icon.svg";
    if (mode === "play") {
      href = "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect x="2" y="2" width="60" height="60" rx="16" fill="#0c0e12" stroke="#e5c07b" stroke-width="3"/><polygon points="24,18 48,32 24,46" fill="#e5c07b"/></svg>');
    } else if (mode === "pause") {
      href = "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect x="2" y="2" width="60" height="60" rx="16" fill="#0c0e12" stroke="#54c688" stroke-width="3"/><rect x="21" y="18" width="8" height="28" rx="2" fill="#54c688"/><rect x="35" y="18" width="8" height="28" rx="2" fill="#54c688"/></svg>');
    }
    document.querySelectorAll('link[rel="icon"],link[rel="shortcut icon"]').forEach(function (el) { el.href = href; });
  }

  function applyCleanPrefs() {
    try {
      /* Keep empty "Extras" hidden without touching user's chosen layout or homeButton */
      if (typeof lmsOptions !== "undefined") {
        lmsOptions.respectFixedVol = 2; // VOL_HIDDEN: hide disabled volume slider
      }
    } catch (e) {}
  }

  /* Fast, zero-lag CSS with crisp tablet & phone responsiveness */
  function injectShellStyles() {
    if (document.getElementById("aurea-shell-css")) return;
    var st = document.createElement("style");
    st.id = "aurea-shell-css";
    st.textContent = [
      /* Top Bar Pills */
      "#aurea-brand-btn{display:inline-flex;align-items:center;gap:8px;height:34px;padding:0 12px 0 9px;margin-left:2px;border-radius:999px;border:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.45);background:rgba(var(--aurea-accent-rgb,229,192,123),0.08);color:var(--aurea-accent,#e5c07b);font-size:12.5px;font-weight:700;letter-spacing:2.2px;cursor:pointer;transition:background .12s ease;flex-shrink:0;}",
      "#aurea-brand-btn:hover{background:rgba(var(--aurea-accent-rgb,229,192,123),0.18);border-color:var(--aurea-accent,#e5c07b);}",
      "#aurea-brand-btn img{width:18px;height:18px;border-radius:5px;}",
      "#aurea-home-pill{display:inline-flex;align-items:center;gap:6px;height:32px;padding:0 12px;margin-left:6px;border-radius:999px;border:1px solid rgba(255,255,255,0.12);background:rgba(255,255,255,0.04);color:#e7ecf4;font-size:12.5px;font-weight:600;cursor:pointer;transition:background .12s ease,border-color .12s ease;flex-shrink:0;}",
      "#aurea-home-pill:hover{background:rgba(var(--aurea-accent-rgb,229,192,123),0.16);border-color:var(--aurea-accent,#e5c07b);color:var(--aurea-accent,#e5c07b);}",
      "#aurea-signal-pill{display:inline-flex;align-items:center;gap:7px;height:30px;padding:0 12px;margin-right:8px;border-radius:999px;border:1px solid rgba(52,211,153,0.45);background:rgba(52,211,153,0.14);color:#34d399;font-size:11.5px;font-weight:700;letter-spacing:.5px;cursor:pointer;transition:background .12s ease;white-space:nowrap;flex-shrink:0;}",
      "#aurea-signal-pill:hover{background:rgba(52,211,153,0.22);}",
      "#aurea-signal-pill.BIT_PERFECT,#aurea-signal-pill.ENHANCED{color:#34d399;border-color:rgba(52,211,153,0.45);background:rgba(52,211,153,0.14);}",
      "#aurea-signal-pill.STANDBY{color:#b0bacb;border-color:rgba(255,255,255,0.14);background:rgba(255,255,255,0.04);}",
      "#aurea-signal-pill.WARNING{color:#fbbf24;border-color:rgba(251,191,36,0.45);background:rgba(251,191,36,0.1);}",
      "#aurea-signal-pill .sdot{width:7px;height:7px;border-radius:50%;background:currentColor;}",
      "#aurea-search-pill{display:inline-flex;align-items:center;justify-content:center;width:32px;height:32px;margin-right:4px;border-radius:50%;border:1px solid rgba(255,255,255,0.12);background:rgba(255,255,255,0.04);color:#e7ecf4;cursor:pointer;flex-shrink:0;}",
      "#aurea-search-pill:hover{border-color:var(--aurea-accent,#e5c07b);color:var(--aurea-accent,#e5c07b);background:rgba(var(--aurea-accent-rgb,229,192,123),0.14);}",
      /* Hide floating bottom-right search FAB everywhere so it never covers album art */
      "#browse-search-btn,.browse-search-btn{display:none!important;}",
      "body[data-aurea-hide-badge='1'] #aurea-signal-pill{display:none!important;}",
      "#main-toolbar .navdrawer-selector{display:none!important;}",

      /* Fast Solid-Obsidian Drawer (instant 60fps slide with GPU translate3d) */
      "#aurea-drawer-scrim{position:fixed;inset:0;z-index:2400;background:rgba(0,0,0,0.62);opacity:0;pointer-events:none;transition:opacity .09s linear;}",
      "#aurea-drawer-scrim.open{opacity:1;pointer-events:auto;}",
      "#aurea-drawer{position:fixed;top:0;left:0;bottom:0;height:100vh;height:100dvh;width:300px;max-width:84vw;z-index:2401;display:flex;flex-direction:column;background:#0e1219;border-right:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.22);box-shadow:18px 0 42px rgba(0,0,0,0.72);transform:translate3d(-104%,0,0);transition:transform .09s ease-out;will-change:transform;color:#f3f5f9;font-family:'Inter',-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;user-select:none;padding-top:env(safe-area-inset-top,0px);padding-bottom:env(safe-area-inset-bottom,0px);}",
      "#aurea-drawer.open{transform:translate3d(0,0,0);}",
      ".ad-head{padding:16px 16px 13px;border-bottom:1px solid rgba(255,255,255,0.08);flex-shrink:0;}",
      ".ad-toprow{display:flex;align-items:center;justify-content:space-between;gap:10px;}",
      ".ad-brand{display:flex;align-items:center;gap:10px;}",
      ".ad-brand img{width:28px;height:28px;border-radius:7px;border:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.4);}",
      ".ad-wordmark{font-size:17px;font-weight:800;letter-spacing:4px;color:var(--aurea-accent,#e5c07b);line-height:1;}",
      ".ad-tag{font-size:9.5px;font-weight:600;letter-spacing:1.8px;color:#8a96ab;margin-top:3px;}",
      /* Pixel-perfect centered SVG close button */
      ".ad-close{width:34px;height:34px;padding:0;margin:0;border-radius:50%;border:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.32);background:rgba(var(--aurea-accent-rgb,229,192,123),0.08);color:var(--aurea-accent,#e5c07b);cursor:pointer;display:flex;align-items:center;justify-content:center;flex-shrink:0;}",
      ".ad-close svg{display:block;width:16px;height:16px;}",
      ".ad-close:hover{background:rgba(var(--aurea-accent-rgb,229,192,123),0.2);}",

      /* Place 'Mi Música' library, search & view-mode icons right beside the title instead of far right */
      /* Order in Mi Música: Title -> [Todas | Variada | Música] -> [Buscar] -> [Alternar vista] */
      "#browse-view .subtoolbar.aurea-mymusic-bar > .layout{justify-content:flex-start!important;align-items:center!important;overflow-x:auto;scrollbar-width:none;flex-wrap:nowrap!important;}",
      "#browse-view .subtoolbar.aurea-mymusic-bar > .layout::-webkit-scrollbar{display:none;}",
      "#browse-view .subtoolbar.aurea-mymusic-bar .browse-title{flex:0 0 auto!important;max-width:fit-content!important;margin-right:8px!important;order:1!important;}",
      "#aurea-mm-libs{display:none;order:2;align-items:center;gap:3px;margin:0 6px 0 2px;padding:3px;border-radius:999px;background:#0a0c11;border:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.32);flex-shrink:0;}",
      "#browse-view .subtoolbar.aurea-mymusic-bar #aurea-mm-libs{display:inline-flex!important;}",
      "#aurea-mm-search{display:none;order:3;align-items:center;justify-content:center;width:32px;height:32px;margin:0 2px;border-radius:50%;border:1px solid rgba(255,255,255,0.14);background:rgba(255,255,255,0.04);color:#e7ecf4;cursor:pointer;flex-shrink:0;}",
      "#aurea-mm-search:hover{border-color:var(--aurea-accent,#e5c07b);color:var(--aurea-accent,#e5c07b);background:rgba(var(--aurea-accent-rgb,229,192,123),0.14);}",
      "#browse-view .subtoolbar.aurea-mymusic-bar #aurea-mm-search{display:inline-flex!important;}",
      "body.aurea-in-mymusic #aurea-search-pill,body.aurea-in-search #aurea-search-pill{display:none!important;}",
      "#browse-view .subtoolbar.aurea-mymusic-bar .browse-commands{flex:0 0 auto!important;margin-left:2px!important;order:4!important;}",
      "#browse-view .subtoolbar.aurea-mymusic-bar .browse-commands tr{display:inline-flex;align-items:center;gap:0;}",
      "#browse-view .subtoolbar.aurea-mymusic-bar .spacer{order:5!important;flex:1 1 auto!important;min-width:0!important;}",
      /* Hide redundant subtitle under 'Mi Música' and center title cleanly */
      "#browse-view .subtoolbar.aurea-mymusic-bar .subtoolbar-subtitle{display:none!important;}",
      "#browse-view .subtoolbar.aurea-mymusic-bar .subtoolbar-title{line-height:var(--sub-toolbar-height,44px)!important;padding-top:0!important;padding-bottom:0!important;margin-top:0!important;}",
      /* Hide redundant library switcher icon on Mi Música and all right-side commands on Inicio */
      "#browse-view.aurea-home-active .subtoolbar button,#browse-view.aurea-home-active .subtoolbar .browse-commands,#browse-view.aurea-home-active .subtoolbar table,#browse-view .subtoolbar.aurea-mymusic-bar .browse-commands button[title*='biblioteca' i],#browse-view .subtoolbar.aurea-mymusic-bar .browse-commands button[title*='library' i]{display:none!important;}",
      ".amm-btn{border:none;background:transparent;color:#a0acc2;font-size:11.5px;font-weight:600;padding:4px 10px;border-radius:999px;cursor:pointer;white-space:nowrap;line-height:1.2;}",
      ".amm-btn:hover{color:#fff!important;}",
      ".amm-btn.is-selected{background:var(--aurea-accent,#e5c07b)!important;color:#080a0f!important;font-weight:700!important;}",

      /* === SALA DE ESCUCHA HI-FI (Minimalist Home Stage confined strictly to LEFT pane!) === */
      "#browse-view.aurea-home-active #browse-list{display:none!important;}",
      "#browse-view.aurea-home-active .jump-list{display:none!important;}",
      ".lms-splitter .left-pane{position:relative!important;overflow:hidden!important;isolation:isolate;}",
      "#browse-view{position:relative!important;overflow:hidden!important;height:calc(100vh - var(--main-toolbar-height,50px) - var(--bottom-toolbar-height,72px))!important;}",
      "#aurea-home-stage{display:none;position:absolute;top:var(--sub-toolbar-height,44px);left:0;right:0;bottom:0;overflow-y:auto;-webkit-overflow-scrolling:touch;background:#0b0d12;padding:16px 18px 28px;color:#f4f6fa;font-family:'Inter',-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;box-sizing:border-box;z-index:0;}",
      "#browse-view.aurea-home-active #aurea-home-stage{display:block;}",
      "#app.np-full #aurea-home-stage,.hide-splitter #aurea-home-stage,body.aurea-np-open #aurea-home-stage{display:none!important;}",
      ".ahs-hero{display:flex;align-items:center;gap:18px;padding:16px 18px;border-radius:15px;background:linear-gradient(135deg,rgba(var(--aurea-accent-rgb,229,192,123),0.12),rgba(17,21,30,0.96) 58%);border:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.26);margin-bottom:16px;}",
      ".ahs-hero-art{width:104px;height:104px;border-radius:10px;object-fit:cover;flex-shrink:0;background:#161b26;box-shadow:0 10px 26px rgba(0,0,0,0.55);}",
      ".ahs-hero-info{min-width:0;flex:1;}",
      ".ahs-eyebrow{font-size:10px;font-weight:700;letter-spacing:1.6px;text-transform:uppercase;color:var(--aurea-accent,#e5c07b);margin-bottom:5px;display:flex;align-items:center;gap:7px;flex-wrap:wrap;}",
      ".ahs-title{font-size:1.3rem;font-weight:700;color:#fff;line-height:1.2;margin-bottom:3px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;}",
      ".ahs-sub{font-size:.86rem;color:#9aa6bc;margin-bottom:11px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;}",
      ".ahs-actions{display:flex;align-items:center;gap:8px;flex-wrap:wrap;}",
      ".ahs-btn-play{height:36px;padding:0 16px;border-radius:999px;border:none;background:var(--aurea-accent,#e5c07b);color:#080a0f;font-size:.82rem;font-weight:700;cursor:pointer;display:inline-flex;align-items:center;gap:7px;}",
      ".ahs-btn-play:hover{opacity:.92;}",
      ".ahs-btn-sec{height:36px;padding:0 14px;border-radius:999px;border:1px solid rgba(255,255,255,0.14);background:rgba(255,255,255,0.04);color:#e7ecf4;font-size:.8rem;font-weight:600;cursor:pointer;display:inline-flex;align-items:center;gap:6px;}",
      ".ahs-btn-sec:hover{border-color:var(--aurea-accent,#e5c07b);color:var(--aurea-accent,#e5c07b);}",
      ".ahs-stats{display:grid;grid-template-columns:repeat(4,1fr);gap:10px;margin-bottom:18px;}",
      ".ahs-stat{background:#12161f;border:1px solid rgba(255,255,255,0.075);border-radius:11px;padding:10px 12px;text-align:center;cursor:pointer;transition:border-color .14s;}",
      ".ahs-stat:hover{border-color:rgba(var(--aurea-accent-rgb,229,192,123),0.45);}",
      ".ahs-stat-v{font-size:1.1rem;font-weight:700;color:#fff;line-height:1.15;}",
      ".ahs-stat-k{font-size:10px;color:#8e9ab0;text-transform:uppercase;letter-spacing:1px;margin-top:3px;}",
      ".ahs-sec-head{display:flex;align-items:center;justify-content:space-between;margin-bottom:10px;}",
      ".ahs-sec-title{font-size:.92rem;font-weight:700;color:#fff;letter-spacing:.2px;}",
      ".ahs-sec-link{background:none;border:none;color:var(--aurea-accent,#e5c07b);font-size:.8rem;font-weight:600;cursor:pointer;}",
      ".ahs-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(138px,1fr));gap:12px;}",
      ".ahs-card{position:relative;background:#12161f;border:1px solid rgba(255,255,255,0.065);border-radius:12px;padding:8px;cursor:pointer;transition:border-color .14s,background .14s;min-width:0;}",
      ".ahs-card:hover{background:#181e2b;border-color:rgba(var(--aurea-accent-rgb,229,192,123),0.48);}",
      ".ahs-art-wrap{position:relative;width:100%;aspect-ratio:1/1;}",
      ".ahs-card img{width:100%;height:100%;aspect-ratio:1/1;object-fit:cover;border-radius:8px;display:block;background:#1a202e;}",
      ".ahs-badge{position:absolute;top:6px;left:6px;padding:2px 7px;border-radius:999px;background:rgba(11,13,18,0.84);border:1px solid rgba(255,255,255,0.16);color:#e7ecf4;font-size:10px;font-weight:700;letter-spacing:.4px;pointer-events:none;}",
      ".ahs-play-fab{position:absolute;right:7px;bottom:7px;width:36px;height:36px;border-radius:50%;border:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.55);background:rgba(11,13,18,0.88);color:var(--aurea-accent,#e5c07b);display:flex;align-items:center;justify-content:center;cursor:pointer;box-shadow:0 4px 14px rgba(0,0,0,0.55);padding:0;transition:transform .12s ease,background .12s ease;}",
      ".ahs-play-fab:hover,.ahs-play-fab:active{background:var(--aurea-accent,#e5c07b);color:#080a0f;transform:scale(1.06);}",
      "#aurea-wait-scrim{position:fixed;inset:0;z-index:3000;background:rgba(8,10,14,0.92);display:none;flex-direction:column;align-items:center;justify-content:center;gap:14px;color:#f3f5f9;font-family:'Inter',-apple-system,sans-serif;text-align:center;padding:24px;}",
      "#aurea-wait-scrim.open{display:flex;}",
      ".aws-spin{width:42px;height:42px;border-radius:50%;border:3px solid rgba(var(--aurea-accent-rgb,229,192,123),0.2);border-top-color:var(--aurea-accent,#e5c07b);animation:aureaSpin .8s linear infinite;}",
      "@keyframes aureaSpin{to{transform:rotate(360deg);}}",
      ".ahs-card-t{font-size:.8rem;font-weight:600;color:#f1f4f9;margin-top:7px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;}",
      ".ahs-card-s{font-size:.72rem;color:#8e9ab0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;margin-top:1px;}",
      "@media (max-width:1100px){.ahs-grid{grid-template-columns:repeat(4,1fr);}}",
      "@media (max-width:600px){",
      "  body:not(.aurea-np-open) .no-navbar{--bottom-toolbar-height:calc(var(--bottom-pad,0px) + 56px)!important;}",
      "  #aurea-home-pill{display:none!important;}",
      "  #browse-view.aurea-home-active #aurea-home-stage{position:fixed!important;top:calc(var(--main-toolbar-height,48px) + var(--sub-toolbar-height,48px))!important;left:0!important;right:0!important;bottom:calc(var(--bottom-toolbar-height,56px) + var(--mobile-npbar-height,60px))!important;width:100vw!important;height:auto!important;z-index:2!important;padding:14px 12px 24px!important;}",
      "  .ahs-grid{grid-template-columns:repeat(2,1fr)!important;gap:10px!important;}",
      "  /* 2-row Mi Musica subtoolbar so every control fits within 390px without clipping */",
      "  #browse-view.aurea-mymusic-active{--sub-toolbar-height:92px!important;}",
      "  #browse-view .subtoolbar.aurea-mymusic-bar{height:92px!important;min-height:92px!important;}",
      "  #browse-view .subtoolbar.aurea-mymusic-bar > .layout{flex-wrap:wrap!important;align-content:flex-start!important;padding:2px 2px 6px!important;row-gap:4px!important;overflow:visible!important;height:92px!important;}",
      "  #browse-view .subtoolbar.aurea-mymusic-bar #back-button{order:0!important;flex-shrink:0!important;height:40px!important;margin:0!important;}",
      "  #browse-view .subtoolbar.aurea-mymusic-bar .browse-title{order:1!important;flex:1 1 auto!important;max-width:none!important;margin-right:4px!important;height:40px!important;display:flex!important;align-items:center!important;}",
      "  #browse-view .subtoolbar.aurea-mymusic-bar .subtoolbar-title,#browse-view .subtoolbar.aurea-mymusic-bar .subtoolbar-title-single{height:40px!important;line-height:40px!important;margin-top:0!important;}",
      "  #browse-view .subtoolbar.aurea-mymusic-bar #aurea-mm-search{order:2!important;width:38px!important;height:38px!important;margin:0 2px!important;}",
      "  #browse-view .subtoolbar.aurea-mymusic-bar .browse-commands{order:3!important;margin-left:0!important;flex-shrink:0!important;height:40px!important;display:flex!important;align-items:center!important;}",
      "  #browse-view .subtoolbar.aurea-mymusic-bar .spacer{display:none!important;}",
      "  #browse-view .subtoolbar.aurea-mymusic-bar #aurea-mm-libs{order:10!important;flex:1 0 100%!important;width:100%!important;margin:0!important;padding:3px!important;justify-content:space-between!important;}",
      "  #browse-view .subtoolbar.aurea-mymusic-bar #aurea-mm-libs .amm-btn{flex:1 1 0!important;text-align:center!important;padding:6px 6px!important;font-size:12.5px!important;min-height:32px!important;}",
      "}",
      "@media (max-width:680px){",
      "  #aurea-home-stage{padding:14px 12px 78px;}",
      "  .ahs-hero{flex-direction:column;text-align:center;gap:14px;padding:18px 14px;}",
      "  .ahs-hero-art{width:128px;height:128px;}",
      "  .ahs-eyebrow,.ahs-actions{justify-content:center;}",
      "  .ahs-title{font-size:1.22rem;}",
      "  .ahs-stats{grid-template-columns:repeat(2,1fr);gap:8px;}",
      "  .ahs-grid{grid-template-columns:repeat(2,1fr);gap:10px;}",
      "}",

      /* Navigation List (touch-friendly spacing, smooth momentum scroll) */
      ".ad-nav{flex:1;overflow-y:auto;-webkit-overflow-scrolling:touch;padding:10px 12px;display:flex;flex-direction:column;gap:3px;}",
      ".ad-item{width:100%;min-height:42px;border:1px solid transparent;background:transparent;color:#e9edf5;padding:9px 13px;border-radius:10px;display:flex;align-items:center;gap:13px;font-size:14px;font-weight:500;cursor:pointer;text-align:left;}",
      ".ad-item svg{width:19px;height:19px;color:var(--aurea-accent,#e5c07b);opacity:.82;flex-shrink:0;}",
      ".ad-item:hover{background:#161c27;color:#fff;}",
      ".ad-item:hover svg{opacity:1;}",
      ".ad-item.is-selected{background:rgba(var(--aurea-accent-rgb,229,192,123),0.15)!important;border-color:rgba(var(--aurea-accent-rgb,229,192,123),0.45)!important;color:var(--aurea-accent,#e5c07b)!important;font-weight:600;}",
      ".ad-item.is-selected svg{opacity:1;color:var(--aurea-accent,#e5c07b)!important;}",

      /* Footer */
      ".ad-foot{padding:11px 14px 15px;border-top:1px solid rgba(255,255,255,0.08);display:flex;flex-direction:column;gap:8px;flex-shrink:0;}",
      ".ad-utils{display:grid;grid-template-columns:1fr 1fr;gap:8px;}",
      ".ad-util-btn{height:38px;border-radius:9px;border:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.26);background:#141923;color:#e5eaf2;font-size:12px;font-weight:600;display:inline-flex;align-items:center;justify-content:center;gap:7px;cursor:pointer;}",
      ".ad-util-btn svg{width:15px;height:15px;color:var(--aurea-accent,#e5c07b);}",
      ".ad-util-btn:hover{background:rgba(var(--aurea-accent-rgb,229,192,123),0.14);border-color:var(--aurea-accent,#e5c07b);}",
      ".ad-power-btn{height:42px;border-radius:999px;border:1px solid rgba(248,113,113,0.38);background:#181316;color:#fca5a5;font-size:13px;font-weight:700;letter-spacing:.3px;display:inline-flex;align-items:center;justify-content:center;gap:8px;cursor:pointer;}",
      ".ad-power-btn svg{width:16px;height:16px;color:#f87171;}",
      ".ad-power-btn:hover{background:rgba(248,113,113,0.22);color:#fff;}",

      /* Fast Solid Full-Screen Overlay (for AUREA Settings, DarkLogic LMS, or CamillaGUI) */
      "body.aurea-overlay-open,body.aurea-drawer-open{touch-action:pan-y!important;}",
      "#aurea-overlay{position:fixed;inset:0;height:100vh;height:100dvh;z-index:2350;background:#0b0e14;display:none;flex-direction:column;overflow:hidden;touch-action:pan-y!important;padding-top:env(safe-area-inset-top,0px);}",
      "#aurea-overlay.open{display:flex;}",
      "#aurea-lms-bar{display:none;height:50px;background:#0d1017;border-bottom:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.32);padding:0 14px;align-items:center;justify-content:space-between;flex-shrink:0;color:#fff;font-family:'Inter',-apple-system,sans-serif;}",
      "#aurea-overlay.mode-bar #aurea-lms-bar{display:flex;}",
      ".alb-title{font-size:13.5px;font-weight:700;letter-spacing:.4px;color:var(--aurea-accent,#e5c07b);display:flex;align-items:center;gap:8px;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;}",
      ".alb-close{width:34px;height:34px;padding:0;margin:0;border-radius:50%;border:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.35);background:rgba(var(--aurea-accent-rgb,229,192,123),0.1);color:var(--aurea-accent,#e5c07b);cursor:pointer;display:flex;align-items:center;justify-content:center;flex-shrink:0;}",
      ".alb-close svg{display:block;width:16px;height:16px;}",
      ".alb-close:hover{background:rgba(var(--aurea-accent-rgb,229,192,123),0.22);}",
      "#aurea-overlay-frame{width:100%;height:100%;flex:1 1 auto;min-height:0;border:none;background:#0b0e14;display:block;touch-action:pan-y!important;-webkit-overflow-scrolling:touch;}",

      /* Fast Solid Power Modal */
      "#aurea-power-modal{position:fixed;inset:0;z-index:2500;background:rgba(0,0,0,0.72);display:none;align-items:center;justify-content:center;padding:18px;}",
      "#aurea-power-modal.open{display:flex;}",
      ".apm-card{width:100%;max-width:380px;background:#121620;border:1px solid rgba(var(--aurea-accent-rgb,229,192,123),0.3);border-radius:16px;padding:22px;box-shadow:0 24px 60px rgba(0,0,0,0.8);color:#f3f5f9;font-family:'Inter',-apple-system,sans-serif;}",
      ".apm-title{font-size:1.08rem;font-weight:700;color:#fff;margin-bottom:4px;}",
      ".apm-sub{font-size:.82rem;color:#8e9ab0;margin-bottom:16px;}",
      ".apm-actions{display:flex;flex-direction:column;gap:9px;}",
      ".apm-btn{height:44px;border-radius:10px;border:1px solid rgba(255,255,255,0.12);background:#1a202c!important;color:#fff!important;font-size:.88rem;font-weight:600;cursor:pointer;display:flex;align-items:center;justify-content:center;gap:9px;}",
      ".apm-btn svg{width:17px;height:17px;flex-shrink:0;}",
      ".apm-btn:hover{background:#232b3b!important;}",
      ".apm-btn.poweroff{background:#28171b!important;border-color:rgba(248,113,113,0.45)!important;color:#fca5a5!important;}",
      ".apm-btn.poweroff:hover{background:rgba(248,113,113,0.28)!important;color:#fff!important;}",
      ".apm-btn.audio-restart{background:rgba(var(--aurea-accent-rgb,229,192,123),0.14)!important;border-color:rgba(var(--aurea-accent-rgb,229,192,123),0.5)!important;color:var(--aurea-accent,#e5c07b)!important;}",
      ".apm-btn.audio-restart:hover{background:rgba(var(--aurea-accent-rgb,229,192,123),0.24)!important;}",

      /* One-handed Mobile Bottom Navigation Bar (hidden on desktop/tablet, hidden during Now Playing & Settings) */
      "#aurea-mob-nav{display:none;}",
      "@media (max-width:600px){",
      "  #aurea-mob-nav{display:grid;grid-template-columns:repeat(4,1fr);position:fixed;left:0;right:0;bottom:0;height:calc(var(--bottom-pad,0px) + 56px);padding-bottom:var(--bottom-pad,0px);z-index:950;background:#0b0e14;border-top:1px solid rgba(255,255,255,0.1);box-shadow:0 -4px 18px rgba(0,0,0,0.45);font-family:'Inter',-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;}",
      "  body.aurea-np-open #aurea-mob-nav,body.aurea-overlay-open #aurea-mob-nav{display:none!important;}",
      "  .amn-btn{border:none;background:transparent;color:#8c98ae;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px;font-size:11px;font-weight:600;cursor:pointer;padding:4px 2px;min-height:52px;transition:color .12s ease;-webkit-tap-highlight-color:transparent;}",
      "  .amn-btn svg{width:20px;height:20px;}",
      "  .amn-btn.is-active{color:var(--aurea-accent,#e5c07b);}",
      "  .amn-btn.is-active svg{color:var(--aurea-accent,#e5c07b);}",
      "}",

      /* Tablet responsiveness */
      "@media (max-width:960px){",
      "  #aurea-signal-pill .stxt-long{display:none;}",
      "  #aurea-brand-btn{padding:0 10px 0 8px;letter-spacing:1.6px;}",
      "}",
      /* Phone responsiveness & touch targets */
      "@media (max-width:680px){",
      "  #aurea-home-pill span{display:none;}",
      "  #aurea-home-pill{padding:0 10px;margin-left:4px;height:36px;}",
      "  #aurea-signal-pill{padding:0 10px;margin-right:4px;height:36px;font-size:11px;}",
      "  #aurea-search-pill{width:38px;height:38px;margin-right:2px;}",
      "  #aurea-brand-btn{height:38px;padding:0 11px 0 9px;gap:7px;}",
      "  #aurea-brand-btn span{letter-spacing:1.4px;font-size:11.5px;}",
      "  #aurea-brand-btn img{width:17px;height:17px;}",
      "  .ad-close,.alb-close{width:40px;height:40px;}",
      "  .ad-item{min-height:46px;font-size:14.5px;padding:10px 14px;}",
      "}"
    ].join("\n");
    document.head.appendChild(st);
  }

  function buildShellDOM() {
    if (document.getElementById("aurea-drawer")) return;

    var scrim = document.createElement("div");
    scrim.id = "aurea-drawer-scrim";
    scrim.onclick = closeDrawer;
    document.body.appendChild(scrim);

    var drawer = document.createElement("aside");
    drawer.id = "aurea-drawer";
    drawer.setAttribute("aria-label", "Menú principal AUREA");
    drawer.innerHTML = [
      '<div class="ad-head">',
      '  <div class="ad-toprow">',
      '    <div class="ad-brand">',
      '      <img src="/signal/aurea-icon.svg" alt="AUREA">',
      '      <div><div class="ad-wordmark">AUREA</div><div class="ad-tag">AUDIO · v1.6.0</div></div>',
      '    </div>',
      '    <button type="button" class="ad-close" id="ad-close-btn" aria-label="Cerrar menú" title="Cerrar menú">' + SVG_CLOSE + '</button>',
      '  </div>',
      '</div>',

      '<nav class="ad-nav">',
      '  <button type="button" class="ad-item is-selected" data-nav="music">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/></svg>',
      '    <span>Música</span>',
      '  </button>',
      '  <button type="button" class="ad-item" data-nav="deezer">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><line x1="4" y1="16" x2="4" y2="12"/><line x1="8" y1="18" x2="8" y2="8"/><line x1="12" y1="18" x2="12" y2="6"/><line x1="16" y1="18" x2="16" y2="10"/><line x1="20" y1="16" x2="20" y2="12"/></svg>',
      '    <span>Deezer</span>',
      '  </button>',
      '  <button type="button" class="ad-item" data-nav="apps">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/></svg>',
      '    <span>Aplicaciones</span>',
      '  </button>',
      '  <button type="button" class="ad-item" data-nav="sources">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><ellipse cx="12" cy="5" rx="9" ry="3"/><path d="M21 12c0 1.66-4 3-9 3s-9-1.34-9-3"/><path d="M3 5v14c0 1.66 4 3 9 3s9-1.34 9-3V5"/></svg>',
      '    <span>Fuentes y Discos</span>',
      '  </button>',
      '  <button type="button" class="ad-item" data-nav="playback">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M2 12h4l3-9 6 18 3-9h4"/></svg>',
      '    <span>Reproducción y DSP</span>',
      '  </button>',
      '  <button type="button" class="ad-item" data-nav="dspgui">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><line x1="4" y1="21" x2="4" y2="14"/><line x1="4" y1="10" x2="4" y2="3"/><line x1="12" y1="21" x2="12" y2="12"/><line x1="12" y1="8" x2="12" y2="3"/><line x1="20" y1="21" x2="20" y2="16"/><line x1="20" y1="12" x2="20" y2="3"/><line x1="1" y1="14" x2="7" y2="14"/><line x1="9" y1="8" x2="15" y2="8"/><line x1="17" y1="16" x2="23" y2="16"/></svg>',
      '    <span>Editor DSP</span>',
      '  </button>',
      '  <button type="button" class="ad-item" data-nav="appearance">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><circle cx="8.5" cy="9.5" r="1.5"/><circle cx="15.5" cy="9.5" r="1.5"/><circle cx="12" cy="15.5" r="1.5"/></svg>',
      '    <span>Apariencia</span>',
      '  </button>',
      '  <button type="button" class="ad-item" data-nav="network">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M5 12.55a11 11 0 0 1 14.08 0"/><path d="M1.42 9a16 16 0 0 1 21.16 0"/><path d="M8.53 16.11a6 6 0 0 1 6.95 0"/><circle cx="12" cy="20" r="1"/></svg>',
      '    <span>Red</span>',
      '  </button>',
      '  <button type="button" class="ad-item" data-nav="system">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>',
      '    <span>Sistema</span>',
      '  </button>',
      '  <button type="button" class="ad-item" data-nav="lms">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="2" y="3" width="20" height="14" rx="2"/><line x1="8" y1="21" x2="16" y2="21"/><line x1="12" y1="17" x2="12" y2="21"/></svg>',
      '    <span>Panel Avanzado LMS</span>',
      '  </button>',
      '</nav>',

      '<div class="ad-foot">',
      '  <div class="ad-utils">',
      '    <button type="button" class="ad-util-btn" id="ad-sleep-btn" title="Temporizador de reposo">',
      '      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>',
      '      <span>Reposo</span>',
      '    </button>',
      '    <button type="button" class="ad-util-btn" id="ad-ui-btn" title="Ajustes de vista">',
      '      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="3" width="7" height="7"/><rect x="14" y="3" width="7" height="7"/><rect x="14" y="14" width="7" height="7"/><rect x="3" y="14" width="7" height="7"/></svg>',
      '      <span>Vista</span>',
      '    </button>',
      '  </div>',
      '  <button type="button" class="ad-power-btn" id="ad-power-btn">',
      '    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M18.36 6.64a9 9 0 1 1-12.73 0"/><line x1="12" y1="2" x2="12" y2="12"/></svg>',
      '    <span>Apagar</span>',
      '  </button>',
      '</div>'
    ].join("\n");
    document.body.appendChild(drawer);

    var ov = document.createElement("div");
    ov.id = "aurea-overlay";
    ov.innerHTML = [
      '<div id="aurea-lms-bar">',
      '  <div class="alb-title" id="alb-title-text">Panel Avanzado Lyrion Music Server</div>',
      '  <button type="button" class="alb-close" id="alb-close-btn" aria-label="Cerrar" title="Cerrar y volver a AUREA">' + SVG_CLOSE + '</button>',
      '</div>',
      '<iframe id="aurea-overlay-frame" title="Ajustes AUREA"></iframe>'
    ].join("\n");
    document.body.appendChild(ov);

    var pm = document.createElement("div");
    pm.id = "aurea-power-modal";
    pm.innerHTML = [
      '<div class="apm-card">',
      '  <div class="apm-title">Control de Energía · AUREA</div>',
      '  <div class="apm-sub">Selecciona qué acción deseas realizar en el streamer</div>',
      '  <div class="apm-actions">',
      '    <button type="button" class="apm-btn poweroff" data-pwr="poweroff"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M18.36 6.64a9 9 0 1 1-12.73 0"/><line x1="12" y1="2" x2="12" y2="12"/></svg><span>Apagar Mini PC de forma segura</span></button>',
      '    <button type="button" class="apm-btn" data-pwr="reboot"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="23 4 23 10 17 10"/><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"/></svg><span>Reiniciar Mini PC</span></button>',
      '    <button type="button" class="apm-btn audio-restart" data-pwr="restart_audio"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M2 12h4l3-9 6 18 3-9h4"/></svg><span>Reiniciar solo Motor de Audio</span></button>',
      '    <button type="button" class="apm-btn" data-pwr="cancel"><span>Cancelar</span></button>',
      '  </div>',
      '</div>'
    ].join("\n");
    var waitScrim = document.createElement("div");
    waitScrim.id = "aurea-wait-scrim";
    waitScrim.innerHTML = '<div class="aws-spin"></div><div id="aws-msg" style="font-size:1rem;font-weight:600">Reconectando con AUREA...</div><div style="font-size:.82rem;color:#8e9ab0">La pantalla se recargará automáticamente</div>';
    document.body.appendChild(waitScrim);

    pm.onclick = function (e) { if (e.target === pm) pm.classList.remove("open"); };
    document.body.appendChild(pm);

    var mobNav = document.createElement("nav");
    mobNav.id = "aurea-mob-nav";
    mobNav.setAttribute("aria-label", "Navegación móvil AUREA");
    mobNav.innerHTML = [
      '<button type="button" class="amn-btn is-active" data-mnav="home">',
      '  <svg viewBox="0 0 24 24" fill="currentColor"><path d="M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z"/></svg>',
      '  <span>Inicio</span>',
      '</button>',
      '<button type="button" class="amn-btn" data-mnav="music">',
      '  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/></svg>',
      '  <span>Mi Música</span>',
      '</button>',
      '<button type="button" class="amn-btn" data-mnav="deezer">',
      '  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><line x1="4" y1="16" x2="4" y2="12"/><line x1="8" y1="18" x2="8" y2="8"/><line x1="12" y1="18" x2="12" y2="6"/><line x1="16" y1="18" x2="16" y2="10"/><line x1="20" y1="16" x2="20" y2="12"/></svg>',
      '  <span>Deezer</span>',
      '</button>',
      '<button type="button" class="amn-btn" data-mnav="menu">',
      '  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><line x1="3" y1="6" x2="21" y2="6"/><line x1="3" y1="12" x2="21" y2="12"/><line x1="3" y1="18" x2="21" y2="18"/></svg>',
      '  <span>Menú</span>',
      '</button>'
    ].join("\n");
    mobNav.querySelectorAll(".amn-btn").forEach(function (btn) {
      btn.onclick = function (e) {
        e.preventDefault();
        e.stopPropagation();
        var k = btn.getAttribute("data-mnav");
        if (k === "menu") {
          openDrawer();
          return;
        }
        closeOverlay();
        closeDrawer();
        highlightMobNav(k);
        if (k === "home") {
          goHomeBrowse();
        } else if (k === "music") {
          highlightDrawerNav("music");
          openBrowseShortcut("top:/mm");
        } else if (k === "deezer") {
          highlightDrawerNav("deezer");
          openDeezerDirect();
        }
      };
    });
    document.body.appendChild(mobNav);

    document.getElementById("ad-close-btn").onclick = closeDrawer;
    document.getElementById("alb-close-btn").onclick = closeOverlay;
    drawer.querySelectorAll(".ad-item").forEach(function (btn) {
      btn.onclick = function () {
        var target = btn.getAttribute("data-nav");
        closeDrawer();
        if (target === "music") {
          closeOverlay();
          highlightDrawerNav("music");
          openBrowseShortcut("top:/mm"); // Mi Música (Biblioteca)
        } else if (target === "deezer") {
          closeOverlay();
          highlightDrawerNav("deezer");
          openDeezerDirect();
        } else if (target === "apps") {
          closeOverlay();
          highlightDrawerNav("apps");
          openBrowseShortcut("top:/apps");
        } else if (target === "dspgui") {
          window.open("/gui/index.html", "_blank", "noopener");
        } else if (target === "lms") {
          openExternalOverlay("lms", "Panel Avanzado Lyrion Music Server (Modo Oscuro)", "/DarkLogic/settings/index.html");
        } else {
          openOverlay(target);
        }
      };
    });
    document.getElementById("ad-sleep-btn").onclick = function () {
      closeDrawer();
      closeOverlay();
      try {
        if (typeof bus !== "undefined" && typeof store !== "undefined") {
          bus.$emit("dlg.open", "sleep", store.state.player);
        }
      } catch (e) {}
    };
    document.getElementById("ad-ui-btn").onclick = function () {
      closeDrawer();
      closeOverlay();
      try {
        if (typeof bus !== "undefined") bus.$emit("dlg.open", "uisettings");
      } catch (e) {}
    };
    document.getElementById("ad-power-btn").onclick = function () {
      closeDrawer();
      pm.classList.add("open");
    };
    pm.querySelectorAll("[data-pwr]").forEach(function (b) {
      b.onclick = function () {
        var act = b.getAttribute("data-pwr");
        pm.classList.remove("open");
        if (act === "cancel") return;
        if ((act === "poweroff" || act === "reboot") && !window.confirm(act === "poweroff" ? "¿Apagar AUREA ahora?" : "¿Reiniciar AUREA ahora?")) {
          return;
        }
        fetch("/signal/api/action", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ action: act })
        }).then(function (r) { return r.json(); }).then(function (d) {
          try {
            if (typeof bus !== "undefined") bus.$emit("showMessage", d.message || "Ejecutado");
          } catch (e) {}
        }).catch(function () {});
      };
    });

    window.addEventListener("keydown", function (e) {
      if (e.key === "Escape") {
        if (pm.classList.contains("open")) pm.classList.remove("open");
        else if (state.drawerOpen) closeDrawer();
        else if (state.overlayOpen) closeOverlay();
      }
    });

    window.addEventListener("message", function (e) {
      var msg = e.data || {};
      if (msg.type === "aurea-close") {
        closeOverlay();
      } else if (msg.type === "aurea-open-lms") {
        openExternalOverlay("lms", "Panel Avanzado Lyrion Music Server (Modo Oscuro)", "/DarkLogic/settings/index.html");
      } else if (msg.type === "aurea-appearance" && msg.appearance) {
        applyAppearance(msg.appearance);
      } else if (msg.type === "aurea-library") {
        syncMaterialLibrary(msg.id, msg.name);
      } else if (msg.type === "aurea-wait") {
        showWaitScrim(msg.message, msg.delay || 2500);
      }
    });
  }

  function showWaitScrim(msg, delayMs) {
    var sc = document.getElementById("aurea-wait-scrim");
    var m = document.getElementById("aws-msg");
    if (m && msg) m.textContent = msg;
    if (sc) sc.classList.add("open");
    var poll = function () {
      fetch("/signal/api/status", { cache: "no-store" }).then(function (r) {
        if (r.ok) window.location.reload();
        else setTimeout(poll, 1500);
      }).catch(function () {
        setTimeout(poll, 1500);
      });
    };
    setTimeout(poll, delayMs || 2500);
  }

  function highlightDrawerNav(key) {
    document.querySelectorAll("#aurea-drawer .ad-item").forEach(function (el) {
      el.classList.toggle("is-selected", el.getAttribute("data-nav") === key);
    });
  }

  function highlightMobNav(key) {
    document.querySelectorAll("#aurea-mob-nav .amn-btn").forEach(function (el) {
      el.classList.toggle("is-active", el.getAttribute("data-mnav") === key);
    });
  }

  function openDrawer() {
    state.drawerOpen = true;
    document.getElementById("aurea-drawer").classList.add("open");
    document.getElementById("aurea-drawer-scrim").classList.add("open");
    document.body.classList.add("aurea-drawer-open");
  }

  function closeDrawer() {
    state.drawerOpen = false;
    var d = document.getElementById("aurea-drawer");
    var s = document.getElementById("aurea-drawer-scrim");
    if (d) d.classList.remove("open");
    if (s) s.classList.remove("open");
    document.body.classList.remove("aurea-drawer-open");
  }

  function syncOverlayBottomOffset() {
    var ov = document.getElementById("aurea-overlay");
    if (!ov) return;
    // Keep bottom mini-player visible on tablets & desktops; full height on small phones
    if (window.innerWidth < 680) {
      ov.style.bottom = "0px";
      return;
    }
    var footer = document.querySelector(".np-bar, .lms-footer");
    var h = footer ? Math.round(footer.getBoundingClientRect().height) : 0;
    ov.style.bottom = (h >= 40 && h <= 110 ? h : 0) + "px";
  }

  function openOverlay(tab) {
    state.overlayOpen = true;
    state.currentOverlayTab = tab || "sources";
    highlightDrawerNav(state.currentOverlayTab);
    syncOverlayBottomOffset();
    var ov = document.getElementById("aurea-overlay");
    var fr = document.getElementById("aurea-overlay-frame");
    ov.classList.remove("mode-bar");
    if (state.overlayMode !== "signal" || !fr.getAttribute("src")) {
      state.overlayMode = "signal";
      fr.setAttribute("src", "/signal?embed=1&v=168#" + state.currentOverlayTab);
    } else {
      try {
        fr.contentWindow.postMessage({ type: "aurea-visibility", visible: true }, "*");
        fr.contentWindow.postMessage({ type: "aurea-navigate", tab: state.currentOverlayTab }, "*");
      } catch (e) {
        fr.setAttribute("src", "/signal?embed=1&v=168#" + state.currentOverlayTab);
      }
    }
    ov.classList.add("open");
    document.body.classList.add("aurea-overlay-open");
    setTimeout(function () {
      try {
        if (state.overlayOpen && state.overlayMode === "signal" && fr.contentWindow) {
          fr.contentWindow.postMessage({ type: "aurea-visibility", visible: true }, "*");
        }
      } catch (e) {}
    }, 180);
  }

  function openExternalOverlay(navKey, titleText, url) {
    state.overlayOpen = true;
    state.overlayMode = navKey;
    highlightDrawerNav(navKey);
    syncOverlayBottomOffset();
    var ov = document.getElementById("aurea-overlay");
    var fr = document.getElementById("aurea-overlay-frame");
    var tEl = document.getElementById("alb-title-text");
    if (tEl) tEl.textContent = titleText;
    ov.classList.add("mode-bar");
    fr.setAttribute("src", url);
    ov.classList.add("open");
    document.body.classList.add("aurea-overlay-open");
  }

  function closeOverlay() {
    state.overlayOpen = false;
    var ov = document.getElementById("aurea-overlay");
    var fr = document.getElementById("aurea-overlay-frame");
    if (ov) ov.classList.remove("open");
    document.body.classList.remove("aurea-overlay-open");
    try {
      if (fr && fr.contentWindow && state.overlayMode === "signal") {
        fr.contentWindow.postMessage({ type: "aurea-visibility", visible: false }, "*");
      }
    } catch (e) {}
  }

  function openBrowseShortcut(targetId, fallbackId) {
    try {
      if (typeof bus !== "undefined") {
        bus.$emit("closeDialog", "iframe-dialog");
        bus.$emit("closeDialog", "info-dialog");
        bus.$emit("expandNowPlaying", false);
        bus.$emit("browse-shortcut", targetId);
      }
      // If targetId wasn't pinned on Home, fall back cleanly (e.g. apps.deezer -> top:/apps)
      if (fallbackId) {
        setTimeout(function () {
          try {
            var subTitle = document.querySelector("#browse-view .subtoolbar .toolbar-title, #browse-view .subtoolbar .ellipsis");
            var txt = subTitle ? (subTitle.textContent || "").trim() : "";
            if (!txt || txt === "Inicio" || txt === "Home") {
              if (typeof bus !== "undefined") bus.$emit("browse-shortcut", fallbackId);
            }
          } catch (e2) {}
        }, 280);
      }
    } catch (e) {}
  }

  function goHomeBrowse() {
    openBrowseShortcut("-h");
    var browseNav = document.querySelector("#nav-browse-btn");
    if (browseNav) browseNav.click();
  }

  function syncMaterialLibrary(id, name) {
    try {
      var target = id ? String(id) : (typeof LMS_DEFAULT_LIBRARY !== "undefined" ? LMS_DEFAULT_LIBRARY : "-1");
      if (typeof store !== "undefined" && store.commit) {
        store.commit("setLibrary", target);
      }
      if (typeof bus !== "undefined") {
        bus.$emit("libraryChanged");
        if (name) bus.$emit("showMessage", "Biblioteca: " + name);
      }
    } catch (e) {}
  }

  function injectTopBar() {
    if (document.getElementById("aurea-brand-btn")) return true;
    var toolbar = document.querySelector("#main-toolbar .v-toolbar__content");
    if (!toolbar) return false;

    var brandBtn = document.createElement("button");
    brandBtn.id = "aurea-brand-btn";
    brandBtn.type = "button";
    brandBtn.title = "Menú AUREA";
    brandBtn.innerHTML = '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2.2"><line x1="3" y1="6" x2="21" y2="6"/><line x1="3" y1="12" x2="21" y2="12"/><line x1="3" y1="18" x2="21" y2="18"/></svg><img src="/signal/aurea-icon.svg" alt=""><span>AUREA</span>';
    brandBtn.onclick = function (e) {
      e.preventDefault();
      e.stopPropagation();
      openDrawer();
    };

    var homeBtn = document.createElement("button");
    homeBtn.id = "aurea-home-pill";
    homeBtn.type = "button";
    homeBtn.title = "Inicio";
    homeBtn.innerHTML = '<svg viewBox="0 0 24 24" width="16" height="16" fill="currentColor"><path d="M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z"/></svg><span>Inicio</span>';
    homeBtn.onclick = function (e) {
      e.preventDefault();
      e.stopPropagation();
      closeOverlay();
      closeDrawer();
      goHomeBrowse();
    };

    toolbar.insertBefore(homeBtn, toolbar.firstChild);
    toolbar.insertBefore(brandBtn, toolbar.firstChild);

    var sigPill = document.createElement("button");
    sigPill.id = "aurea-signal-pill";
    sigPill.type = "button";
    sigPill.title = "Ver Ruta de Señal Bit-Perfect y CamillaDSP";
    sigPill.innerHTML = '<span class="sdot"></span><span class="stxt-short">44.1 kHz</span><span class="stxt-long"> · LISTO</span>';
    sigPill.onclick = function (e) {
      e.preventDefault();
      e.stopPropagation();
      openOverlay("playback");
    };

    var searchPill = document.createElement("button");
    searchPill.id = "aurea-search-pill";
    searchPill.type = "button";
    searchPill.title = "Buscar música (local y Deezer)";
    searchPill.setAttribute("aria-label", "Buscar música");
    searchPill.innerHTML = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><line x1="20" y1="20" x2="16.2" y2="16.2"/></svg>';
    searchPill.onclick = function (e) {
      e.preventDefault();
      e.stopPropagation();
      closeOverlay();
      closeDrawer();
      openBrowseShortcut("-s");
    };

    var spacer = toolbar.querySelector(".spacer");
    if (spacer && spacer.nextSibling) {
      toolbar.insertBefore(searchPill, spacer.nextSibling);
      toolbar.insertBefore(sigPill, searchPill);
    } else {
      toolbar.appendChild(sigPill);
      toolbar.appendChild(searchPill);
    }
    return true;
  }

  function applyAppearance(app) {
    if (!app) return;
    state.appearance = app;
    var key = ACCENTS[app.accent] ? app.accent : "gold";
    var tok = ACCENTS[key];
    document.documentElement.setAttribute("data-aurea-accent", key);
    document.body.setAttribute("data-aurea-accent", key);
    document.body.setAttribute("data-aurea-backdrop", app.backdrop || "vivid");
    document.body.setAttribute("data-aurea-hide-badge", app.show_badge === false ? "1" : "0");

    var rootStyle = document.documentElement.style;
    rootStyle.setProperty("--aurea-accent", tok.hex);
    rootStyle.setProperty("--aurea-accent-rgb", tok.rgb);
    rootStyle.setProperty("--aurea-accent-soft", "rgba(" + tok.rgb + ", 0.14)");
    rootStyle.setProperty("--aurea-accent-border", "rgba(" + tok.rgb + ", 0.44)");
    rootStyle.setProperty("--primary-color", tok.hex);
    rootStyle.setProperty("--accent-color", tok.hex);
    rootStyle.setProperty("--active-color", tok.hex);
    rootStyle.setProperty("--active-nav-btn-color", tok.hex);
    rootStyle.setProperty("--highlight-rgb", tok.rgb);

    var en = app.lang === "en";
    var navMap = {
      music: en ? "My Music" : "Mi Música",
      deezer: "Deezer",
      apps: en ? "Apps" : "Aplicaciones",
      sources: en ? "Sources & Disks" : "Fuentes y Discos",
      playback: en ? "Playback & DSP" : "Reproducción y DSP",
      dspgui: en ? "DSP Editor" : "Editor DSP",
      appearance: en ? "Appearance" : "Apariencia",
      network: en ? "Network & Wi-Fi" : "Red y Wi-Fi",
      system: en ? "System" : "Sistema",
      lms: en ? "Advanced LMS Panel" : "Panel Avanzado LMS"
    };
    document.querySelectorAll("#aurea-drawer [data-nav]").forEach(function (el) {
      var k = el.getAttribute("data-nav");
      var sp = el.querySelector("span");
      if (sp && navMap[k]) sp.textContent = navMap[k];
    });
  }

  function openDeezerDirect() {
    try {
      if (typeof bus !== "undefined") {
        bus.$emit("closeDialog", "iframe-dialog");
        bus.$emit("closeDialog", "info-dialog");
        bus.$emit("expandNowPlaying", false);
        bus.$emit("browse", ["deezer", "items"], ["menu:deezer", "tags:aAbcCKWdegGiJkKloPqrRStTuEyY4", "features:hi"], "Deezer");
      }
    } catch (e) {
      openBrowseShortcut("top:/apps");
    }
  }

  function escHtml(s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, function (m) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[m];
    });
  }

  var lastHomeFetch = 0;
  function mountHomeStage() {
    var bv = document.getElementById("browse-view");
    if (!bv || document.getElementById("aurea-home-stage")) return;
    var stage = document.createElement("div");
    stage.id = "aurea-home-stage";
    stage.innerHTML = '<div style="color:#8e9ab0;font-size:.88rem;padding:24px 0">Cargando tu Sala de Escucha AUREA...</div>';
    var sub = bv.querySelector(".subtoolbar");
    if (sub && sub.nextSibling) {
      bv.insertBefore(stage, sub.nextSibling);
    } else {
      bv.appendChild(stage);
    }
  }

  function renderHomeStage(force) {
    mountHomeStage();
    var stage = document.getElementById("aurea-home-stage");
    if (!stage) return;
    var nowMs = Date.now();
    if (!force && nowMs - lastHomeFetch < 3500) return;
    lastHomeFetch = nowMs;

    fetch("/signal/api/home").then(function (r) { return r.json(); }).then(function (d) {
      if (!d || !d.ok) return;
      var s = d.stats || {};
      var now = d.now;
      var isPlaying = d.mode === "play";
      var heroTitle = now && now.title ? now.title : "Tu Sala de Escucha Hi-Fi";
      var heroSub = now && now.artist ? [now.artist, now.album].filter(Boolean).join(" — ") : "Selecciona un álbum reciente o abre tu biblioteca";
      var heroArt = now && now.artwork ? now.artwork : "/signal/aurea-icon.svg";
      var badgeTxt = now ? (escHtml(now.source) + " · " + escHtml(now.samplesize || "16") + "-bit / 44.1 kHz " + escHtml(now.type || "FLAC")) : "BIT-PERFECT · 16-BIT / 44.1 KHZ";

      var albumsHtml = (d.recent_albums || []).map(function (a) {
        var badge = a.source_label ? '<span class="ahs-badge">' + escHtml(a.source_label) + '</span>' : '';
        return '<div class="ahs-card" data-album-id="' + escHtml(a.id) + '" data-album-title="' + escHtml(a.album) + '">' +
          '<div class="ahs-art-wrap">' +
            '<img src="' + escHtml(a.artwork) + '" loading="lazy" alt="">' +
            badge +
            '<button type="button" class="ahs-play-fab" data-play-album="' + escHtml(a.id) + '" title="Reproducir álbum" aria-label="Reproducir álbum">' +
              '<svg viewBox="0 0 24 24" width="16" height="16" fill="currentColor"><polygon points="7,4 20,12 7,20"/></svg>' +
            '</button>' +
          '</div>' +
          '<div class="ahs-card-t">' + escHtml(a.album) + '</div>' +
          '<div class="ahs-card-s">' + escHtml(a.artist) + (a.year ? ' · ' + escHtml(a.year) : '') + '</div>' +
        '</div>';
      }).join("");

      stage.innerHTML =
        '<div class="ahs-sec-head">' +
          '<div class="ahs-sec-title">Últimos Álbumes Agregados</div>' +
          '<button type="button" class="ahs-sec-link" id="ahs-all-music">Abrir biblioteca ›</button>' +
        '</div>' +
        '<div class="ahs-grid">' + albumsHtml + '</div>';

      var allBtn = document.getElementById("ahs-all-music");
      if (allBtn) allBtn.onclick = function () { openBrowseShortcut("top:/mm"); };
      stage.querySelectorAll(".ahs-play-fab").forEach(function (pb) {
        pb.onclick = function (e) {
          e.preventDefault();
          e.stopPropagation();
          var aid = pb.getAttribute("data-play-album");
          if (!aid) return;
          fetch("/signal/api/home/control", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ cmd: "play_album", album_id: Number(aid) })
          }).then(function () {
            try { if (typeof bus !== "undefined") bus.$emit("showMessage", "Reproduciendo álbum"); } catch (err) {}
          }).catch(function () {});
        };
      });
      stage.querySelectorAll(".ahs-card").forEach(function (card) {
        card.onclick = function () {
          var aid = card.getAttribute("data-album-id");
          var atitle = card.getAttribute("data-album-title");
          if (aid && typeof bus !== "undefined") {
            bus.$emit("browse", ["tracks"], ["album_id:" + aid, "tags:tcuCyqKd", "sort:tracknum"], atitle || "Álbum");
          }
        };
      });
    }).catch(function () {});
  }

  var cachedLibs = null;
  var libsPainted = false;
  var lastSubTitle = "";
  var mmObserver = null;

  function updateLibPillActive() {
    var wrap = document.getElementById("aurea-mm-libs");
    if (!wrap || !cachedLibs) return;
    var activeId = String(cachedLibs.active_library_id || "");
    wrap.querySelectorAll(".amm-btn").forEach(function (btn) {
      btn.classList.toggle("is-selected", String(btn.getAttribute("data-lib-id") || "") === activeId);
    });
  }

  function renderMyMusicLibPills(sub) {
    if (!sub) return;
    var row = sub.querySelector(".layout");
    if (!row) return;
    if (!document.getElementById("aurea-mm-search")) {
      var sbtn = document.createElement("button");
      sbtn.id = "aurea-mm-search";
      sbtn.type = "button";
      sbtn.title = "Buscar música (local y Deezer)";
      sbtn.setAttribute("aria-label", "Buscar música");
      sbtn.innerHTML = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><line x1="20" y1="20" x2="16.2" y2="16.2"/></svg>';
      sbtn.onclick = function (e) {
        e.preventDefault();
        e.stopPropagation();
        closeOverlay();
        closeDrawer();
        openBrowseShortcut("-s");
      };
      row.appendChild(sbtn);
    }
    var wrap = document.getElementById("aurea-mm-libs");
    if (!wrap) {
      wrap = document.createElement("div");
      wrap.id = "aurea-mm-libs";
      row.appendChild(wrap);
      libsPainted = false;
    }
    var paint = function (d) {
      if (!d || !d.ok || !d.libraries || d.libraries.length <= 1) {
        wrap.style.display = "none";
        return;
      }
      // Keep Material Skin's Vuex library state synchronized with server's active library
      try {
        var desired = d.active_library_id ? String(d.active_library_id) : (typeof LMS_DEFAULT_LIBRARY !== "undefined" ? LMS_DEFAULT_LIBRARY : "-1");
        if (typeof store !== "undefined" && store.state && store.commit) {
          var cur = store.state.library ? String(store.state.library) : "-1";
          if (cur === "0") cur = "-1";
          if (cur !== desired) {
            store.commit("setLibrary", desired);
          }
        }
      } catch (e) {}
      if (libsPainted && wrap.children.length === d.libraries.length) {
        updateLibPillActive();
        return;
      }
      wrap.innerHTML = "";
      d.libraries.forEach(function (lib) {
        var b = document.createElement("button");
        b.type = "button";
        b.setAttribute("data-lib-id", String(lib.id || ""));
        var isActive = String(lib.id) === String(d.active_library_id || "");
        b.className = "amm-btn" + (isActive ? " is-selected" : "");
        b.textContent = lib.id === "" ? "Todas" : lib.name;
        b.onclick = function (e) {
          e.preventDefault();
          e.stopPropagation();
          fetch("/signal/api/library/select", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ id: lib.id })
          }).then(function (r) { return r.json(); }).then(function (res) {
            if (res.ok) {
              if (cachedLibs) cachedLibs.active_library_id = lib.id;
              updateLibPillActive();
              syncMaterialLibrary(lib.id, lib.id === "" ? "Todas" : lib.name);
            }
          }).catch(function () {});
        };
        wrap.appendChild(b);
      });
      libsPainted = true;
    };
    if (cachedLibs) {
      paint(cachedLibs);
    }
    fetch("/signal/api/library").then(function (r) { return r.json(); }).then(function (d) {
      cachedLibs = d;
      paint(d);
    }).catch(function () {});
  }

  function syncMyMusicToolbarLayout() {
    var isNp = false;
    try {
      if (typeof store !== "undefined" && store.state && store.state.page === "now-playing") {
        isNp = true;
      } else {
        var npEl = document.getElementById("np-page");
        if (npEl) {
          var cs = window.getComputedStyle(npEl);
          isNp = cs.display !== "none" && cs.visibility !== "hidden" && npEl.getBoundingClientRect().height > 100;
        }
      }
    } catch (e) {}
    document.body.classList.toggle("aurea-np-open", isNp);

    var bv = document.getElementById("browse-view");
    var sub = document.querySelector("#browse-view .subtoolbar");
    if (!bv || !sub) return;
    var titleEl = sub.querySelector(".subtoolbar-title");
    var txt = titleEl ? (titleEl.textContent || "").trim().toLowerCase() : "";
    var hasBackBtn = !!sub.querySelector("#back-button, #close-search-button");
    var isSearch = !!sub.querySelector("#close-search-button") || txt === "buscar" || txt === "search";
    var stateKey = (hasBackBtn ? "1:" : "0:") + (isSearch ? "s:" : "n:") + txt;
    if (stateKey === lastSubTitle) return;
    lastSubTitle = stateKey;
    var isMyMusic = hasBackBtn && (txt === "mi música" || txt === "mi musica" || txt === "my music");
    var isHome = !hasBackBtn && (txt === "inicio" || txt === "home");
    var isDeezer = hasBackBtn && txt.indexOf("deezer") !== -1;
    sub.classList.toggle("aurea-mymusic-bar", isMyMusic);
    bv.classList.toggle("aurea-mymusic-active", isMyMusic);
    bv.classList.toggle("aurea-home-active", isHome);
    document.body.classList.toggle("aurea-in-mymusic", isMyMusic);
    document.body.classList.toggle("aurea-in-search", isSearch);
    if (isHome) highlightMobNav("home");
    else if (isMyMusic) highlightMobNav("music");
    else if (isDeezer) highlightMobNav("deezer");
    if (isMyMusic) renderMyMusicLibPills(sub);
    if (isHome) renderHomeStage(false);
  }

  function observeMyMusicToolbar() {
    syncMyMusicToolbarLayout();
    // Lightweight 250ms title check (zero MutationObserver recursion/freeze risk!)
    setInterval(syncMyMusicToolbarLayout, 250);
  }

  function pollAureaStatus() {
    if (document.hidden) return;
    fetch("/signal/api/status").then(function (r) { return r.json(); }).then(function (d) {
      if (!d) return;
      if (d.appearance) applyAppearance(d.appearance);
      if (d.lms && d.lms.mode) updateDynamicFavicon(d.lms.mode);

      var pill = document.getElementById("aurea-signal-pill");
      if (pill) {
        pill.className = d.grade || "STANDBY";
        if (d.grade === "BIT_PERFECT") {
          pill.innerHTML = '<span class="sdot"></span><span class="stxt-short">✦ BIT-PERFECT</span><span class="stxt-long"> · 44.1 kHz</span>';
        } else if (d.grade === "ENHANCED") {
          pill.innerHTML = '<span class="sdot"></span><span class="stxt-short">✦ DSP 64-BIT</span><span class="stxt-long"> · 44.1 kHz</span>';
        } else if (d.grade === "WARNING") {
          pill.innerHTML = '<span class="sdot"></span><span class="stxt-short">⚠ REVISAR</span><span class="stxt-long"> · SEÑAL</span>';
        } else {
          pill.innerHTML = '<span class="sdot"></span><span class="stxt-short">44.1 kHz</span><span class="stxt-long"> · LISTO</span>';
        }
      }
    }).catch(function () {});
  }

  function boot() {
    applyAureaBranding();
    applyCleanPrefs();
    injectShellStyles();
    buildShellDOM();

    window.addEventListener("resize", function () {
      if (state.overlayOpen) syncOverlayBottomOffset();
    });

    var ccss = document.getElementById("customcss");
    if (ccss && ccss.href && ccss.href.indexOf("v=aurea16") === -1) {
      ccss.href = ccss.href.split("?")[0] + "?v=aurea16";
    }

    var tries = 0;
    var timer = setInterval(function () {
      tries++;
      if (injectTopBar()) {
        // Keep right-side queue panel pinned open on desktop like before
        try {
          if (typeof store !== "undefined" && store.state && store.state.desktopLayout && !store.state.showQueue) {
            store.commit("setShowQueue", true);
          }
        } catch (eq) {}
        observeMyMusicToolbar();
        pollAureaStatus();
        clearInterval(timer);
      } else if (tries > 40) {
        clearInterval(timer);
      }
    }, 150);

    // Preload AUREA Settings iframe silently when idle so opening any menu item is instant (0 ms)
    setTimeout(function () {
      var fr = document.getElementById("aurea-overlay-frame");
      if (fr && !fr.getAttribute("src")) {
        state.overlayMode = "signal";
        fr.setAttribute("src", "/signal?embed=1&v=168#sources");
      }
    }, 1200);

    // First-Run Setup Wizard redirect (only on brand-new installations where completed === false)
    fetch("/signal/api/setup").then(function (r) { return r.json(); }).then(function (d) {
      if (d && d.ok && d.completed === false && window.location.pathname.indexOf("/signal/setup") === -1) {
        window.location.href = "/signal/setup";
      }
    }).catch(function () {});

    setInterval(pollAureaStatus, 6000);
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", boot);
  } else {
    boot();
  }
})();
