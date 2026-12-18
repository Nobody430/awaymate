// Awaymate push relay (Cloudflare Worker). Run by whoever publishes the app: it holds the Apple push key and
// forwards pushes from users' own servers to Apple. It receives push tokens and the finished notification
// or Live Activity payload (which may contain flight details), never a flight-data API key. It only ever sends to this one app.
import { pushViaFetch } from "../server/apns.mjs";

const recent = new Map();   // deviceToken -> timestamps (best effort, per isolate)
// A ceiling over everything, so Apple is not hammered in the publisher's name – counted apart for the two doors:
// asking for a pass needs nothing, so a flood of such requests must never use up what senders with a pass may send.
let minute = 0;
const inMinute = { open: 0, passed: 0 };

function limited(token, perMinute, door = "passed") {
  const now = Date.now();
  if (Math.floor(now / 60_000) !== minute) { minute = Math.floor(now / 60_000); inMinute.open = 0; inMinute.passed = 0; }
  if (++inMinute[door] > (door === "open" ? 300 : 600)) return true;
  if (!token) return false;
  const list = (recent.get(token) || []).filter((t) => now - t < 60_000);
  if (list.length >= perMinute) return true;
  list.push(now);
  recent.set(token, list);
  // make room by dropping the oldest entries, never all at once (that would lift every limit)
  if (recent.size > 5000) for (const k of recent.keys()) { recent.delete(k); if (recent.size <= 4000) break; }
  return false;
}

/** A phone's pass: a keyed hash of its push address. The key is the relay's own secret (RELAY_SECRET), or derived
 *  from its Apple key; the pass only ever reaches the phone itself, inside a silent push to that very address. */
const passKeys = new Map();
async function passFor(env, token, live) {
  // RELAY_EPOCH: raise it to take back every pass at once (phones get a new one by themselves)
  const secret = (env.RELAY_SECRET || "awaymate-relay-pass-v1|" + (env.APNS_KEY_P8 || "")) + "|" + (env.RELAY_EPOCH || "1");
  let key = passKeys.get(secret);
  if (!key) {
    const raw = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(secret));
    key = await crypto.subtle.importKey("raw", raw, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
    passKeys.clear(); passKeys.set(secret, key);
  }
  // a Live Activity's pass belongs to the one phone it was sent to
  const what = live ? "live|" + live.toLowerCase() + "|" + token.toLowerCase() : "v1|" + token.toLowerCase();
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(what)));
  return btoa(String.fromCharCode(...mac.slice(0, 24))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
function sameText(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}
const asked = new Map();   // deviceToken -> last pass sent (per isolate)
const askedLive = new Map();   // deviceToken -> when passes for its Live Activities were sent

const str = (v, max) => (typeof v === "string" ? v.slice(0, max) : undefined);
const num = (v) => (typeof v === "number" && Number.isFinite(v) ? v : undefined);

/** Only what the app's own servers send goes on to Apple: a plain notification or a Live Activity update.
 *  Badges, silent pushes, own buttons or extra fields are not passed on. */
function clean(payload, type) {
  const a = payload && typeof payload === "object" && payload.aps && typeof payload.aps === "object" ? payload.aps : null;
  if (!a) return null;
  if (type === "alert") {
    const title = str(a.alert?.title, 200), body = str(a.alert?.body, 1000);
    if (!title && !body) return null;
    const aps = { alert: { title: title || "", body: body || "" }, sound: "default" };
    if (str(a["thread-id"], 64)) aps["thread-id"] = str(a["thread-id"], 64);
    return { aps };
  }
  const c = a["content-state"];
  if (!c || typeof c !== "object" || (a.event !== "update" && a.event !== "end") || num(a.timestamp) === undefined) return null;
  const orNull = (v) => (v === undefined ? null : v);
  const aps = { timestamp: a.timestamp, event: a.event, "content-state": {
    status: str(c.status, 80) || "", departure: orNull(num(c.departure)), arrival: orNull(num(c.arrival)),
    gate: orNull(str(c.gate, 12)), terminal: orNull(str(c.terminal, 12)), delayMinutes: Math.max(0, Math.min(num(c.delayMinutes) || 0, 100000)),
    belt: orNull(str(c.belt, 12)), inAir: c.inAir === true, landed: c.landed === true,
    checkIn: orNull(str(c.checkIn, 40)), landing: orNull(num(c.landing)) } };
  if (num(a["stale-date"]) !== undefined) aps["stale-date"] = a["stale-date"];
  if (num(a["dismissal-date"]) !== undefined) aps["dismissal-date"] = a["dismissal-date"];
  return { aps };
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    // never over an unencrypted connection
    if (url.protocol === "http:" && url.hostname !== "localhost" && url.hostname !== "127.0.0.1") {
      return Response.json({ ok: false, reason: "https only" }, { status: 400 });
    }
    const creds = { keyId: env.APNS_KEY_ID || "", teamId: env.APPLE_TEAM_ID || "", p8: env.APNS_KEY_P8 || "",
                    topic: env.APNS_TOPIC || "com.nobody430.skylog" };
    if (url.pathname === "/health") return Response.json({ ok: true }, { headers: { "cache-control": "no-store", "strict-transport-security": "max-age=31536000", "x-content-type-options": "nosniff" } });
    if (request.method !== "POST" || (url.pathname !== "/push" && url.pathname !== "/ticket")) return Response.json({ error: "not found" }, { status: 404 });

    // small by nature: refused by its announced size, and never read further than that
    if (Number(request.headers.get("content-length") || 0) > 24_000) return Response.json({ ok: false, reason: "too large" }, { status: 413 });
    let text = "";
    if (request.body) {
      const decoder = new TextDecoder(), reader = request.body.getReader();
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        text += decoder.decode(value, { stream: true });
        if (text.length > 6000) { reader.cancel().catch(() => {}); return Response.json({ ok: false, reason: "too large" }, { status: 413 }); }
      }
      text += decoder.decode();
    }
    let body;
    try { body = JSON.parse(text); } catch { return Response.json({ ok: false, reason: "json" }, { status: 400 }); }
    if (!body || typeof body !== "object") return Response.json({ ok: false, reason: "json" }, { status: 400 });
    const { type = "alert", priority = 10 } = body;
    const hex = (v) => typeof v === "string" && /^[0-9a-f]{32,200}$/i.test(v);
    if (!hex(body.deviceToken)) return Response.json({ ok: false, reason: "deviceToken" }, { status: 400 });
    // one spelling per phone (a push address is the same in capitals): limits and passes cannot be doubled by writing it differently
    const deviceToken = body.deviceToken.toLowerCase();
    if (url.pathname === "/ticket") {
      // the pass goes to the phone itself, never back to whoever asked; once per ten minutes per phone and thing.
      // With `liveToken`: the pass for one Live Activity of this phone – it too only reaches this phone.
      if (body.liveToken !== undefined && body.liveToken !== null && !hex(body.liveToken)) return Response.json({ ok: false, reason: "liveToken" }, { status: 400 });
      const liveToken = body.liveToken ? body.liveToken.toLowerCase() : null;
      const slot = deviceToken + (liveToken ? ">" + liveToken : "");
      const last = asked.get(slot) || 0;
      // … and for its Live Activities together not more than six in ten minutes, whatever they are called (made-up
      // names must not turn into any number of silent pushes to one phone)
      const lives = (askedLive.get(deviceToken) || []).filter((t) => Date.now() - t < 10 * 60_000);
      if (Date.now() - last < 10 * 60_000 || (liveToken && lives.length >= 6) || limited(null, 0, "open")) return Response.json({ ok: false, reason: "rate limit" }, { status: 429 });
      asked.set(slot, Date.now());
      if (liveToken) {
        askedLive.set(deviceToken, [...lives, Date.now()]);
        if (askedLive.size > 5000) for (const k of askedLive.keys()) { askedLive.delete(k); if (askedLive.size <= 4000) break; }
      }
      if (asked.size > 5000) for (const k of asked.keys()) { asked.delete(k); if (asked.size <= 4000) break; }
      const content = liveToken ? { relayLiveTicket: { token: liveToken, ticket: await passFor(env, deviceToken, liveToken) } }
                                : { relayTicket: await passFor(env, deviceToken) };
      const r = await pushViaFetch(creds, deviceToken, { aps: { "content-available": 1 }, ...content }, { type: "background", priority: 5 });
      return Response.json({ ok: r.ok, status: r.status, reason: r.ok ? undefined : r.reason }, { status: r.ok ? 200 : 502 });
    }
    // Only a sender with the phone's pass may write to it. A Live Activity needs the pass made for exactly this
    // Live Activity on exactly the phone it belongs to (`owner`), which only that phone received.
    // REQUIRE_TICKET=1 turns away senders without one; until then a missing pass is let through, a wrong one never.
    if (body.ticket !== undefined || env.REQUIRE_TICKET === "1") {
      const good = type === "liveactivity"
        ? hex(body.owner) && sameText(body.ticket, await passFor(env, body.owner.toLowerCase(), deviceToken))
        : sameText(body.ticket, await passFor(env, deviceToken));
      if (!good) return Response.json({ ok: false, reason: "ticket" }, { status: 403 });
    }
    if (type !== "alert" && type !== "liveactivity") return Response.json({ ok: false, reason: "type" }, { status: 400 });
    const payload = clean(body.payload, type);
    if (!payload) return Response.json({ ok: false, reason: "payload" }, { status: 400 });
    if (limited(deviceToken, Number(env.MAX_PER_MINUTE || 20))) return Response.json({ ok: false, reason: "rate limit" }, { status: 429 });

    const r = await pushViaFetch(creds, deviceToken, payload, { type, priority: priority === 5 ? 5 : 10 });
    return Response.json(r, { status: r.ok ? 200 : 502 });
  },
};
