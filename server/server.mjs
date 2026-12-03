// Awaymate push server for Node 20+ / Docker (Fly.io, a VPS, a Raspberry Pi …). No dependencies.
// Pushes go through the Awaymate relay (RELAY_URL) or – if you built the app yourself – directly to Apple
// with your own APNs key (APNS_KEY_ID, APNS_KEY_P8, APPLE_TEAM_ID, APNS_TOPIC).
import http from "node:http";
import http2 from "node:http2";
import fs from "node:fs";
import path from "node:path";
import { createEngine } from "./core.mjs";
import { apnsJwt, apnsHeaders, pushViaRelay } from "./apns.mjs";

const env = process.env;
const creds = { keyId: env.APNS_KEY_ID || "", teamId: env.APPLE_TEAM_ID || "", p8: env.APNS_KEY_P8 || "",
                topic: env.APNS_TOPIC || "com.nobody430.skylog", host: env.APNS_HOST || "https://api.push.apple.com" };
const direct = !!(creds.keyId && creds.p8 && creds.teamId);
const relay = env.RELAY_URL || "";
const cfg = {
  port: Number(env.PORT || 8080), token: env.SERVER_TOKEN || "", faKey: env.FLIGHTAWARE_KEY || "",
  maxDevices: Number(env.MAX_DEVICES || 20), pushMode: direct ? "direct" : relay ? "relay" : "off",
};
const dataDir = env.DATA_DIR || "/data";
const stateFile = path.join(dataDir, "state.json");
const log = (...a) => console.log(new Date().toISOString(), ...a);

// A missing file is a fresh start; a file that cannot be read or understood stops the server instead of being
// overwritten with an empty state (invitations, devices and the connector would be lost).
let state = { devices: {} };
try { state = JSON.parse(fs.readFileSync(stateFile, "utf8")); }
catch (e) { if (e.code !== "ENOENT") { log("state file unreadable, not starting:", e.message); process.exit(1); } }
async function save() {
  // written next to the file and then swapped in: a crash in the middle never leaves half a file
  try { fs.mkdirSync(dataDir, { recursive: true }); fs.writeFileSync(stateFile + ".tmp", JSON.stringify(state), { mode: 0o600 }); fs.renameSync(stateFile + ".tmp", stateFile); }
  // not swallowed: whoever asked must learn that nothing reached the disk (the app then tries again), instead of
  // an "ok" for something that is gone after the next restart
  catch (e) { log("save", e.message); throw e; }
}
// one request that goes wrong must never end the whole server
process.on("unhandledRejection", (e) => log("unhandled", e?.message || String(e)));

// Apple only speaks HTTP/2, which Node's fetch doesn't – so the direct path uses node:http2.
let session = null;
function apns() {
  if (!session || session.closed || session.destroyed) {
    session = http2.connect(creds.host);
    session.on("error", (e) => { log("apns session", e.message); session = null; });
  }
  return session;
}
async function sendDirect(deviceToken, payload, opts = {}) {
  const jwt = await apnsJwt(creds);
  return new Promise((resolve) => {
    const req = apns().request({ ":method": "POST", ":path": `/3/device/${deviceToken}`, ...apnsHeaders(jwt, { ...opts, topic: creds.topic }) });
    let status = 0, body = "";
    req.on("response", (h) => { status = h[":status"]; });
    req.on("data", (d) => (body += d));
    req.on("end", () => {
      let reason = "";
      try { reason = JSON.parse(body).reason || ""; } catch {}
      resolve({ ok: status === 200, status, reason });
    });
    req.on("error", (e) => resolve({ ok: false, status: 0, reason: e.message }));
    // a connection that died without a word must not hold up the whole flight check: after 15 seconds it is given
    // up (and opened anew for the next push)
    req.setTimeout(15_000, () => {
      try { req.close(http2.constants.NGHTTP2_CANCEL); } catch {}
      try { session?.destroy(); } catch {}
      session = null;
      resolve({ ok: false, status: 0, reason: "timeout" });
    });
    req.end(JSON.stringify(payload));
  });
}
const sendPush = (t, p, o) => direct ? sendDirect(t, p, o) : relay ? pushViaRelay(relay, t, p, o) : Promise.resolve({ ok: false, status: 0, reason: "no push configured" });

// Device sync document (one file)
const dataFile = path.join(dataDir, "sync.json");
const store = {
  // a missing file means "nothing stored yet"; an unreadable one is an error, never taken for "nothing stored"
  get: async () => {
    let text;
    try { text = fs.readFileSync(dataFile, "utf8"); } catch (e) { if (e.code === "ENOENT") return null; throw e; }
    return JSON.parse(text);
  },
  put: async (doc) => { fs.mkdirSync(dataDir, { recursive: true }); fs.writeFileSync(dataFile + ".tmp", JSON.stringify(doc), { mode: 0o600 }); fs.renameSync(dataFile + ".tmp", dataFile); },
};
const engine = createEngine({ cfg, state, save, sendPush, store, log });
setInterval(() => engine.loop().catch((e) => log("loop", e.message)), 60_000);

// PUBLIC_ORIGIN: the address this server is reached at (https://…). Sign-in pages and links are built from it, never
// from what a request claims. TRUST_PROXY=1: the server sits behind a proxy of its own (Fly.io, nginx) whose headers count.
const publicOrigin = String(env.PUBLIC_ORIGIN || "").replace(/\/+$/, "");
const trustProxy = env.TRUST_PROXY === "1";
if (!publicOrigin && !trustProxy) log("note", "PUBLIC_ORIGIN is not set: the connector's sign-in needs it (or TRUST_PROXY=1 behind your own proxy).");

// compared without giving away how much of it was right
const sameText = (a, b) => { if (typeof a !== "string" || a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; };

/** The caller's address behind an own proxy: Fly's own header only on Fly (elsewhere a caller could write it), else
 *  the last entry of X-Forwarded-For – the one the proxy itself added (what stands before it is the caller's word). */
function callerAddress(req) {
  if (trustProxy) {
    const fly = env.FLY_APP_NAME ? String(req.headers["fly-client-ip"] || "").trim() : "";
    const last = String(req.headers["x-forwarded-for"] || "").split(",").pop().trim();
    if (fly || last) return fly || last;
  }
  return req.socket.remoteAddress || "";
}

http.createServer(async (req, res) => {
  let body = "";
  req.setEncoding("utf8");   // decode across chunk borders: a split umlaut must not turn into a replacement character
  const pathOnly = (req.url || "/").split("?")[0];
  // Behind an own proxy that says the request came in unencrypted: a page is sent on to the safe address, everything
  // else is refused, so no password or sign-in travels in the clear. (Without a proxy in front this server speaks
  // plain http by nature – it belongs behind one, see the README.)
  if (trustProxy && String(req.headers["x-forwarded-proto"] || "").split(",")[0].trim().toLowerCase() === "http") {
    if ((req.method === "GET" || req.method === "HEAD") && req.headers.host) {
      res.writeHead(308, { location: `https://${req.headers.host}${req.url || "/"}`, connection: "close" });
      res.end();
    } else {
      res.writeHead(400, { "content-type": "application/json", connection: "close" });
      res.end('{"error":"https only"}');
    }
    return;
  }
  // only the sync document and the hand-over to a new server (which carries it) may be large – and only from the
  // owner: everyone else is small by nature, so a stranger cannot make the server hold megabytes
  const owner = !!cfg.token && sameText(req.headers.authorization, `Bearer ${cfg.token}`);
  const most = owner && ((pathOnly === "/data" && req.method === "PUT") || pathOnly === "/move/import") ? 4_600_000 : 300_000;
  if (Number(req.headers["content-length"] || 0) > most * 4) { res.writeHead(413, { connection: "close" }); res.end(); return; }
  let tooMuch = false;
  // a caller that hangs up in the middle ends this one request, nothing else
  try { for await (const chunk of req) { body += chunk; if (body.length > most) { tooMuch = true; break; } } }
  catch { res.destroy(); return; }
  if (tooMuch) { res.writeHead(413, { "content-type": "application/json", connection: "close" }); res.end('{"error":"too large"}'); return; }
  const r = await engine.handle({ method: req.method, path: pathOnly,
                                  // what a caller writes into a header is believed only behind an own proxy (TRUST_PROXY=1)
                                  ip: callerAddress(req),
                                  query: (req.url || "").includes("?") ? "?" + (req.url || "").split("?").slice(1).join("?") : "",
                                  origin: publicOrigin || `https://${trustProxy ? req.headers.host || "" : ""}`,
                                  authorization: req.headers.authorization,
                                  language: req.headers["accept-language"] || "", body })
    .catch((e) => { log("error", e.message); return { status: 500, json: { error: "server error" } }; });
  if (r.redirect) {
    res.writeHead(r.status, { location: r.redirect, "cache-control": "no-store" });
    res.end();
  } else if (r.empty) {
    res.writeHead(r.status);
    res.end();
  } else if (r.text !== undefined) {
    res.writeHead(r.status, { "content-type": "application/json", "cache-control": "no-store" });
    res.end(r.text);
  } else if (r.html) {
    res.writeHead(r.status, { "content-type": "text/html; charset=utf-8", "cache-control": "no-store", "referrer-policy": "no-referrer",
                             "x-frame-options": "DENY", "x-content-type-options": "nosniff", "content-security-policy": "frame-ancestors 'none'; base-uri 'none'; object-src 'none'" });
    res.end(r.html);
  } else {
    res.writeHead(r.status, { "content-type": "application/json", "cache-control": "no-store", "x-content-type-options": "nosniff", ...(r.headers || {}) });
    res.end(JSON.stringify(r.json));
  }
  if (r.after) r.after().catch((e) => log("loop", e.message));
}).listen(cfg.port, () => log(`Awaymate push server on :${cfg.port} (push ${cfg.pushMode}, flightaware ${cfg.faKey ? "on" : "per device"})`));
