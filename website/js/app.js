/* ==========================================================================
   AUREA Hi-Fi (aureahifi.com) — Interactive Engine
   Auto-detect ES/EN, 60fps 44.1kHz harmonic canvas, Signal Path inspector,
   SHA-256 live proof, UI colorway showcase & GitHub Releases live sync.
   ========================================================================== */
(function () {
  "use strict";

  const CFG = window.AUREA_SITE_CONFIG || {};
  const I18N = window.AUREA_I18N || {};

  let currentLang = detectInitialLang();
  let activeStage = 0;
  let activeShaMode = "unity";
  let activeShowcaseTab = "desktop";
  let currentSha256 = (CFG.fallbackRelease && CFG.fallbackRelease.sha256) || "";

  const SHOWCASE_MEDIA = {
    desktop: { src: "assets/img/home-desktop.png?v=162", url: "https://streamer.local", mobile: false },
    wizard:  { src: "assets/img/setup-wizard-v16.png?v=161", url: "https://streamer.local/signal/setup", mobile: false },
    mobile:  { src: "assets/img/home-mobile.png?v=161", url: "https://streamer.local", mobile: true },
    cleanup: { src: "assets/img/system-cleanup.png?v=161", url: "https://streamer.local/signal#system", mobile: false }
  };

  function detectInitialLang() {
    try {
      const qs = new URLSearchParams(window.location.search).get("lang");
      if (qs === "es" || qs === "en") return qs;
      const saved = localStorage.getItem("aurea_web_lang");
      if (saved === "es" || saved === "en") return saved;
    } catch (e) {}
    const nav = (navigator.language || navigator.userLanguage || "es").toLowerCase();
    return nav.startsWith("es") ? "es" : "en";
  }

  function t(path) {
    const dict = I18N[currentLang] || I18N.es;
    let cur = dict;
    for (const k of path.split(".")) {
      if (cur && Object.prototype.hasOwnProperty.call(cur, k)) cur = cur[k];
      else return path;
    }
    return cur;
  }

  /* ---------------- Language Application ---------------- */
  function setLang(lang, persist) {
    currentLang = lang === "en" ? "en" : "es";
    if (persist) {
      try { localStorage.setItem("aurea_web_lang", currentLang); } catch (e) {}
    }
    document.documentElement.lang = currentLang;
    document.title = t("meta.title");
    const descEl = document.querySelector('meta[name="description"]');
    if (descEl) descEl.setAttribute("content", t("meta.desc"));

    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const key = el.getAttribute("data-i18n");
      const val = t(key);
      if (typeof val === "string" && val !== key) el.textContent = val;
    });

    document.querySelectorAll("[data-lang-btn]").forEach((btn) => {
      btn.classList.toggle("active", btn.getAttribute("data-lang-btn") === currentLang);
    });

    renderSignalNodes();
    renderSignalInspector();
    renderShaProof();
    renderShowcaseCaption();
    renderPillars();
  }

  /* ---------------- 1. Signal Path Interactive Diagram ---------------- */
  function renderSignalNodes() {
    const wrap = document.getElementById("signalNodes");
    if (!wrap) return;
    const stages = t("signal.stages") || [];
    wrap.innerHTML = stages.map((st, idx) => `
      <button type="button" class="sig-node ${idx === activeStage ? "active" : ""}" role="tab" aria-selected="${idx === activeStage}" data-stage="${idx}">
        <span class="sig-num">${st.num}</span>
        <div class="sig-short">${st.short}</div>
        <div class="sig-mini">${st.badge.split("·")[0].trim()}</div>
      </button>
    `).join("");

    wrap.querySelectorAll(".sig-node").forEach((btn) => {
      btn.addEventListener("click", () => {
        activeStage = Number(btn.getAttribute("data-stage"));
        renderSignalNodes();
        renderSignalInspector();
      });
    });
  }

  function renderSignalInspector() {
    const stages = t("signal.stages") || [];
    const st = stages[activeStage];
    if (!st) return;
    document.getElementById("inspBadge").textContent = st.badge;
    document.getElementById("inspTitle").textContent = st.name;
    document.getElementById("inspSummary").textContent = st.summary;
    document.getElementById("inspSpecs").innerHTML = st.specs.map(([k, v]) => `
      <div class="spec-row">
        <div class="spec-k">${k}</div>
        <div class="spec-v">${v}</div>
      </div>
    `).join("");
  }

  /* ---------------- 2. Interactive SHA-256 Proof ---------------- */
  function renderShaProof() {
    const isUnity = activeShaMode === "unity";
    const inHash = "9f4c82d1a07b5e39c6410b8d7e23a4f1c9b08e12d45a7301e6b92c4d8a17f502";
    const outHash = isUnity
      ? inHash
      : "3b19e7a48c20f5129e8d47b06a31c95f02e74a8b13d6c509f82a4e17b0c39d61";

    const btnU = document.getElementById("btnShaUnity");
    const btnA = document.getElementById("btnShaAtten");
    const outEl = document.getElementById("shaOutHash");
    const altEl = document.getElementById("shaAltered");
    const verEl = document.getElementById("shaVerdict");

    if (btnU && btnA) {
      btnU.classList.toggle("active", isUnity);
      btnA.classList.toggle("active", !isUnity);
      btnA.classList.toggle("warn", !isUnity);
    }
    if (outEl) {
      outEl.textContent = outHash;
      outEl.className = "sha-v " + (isUnity ? "match" : "mismatch");
    }
    if (altEl) {
      altEl.textContent = isUnity ? "0 / 88,200" : "88,198 / 88,200";
      altEl.className = "sha-v " + (isUnity ? "match" : "mismatch");
    }
    if (verEl) {
      verEl.textContent = isUnity ? t("proof.sha_verdict_ok") : t("proof.sha_verdict_warn");
      verEl.className = "sha-verdict " + (isUnity ? "ok" : "warn");
    }
  }

  /* ---------------- 3. Interface Showcase & Live Accent ---------------- */
  function renderShowcase() {
    const media = SHOWCASE_MEDIA[activeShowcaseTab] || SHOWCASE_MEDIA.desktop;
    const frame = document.getElementById("deviceFrame");
    const img = document.getElementById("showcaseImg");
    const url = document.getElementById("deviceUrl");
    if (frame) frame.classList.toggle("mobile-mode", media.mobile);
    if (img) img.src = media.src;
    if (url) url.textContent = media.url;
    document.querySelectorAll("[data-sc-tab]").forEach((b) => {
      b.classList.toggle("active", b.getAttribute("data-sc-tab") === activeShowcaseTab);
    });
    renderShowcaseCaption();
  }

  function renderShowcaseCaption() {
    const cap = document.getElementById("showcaseCaption");
    if (cap) cap.textContent = t("showcase.captions." + activeShowcaseTab);
  }

  /* ---------------- 4. Open-Source Pillars ---------------- */
  function renderPillars() {
    const grid = document.getElementById("pillarsGrid");
    if (!grid) return;
    const items = t("pillars.items") || [];
    grid.innerHTML = items.map((it) => `
      <div class="pillar-card">
        <div class="card-tag">${it.tag}</div>
        <h3>${it.title}</h3>
        <p>${it.desc}</p>
      </div>
    `).join("");
  }

  /* ---------------- 5. GitHub Releases Live Sync ---------------- */
  async function syncLatestRelease() {
    const fb = CFG.fallbackRelease;
    if (fb) applyReleaseUI(fb);

    try {
      const r = await fetch(`https://api.github.com/repos/${CFG.githubRepo}/releases/latest`, {
        headers: { Accept: "application/vnd.github+json" }
      });
      if (!r.ok) return;
      const data = await r.json();
      const tag = data.tag_name || fb.version;
      const imgAsset = (data.assets || []).find((a) => a.name && a.name.endsWith(".img.xz"));
      if (!imgAsset) return;

      const sizeMb = Math.ceil(imgAsset.size / (1024 * 1024)) + " MB";
      const shaMatch = (data.body || "").match(/\b([a-f0-9]{64})\b/i);
      applyReleaseUI({
        version: tag,
        fileName: imgAsset.name,
        sizeLabel: sizeMb,
        sha256: shaMatch ? shaMatch[1].toLowerCase() : fb.sha256,
        downloadUrl: imgAsset.browser_download_url,
        releaseUrl: data.html_url || fb.releaseUrl
      });
    } catch (e) {}
  }

  function applyReleaseUI(rel) {
    currentSha256 = rel.sha256 || currentSha256;
    const set = (id, v) => { const e = document.getElementById(id); if (e && v) e.textContent = v; };
    set("heroVerBadge", rel.version);
    set("heroSizeVal", rel.sizeLabel);
    set("dlVersionTag", rel.version);
    set("dlFileName", rel.fileName);
    set("dlSizeVal", rel.sizeLabel);
    set("dlShaCode", currentSha256);

    const pBtn = document.getElementById("dlPrimaryBtn");
    if (pBtn && rel.downloadUrl) pBtn.href = rel.downloadUrl;
    const rBtn = document.getElementById("dlReleaseBtn");
    if (rBtn && rel.releaseUrl) rBtn.href = rel.releaseUrl;
  }

  /* ---------------- 6. Donations Config Binding ---------------- */
  function bindDonations() {
    const d = CFG.donations || {};
    const bind = (id, url) => {
      const el = document.getElementById(id);
      if (el && url) el.href = url;
    };
    bind("linkBmc", d.buyMeACoffee);
    bind("linkPaypal", d.paypal);
    bind("linkSponsors", d.githubSponsors);
  }

  /* ---------------- 7. 60fps Harmonic Bit-Perfect Canvas ---------------- */
  function initHeroCanvas() {
    const canvas = document.getElementById("heroWaveCanvas");
    if (!canvas) return;
    if (window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    const ctx = canvas.getContext("2d");
    let w = 0, h = 0, dpr = Math.min(window.devicePixelRatio || 1, 2);
    let mouseY = 0.52;
    let targetMouseY = 0.52;
    let phase = 0;

    function resize() {
      w = canvas.clientWidth;
      h = canvas.clientHeight;
      canvas.width = Math.floor(w * dpr);
      canvas.height = Math.floor(h * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    }
    resize();
    window.addEventListener("resize", resize, { passive: true });
    window.addEventListener("mousemove", (e) => {
      targetMouseY = Math.max(0.2, Math.min(0.82, e.clientY / Math.max(window.innerHeight, 1)));
    }, { passive: true });

    const curves = [
      { amp: 24, freq: 0.0052, speed: 0.014, alpha: 0.34, width: 1.4, color: "229, 192, 123" },
      { amp: 14, freq: 0.0091, speed: 0.021, alpha: 0.18, width: 1.0, color: "245, 223, 178" },
      { amp: 34, freq: 0.0033, speed: 0.009, alpha: 0.11, width: 1.0, color: "56, 232, 255" }
    ];

    function draw() {
      ctx.clearRect(0, 0, w, h);
      mouseY += (targetMouseY - mouseY) * 0.04;
      const baseY = h * (0.48 + (mouseY - 0.5) * 0.16);

      for (const c of curves) {
        const grad = ctx.createLinearGradient(0, 0, w, 0);
        grad.addColorStop(0, `rgba(${c.color}, 0)`);
        grad.addColorStop(0.22, `rgba(${c.color}, ${c.alpha})`);
        grad.addColorStop(0.72, `rgba(${c.color}, ${c.alpha * 0.85})`);
        grad.addColorStop(1, `rgba(${c.color}, 0)`);

        ctx.beginPath();
        ctx.strokeStyle = grad;
        ctx.lineWidth = c.width;
        const step = Math.max(6, Math.floor(w / 140));
        for (let x = 0; x <= w; x += step) {
          const env = Math.sin((x / w) * Math.PI);
          const y = baseY + Math.sin(x * c.freq + phase * c.speed * 60) * c.amp * env
            + Math.cos(x * c.freq * 2.1 - phase * c.speed * 42) * (c.amp * 0.32) * env;
          if (x === 0) ctx.moveTo(x, y);
          else ctx.lineTo(x, y);
        }
        ctx.stroke();
      }
      phase += 0.016;
      requestAnimationFrame(draw);
    }
    requestAnimationFrame(draw);
  }

  /* ---------------- 8. Scroll Reveal & Navbar ---------------- */
  function initScrollEffects() {
    const nav = document.getElementById("navWrap");
    const onScroll = () => {
      if (nav) nav.classList.toggle("scrolled", window.scrollY > 36);
    };
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });

    const obs = new IntersectionObserver((entries) => {
      entries.forEach((en) => {
        if (en.isIntersecting) {
          en.target.classList.add("visible");
          obs.unobserve(en.target);
        }
      });
    }, { threshold: 0.12 });
    document.querySelectorAll(".reveal").forEach((el) => obs.observe(el));
  }

  /* ---------------- Boot ---------------- */
  document.addEventListener("DOMContentLoaded", () => {
    document.querySelectorAll("[data-lang-btn]").forEach((btn) => {
      btn.addEventListener("click", () => setLang(btn.getAttribute("data-lang-btn"), true));
    });

    const btnU = document.getElementById("btnShaUnity");
    const btnA = document.getElementById("btnShaAtten");
    if (btnU) btnU.addEventListener("click", () => { activeShaMode = "unity"; renderShaProof(); });
    if (btnA) btnA.addEventListener("click", () => { activeShaMode = "atten"; renderShaProof(); });

    document.querySelectorAll("[data-sc-tab]").forEach((btn) => {
      btn.addEventListener("click", () => {
        activeShowcaseTab = btn.getAttribute("data-sc-tab");
        renderShowcase();
      });
    });

    document.querySelectorAll("[data-sc-accent]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const accent = btn.getAttribute("data-sc-accent");
        const sec = document.getElementById("interface");
        if (sec) sec.setAttribute("data-showcase-accent", accent);
        document.querySelectorAll("[data-sc-accent]").forEach((b) => {
          b.classList.toggle("active", b === btn);
        });
      });
    });

    const copyBtn = document.getElementById("btnCopySha");
    if (copyBtn) {
      copyBtn.addEventListener("click", async () => {
        try {
          await navigator.clipboard.writeText(currentSha256);
          copyBtn.textContent = t("download.copied_sha");
          setTimeout(() => { copyBtn.textContent = t("download.copy_sha"); }, 2200);
        } catch (e) {}
      });
    }

    const burger = document.getElementById("navBurger");
    const mMenu = document.getElementById("mobileMenu");
    const mClose = document.getElementById("mobileClose");
    if (burger && mMenu) {
      burger.addEventListener("click", () => mMenu.classList.add("open"));
      if (mClose) mClose.addEventListener("click", () => mMenu.classList.remove("open"));
      mMenu.querySelectorAll("a").forEach((a) => a.addEventListener("click", () => mMenu.classList.remove("open")));
    }

    bindDonations();
    setLang(currentLang, false);
    renderShowcase();
    syncLatestRelease();
    initHeroCanvas();
    initScrollEffects();
  });
})();
