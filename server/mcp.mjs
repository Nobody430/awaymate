// Read-only MCP endpoint (Model Context Protocol, streamable HTTP without sessions): lets an AI assistant such as
// Claude or ChatGPT look up the traveller's flights, trips, bookings and lists. The data is the device-sync document.

const VERSIONS = ["2025-06-18", "2025-03-26", "2024-11-05"];

const TOOLS = [
  { name: "list_trips", description: "All trips of the traveller with dates, newest first. Use get_trip for the details of one.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false } },
  { name: "get_trip", description: "One trip in full: its flights and bookings (hotels, cars, trains …) in order, notes, packing list, preparation checklist and the day-by-day plan if there is one.",
    inputSchema: { type: "object", properties: { trip: { type: "string", description: "Name or id of the trip (part of the name is enough)" } },
                   required: ["trip"], additionalProperties: false } },
  { name: "list_flights", description: "Flights of the traveller. scope: upcoming (default), past or all. Times are given in UTC and in local airport time.",
    inputSchema: { type: "object", properties: { scope: { type: "string", enum: ["upcoming", "past", "all"] },
                                                  limit: { type: "integer", minimum: 1, maximum: 200 } }, additionalProperties: false } },
  { name: "list_bookings", description: "Bookings (hotels, rental cars, trains, activities). scope: upcoming (default), past or all.",
    inputSchema: { type: "object", properties: { scope: { type: "string", enum: ["upcoming", "past", "all"] } }, additionalProperties: false } },
];

const day = (s) => { const t = Date.parse(s); return Number.isNaN(t) ? null : new Date(t + 12 * 3600e3).toISOString().slice(0, 10); };

function local(iso, tz) {
  const t = Date.parse(iso || "");
  if (Number.isNaN(t)) return undefined;
  try {
    return new Intl.DateTimeFormat("sv-SE", { timeZone: tz || "UTC", dateStyle: "short", timeStyle: "short" }).format(new Date(t));
  } catch { return undefined; }
}

function endpoint(e = {}) {
  const best = e.runway || e.revised || e.predicted || e.scheduled;
  return { airport: e.iata || e.icao, city: e.city, country: e.countryCode, scheduledUtc: e.scheduled, bestUtc: best,
           localTime: local(best, e.timeZone), terminal: e.terminal, gate: e.gate, checkInDesk: e.checkInDesk, baggageBelt: e.baggageBelt };
}

const flightTime = (f) => Date.parse(f.departure?.scheduled || f.departure?.revised || `${f.date}T12:00:00Z`) || 0;

const flight = (f) => ({ id: f.id, number: f.number, airline: f.airlineName, status: f.status, departure: endpoint(f.departure),
                         arrival: endpoint(f.arrival), aircraft: f.aircraftModel, seat: f.seat || undefined,
                         bookingReference: f.bookingReference || undefined, notes: f.notes || undefined });

const booking = (b) => ({ kind: b.kind, name: b.name, city: b.city, address: b.address || undefined, from: day(b.start), to: day(b.end),
                          bookingReference: b.bookingReference || undefined, provider: b.provider || undefined, cancelled: b.cancelled || undefined });

const checklist = (items) => (items || []).map((i) => ({ item: i.name, done: !!i.done, group: i.category || undefined, note: i.note || undefined }));

function scoped(list, scope, time) {
  const now = Date.now() - 6 * 3600e3;
  const sorted = [...list].sort((a, b) => time(a) - time(b));
  if (scope === "all") return sorted;
  return scope === "past" ? sorted.filter((x) => time(x) < now).reverse() : sorted.filter((x) => time(x) >= now);
}

function call(name, args, doc, codes) {
  // Booking codes open the airline's and hotel's "manage booking" pages, and free text (notes, the day plan) may
  // contain them as well – both are only handed out when the owner allowed it.
  const strip = (x) => (codes ? x : { ...x, bookingReference: undefined, notes: undefined, plan: undefined });
  const list = (v) => (Array.isArray(v) ? v.filter((x) => x && typeof x === "object") : []);
  const flights = list(doc.flights).map(strip), trips = list(doc.trips).map(strip), bookings = list(doc.bookings).map(strip);
  if (name === "list_trips") {
    return [...trips].sort((a, b) => Date.parse(b.start) - Date.parse(a.start))
      .map((t) => ({ id: t.id, name: t.name, from: day(t.start), to: day(t.end) }));
  }
  if (name === "get_trip") {
    const q = String(args.trip || "").trim().toLowerCase();
    const t = !q ? null : trips.find((x) => String(x.id).toLowerCase() === q) || trips.find((x) => String(x.name || "").toLowerCase() === q)
      || trips.find((x) => q && String(x.name || "").toLowerCase().includes(q));
    if (!t) return { error: "No trip with that name.", trips: trips.map((x) => x.name) };
    const from = Date.parse(t.start) - 86400e3, to = Date.parse(t.end) + 2 * 86400e3;
    const inside = (ms) => ms >= from && ms <= to;
    return { id: t.id, name: t.name, from: day(t.start), to: day(t.end), notes: t.notes || undefined,
             flights: scoped(flights.filter((f) => inside(flightTime(f))), "all", flightTime).map(flight),
             bookings: scoped(bookings.filter((b) => Date.parse(b.end) >= from && Date.parse(b.start) <= to), "all", (b) => Date.parse(b.start)).map(booking),
             packingList: checklist(t.packing), preparation: checklist(t.prep),
             plan: t.plan ? { summary: t.plan.summary, days: t.plan.days, tips: t.plan.tips } : undefined };
  }
  if (name === "list_flights") {
    return scoped(flights, args.scope || "upcoming", flightTime).slice(0, Math.min(Number(args.limit) || 50, 200)).map(flight);
  }
  if (name === "list_bookings") {
    return scoped(bookings, args.scope || "upcoming", (b) => Date.parse(b.end)).slice(0, 200).map(booking);
  }
  return null;
}

/** One JSON-RPC message in, one answer out (null = nothing to answer, e.g. a notification). `load` returns the sync document. */
export async function mcp(message, load, codes = false) {
  const { id, method } = message || {};
  const params = (message && typeof message.params === "object" && message.params) || {};
  const ok = (result) => ({ jsonrpc: "2.0", id, result });
  const fail = (code, text) => ({ jsonrpc: "2.0", id: id ?? null, error: { code, message: text } });
  if (typeof method !== "string") return fail(-32600, "invalid request");
  if (id === undefined || id === null) return null;
  if (method === "initialize") {
    return ok({ protocolVersion: VERSIONS.includes(params.protocolVersion) ? params.protocolVersion : VERSIONS[0],
                capabilities: { tools: {} }, serverInfo: { name: "awaymate", title: "Awaymate", version: "1.0" },
                instructions: "Read-only access to the traveller's own flights, trips, bookings, packing lists and preparation checklists from the Awaymate app." });
  }
  if (method === "ping") return ok({});
  if (method === "tools/list") return ok({ tools: TOOLS.map((t) => ({ ...t, annotations: { readOnlyHint: true } })) });
  if (method === "tools/call") {
    if (!TOOLS.some((t) => t.name === params.name)) return fail(-32602, "unknown tool");
    const doc = await load();
    const text = doc && typeof doc === "object"
      ? JSON.stringify(call(params.name, (typeof params.arguments === "object" && params.arguments) || {}, doc, codes))
      : "No data on the server yet. Switch on the sync between devices in the Awaymate settings and open the app once.";
    return ok({ content: [{ type: "text", text }], isError: !doc });
  }
  return fail(-32601, "method not found");
}
