// Validate the shared envelope and known fields without rebuilding it from a whitelist.
// Older versions can omit optional fields. Unknown keys travel unchanged, including on a move.
const record = (v) => !!v && typeof v === "object" && !Array.isArray(v);
const string = (v) => typeof v === "string" && !/[\ud800-\udfff]/u.test(v);
const bool = (v) => typeof v === "boolean";
const optional = (check) => (v) => v == null || check(v);
const list = (check) => (v) => Array.isArray(v) && v.every(check);
const dictionary = (check) => (v) => record(v) && Object.values(v).every(check);
const fields = (schema) => {
  const checks = Object.entries(schema);
  return (v) => record(v) && checks.every(([key, check]) => check(v[key]));
};
const id = (v) => string(v) && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(v);
const date = (v) => string(v) && /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:Z|[+-]\d\d:\d\d)$/.test(v)
  && Number.isFinite(Date.parse(v)) && new Date(v.slice(0, 10)).toISOString().slice(0, 10) === v.slice(0, 10);
const text = optional(string), number = optional(Number.isFinite), time = optional(date);
const pack = fields({ id, name: string, done: bool, category: text, note: text, perDay: optional(bool), personal: optional(bool) });
const item = fields({ title: string, time: string, description: string, kind: string, address: text,
  lat: number, lon: number, found: text, picked: optional(bool), done: optional(bool), missing: optional(bool) });
const plan = fields({ summary: string, tips: list(string), packing: list(string), budget: string,
  days: list(fields({ date: string, title: string, items: list(item) })) });
const trip = fields({ id, name: string, start: date, end: date, notes: string, packing: list(pack), prep: optional(list(pack)),
  modified: time, plan: optional(plan), shareToken: text });
const booking = fields({ id, name: string, kind: string, city: string, address: string, start: date, end: date,
  bookingReference: string, provider: string, cancelled: bool, modified: time, manageURL: text, accessSealed: text,
  camp: text, lat: number, lon: number, country: text, note: text, driveKm: number, driveMinutes: optional(Number.isSafeInteger) });
const endpoint = fields({ iata: text, icao: text, name: text, city: text, countryCode: text, timeZone: text, lat: number, lon: number,
  scheduled: time, revised: time, predicted: time, runway: time, terminal: text, gate: text, checkInDesk: text, baggageBelt: text });
const inbound = fields({ number: string, fromCode: string, fromCity: text, toCode: text, status: text, departure: time,
  departed: bool, arrival: time, scheduledArrival: time, landed: bool, updated: date });
const flight = fields({ id, number: string, date: string, departure: endpoint, arrival: endpoint, seat: string, notes: string,
  callSign: text, airlineName: text, airlineIata: text, airlineIcao: text, status: text, aircraftModel: text, aircraftReg: text,
  icao24: text, distanceKm: number, lastUpdated: time, modified: time, edited: time, bookingReference: text, shareToken: text,
  faFlightID: text, inboundFAID: text, inbound: optional(inbound), lastNotifiedDeparture: time, timesSource: text, timesAt: time,
  replacesID: optional(id), warnedLayover: optional(Number.isSafeInteger), adbGate: text, gateConflict: text,
  lastPosition: optional(fields({ lat: Number.isFinite, lon: Number.isFinite, altitudeM: number, speedKmh: number, heading: number,
    verticalRate: number, onGround: bool, timestamp: date, source: string })),
  timetable: optional(fields({ outScheduled: time, outEstimated: time, outActual: time, offScheduled: time, offEstimated: time,
    offActual: time, onScheduled: time, onEstimated: time, onActual: time, inScheduled: time, inEstimated: time, inActual: time })),
  updates: optional(list(fields({ id, date, text: string }))), planeLegs: optional(list(inbound)) });
const profile = fields({ aboutMe: text, answers: optional(dictionary(string)), modified: time,
  essentials: optional(list(fields({ name: string, category: string, perDay: bool }))) });
const document = fields({ version: optional((v) => Number.isSafeInteger(v) && v >= 0),
  flights: list(flight), trips: list(trip), bookings: list(booking), deleted: dictionary(Number.isFinite),
  profile: optional(profile), accessKey: text });

export class InvalidDocument extends Error {
  constructor() { super("invalid sync document"); }
}

export function syncData(raw) {
  if (typeof raw !== "string" || raw.length > 4_000_000) throw new InvalidDocument();
  let doc;
  try { doc = JSON.parse(raw); } catch { throw new InvalidDocument(); }
  if (!document(doc)) throw new InvalidDocument();
  if ((doc.version ?? 0) <= 5 && doc.bookings.some((b) => b.id && !["hotel", "car", "train", "bus", "ferry", "activity", "other"].includes(b.kind))) {
    throw new InvalidDocument();
  }
  // Door codes and the personal items in trip checklists belong to the device only.
  // The separately opted-in profile (including its essentials) is left alone.
  let changed = false;
  for (const b of doc.bookings) {
    if (Object.hasOwn(b, "access")) { delete b.access; changed = true; }
  }
  for (const t of doc.trips) for (const key of ["packing", "prep"]) {
    if (t[key]?.some((x) => x.personal)) {
      t[key] = t[key].filter((x) => !x.personal);
      changed = true;
    }
  }
  return changed ? JSON.stringify(doc) : raw;
}

// Durable Object values are size-limited. Store the chunks and their revision atomically
// so a failed write cannot leave half of the preceding revision and half of its successor.
export function chunkStore(storage) {
  return {
    async get() {
      const meta = await storage.get("sync:meta");
      if (!meta) return null;
      if (meta.chunks === 0) return { rev: meta.rev, data: null };
      const keys = Array.from({ length: meta.chunks }, (_, i) => "sync:" + i);
      const parts = await storage.get(keys);
      const data = keys.map((k) => parts.get(k));
      if (!data.length || data.some((part) => typeof part !== "string" || !part.length)) throw new InvalidDocument();
      return { rev: meta.rev, data: data.join("") };
    },
    put({ rev, data }) {
      return storage.transaction(async (tx) => {
        const size = 50_000; // UTF-16 code units, including multi-byte text
        const old = (await tx.get("sync:meta"))?.chunks || 0;
        const chunks = data === null ? 0 : Math.ceil(data.length / size);
        for (let i = 0; i < chunks; i++) await tx.put("sync:" + i, data.slice(i * size, (i + 1) * size));
        for (let i = chunks; i < old; i++) await tx.delete("sync:" + i);
        await tx.put("sync:meta", { rev, chunks });
      });
    },
  };
}
