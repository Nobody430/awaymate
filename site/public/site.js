// ---- language: the visitor's own, as far as the app speaks it (German, English, French, Italian, Spanish);
// English for everyone else. A choice made by hand is remembered on this device.
const LANGS = ["de", "en", "fr", "it", "es"];
function preferred() {
  try { const kept = localStorage.getItem("lang"); if (LANGS.includes(kept)) return kept; } catch {}
  for (const tag of (navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language || "en"])) {
    const short = String(tag).toLowerCase().slice(0, 2);
    if (LANGS.includes(short)) return short;
  }
  return "en";
}
let lang = preferred();
const picker = document.getElementById("lang");
function paint() {
  document.documentElement.lang = lang;
  picker.value = lang;
  document.querySelectorAll("[data-de]").forEach(el => { el.textContent = el.dataset[lang] || el.dataset.en; });
  document.title = "Awaymate – " + document.querySelector("h1").textContent;
  picker.setAttribute("aria-label", { de: "Sprache", en: "Language", fr: "Langue", it: "Lingua", es: "Idioma" }[lang]);
  document.querySelector(".term").setAttribute("aria-label", { de: "Beispiel", en: "Example", fr: "Exemple", it: "Esempio", es: "Ejemplo" }[lang]);
  const privacy = { de: "README.de.md#datenschutz", en: "README.md#privacy", fr: "README.fr.md#confidentialité", it: "README.it.md#privacy", es: "README.es.md#privacidad" };
  for (const a of document.querySelectorAll(".privacy")) a.href = "https://github.com/Nobody430/awaymate/blob/main/" + privacy[lang];
}
picker.addEventListener("change", () => {
  lang = picker.value;
  try { localStorage.setItem("lang", lang); } catch {}
  paint();
});
paint();
picker.hidden = false;

// ---- copy an address; the label answers, and falls back to selecting the text where copying is refused
document.querySelectorAll("[data-copy]").forEach(button => {
  button.hidden = false;
  let reset;
  button.addEventListener("click", async () => {
    clearTimeout(reset);
    const code = document.getElementById(button.dataset.copy);
    try {
      await navigator.clipboard.writeText(code.textContent.trim());
      button.textContent = { de: "Kopiert", en: "Copied", fr: "Copié", it: "Copiato", es: "Copiado" }[lang];
    } catch {
      getSelection().selectAllChildren(code);
      button.textContent = { de: "Markiert – jetzt kopieren", en: "Selected – copy now", fr: "Sélectionné – copie maintenant",
                             it: "Selezionato – ora copia", es: "Seleccionado: ahora copia" }[lang];
    }
    reset = setTimeout(() => { button.textContent = button.dataset[lang] || button.dataset.en; }, 2500);
  });
});

// ---- hero: the world as dots; countries light up one after the other, like the scratch map in the app
const canvas = document.getElementById("map"), g = canvas.getContext("2d");
const LIT = ["CH","IT","FR","ES","PT","GB","NO","GR","US","MX","BR","AR","PE","ZA","EG","JP","TH","AU","IN","CA"];
let dots = [], lit = new Set(), started = 0;
function inside(r, lat, lon) {
  let hit = false; const n = r.length / 2;
  for (let i = 0, j = n - 1; i < n; j = i++) {
    const yi = r[2*i], xi = r[2*i+1], yj = r[2*j], xj = r[2*j+1];
    if ((yi > lat) !== (yj > lat) && lon < (xj - xi) * (lat - yi) / (yj - yi) + xi) hit = !hit;
  }
  return hit;
}
function build(world) {
  const rings = [];
  for (const code in world) for (const r of world[code]) {
    let s = 90, n = -90, w = 180, e = -180;
    for (let i = 0; i < r.length; i += 2) { s = Math.min(s, r[i]); n = Math.max(n, r[i]); w = Math.min(w, r[i+1]); e = Math.max(e, r[i+1]); }
    rings.push({ code, r, s, n, w, e });
  }
  for (let lat = 80; lat >= -56; lat -= 2.4) for (let lon = -168; lon <= 178; lon += 2.4) {
    const hit = rings.find(k => lat >= k.s && lat <= k.n && lon >= k.w && lon <= k.e && inside(k.r, lat, lon));
    if (hit) dots.push([lat, lon, hit.code]);
  }
}
function draw() {
  const w = canvas.clientWidth, h = canvas.clientHeight, ratio = Math.min(devicePixelRatio || 1, 2);
  const width = Math.round(w * ratio), height = Math.round(h * ratio);
  if (canvas.width !== width || canvas.height !== height) {
    canvas.width = width;
    canvas.height = height;
  }
  g.setTransform(ratio, 0, 0, ratio, 0, 0); g.clearRect(0, 0, w, h);
  // the map sits in the right two thirds, so the headline keeps clear ground on wide screens
  const left = w > 760 ? w * .4 : 0, scale = Math.min((w - left) / 346, h / 136), ox = left + ((w - left) - 346 * scale) / 2, oy = (h - 136 * scale) / 2;
  const r = Math.max(1, scale * .62);
  for (const [lat, lon, code] of dots) {
    const on = lit.has(code);
    g.beginPath(); g.arc(ox + (lon + 168) * scale, oy + (80 - lat) * scale, on ? r * 1.25 : r, 0, 7);
    g.fillStyle = on ? "#5c9eff" : "#1b2433"; g.fill();
  }
}
function tick(t) {
  if (!started) started = t;
  const n = Math.min(LIT.length, Math.floor((t - started) / 420));
  if (n !== lit.size) { lit = new Set(LIT.slice(0, n)); draw(); }
  if (n < LIT.length) requestAnimationFrame(tick);
}
fetch("countries.json").then(r => r.json()).then(world => {
  build(world);
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) { lit = new Set(LIT); draw(); } else { draw(); requestAnimationFrame(tick); }
  new ResizeObserver(draw).observe(canvas);
}).catch(() => {});
