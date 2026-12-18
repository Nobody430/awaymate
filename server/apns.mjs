// Sending pushes: directly to Apple (needs the publisher's APNs key) or through the Awaymate relay.
// Uses only WebCrypto + fetch, so it runs in Node 20+ and in Cloudflare Workers.

const b64url = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const b64urlJson = (o) => b64url(new TextEncoder().encode(JSON.stringify(o)));

let jwtCache = { token: "", at: 0, kid: "" };

/** Provider token for APNs (ES256), cached for 50 minutes. */
export async function apnsJwt({ keyId, teamId, p8 }) {
  const now = Math.floor(Date.now() / 1000);
  if (jwtCache.token && jwtCache.kid === keyId && now - jwtCache.at < 3000) return jwtCache.token;
  const pem = String(p8).replace(/\\n/g, "\n").replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const unsigned = `${b64urlJson({ alg: "ES256", kid: keyId })}.${b64urlJson({ iss: teamId, iat: now })}`;
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(unsigned));
  jwtCache = { token: `${unsigned}.${b64url(sig)}`, at: now, kid: keyId };
  return jwtCache.token;
}

export function apnsHeaders(jwt, { type = "alert", topic, priority = 10 }) {
  return {
    authorization: `bearer ${jwt}`,
    "apns-topic": type === "liveactivity" ? `${topic}.push-type.liveactivity` : topic,
    "apns-push-type": type,
    "apns-priority": String(priority),
    "content-type": "application/json",
  };
}

// Keep the deadline active until the response body is consumed. A timeout or malformed
// relay response must never be treated as a successful delivery.
async function sendWithDeadline(opts, send) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), opts.timeoutMs ?? 12_000);
  try {
    return await send(controller.signal);
  } catch {
    return { ok: false, status: 0, reason: controller.signal.aborted ? "timeout" : "delivery failed" };
  } finally { clearTimeout(timer); }
}

/** Direct to Apple with fetch (Cloudflare Workers). Returns { ok, status, reason }. */
export async function pushViaFetch(creds, deviceToken, payload, opts = {}) {
  return sendWithDeadline(opts, async (signal) => {
    const jwt = await apnsJwt(creds);
    const host = creds.host || "https://api.push.apple.com";
    const r = await fetch(`${host}/3/device/${deviceToken}`, {
      method: "POST", signal, redirect: "error", headers: apnsHeaders(jwt, { ...opts, topic: creds.topic }), body: JSON.stringify(payload),
    });
    const text = r.status === 200 ? "" : await r.text();
    let reason = "";
    try { reason = JSON.parse(text).reason || ""; } catch { reason = text.slice(0, 120); }
    return { ok: r.status === 200, status: r.status, reason };
  });
}

/** Through the relay of whoever published the app (no Apple key needed on this server). */
export async function pushViaRelay(relayUrl, deviceToken, payload, opts = {}) {
  return sendWithDeadline(opts, async (signal) => {
    // type "ticket": ask the relay to send this phone its pass (a silent push only the phone itself receives)
    const ticket = opts.type === "ticket";
    const r = await fetch(relayUrl.replace(/\/+$/, "") + (ticket ? "/ticket" : "/push"), {
      method: "POST", signal, redirect: "error", headers: { "content-type": "application/json" },
      body: JSON.stringify(ticket ? { deviceToken, liveToken: opts.liveToken } : { deviceToken, payload, type: opts.type || "alert", priority: opts.priority || 10,
                                                        ticket: opts.ticket, owner: opts.owner }),
    });
    const j = await r.json();
    return { ok: r.ok && j.ok === true, status: j.status || r.status, reason: j.reason || "" };
  });
}
