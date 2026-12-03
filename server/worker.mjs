// Awaymate push server for Cloudflare Workers (free plan): one Durable Object keeps the state,
// a cron trigger runs the flight check every minute.
import { DurableObject } from "cloudflare:workers";
import { createEngine } from "./core.mjs";
import { pushViaFetch, pushViaRelay } from "./apns.mjs";

// compared without giving away how much of it was right
const sameText = (a, b) => { if (typeof a !== "string" || a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; };

export class SkylogState extends DurableObject {
  async engine() {
    if (this._engine) return this._engine;
    const env = this.env;
    const state = (await this.ctx.storage.get("state")) || { devices: {} };
    const creds = { keyId: env.APNS_KEY_ID || "", teamId: env.APPLE_TEAM_ID || "", p8: env.APNS_KEY_P8 || "",
                    topic: env.APNS_TOPIC || "com.nobody430.skylog" };
    const direct = !!(creds.keyId && creds.p8 && creds.teamId);
    const relay = env.RELAY_URL || "";
    // MOVED_TO: this server has moved there (set by the deploy when a hidden server name is in use)
    const cfg = { movedTo: /^https:\/\/[a-z0-9.-]+$/.test(env.MOVED_TO || "") ? env.MOVED_TO : "", token: env.SERVER_TOKEN || "", faKey: env.FLIGHTAWARE_KEY || "", maxDevices: Number(env.MAX_DEVICES || 20),
                  pushMode: direct ? "direct" : relay ? "relay" : "off" };
    // a signpost to itself, found out on an earlier call (see fetch): ignored from the start, so the minute checks
    // do not stand still after a restart until someone calls the server again
    if (cfg.movedTo && cfg.movedTo === "https://" + ((await this.ctx.storage.get("selfHost")) || "")) cfg.movedTo = "";
    const sendPush = (t, p, o) => direct ? pushViaFetch(creds, t, p, o) : relay ? pushViaRelay(relay, t, p, o)
      : Promise.resolve({ ok: false, status: 0, reason: "no push configured" });
    // Device sync document, stored in chunks (Durable Object values are size-limited)
    const storage = this.ctx.storage;
    const store = {
      get: async () => {
        const meta = await storage.get("sync:meta");
        if (!meta) return null;
        const parts = await storage.get(Array.from({ length: meta.chunks }, (_, i) => `sync:${i}`));
        // no chunks: the owner took the document off the server
        if (!meta.chunks) return { rev: meta.rev, data: null };
        return { rev: meta.rev, data: Array.from({ length: meta.chunks }, (_, i) => parts.get(`sync:${i}`) || "").join("") };
      },
      put: async ({ rev, data }) => {
        const size = 100_000, old = (await storage.get("sync:meta"))?.chunks || 0;
        // data null = delete: every stored piece goes, only the revision counter stays
        const chunks = typeof data === "string" ? Math.max(1, Math.ceil(data.length / size)) : 0;
        for (let i = 0; i < chunks; i++) await storage.put(`sync:${i}`, data.slice(i * size, (i + 1) * size));
        for (let i = chunks; i < old; i++) await storage.delete(`sync:${i}`);
        await storage.put("sync:meta", { rev, chunks });
      },
    };
    this._cfg = cfg;
    this._engine = createEngine({ cfg, state, sendPush, store, log: (...a) => console.log(...a),
                                  save: () => this.ctx.storage.put("state", state) });
    return this._engine;
  }

  async fetch(request) {
    const engine = await this.engine();
    const url = new URL(request.url);
    if (url.pathname === "/__tick") { await engine.loop(); return new Response("ok"); }
    // a signpost to itself is no move: such a setting is ignored instead of locking everyone out of the only server
    if (this._cfg.movedTo && this._cfg.movedTo.replace(/\/+$/, "") === "https://" + url.host) {
      this._cfg.movedTo = "";
      await this.ctx.storage.put("selfHost", url.host);
    }
    // Never over an unencrypted connection: a page is sent on to the safe address, everything else is refused,
    // so a password or sign-in can not travel in the clear.
    if (url.protocol === "http:" && url.hostname !== "localhost" && url.hostname !== "127.0.0.1") {
      if (request.method === "GET" || request.method === "HEAD") return Response.redirect("https://" + url.host + url.pathname + url.search, 308);
      return Response.json({ error: "https only" }, { status: 400 });
    }
    // only the sync document and the hand-over to a new server (which carries it) may be large – and only from the
    // owner: everyone else is small by nature, so a stranger cannot make the server hold megabytes
    const owner = !!this.env.SERVER_TOKEN && sameText(request.headers.get("authorization") || "", `Bearer ${this.env.SERVER_TOKEN}`);
    const most = owner && ((url.pathname === "/data" && request.method === "PUT") || url.pathname === "/move/import") ? 4_600_000 : 300_000;
    if (Number(request.headers.get("content-length") || 0) > most * 4) return Response.json({ error: "too large" }, { status: 413 });
    let body = "";
    if (request.body) {
      const decoder = new TextDecoder();
      const reader = request.body.getReader();
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        body += decoder.decode(value, { stream: true });
        if (body.length > most) { reader.cancel().catch(() => {}); return Response.json({ error: "too large" }, { status: 413 }); }
      }
      body += decoder.decode();
    }
    let r;
    try {
      r = await engine.handle({ method: request.method, path: url.pathname, query: url.search, origin: url.origin,
                                    ip: request.headers.get("cf-connecting-ip") || "",
                                    authorization: request.headers.get("authorization") || "",
                                    language: request.headers.get("accept-language") || "", body });
    } catch (e) {
      console.log("error", e.message);
      return Response.json({ error: "server error" }, { status: 500 });
    }
    if (r.after) this.ctx.waitUntil(r.after());
    if (r.redirect) return new Response(null, { status: r.status, headers: { location: r.redirect, "cache-control": "no-store" } });
    if (r.empty) return new Response(null, { status: r.status });
    if (r.text !== undefined) return new Response(r.text, { status: r.status, headers: { "content-type": "application/json", "cache-control": "no-store", "strict-transport-security": "max-age=31536000" } });
    if (r.html) {
      return new Response(r.html, { status: r.status, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store", "referrer-policy": "no-referrer",
        "x-frame-options": "DENY", "x-content-type-options": "nosniff", "strict-transport-security": "max-age=31536000", "content-security-policy": "frame-ancestors 'none'; base-uri 'none'; object-src 'none'" } });
    }
    // nothing here is for a cache, and a browser that was here once only ever comes back encrypted
    return Response.json(r.json, { status: r.status, headers: { "cache-control": "no-store", "strict-transport-security": "max-age=31536000", "x-content-type-options": "nosniff", ...(r.headers || {}) } });
  }
}

const stub = (env) => env.STATE.get(env.STATE.idFromName("main"));

export default {
  // "/__tick" runs the flight check and is only for the cron trigger below, not for callers from outside
  fetch: (request, env) => (new URL(request.url).pathname === "/__tick"
    ? new Response("not found", { status: 404 }) : stub(env).fetch(request)),
  scheduled: (event, env, ctx) => ctx.waitUntil(stub(env).fetch("https://skylog/__tick")),
};
