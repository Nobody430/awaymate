// Awaymate push server for Cloudflare Workers (free plan): one Durable Object keeps the state,
// a cron trigger runs the flight check every minute.
import { DurableObject } from "cloudflare:workers";
import { createEngine, responseHeaders } from "./core.mjs";
import { chunkStore } from "./document.mjs";
import { pushViaFetch, pushViaRelay } from "./apns.mjs";

// compared without giving away how much of it was right
const sameText = (a, b) => { if (typeof a !== "string" || a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; };

export class SkylogState extends DurableObject {
  engine() {
    // Concurrent cold requests must share one revision queue and one in-memory state.
    return this._engine ??= this.createEngine().catch((error) => { this._engine = null; throw error; });
  }

  async createEngine() {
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
    const store = chunkStore(this.ctx.storage);
    this._cfg = cfg;
    return createEngine({ cfg, state, sendPush, store, log: (...a) => console.log(...a),
                          save: () => this.ctx.storage.put("state", state) });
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
    } catch {
      console.log("request failed");
      r = { status: 500, json: { error: "server error" } };
    }
    if (r.after) this.ctx.waitUntil(r.after());
    const payload = r.redirect || r.empty ? null : r.text ?? r.html ?? JSON.stringify(r.json);
    return new Response(payload, { status: r.status, headers: responseHeaders(r) });
  }
}

const stub = (env) => env.STATE.get(env.STATE.idFromName("main"));

export default {
  // "/__tick" runs the flight check and is only for the cron trigger below, not for callers from outside
  fetch: (request, env) => (new URL(request.url).pathname === "/__tick"
    ? new Response("not found", { status: 404 }) : stub(env).fetch(request)),
  scheduled: (event, env, ctx) => ctx.waitUntil(stub(env).fetch("https://skylog/__tick")),
};
