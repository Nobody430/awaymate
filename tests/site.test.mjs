import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { runInNewContext } from "node:vm";

const file = name => readFileSync(new URL("../site/public/" + name, import.meta.url), "utf8");
const html = file("index.html");

test("site can load under a same-origin CSP without inline code", () => {
  const headers = file("_headers");
  assert.ok(!headers.includes("unsafe-inline"));
  for (const kind of ["script", "style"]) assert.ok(headers.includes(kind + "-src 'self'"));
  assert.ok(!/<style| style=|<script>/i.test(html));
  assert.match(html, /<script src="site.js" defer>/);
  assert.match(html, /<link rel="stylesheet" href="site.css">/);
  assert.ok(file("site.css").length);
});

test("main content, progressive controls and a consistent public invitation", () => {
  assert.equal(html.match(/<main>/g)?.length, 1);
  assert.ok(html.indexOf("<h2") < html.indexOf("<h3"));
  const links = [...html.matchAll(/<a class="[^"]*testflight" href="([^"]*)"/g)];
  assert.equal(links.length, 3);
  assert.ok(links.every(m => m[1] === links[0][1]));
  assert.match(links[0][1], /^https:\/\/testflight\.apple\.com\/join\/[a-zA-Z0-9]+$/);
  assert.ok([...html.matchAll(/<(?:select|button)\b[^>]*>/g)].every(m => /\bhidden\b/.test(m[0])));
  assert.ok(!html.includes("Alles bleibt auf deinem iPhone"));
});

test("map buffer tracks height-only changes and fractional DPR", () => {
  const canvas = { clientWidth: 375, clientHeight: 300, getContext: () => ({ setTransform() {}, clearRect() {} }) };
  const picker = { addEventListener() {}, setAttribute() {} };
  const context = {
    navigator: { languages: ["fr-CA", "en"] },
    document: {
      documentElement: {},
      getElementById: id => id === "map" ? canvas : picker,
      querySelector: () => picker,
      querySelectorAll: () => [],
    },
    fetch: () => new Promise(() => {}),
    devicePixelRatio: 1.5,
  };
  runInNewContext(file("site.js"), context);
  assert.equal(picker.value, "fr");
  context.draw();
  assert.equal(canvas.width, 563);
  canvas.clientHeight = 400;
  context.draw();
  assert.equal(canvas.height, 600);
});
