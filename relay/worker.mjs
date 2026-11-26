// Awaymate push relay (Cloudflare Worker). Run by whoever publishes the app: it holds the Apple push key and
// forwards pushes from users' own servers to Apple. It knows no flights and no API keys – only a device token
// and the finished notification. It only ever sends to this one app.
import { pushViaFetch } from "../server/apns.mjs";

const recent = new Map();   // deviceToken -> timestamps (best effort, per isolate)
let minute = 0, inMinute = 0;   // everything together, per isolate

function limited(token, perMinute) {
  const now = Date.now();
  // a flood with made-up phones: a ceiling over everything, so Apple is not hammered in the publisher's name
  if (Math.floor(now / 60_000) !== minute) { minute = Math.floor(now / 60_000); inMinute = 0; }
  if (++inMinute > 600) return true;
  const list = (recent.get(token) || []).filter((t) => now - t < 60_000);
  if (list.length >= perMinute) return true;
  list.push(now);
  recent.set(token, list);
  // make room by dropping the oldest entries, never all at once (that would lift every limit)
  if (recent.size > 5000) for (const k of recent.keys()) { recent.delete(k); if (recent.size <= 4000) break; }
  return false;
}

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
    if (request.method !== "POST" || url.pathname !== "/push") return Response.json({ error: "not found" }, { status: 404 });

    const text = await request.text();
    if (text.length > 6000) return Response.json({ ok: false, reason: "too large" }, { status: 413 });
    let body;
    try { body = JSON.parse(text); } catch { return Response.json({ ok: false, reason: "json" }, { status: 400 }); }
    if (!body || typeof body !== "object") return Response.json({ ok: false, reason: "json" }, { status: 400 });
    const { deviceToken, type = "alert", priority = 10 } = body;
    if (typeof deviceToken !== "string" || !/^[0-9a-f]{32,200}$/i.test(deviceToken)) return Response.json({ ok: false, reason: "deviceToken" }, { status: 400 });
    if (type !== "alert" && type !== "liveactivity") return Response.json({ ok: false, reason: "type" }, { status: 400 });
    const payload = clean(body.payload, type);
    if (!payload) return Response.json({ ok: false, reason: "payload" }, { status: 400 });
    if (limited(deviceToken, Number(env.MAX_PER_MINUTE || 20))) return Response.json({ ok: false, reason: "rate limit" }, { status: 429 });

    const r = await pushViaFetch(creds, deviceToken, payload, { type, priority: priority === 5 ? 5 : 10 });
    return Response.json(r, { status: r.ok ? 200 : 502 });
  },
};
