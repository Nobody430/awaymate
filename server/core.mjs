// Awaymate push engine – watches the flights the app reports and decides which pushes to send.
// Platform independent: storage, push sending and logging are injected (Node server or Cloudflare Worker).
import { mcp } from "./mcp.mjs";
import { InvalidDocument, syncData } from "./document.mjs";

const MIN = 60_000;

// The same protections apply to public links, OAuth, sync and guest responses on both runtimes.
export function responseHeaders(r) {
  const headers = {
    "cache-control": "no-store", "referrer-policy": "no-referrer",
    "strict-transport-security": "max-age=31536000", "x-content-type-options": "nosniff",
    ...r.headers,
  };
  if (r.redirect) headers.location = r.redirect;
  else if (r.html) {
    headers["content-type"] = "text/html; charset=utf-8";
    headers["x-frame-options"] = "DENY";
    headers["content-security-policy"] = "frame-ancestors 'none'; base-uri 'none'; object-src 'none'";
  } else if (!r.empty) headers["content-type"] = "application/json";
  return headers;
}

// Texts in the language of the device (sent by the app with each sync). {0}, {1} … are placeholders.
const TEXTS = {
  de: {
    delayed: "Verspätet", scheduled: "Planmässig", cancelled: "Annulliert", diverted: "Umgeleitet", leftGate: "Gate verlassen", inAir: "In der Luft",
    landed: "Gelandet", atGate: "Am Gate", boarding: "Boarding (ca.)",
    boardingNow: "Boarding", gateClosed: "Gate geschlossen", boardingNowTitle: "{0}: Boarding läuft", boardingNowBody: "Das Boarding hat begonnen.", boardingNowBodyGate: "Das Boarding hat an Gate {0} begonnen.", gateClosedTitle: "{0}: Gate geschlossen", gateClosedBody: "Das Gate ist geschlossen.",
    leftGateTitle: "🛫 Gate verlassen", leftGateBody: "{0} rollt zur Startbahn.",
    departedTitle: "{0} ist gestartet", departedEta: "Ankunft ca. {0}.", departedTo: "Unterwegs nach {0}.",
    landedTitle: "{0} ist gelandet", landedBody: "Willkommen in {0}!",
    gateChangeTitle: "{0}: Gate-Wechsel", gateTitle: "{0}: Gate {1}", gateChangeBody: "Neues Gate {0} (vorher {1}).",
    gateBody: "Abflug von Gate {0}.", gateBodyTerminal: "Abflug von Gate {0}, Terminal {1}.",
    newDepTitle: "{0}: neue Abflugzeit", newDepBody: "Abflug jetzt {0}.", newDepBodyDelay: "Abflug jetzt {0} (+{1} Min.).",
    beltTitle: "{0}: Gepäckband {1}", beltBody: "Dein Gepäck kommt auf Band {0}.",
    cancelledTitle: "{0} annulliert", cancelledBody: "Dein Flug wurde annulliert.",
    boardingTitle: "{0}: Boarding beginnt", boardingBody: "Voraussichtlich jetzt. Abflug {0}.", boardingBodyGate: "Voraussichtlich jetzt an Gate {0}. Abflug {1}.",
    testTitle: "Awaymate-Server verbunden ✅", testBody: "Pushs funktionieren.",
  },
  en: {
    delayed: "Delayed", scheduled: "On time", cancelled: "Cancelled", diverted: "Diverted", leftGate: "Left the gate", inAir: "In the air",
    landed: "Landed", atGate: "At the gate", boarding: "Boarding (est.)",
    boardingNow: "Boarding", gateClosed: "Gate closed", boardingNowTitle: "{0}: now boarding", boardingNowBody: "Boarding has started.", boardingNowBodyGate: "Boarding has started at gate {0}.", gateClosedTitle: "{0}: gate closed", gateClosedBody: "The gate is closed.",
    leftGateTitle: "🛫 Left the gate", leftGateBody: "{0} is taxiing to the runway.",
    departedTitle: "{0} has taken off", departedEta: "Arrival around {0}.", departedTo: "On the way to {0}.",
    landedTitle: "{0} has landed", landedBody: "Welcome to {0}!",
    gateChangeTitle: "{0}: gate change", gateTitle: "{0}: gate {1}", gateChangeBody: "New gate {0} (was {1}).",
    gateBody: "Departing from gate {0}.", gateBodyTerminal: "Departing from gate {0}, terminal {1}.",
    newDepTitle: "{0}: new departure time", newDepBody: "Now departing at {0}.", newDepBodyDelay: "Now departing at {0} (+{1} min).",
    beltTitle: "{0}: baggage belt {1}", beltBody: "Your bags arrive on belt {0}.",
    cancelledTitle: "{0} cancelled", cancelledBody: "Your flight has been cancelled.",
    boardingTitle: "{0}: boarding starts", boardingBody: "Probably now. Departure {0}.", boardingBodyGate: "Probably now at gate {0}. Departure {1}.",
    testTitle: "Awaymate server connected ✅", testBody: "Push notifications work.",
  },
  fr: {
    delayed: "Retardé", scheduled: "À l'heure", cancelled: "Annulé", diverted: "Dérouté", leftGate: "A quitté la porte", inAir: "En vol",
    landed: "Atterri", atGate: "À la porte", boarding: "Embarquement (env.)",
    boardingNow: "Embarquement", gateClosed: "Porte fermée", boardingNowTitle: "{0} : embarquement en cours", boardingNowBody: "L'embarquement a commencé.", boardingNowBodyGate: "L'embarquement a commencé à la porte {0}.", gateClosedTitle: "{0} : porte fermée", gateClosedBody: "La porte est fermée.",
    leftGateTitle: "🛫 Porte quittée", leftGateBody: "{0} roule vers la piste.",
    departedTitle: "{0} a décollé", departedEta: "Arrivée vers {0}.", departedTo: "En route pour {0}.",
    landedTitle: "{0} a atterri", landedBody: "Bienvenue à {0} !",
    gateChangeTitle: "{0} : changement de porte", gateTitle: "{0} : porte {1}", gateChangeBody: "Nouvelle porte {0} (avant : {1}).",
    gateBody: "Départ de la porte {0}.", gateBodyTerminal: "Départ de la porte {0}, terminal {1}.",
    newDepTitle: "{0} : nouvelle heure de départ", newDepBody: "Départ maintenant à {0}.", newDepBodyDelay: "Départ maintenant à {0} (+{1} min).",
    beltTitle: "{0} : tapis {1}", beltBody: "Vos bagages arrivent sur le tapis {0}.",
    cancelledTitle: "{0} annulé", cancelledBody: "Votre vol a été annulé.",
    boardingTitle: "{0} : l'embarquement commence", boardingBody: "Probablement maintenant. Départ {0}.", boardingBodyGate: "Probablement maintenant à la porte {0}. Départ {1}.",
    testTitle: "Serveur Awaymate connecté ✅", testBody: "Les notifications fonctionnent.",
  },
  it: {
    delayed: "In ritardo", scheduled: "In orario", cancelled: "Cancellato", diverted: "Dirottato", leftGate: "Ha lasciato il gate", inAir: "In volo",
    landed: "Atterrato", atGate: "Al gate", boarding: "Imbarco (ca.)",
    boardingNow: "Imbarco", gateClosed: "Gate chiuso", boardingNowTitle: "{0}: imbarco in corso", boardingNowBody: "L'imbarco è iniziato.", boardingNowBodyGate: "L'imbarco è iniziato al gate {0}.", gateClosedTitle: "{0}: gate chiuso", gateClosedBody: "Il gate è chiuso.",
    leftGateTitle: "🛫 Gate lasciato", leftGateBody: "{0} sta rullando verso la pista.",
    departedTitle: "{0} è decollato", departedEta: "Arrivo verso le {0}.", departedTo: "In viaggio verso {0}.",
    landedTitle: "{0} è atterrato", landedBody: "Benvenuto a {0}!",
    gateChangeTitle: "{0}: cambio gate", gateTitle: "{0}: gate {1}", gateChangeBody: "Nuovo gate {0} (prima {1}).",
    gateBody: "Partenza dal gate {0}.", gateBodyTerminal: "Partenza dal gate {0}, terminal {1}.",
    newDepTitle: "{0}: nuovo orario di partenza", newDepBody: "Partenza ora alle {0}.", newDepBodyDelay: "Partenza ora alle {0} (+{1} min).",
    beltTitle: "{0}: nastro bagagli {1}", beltBody: "I tuoi bagagli arrivano sul nastro {0}.",
    cancelledTitle: "{0} cancellato", cancelledBody: "Il tuo volo è stato cancellato.",
    boardingTitle: "{0}: inizia l'imbarco", boardingBody: "Probabilmente ora. Partenza {0}.", boardingBodyGate: "Probabilmente ora al gate {0}. Partenza {1}.",
    testTitle: "Server Awaymate collegato ✅", testBody: "Le notifiche funzionano.",
  },
  es: {
    delayed: "Retrasado", scheduled: "A tiempo", cancelled: "Cancelado", diverted: "Desviado", leftGate: "Salió de la puerta", inAir: "En vuelo",
    landed: "Aterrizado", atGate: "En la puerta", boarding: "Embarque (aprox.)",
    boardingNow: "Embarque", gateClosed: "Puerta cerrada", boardingNowTitle: "{0}: embarque en curso", boardingNowBody: "El embarque ha comenzado.", boardingNowBodyGate: "El embarque ha comenzado en la puerta {0}.", gateClosedTitle: "{0}: puerta cerrada", gateClosedBody: "La puerta está cerrada.",
    leftGateTitle: "🛫 Salió de la puerta", leftGateBody: "{0} rueda hacia la pista.",
    departedTitle: "{0} ha despegado", departedEta: "Llegada sobre las {0}.", departedTo: "Rumbo a {0}.",
    landedTitle: "{0} ha aterrizado", landedBody: "¡Bienvenido a {0}!",
    gateChangeTitle: "{0}: cambio de puerta", gateTitle: "{0}: puerta {1}", gateChangeBody: "Nueva puerta {0} (antes {1}).",
    gateBody: "Salida desde la puerta {0}.", gateBodyTerminal: "Salida desde la puerta {0}, terminal {1}.",
    newDepTitle: "{0}: nueva hora de salida", newDepBody: "Salida ahora a las {0}.", newDepBodyDelay: "Salida ahora a las {0} (+{1} min).",
    beltTitle: "{0}: cinta de equipaje {1}", beltBody: "Tu equipaje llega por la cinta {0}.",
    cancelledTitle: "{0} cancelado", cancelledBody: "Tu vuelo ha sido cancelado.",
    boardingTitle: "{0}: comienza el embarque", boardingBody: "Probablemente ahora. Salida {0}.", boardingBodyGate: "Probablemente ahora en la puerta {0}. Salida {1}.",
    testTitle: "Servidor Awaymate conectado ✅", testBody: "Las notificaciones funcionan.",
  },
};
// Texts of the public status page (link shared with family & friends)
const PAGE = {
  de: { tripNow: "Jetzt", tripFlying: "Im Flug {0} nach {1}", tripAt: "In {0}", tripNext: "Nächster Flug: {0} am {1}", tripOver: "Die Reise ist zu Ende.", tripLive: "Live", tripTitle: "Reise", alt: "Höhe", spd: "Geschwindigkeit", left: "Noch", climb: "steigt", desc: "sinkt", live: "Live-Position, Stand {0}", est: "Geschätzte Position (keine Live-Daten)", title: "Flugstatus", dep: "Abflug", arr: "Ankunft", gate: "Gate", terminal: "Terminal", belt: "Gepäckband", delay: "{0} Min. später",
        onTime: "pünktlich", updated: "Stand {0}", local: "Ortszeit", ended: "Dieser Link ist abgelaufen oder ungültig.", by: "Geteilt mit Awaymate", reload: "Die Seite aktualisiert sich jede Minute.", history: "Verlauf" },
  en: { tripNow: "Now", tripFlying: "On flight {0} to {1}", tripAt: "In {0}", tripNext: "Next flight: {0} on {1}", tripOver: "The trip is over.", tripLive: "Live", tripTitle: "Trip", alt: "Altitude", spd: "Speed", left: "Remaining", climb: "climbing", desc: "descending", live: "Live position as of {0}", est: "Estimated position (no live data)", title: "Flight status", dep: "Departure", arr: "Arrival", gate: "Gate", terminal: "Terminal", belt: "Baggage belt", delay: "{0} min late",
        onTime: "on time", updated: "As of {0}", local: "local time", ended: "This link has expired or is invalid.", by: "Shared with Awaymate", reload: "This page refreshes every minute.", history: "History" },
  fr: { tripNow: "Maintenant", tripFlying: "En vol {0} vers {1}", tripAt: "À {0}", tripNext: "Prochain vol : {0} le {1}", tripOver: "Le voyage est terminé.", tripLive: "En direct", tripTitle: "Voyage", alt: "Altitude", spd: "Vitesse", left: "Restant", climb: "en montée", desc: "en descente", live: "Position en direct à {0}", est: "Position estimée (pas de données en direct)", title: "Statut du vol", dep: "Départ", arr: "Arrivée", gate: "Porte", terminal: "Terminal", belt: "Tapis à bagages", delay: "{0} min de retard",
        onTime: "à l'heure", updated: "Mis à jour à {0}", local: "heure locale", ended: "Ce lien a expiré ou n'est pas valide.", by: "Partagé avec Awaymate", reload: "La page s'actualise chaque minute.", history: "Historique" },
  it: { tripNow: "Adesso", tripFlying: "In volo {0} per {1}", tripAt: "A {0}", tripNext: "Prossimo volo: {0} il {1}", tripOver: "Il viaggio è finito.", tripLive: "Live", tripTitle: "Viaggio", alt: "Quota", spd: "Velocità", left: "Mancano", climb: "in salita", desc: "in discesa", live: "Posizione in tempo reale alle {0}", est: "Posizione stimata (nessun dato in tempo reale)", title: "Stato del volo", dep: "Partenza", arr: "Arrivo", gate: "Gate", terminal: "Terminal", belt: "Nastro bagagli", delay: "{0} min di ritardo",
        onTime: "in orario", updated: "Aggiornato alle {0}", local: "ora locale", ended: "Questo link è scaduto o non è valido.", by: "Condiviso con Awaymate", reload: "La pagina si aggiorna ogni minuto.", history: "Cronologia" },
  es: { tripNow: "Ahora", tripFlying: "En el vuelo {0} a {1}", tripAt: "En {0}", tripNext: "Próximo vuelo: {0} el {1}", tripOver: "El viaje ha terminado.", tripLive: "En directo", tripTitle: "Viaje", alt: "Altitud", spd: "Velocidad", left: "Faltan", climb: "ascendiendo", desc: "descendiendo", live: "Posición en directo a las {0}", est: "Posición estimada (sin datos en directo)", title: "Estado del vuelo", dep: "Salida", arr: "Llegada", gate: "Puerta", terminal: "Terminal", belt: "Cinta de equipaje", delay: "{0} min de retraso",
        onTime: "a tiempo", updated: "Actualizado a las {0}", local: "hora local", ended: "Este enlace ha caducado o no es válido.", by: "Compartido con Awaymate", reload: "La página se actualiza cada minuto.", history: "Historial" },
};
const esc = (v) => String(v ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
// texts of the trip page for friends and family
const TRIP_TEXT = {
  de: { tripMap: "Route auf der Karte zeigen", tripMapNote: "Lädt Kartendaten von unpkg und OpenStreetMap.", tripPast1: "Bisherige Reise zeigen ({0})", tripDay: "Tag {0} von {1}", tripSoon: "Noch {0} Tage bis zur Abreise", tripTomorrow: "Morgen geht es los", tripToday: "Heute", tripOn: "Unterwegs",
        tripFlights: "Flüge", tripKm: "km", tripNights: "Nächte", tripPlaces: "Orte", tripPast: "Bisherige Reise zeigen ({0} – {1})",
        tripHere: "Jetzt hier", tripNightsN: "{0} Nächte", tripNight1: "1 Nacht", tripIn: "in {0}", tripH: "{0} h {1} min", tripM: "{0} min" },
  en: { tripMap: "Show the route on a map", tripMapNote: "Loads map data from unpkg and OpenStreetMap.", tripPast1: "Show the trip so far ({0})", tripDay: "Day {0} of {1}", tripSoon: "{0} days to go", tripTomorrow: "Off tomorrow", tripToday: "Today", tripOn: "On the trip",
        tripFlights: "flights", tripKm: "km", tripNights: "nights", tripPlaces: "places", tripPast: "Show the trip so far ({0} – {1})",
        tripHere: "Here now", tripNightsN: "{0} nights", tripNight1: "1 night", tripIn: "in {0}", tripH: "{0} h {1} min", tripM: "{0} min" },
  fr: { tripMap: "Afficher l'itinéraire sur une carte", tripMapNote: "Charge les données de carte depuis unpkg et OpenStreetMap.", tripPast1: "Afficher le voyage jusqu'ici ({0})", tripDay: "Jour {0} sur {1}", tripSoon: "Départ dans {0} jours", tripTomorrow: "Départ demain", tripToday: "Aujourd'hui", tripOn: "En voyage",
        tripFlights: "vols", tripKm: "km", tripNights: "nuits", tripPlaces: "lieux", tripPast: "Afficher le voyage jusqu'ici ({0} – {1})",
        tripHere: "Ici maintenant", tripNightsN: "{0} nuits", tripNight1: "1 nuit", tripIn: "dans {0}", tripH: "{0} h {1} min", tripM: "{0} min" },
  it: { tripMap: "Mostra il percorso sulla mappa", tripMapNote: "Carica i dati della mappa da unpkg e OpenStreetMap.", tripPast1: "Mostra il viaggio finora ({0})", tripDay: "Giorno {0} di {1}", tripSoon: "Mancano {0} giorni alla partenza", tripTomorrow: "Si parte domani", tripToday: "Oggi", tripOn: "In viaggio",
        tripFlights: "voli", tripKm: "km", tripNights: "notti", tripPlaces: "luoghi", tripPast: "Mostra il viaggio finora ({0} – {1})",
        tripHere: "Qui adesso", tripNightsN: "{0} notti", tripNight1: "1 notte", tripIn: "tra {0}", tripH: "{0} h {1} min", tripM: "{0} min" },
  es: { tripMap: "Mostrar la ruta en un mapa", tripMapNote: "Carga datos del mapa desde unpkg y OpenStreetMap.", tripPast1: "Mostrar el viaje hasta ahora ({0})", tripDay: "Día {0} de {1}", tripSoon: "Faltan {0} días para salir", tripTomorrow: "Mañana empieza", tripToday: "Hoy", tripOn: "De viaje",
        tripFlights: "vuelos", tripKm: "km", tripNights: "noches", tripPlaces: "lugares", tripPast: "Mostrar el viaje hasta ahora ({0} – {1})",
        tripHere: "Aquí ahora", tripNightsN: "{0} noches", tripNight1: "1 noche", tripIn: "en {0}", tripH: "{0} h {1} min", tripM: "{0} min" },
};
for (const [l, x] of Object.entries(TRIP_TEXT)) Object.assign(PAGE[l], x);

/** The whole trip on one map: every flight as an arc, done ones solid, coming ones dashed, the plane when in the air. */
const TRIP_MAP_JS = String.raw`function tripMap(D) {
  var box = document.getElementById("tmap");
  if (!window.L || !D.legs.length) { box.style.display = "none"; return; }
  try {
  var rad = Math.PI / 180;
  function gc(a, b, f) {
    var p1 = a[0] * rad, l1 = a[1] * rad, p2 = b[0] * rad, l2 = b[1] * rad;
    var d = 2 * Math.asin(Math.sqrt(Math.pow(Math.sin((p2 - p1) / 2), 2) + Math.cos(p1) * Math.cos(p2) * Math.pow(Math.sin((l2 - l1) / 2), 2)));
    if (d < 1e-9) return a;
    var A = Math.sin((1 - f) * d) / Math.sin(d), B = Math.sin(f * d) / Math.sin(d);
    var x = A * Math.cos(p1) * Math.cos(l1) + B * Math.cos(p2) * Math.cos(l2);
    var y = A * Math.cos(p1) * Math.sin(l1) + B * Math.cos(p2) * Math.sin(l2);
    var z = A * Math.sin(p1) + B * Math.sin(p2);
    return [Math.atan2(z, Math.sqrt(x * x + y * y)) / rad, Math.atan2(y, x) / rad];
  }
  var map = L.map("tmap", { zoomControl: false, attributionControl: true, scrollWheelZoom: false, dragging: !L.Browser.mobile, tap: false });
  map.attributionControl.setPrefix(false);
  // OpenStreetMap's own tiles (CARTO now wants a key), made dark by the page's style
  L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", { maxZoom: 10, attribution: "© OpenStreetMap" }).addTo(map);
  var all = [], seen = {}, placed = {}, last = null;
  var key = function (c) { return c[0] + "," + c[1]; };
  D.legs.forEach(function (g) {
    // A route across the date line runs on past 180°. Each leg starts where its airport was drawn before (or next
    // to where the last leg ended), so lines, dots and the frame of the map stay in one piece.
    var from = placed[key(g.a)], shift = from ? from[1] - g.a[1] : 0;
    if (!from && last) { while (g.a[1] + shift - last[1] > 180) shift -= 360; while (g.a[1] + shift - last[1] < -180) shift += 360; }
    var pts = [], prev = null;
    for (var i = 0; i <= 48; i++) {
      var p = gc(g.a, g.b, i / 48);
      p[1] += shift;
      if (prev) { while (p[1] - prev[1] > 180) p[1] -= 360; while (p[1] - prev[1] < -180) p[1] += 360; }
      pts.push(p); prev = p;
    }
    if (!placed[key(g.a)]) placed[key(g.a)] = pts[0];
    if (!placed[key(g.b)]) placed[key(g.b)] = pts[48];
    last = pts[48];
    all = all.concat(pts);
    L.polyline(pts, g.done ? { color: "#7fb0ff", weight: 3, opacity: .55 } : { color: "#ffcf6e", weight: 3, dashArray: "6 7", opacity: .95 }).addTo(map);
    [[pts[0], g.ac], [pts[48], g.bc]].forEach(function (e) {
      var id = e[1] + "@" + Math.round(e[0][1]);
      if (seen[id]) return; seen[id] = 1;
      L.circleMarker(e[0], { radius: 5, color: "#0b1220", fillColor: "#e8eeff", fillOpacity: 1, weight: 2 }).addTo(map);
      L.marker(e[0], { icon: L.divIcon({ className: "apt", html: String(e[1] || "").replace(/[^A-Za-z0-9]/g, ""), iconSize: [40, 16], iconAnchor: [20, -9] }), interactive: false }).addTo(map);
    });
    if (g.frac > 0 && g.frac < 1) {
      var q = pts[Math.round(g.frac * 48)], n = pts[Math.min(48, Math.round(g.frac * 48) + 1)];
      var hd = Math.atan2(n[1] - q[1], n[0] - q[0]) / rad;
      L.marker(q, { icon: L.divIcon({ className: "plane", html: '<div style="transform:rotate(' + (hd - 90) + 'deg)">✈</div>', iconSize: [26, 26], iconAnchor: [13, 13] }), interactive: false }).addTo(map);
    }
  });
  var where = function (c) { return placed[key(c)] || c; };
  if (D.here) L.marker(where(D.here), { icon: L.divIcon({ className: "", html: '<div class="pulse"></div>', iconSize: [14, 14], iconAnchor: [7, 7] }), interactive: false }).addTo(map);
  // frame the places of the trip itself; the long way from and back home may run off the edge
  var focus = D.focus && D.focus.length > 1 ? D.focus.map(where) : all;
  var frame = function () { map.invalidateSize(); map.fitBounds(L.latLngBounds(focus).pad(0.25)); };
  frame();
  // once the box has its final size (a phone may lay the page out again), frame the trip once more
  setTimeout(frame, 300);
  } catch (e) { box.style.display = "none"; }
}`;

const LOCALES = { de: "de-CH", en: "en-GB", fr: "fr-FR", it: "it-IT", es: "es-ES" };

// Runs in the visitor's browser: draws the great-circle route and the plane with Leaflet / OpenStreetMap.
// Kept as text on purpose: bundlers rewrite real functions (helper calls that don't exist in the browser).
const MAP_JS = String.raw`function mapScript(D) {
  var box = document.getElementById("map");
  // no map library (blocked or offline): show no empty box
  if (!window.L) { box.style.display = "none"; return; }
  try {
  var rad = Math.PI / 180;
  function gc(a, b, f) {      // point at fraction f on the great circle a → b
    var p1 = a[0] * rad, l1 = a[1] * rad, p2 = b[0] * rad, l2 = b[1] * rad;
    var d = 2 * Math.asin(Math.sqrt(Math.pow(Math.sin((p2 - p1) / 2), 2) + Math.cos(p1) * Math.cos(p2) * Math.pow(Math.sin((l2 - l1) / 2), 2)));
    if (d < 1e-9) return a;
    var A = Math.sin((1 - f) * d) / Math.sin(d), B = Math.sin(f * d) / Math.sin(d);
    var x = A * Math.cos(p1) * Math.cos(l1) + B * Math.cos(p2) * Math.cos(l2);
    var y = A * Math.cos(p1) * Math.sin(l1) + B * Math.cos(p2) * Math.sin(l2);
    var z = A * Math.sin(p1) + B * Math.sin(p2);
    return [Math.atan2(z, Math.sqrt(x * x + y * y)) / rad, Math.atan2(y, x) / rad];
  }
  function bearing(a, b) {
    var p1 = a[0] * rad, p2 = b[0] * rad, dl = (b[1] - a[1]) * rad;
    return (Math.atan2(Math.sin(dl) * Math.cos(p2), Math.cos(p1) * Math.sin(p2) - Math.sin(p1) * Math.cos(p2) * Math.cos(dl)) / rad + 360) % 360;
  }
  var pts = [], prev = null;
  for (var i = 0; i <= 64; i++) {     // keep the line continuous across the date line
    var p = gc(D.from, D.to, i / 64);
    if (prev) { while (p[1] - prev[1] > 180) p[1] -= 360; while (p[1] - prev[1] < -180) p[1] += 360; }
    pts.push(p); prev = p;
  }
  var map = L.map("map", { zoomControl: false, attributionControl: true, scrollWheelZoom: false });
  L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", { maxZoom: 10, attribution: "© OpenStreetMap" }).addTo(map);
  L.polyline(pts, { color: "#7fb0ff", weight: 3, dashArray: "6 6" }).addTo(map);
  function label(pos, text) {
    L.circleMarker(pos, { radius: 5, color: "#fff", fillColor: "#7fb0ff", fillOpacity: 1, weight: 2 }).addTo(map);
    L.marker(pos, { icon: L.divIcon({ className: "apt", html: String(text || "").replace(/[^A-Za-z0-9 ?]/g, ""), iconSize: [40, 16], iconAnchor: [20, -6] }), interactive: false }).addTo(map);
  }
  label(pts[0], D.fromCode); label(pts[pts.length - 1], D.toCode);
  var plane = D.pos, heading = D.track;
  if (!plane && D.frac > 0 && D.frac < 1) { plane = pts[Math.round(D.frac * 64)]; }
  if (plane) {
    // put the live position on the same side of the date line as the drawn route
    while (plane[1] - pts[0][1] > 180) plane[1] -= 360; while (plane[1] - pts[0][1] < -180) plane[1] += 360;
    if (heading == null) heading = bearing(plane, D.to);
    L.marker(plane, { icon: L.divIcon({ className: "plane", html: '<div style="transform:rotate(' + ((Number(heading) || 0) - 90) + 'deg)">✈</div>', iconSize: [26, 26], iconAnchor: [13, 13] }), interactive: false }).addTo(map);
  }
  map.fitBounds(L.latLngBounds(pts).pad(0.15));
  } catch (e) { box.style.display = "none"; }
}`;

function t(lang, key, ...args) {
  // a language the server does not have gets English, not German
  const text = (TEXTS[lang] || TEXTS.en)[key] ?? TEXTS.en[key] ?? TEXTS.de[key] ?? key;
  return text.replace(/\{(\d)\}/g, (_, i) => String(args[Number(i)] ?? ""));
}

export function createEngine({ cfg, state, save, sendPush, store = null, log = () => {} }) {
  state.devices ||= {};

  // Even a stalled transport or a closed HTTP/2 stream must release the flight loop.
  async function deliver(token, payload, options) {
    let timer;
    try {
      return await Promise.race([
        sendPush(token, payload, options),
        new Promise((resolve) => {
          timer = setTimeout(() => resolve({ ok: false, status: 0, reason: "timeout" }), cfg.pushTimeoutMs || 16_000);
        }),
      ]);
    } catch {
      return { ok: false, status: 0, reason: "delivery failed" };
    } finally { clearTimeout(timer); }
  }

  function forgetToken(t) {
    if (state.devices[t]) { delete state.devices[t]; return; }
    for (const d of Object.values(state.devices)) for (const [k, v] of Object.entries(d.live || {})) if (v === t) delete d.live[k];
  }

  /** The relay only sends to a phone with its pass: the device's own pass, or for a Live Activity the pass of the
   *  phone it belongs to. The pass came to the phone itself from the relay, so only the phone and its servers have it. */
  function relayPass(token) {
    const own = state.devices[token];
    if (own) return own.relayTicket ? { ticket: own.relayTicket } : {};
    for (const [dt, d] of Object.entries(state.devices)) {
      if (Object.values(d.live || {}).includes(token)) { const tk = (d.liveTickets || {})[token]; return tk ? { ticket: tk, owner: dt } : {}; }
    }
    return {};
  }
  /** The phone a push address belongs to: the phone itself, or the one whose Live Activity it is. */
  function phoneOf(token) {
    if (state.devices[token]) return token;
    for (const [dt, d] of Object.entries(state.devices)) if (Object.values(d.live || {}).includes(token)) return dt;
    return null;
  }
  // A pass the relay refused is held back for ten minutes only: passes are the same again for the same phone while
  // the relay's key stays, so after a hiccup of the relay the pass the phone gets anew must count again.
  const spentList = (d) => (d.spentTickets || []).map((x) => (typeof x === "string" ? { t: x, at: 0 } : x))
    .filter((x) => x && typeof x.t === "string" && Date.now() - (x.at || 0) < 10 * MIN);
  const isSpent = (d, ticket) => spentList(d).some((x) => x.t === ticket);
  /** Asks the relay to send a phone its pass (or the pass for one of its Live Activities) – at most every ten
   *  minutes per phone and thing. The pass arrives on the phone as a silent push; the phone then syncs. */
  async function askPass(phone, liveToken) {
    const d = state.devices[phone];
    if (!d || cfg.pushMode !== "relay") return;
    if (liveToken) {
      d.liveAsked ||= {};
      if (Date.now() - (d.liveAsked[liveToken] || 0) <= 10 * MIN) return;
      d.liveAsked[liveToken] = Date.now();
    } else {
      if (Date.now() - (d.ticketAsked || 0) <= 10 * MIN) return;
      d.ticketAsked = Date.now();
    }
    // awaited: a request still running after the answer may be cut off (Cloudflare)
    await deliver(phone, null, liveToken ? { type: "ticket", liveToken } : { type: "ticket" });
  }
  const sendWithPass = async (token, payload, opts = {}) => {
    const relayed = cfg.pushMode === "relay";
    const pass = relayed ? relayPass(token) : {};
    const r = await deliver(token, payload, { ...opts, ...pass });
    // The relay wants a pass and this one is missing or no longer accepted (its key changed): what could not go out
    // waits (half an hour at most), a pass that was refused is not taken again right away, and a new one is asked
    // for at once – that wakes the phone, it syncs, and what waited goes out.
    if (relayed && !r.ok && r.reason === "ticket" && opts.type !== "ticket") {
      const phone = pass.owner || phoneOf(token), d = phone ? state.devices[phone] : null;
      if (d) {
        const live = phone !== token;
        if (payload) {
          // of a Live Activity only the newest picture is worth keeping
          const waiting = (d.pendingPushes || []).filter((x) => !(opts.type === "liveactivity" && x.token === token && x.opts?.type === "liveactivity"));
          d.pendingPushes = [...waiting, { token, payload, opts: { type: opts.type, priority: opts.priority }, at: Date.now() }].slice(-10);
        }
        if (pass.ticket) {
          d.spentTickets = [...spentList(d), { t: pass.ticket, at: Date.now() }].slice(-20);
          if (live) { delete (d.liveTickets || {})[token]; delete (d.liveAsked || {})[token]; }
          else { delete d.relayTicket; delete d.ticketAsked; }
        }
        await askPass(phone, live ? token : null);
      }
    }
    return r;
  };

  // a push that did not get through for a passing reason (network, the other side busy) is tried once more
  const passing = (r) => !r.ok && (r.status === 0 || r.status === 429 || r.status >= 500) && r.reason !== "ticket" && r.reason !== "no push configured";
  async function push(token, payload, opts) {
    let r = await sendWithPass(token, payload, opts);
    if (passing(r)) {
      await new Promise((done) => setTimeout(done, 400));
      r = await sendWithPass(token, payload, opts);
    }
    if (!r.ok) log("push", r.status);
    if (r.status === 410 || /BadDeviceToken|Unregistered/.test(r.reason || "")) forgetToken(token);
    return r.ok;
  }

  const alert = (deviceToken, title, body, flightId) =>
    push(deviceToken, { aps: { alert: { title, body }, sound: "default", "thread-id": flightId } }, { type: "alert" });

  // ---------- what was said about a flight ----------
  // A notification is kept as what it says, not as its text: title and body are each [key, ...arguments] of a text
  // above. A time goes in as { iso, tz } and is written out when the text is made – the phone's way for the push,
  // the reader's way on the public page, which shows these notifications as the flight's history in the reader's
  // own language.
  const HISTORY = 30;
  function words(part, lang, h12) {
    if (!Array.isArray(part) || typeof part[0] !== "string") return "";
    const [key, ...args] = part;
    // (only a text the server has – a name every object carries, such as "constructor", is none)
    if (!Object.hasOwn(TEXTS.en, key) && !Object.hasOwn(TEXTS.de, key)) return "";
    return t(lang, key, ...args.map((a) => (a && typeof a === "object" ? fmtTime(a.iso, a.tz, lang, h12) : a)));
  }
  /** Adds notifications to a flight's history: the newest last, the oldest go when it gets long. */
  function remember(dev, id, said, at) {
    if (!said.length) return;
    // kept beside the flight's snapshot, not in it: what the server knows and says must not depend on the history
    dev.said ||= {};
    const sofar = Array.isArray(dev.said[id]) ? dev.said[id] : [];
    dev.said[id] = [...sofar, ...said.map((m) => ({ at, t: m.title, b: m.body }))].slice(-HISTORY);
  }
  const cancelNote = (f) => ({ title: ["cancelledTitle", shown(f.number)], body: ["cancelledBody"] });
  const cancelNoted = (dev, id) => {
    const sofar = (dev.said || {})[id];
    return (Array.isArray(sofar) ? sofar : []).some((x) => Array.isArray(x?.t) && x.t[0] === "cancelledTitle");
  };
  /** The entry of a phone now stands for another flight (rebooked in place: other number, route or day). */
  function otherFlight(was, is) {
    const number = (n) => String(n || "").replace(/\s+/g, "").toUpperCase();
    if (number(was.number) !== number(is.number)) return true;
    for (const k of ["from", "to"]) if (was[k] && is[k] && was[k] !== is[k]) return true;
    const before = Date.parse(was.depPlanned || ""), now = Date.parse(is.depPlanned || "");
    return !Number.isNaN(before) && !Number.isNaN(now) && Math.abs(now - before) >= 12 * 3600_000;
  }
  /** What has been said about a flight, out of the histories of every phone that shows it under one link. A phone
   *  that comes back under a new push address (a new phone, a restored one) starts an entry of its own, and the
   *  page must not lose what the earlier one was told. The same words said to several phones count once, at the
   *  earliest time; what was said twice to one phone stays twice. Oldest first. */
  function saidSoFar(lists) {
    const byText = new Map();
    for (const list of lists) {
      const nth = new Map();
      for (const x of Array.isArray(list) ? list.slice(-HISTORY) : []) {
        if (!x || !Number.isFinite(x.at) || Math.abs(x.at) > 8.64e15 || !Array.isArray(x.t) || !Array.isArray(x.b)) continue;
        const key = JSON.stringify([x.t, x.b]);
        const i = nth.get(key) || 0;
        nth.set(key, i + 1);
        const times = byText.get(key) || [];
        if (!times[i] || x.at < times[i].at) times[i] = x;
        byText.set(key, times);
      }
    }
    return [...byText.values()].flat().filter(Boolean).sort((a, b) => a.at - b.at).slice(-HISTORY);
  }

  // Live Activity content-state must match FlightActivityAttributes.ContentState (dates = seconds since 2001-01-01).
  const refDate = (iso) => (iso ? (Date.parse(iso) - Date.UTC(2001, 0, 1)) / 1000 : null);
  function liveUpdate(liveToken, snap, lang, f) {
    const aps = {
      timestamp: Math.floor(Date.now() / 1000),
      event: snap.final ? "end" : "update",
      "content-state": {
        status: snap.statusKey ? t(lang, snap.statusKey) : snap.statusLabel, departure: refDate(snap.dep), arrival: refDate(snap.arr),
        // on the way and after landing the arrival side counts (as in the app), before that the departure side
        gate: (snap.inAir || snap.landed ? snap.arrGate : snap.gate) || null,
        terminal: (snap.inAir || snap.landed ? snap.arrTerminal : snap.terminal) || null, delayMinutes: Math.max(0, snap.delay || 0),
        belt: snap.belt || null, inAir: !!snap.inAir, landed: !!snap.landed,
        // check-in desks matter until the plane has left the gate
        checkIn: snap.leftGate || snap.inAir || snap.landed ? null : (f?.checkIn || null),
        landing: snap.on ? refDate(snap.on) : null,
      },
    };
    if (snap.final) aps["dismissal-date"] = Math.floor(Date.now() / 1000) + 30 * 60;
    // The phone only redraws the card on an update or when it goes stale: let it go stale at the next change (departure,
    // touch-down, then the gate), as the app does. Without it a phone in flight mode showed "landing in 0:00" from the
    // touch-down time it last knew, although the arrival was still ahead.
    else {
      const now = Date.now(), dep = Date.parse(snap.dep || ""), on = Date.parse(snap.on || ""), arr = Date.parse(snap.arr || "");
      const at = !snap.inAir && !snap.landed && dep > now ? dep + 30_000 : !snap.landed && on > now ? on + 30_000 : arr > now ? arr + 5 * MIN : 0;
      if (at) aps["stale-date"] = Math.floor(at / 1000);
    }
    return push(liveToken, { aps }, { type: "liveactivity" });
  }

  /** "LX338" → "LX 338" (the way the app shows flight numbers) */
  const shown = (n) => String(n || "").replace(/^([A-Z0-9]{2})(\d{1,4}[A-Z]?)$/, "$1 $2");

  // ---------- data sources ----------
  async function adsb(callsign) {
    for (const base of ["https://api.adsb.lol/v2/callsign/", "https://api.airplanes.live/v2/callsign/"]) {
      try {
        const r = await fetch(base + callsign, { headers: { "User-Agent": "Awaymate push server (personal)" }, signal: AbortSignal.timeout(8000) });
        if (!r.ok) continue;
        const j = await r.json();
        const ac = (j.ac || []).filter((a) => (a.flight || "").trim().toUpperCase() === callsign).sort((a, b) => (a.seen ?? 99) - (b.seen ?? 99))[0];
        if (ac && ac.lat != null) return { lat: ac.lat, lon: ac.lon, onGround: ac.alt_baro === "ground", gs: ac.gs, alt: ac.alt_baro, track: ac.track ?? ac.true_heading ?? null, rate: ac.baro_rate ?? ac.geom_rate ?? null };
        return null;
      } catch {}
    }
    return null;
  }

  /** Same networks, looked up by the aircraft's transponder code (works when the callsign differs). */
  async function adsbHex(hex) {
    if (!/^[0-9a-f]{6}$/i.test(hex)) return null;
    for (const base of ["https://api.adsb.lol/v2/hex/", "https://api.airplanes.live/v2/hex/"]) {
      try {
        const r = await fetch(base + hex.toLowerCase(), { headers: { "User-Agent": "Awaymate push server (personal)" }, signal: AbortSignal.timeout(8000) });
        if (!r.ok) continue;
        const ac = ((await r.json()).ac || [])[0];
        if (ac && ac.lat != null) return { lat: ac.lat, lon: ac.lon, onGround: ac.alt_baro === "ground", gs: ac.gs, alt: ac.alt_baro, track: ac.track ?? ac.true_heading ?? null, rate: ac.baro_rate ?? ac.geom_rate ?? null };
      } catch {}
    }
    return null;
  }

  /** Same networks by aircraft registration (when neither callsign nor transponder code finds the plane). */
  async function adsbReg(reg) {
    const want = String(reg || "").replace(/\s/g, "").toUpperCase();
    if (want.length < 4) return null;
    for (const base of ["https://api.adsb.lol/v2/reg/", "https://api.airplanes.live/v2/reg/"]) {
      try {
        const r = await fetch(base + encodeURIComponent(want), { headers: { "User-Agent": "Awaymate push server (personal)" }, signal: AbortSignal.timeout(8000) });
        if (!r.ok) continue;
        const ac = ((await r.json()).ac || []).find((a) => String(a.r || "").replace(/\s/g, "").toUpperCase() === want);
        if (ac && ac.lat != null) return { lat: ac.lat, lon: ac.lon, onGround: ac.alt_baro === "ground", gs: ac.gs, alt: ac.alt_baro, track: ac.track ?? ac.true_heading ?? null, rate: ac.baro_rate ?? null };
      } catch {}
    }
    return null;
  }

  /** The departure FlightAware's answer stands for. Before the aircraft has left, its gate time often stays at the
   *  planned one while its take-off and arrival estimates already carry the delay (the aircraft is still coming in):
   *  the planned time plus that delay is then the better answer. Returns { at, late } – `late` (minutes) only when
   *  the time was worked out here. */
  function faDeparture(x) {
    const given = x.actual_out || x.estimated_out || x.scheduled_out || null;
    const planned = Date.parse(x.scheduled_out || "");
    if (x.actual_out || x.actual_off || x.cancelled || Number.isNaN(planned)) return { at: given };
    const late = (est, plan) => { const d = Date.parse(est || "") - Date.parse(plan || ""); return Number.isNaN(d) ? 0 : d; };
    const off = late(x.estimated_off, x.scheduled_off);
    const arr = x.estimated_in ? late(x.estimated_in, x.scheduled_in) : late(x.estimated_on, x.scheduled_on);
    // an arrival estimate moves a little with the route and the wind: it only counts from a quarter of an hour.
    // Steps of five minutes, so the time does not flicker.
    const implied = Math.round(Math.max(off >= 10 * MIN ? off : 0, arr >= 15 * MIN ? arr : 0) / (5 * MIN)) * 5 * MIN;
    if (!implied || planned + implied - Date.parse(given) <= 5 * MIN) return { at: given };
    return { at: new Date(planned + implied).toISOString().replace(/\.\d{3}Z$/, "Z"), late: implied / MIN };
  }

  // `extra`: called for every lookup beyond the first, so the caller can count it.
  async function flightAware(f, key, extra) {
    if (!key) return null;
    try {
      const url = f.faFlightID
        ? `https://aeroapi.flightaware.com/aeroapi/flights/${encodeURIComponent(f.faFlightID)}`
        : `https://aeroapi.flightaware.com/aeroapi/flights/${encodeURIComponent(f.number)}?ident_type=designator`;
      const r = await fetch(url, { headers: { "x-apikey": key }, signal: AbortSignal.timeout(15000) });
      if (!r.ok) { log("fa", r.status); return null; }
      const list = (await r.json()).flights || [];
      // asked by flight number, the answer holds several days: only the flight planned near ours counts. Without it
      // (not published yet, renumbered) nothing is taken – never yesterday's flight, whose landing would be reported.
      const planned = Date.parse(f.depPlanned || f.dep || "");
      const when = (x) => Date.parse(x.scheduled_out || x.scheduled_off || "");
      const pick = (flights, within) => flights.filter((x) => (!f.from || (x.origin?.code_iata || "") === f.from) &&
                                       (f.faFlightID || Math.abs(when(x) - planned) <= within))
        .sort((a, b) => Math.abs(when(a) - planned) - Math.abs(when(b) - planned))[0];
      let match = pick(list, 12 * 3600_000);
      // FlightAware files some flights under another airline's number than the booked one (a sister company flies
      // it): asked by the booked number it knows nothing, and the flight went through unseen. The aircraft is known
      // from the phone in the last day before departure – its list of flights holds ours: same route, same time.
      const reg = String(f.reg || "").replace(/\s/g, "").toUpperCase();
      if (!match && !f.faFlightID && f.from && f.to && /^[A-Z0-9-]{3,10}$/.test(reg) && Math.abs(planned - Date.now()) < 26 * 3600_000) {
        if (extra && !extra()) return null;
        const r2 = await fetch(`https://aeroapi.flightaware.com/aeroapi/flights/${encodeURIComponent(reg)}?ident_type=registration`,
          { headers: { "x-apikey": key }, signal: AbortSignal.timeout(15000) });
        if (r2.ok) match = pick(((await r2.json()).flights || []).filter((x) => (x.destination?.code_iata || "") === f.to), 3 * 3600_000);
        else log("fa reg", r2.status);
      }
      if (match) f.faFlightID = match.fa_flight_id;
      return match || null;
    } catch (e) { log("fa err", e.message); return null; }
  }

  /** Boarding status from the airport feed (AeroDataBox): "CheckIn", "Boarding", "GateClosed", … or null. */
  async function airportStatus(f, key) {
    try {
      // the feed lists a flight under its planned day, also when a delay carries it past midnight
      const day = new Date(f.depPlanned || f.dep).toLocaleDateString("en-CA", { timeZone: f.depTz || "UTC" });
      const url = `https://aerodatabox.p.rapidapi.com/flights/number/${encodeURIComponent(f.number)}/${day}?withAircraftImage=false&withLocation=false&dateLocalRole=Departure`;
      const r = await fetch(url, { headers: { "X-RapidAPI-Key": key, "X-RapidAPI-Host": "aerodatabox.p.rapidapi.com" }, signal: AbortSignal.timeout(15000) });
      if (!r.ok) { log("adb", r.status); return null; }
      const list = await r.json();
      const leg = (Array.isArray(list) ? list : []).find((x) => !f.from || x?.departure?.airport?.iata === f.from);
      return leg ? { status: String(leg.status || ""), gate: leg.departure?.gate || null } : null;
    } catch (e) { log("adb err", e.message); return null; }
  }

  function distKm(a, b) {
    const R = 6371, rad = (x) => (x * Math.PI) / 180;
    const h = Math.sin(rad(b.lat - a.lat) / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(rad(b.lon - a.lon) / 2) ** 2;
    return 2 * R * Math.asin(Math.sqrt(h));
  }

  // h12: the phone shows 12-hour times (true), 24-hour (false) or it did not say (the language's custom)
  function fmtTime(iso, tz, lang, h12) {
    if (!iso) return "–";
    const opts = { hour: "2-digit", minute: "2-digit", timeZone: tz || "UTC" };
    if (typeof h12 === "boolean") { opts.hour12 = h12; if (h12) opts.hour = "numeric"; }
    try { return new Date(iso).toLocaleTimeString(LOCALES[lang] || "en-GB", opts); }
    catch { return new Date(iso).toISOString().slice(11, 16); }
  }

  // ---------- guests ----------
  // The owner can invite people (family, friends). A guest's app asks this server instead of the data services;
  // the server answers with the owner's keys and counts every paid lookup against the guest's monthly limit.
  const thisMonth = () => new Date().toISOString().slice(0, 7);
  function guest(code) {
    const g = state.guests && Object.hasOwn(state.guests, code) ? state.guests[code] : null;
    if (!g) return null;
    if (g.month !== thisMonth()) { g.month = thisMonth(); g.used = 0; }
    return g;
  }
  function ownerKey(kind) {
    for (const d of Object.values(state.devices)) {
      const k = d.guest ? "" : kind === "fa" ? d.faKey : d.adbKey;
      if (k) return k;
    }
    return kind === "fa" ? (cfg.faKey || "") : "";
  }
  /** The key a device's flights are checked with: its own, or – for a guest within the limit – the owner's. */
  function keyFor(dev, kind) {
    if (!dev.guest) return kind === "fa" ? (dev.faKey || cfg.faKey) : dev.adbKey;
    const g = guest(dev.guest);
    return g && g.used < g.limit ? ownerKey(kind) : "";
  }
  // Reserve each lookup before awaiting it. Another request, the other provider or the
  // registration fallback may already have consumed the last paid query for this guest.
  function spend(dev) {
    if (!dev.guest) return true;
    const g = guest(dev.guest);
    if (!g || g.used >= g.limit) return false;
    g.used += 1;
    return true;
  }
  function newCode() {
    const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
    return [...crypto.getRandomValues(new Uint8Array(16))].map((b) => alphabet[b % alphabet.length]).join("");
  }
  const guestView = (code, g) => ({ code, name: g.name, limit: g.limit, used: g.month === thisMonth() ? g.used : 0,
                                    devices: Object.values(state.devices).filter((d) => d.guest === code).length });
  const PROXY = {
    adb: { base: "https://aerodatabox.p.rapidapi.com", allow: [/^\/flights\/(number|reg)\/[A-Za-z0-9-]{2,12}(\/\d{4}-\d\d-\d\d)?$/, /^\/airports\/iata\/[A-Za-z]{3}$/, /^\/aircrafts\/reg\/[A-Za-z0-9-]{2,12}$/],
           query: ["withLocation", "dateLocalRole", "withAircraftImage"],
           headers: (k) => ({ "X-RapidAPI-Key": k, "X-RapidAPI-Host": "aerodatabox.p.rapidapi.com" }) },
    fa: { base: "https://aeroapi.flightaware.com/aeroapi", allow: [/^\/flights\/[A-Za-z0-9_:-]{2,80}(\/position)?$/, /^\/airports\/[A-Za-z0-9]{3,4}(\/delays)?$/],
          query: ["ident_type", "start", "end"], headers: (k) => ({ "x-apikey": k }) },
  };

  // ---------- per-flight logic ----------
  /** Returns true if something worth storing changed. */
  async function checkFlight(deviceToken, dev, f) {
    const now = Date.now();
    const dep = Date.parse(f.dep);
    // Watched from a day before until three hours after the arrival – by the newest times known, the phone's or the
    // server's own (a long delay the server learnt of itself must not end the watch before the landing).
    const newest = (...times) => Math.max(...times.map((x) => Date.parse(x || "")).filter((x) => !Number.isNaN(x)), -Infinity);
    const seen = dev.last[f.id];
    const depLast = newest(f.dep, seen?.dep), arrLast = newest(f.arr, seen?.arr);
    const until = Math.min(Math.max(arrLast, depLast + (arrLast === -Infinity ? 3 * 3600_000 : 0)), depLast + 48 * 3600_000) + 3 * 3600_000;
    const lang = dev.lang || "de";
    const L = (key, ...args) => t(lang, key, ...args);
    // A flight the phone reports as cancelled or diverted is over: nothing is looked up for it any more (it stays in
    // the phone's list for its public page and for this). One thing is still said – a cancellation the phone learnt
    // first: with a server set up the phone leaves the telling to the server. /sync notes it when the flight turns
    // to cancelled there, days ahead as well; the phone says so (`told`) when it has told it itself.
    if (f.state === "canceled" || f.state === "diverted") {
      const known = dev.last[f.id];
      if (!known?.tellCancel) return false;
      delete known.tellCancel;
      const said = known.cancelTold || known.statusKey === "cancelled";
      known.cancelTold = true;
      known.statusKey = "cancelled";
      known.final = true;
      if (!said) {
        const note = cancelNote(f);
        remember(dev, f.id, [note], now);
        await alert(deviceToken, words(note.title, lang, dev.h12), words(note.body, lang, dev.h12), f.id);
      }
      return true;
    }
    if (!dep || now < dep - 24 * 3600_000 || now > until) return false;
    // statusLabel = text from the app (already in the user's language); statusKey = set by this server
    const prev = dev.last[f.id] || { statusLabel: f.statusLabel || L("scheduled"), dep: f.dep, arr: f.arr, gate: f.gate, terminal: f.terminal };
    // Landed, says the phone: the aircraft is not followed any further (it would be picked up on its next leg). What
    // is left is the question for the baggage belt.
    if (f.state === "arrived") { prev.landed = true; prev.inAir = false; }
    const snap = { ...prev };
    // what is to be said this time: { title, body }, each [key, ...arguments] (see `words`)
    const msgs = [];
    let fetched = false;

    // FlightAware (the device's own key, sent by the app; or the server's): 24–4 h before every 2 h,
    // then every 10 min until landing, after landing a few times (belt)
    const faKey = keyFor(dev, "fa"), adbKey = keyFor(dev, "adb");
    const sinceFA = now - (prev.faAt || 0);
    // a cancelled flight is only looked at once an hour (nothing more is to come)
    const faEvery = snap.statusKey === "cancelled" ? 60 * MIN : now < dep - 4 * 3600_000 ? 120 * MIN : snap.landed ? 20 * MIN : 10 * MIN;
    if (faKey && sinceFA > faEvery && !(snap.landed && snap.belt) && spend(dev)) {
      const x = await flightAware(f, faKey, () => spend(dev));
      snap.faAt = now;
      fetched = true;
      if (x) {
        const leaves = faDeparture(x);
        snap.dep = leaves.at || snap.dep;
        snap.arr = x.actual_in || x.estimated_in || x.scheduled_in || snap.arr;
        snap.faArr = !!(x.actual_in || x.estimated_in);          // an arrival time FlightAware worked out itself
        snap.on = x.actual_on || x.estimated_on || snap.on;      // touch-down (snap.arr is at the gate)
        // FlightAware's gate goes in when FlightAware itself says something new, not with every answer: the phone may
        // know the gate from the airport's own data (it prefers that one), and the two would take turns otherwise.
        if (x.gate_origin && (x.gate_origin !== snap.faGate || !snap.gate)) snap.gate = x.gate_origin;
        if (x.gate_origin) snap.faGate = x.gate_origin;
        snap.terminal = x.terminal_origin || snap.terminal;
        snap.arrGate = x.gate_destination || snap.arrGate;
        snap.arrTerminal = x.terminal_destination || snap.arrTerminal;
        snap.belt = x.baggage_claim || snap.belt;
        // a delay that was taken back is 0 again (0 is an answer, not a missing one)
        snap.delay = typeof x.departure_delay === "number" ? Math.round(x.departure_delay / 60) : snap.delay || 0;
        if (leaves.late) snap.delay = leaves.late;
        if (x.diverted) snap.statusKey = "diverted";
        if (x.actual_out && !prev.leftGate) { snap.leftGate = true; snap.statusKey = "leftGate"; msgs.push({ title: ["leftGateTitle"], body: ["leftGateBody", shown(f.number)] }); }
        if (x.actual_off && !prev.inAir && !prev.landed) { snap.inAir = true; snap.statusKey = "inAir"; msgs.push({ title: ["departedTitle", shown(f.number)], body: ["departedEta", { iso: snap.arr, tz: f.arrTz }] }); }
        if ((x.actual_on || x.actual_in) && !prev.landed) { snap.landed = true; snap.inAir = false; snap.statusKey = "landed"; msgs.push({ title: ["landedTitle", shown(f.number)], body: ["landedBody", f.toCity || f.to] }); }
        if (x.actual_in && !prev.atGate) { snap.atGate = true; snap.statusKey = "atGate"; }
        // last, so nothing above writes over it
        if (x.cancelled) { snap.statusKey = "cancelled"; snap.final = true; }
      }
    }
    const cancelled = snap.statusKey === "cancelled";

    // Free ADS-B: from 15 min before departure while not landed (every loop = 1 min)
    if ((f.callsign || f.icao24 || f.reg) && now > dep - 15 * MIN && !snap.landed && !cancelled) {
      let p = f.callsign ? await adsb(f.callsign) : null;
      // Found by the aircraft's own code or registration instead of the flight's callsign, the aircraft may still be
      // flying its previous leg: in the air it only counts once our flight has left the gate or is clearly past its
      // departure time (on the ground it always counts).
      // … and even then not while it is plainly still coming in: close to our departure airport and sinking or
      // flying towards it, or further out and heading away from where we are going.
      const comingIn = (x) => {
        if (snap.inAir || f.fromLat == null || f.toLat == null) return false;
        const rad = Math.PI / 180, from = { lat: f.fromLat, lon: f.fromLon }, to = { lat: f.toLat, lon: f.toLon };
        // how far the aircraft's course is off the direct way to a place (0 = straight towards it)
        const off = (place) => {
          if (typeof x.track !== "number") return null;
          const y = Math.sin((place.lon - x.lon) * rad) * Math.cos(place.lat * rad);
          const z = Math.cos(x.lat * rad) * Math.sin(place.lat * rad) - Math.sin(x.lat * rad) * Math.cos(place.lat * rad) * Math.cos((place.lon - x.lon) * rad);
          return Math.abs(((x.track - (Math.atan2(y, z) / rad + 360) % 360 + 540) % 360) - 180);
        };
        const km = distKm(from, x), rate = typeof x.rate === "number" ? x.rate : null;
        if (km < 80) return (rate !== null && rate < -200) || (km > 5 && off(from) !== null && off(from) < 45 && !(rate !== null && rate > 200));
        return off(to) !== null && off(to) > 110;
      };
      const ours = (x) => x && (x.onGround || ((snap.leftGate || snap.inAir || now > Date.parse(snap.dep || f.dep) + 10 * MIN) && !comingIn(x)));
      if (!p && f.icao24) { const h = await adsbHex(f.icao24); if (ours(h)) p = h; }
      if (!p && f.reg) { const r = await adsbReg(f.reg); if (ours(r)) p = r; }
      // ignore the 0°/0° placeholder and fixes far off the route (another aircraft with the same callsign)
      const sane = p && (Math.abs(p.lat) > 0.05 || Math.abs(p.lon) > 0.05) &&
        (f.fromLat == null || f.toLat == null ||
         distKm({ lat: f.fromLat, lon: f.fromLon }, p) + distKm(p, { lat: f.toLat, lon: f.toLon }) < distKm({ lat: f.fromLat, lon: f.fromLon }, { lat: f.toLat, lon: f.toLon }) * 1.6 + 400);
      if (p && !sane) p = null;
      if (p) snap.pos = { lat: p.lat, lon: p.lon, track: p.track, ground: !!p.onGround, t: now,
                          altFt: typeof p.alt === "number" ? p.alt : null, kt: typeof p.gs === "number" ? p.gs : null, fpm: typeof p.rate === "number" ? p.rate : null };
      if (p && !p.onGround && !snap.inAir) { snap.inAir = true; snap.statusKey = "inAir"; msgs.push({ title: ["departedTitle", shown(f.number)], body: ["departedTo", f.toCity || f.to] }); }
      if (p && !p.onGround && f.toLat != null && p.gs > 100) {
        const km = distKm(p, { lat: f.toLat, lon: f.toLon });
        const eta = now + (km / (p.gs * 1.852)) * 3600_000 + 10 * MIN;
        // The speed says something about the arrival in cruise and on the way down, not while climbing out (slow, so
        // the time would jump hours ahead and creep back). And an arrival time FlightAware just worked out knows better.
        const climbing = typeof p.rate === "number" && p.rate > 800;
        const telling = (km < 200 || (p.gs > 250 && !climbing)) && !(snap.faArr && now - (snap.faAt || 0) < 12 * MIN);
        // only move the ETA in steps of 3 minutes (fewer updates and writes)
        if (telling && Math.abs(eta - Date.parse(snap.arr || 0)) >= 3 * MIN) snap.arr = new Date(eta).toISOString();
      }
      if (p && p.onGround && snap.inAir && f.toLat != null && distKm(p, { lat: f.toLat, lon: f.toLon }) < 15) {
        snap.inAir = false; snap.landed = true; snap.statusKey = "landed";
        msgs.push({ title: ["landedTitle", shown(f.number)], body: ["landedBody", f.toCity || f.to] });
      }
    }

    // Paid fallback, only for flights shared via status link: FlightAware's last position (at most every 5 min)
    if (f.share && faKey && f.faFlightID && snap.inAir && !snap.landed &&
        !(snap.pos && now - snap.pos.t < 5 * MIN) && now - (snap.faPosAt || 0) > 5 * MIN && spend(dev)) {
      snap.faPosAt = now;
      fetched = true;      // paid for and counted: must be stored, or it is asked and counted again after a restart
      try {
        const r = await fetch(`https://aeroapi.flightaware.com/aeroapi/flights/${encodeURIComponent(f.faFlightID)}/position`,
                              { headers: { "x-apikey": faKey }, signal: AbortSignal.timeout(15000) });
        const lp = r.ok ? (await r.json()).last_position : null;
        if (lp && lp.latitude != null) {
          snap.pos = { lat: lp.latitude, lon: lp.longitude, track: lp.heading ?? null, ground: false, t: Date.parse(lp.timestamp) || now,
                       altFt: lp.altitude != null ? lp.altitude * 100 : null, kt: lp.groundspeed ?? null,
                       fpm: lp.altitude_change === "C" ? 500 : lp.altitude_change === "D" ? -500 : 0 };
        }
      } catch (e) { log("fa pos", e.message); }
    }

    // Change notifications. The gate is compared with the one that was last said, not with the one known: a gate the
    // phone learnt first is in the picture already (see /sync) and still has to be said.
    const toldGate = prev.toldGate !== undefined ? prev.toldGate : prev.gate;
    if (snap.gate && snap.gate !== toldGate && !snap.inAir && !snap.landed && !cancelled) {
      snap.toldGate = snap.gate;
      msgs.push(toldGate
        ? { title: ["gateChangeTitle", shown(f.number)], body: ["gateChangeBody", snap.gate, toldGate] }
        : { title: ["gateTitle", shown(f.number), snap.gate], body: snap.terminal ? ["gateBodyTerminal", snap.gate, snap.terminal] : ["gateBody", snap.gate] });
    }
    // compare with the time the user was last told about, so creeping delays are noticed
    const told = Date.parse(prev.toldDep || prev.dep || snap.dep);
    if (!snap.inAir && !snap.landed && !cancelled && Math.abs(Date.parse(snap.dep) - told) >= 5 * MIN) {
      snap.toldDep = snap.dep;
      const when = { iso: snap.dep, tz: f.depTz };
      msgs.push({ title: ["newDepTitle", shown(f.number)], body: snap.delay > 0 ? ["newDepBodyDelay", when, snap.delay] : ["newDepBody", when] });
    }
    // The belt only matters once the plane is on its way down. It is compared with what was said, not with what was
    // known: a belt published early (before take-off) is announced when its time has come.
    const toldBelt = prev.toldBelt !== undefined ? prev.toldBelt : (prev.landed ? prev.belt : undefined);
    if (snap.belt && snap.belt !== toldBelt && (snap.landed || (snap.inAir && Date.parse(snap.arr) - now < 45 * MIN))) {
      snap.toldBelt = snap.belt;
      msgs.push({ title: ["beltTitle", shown(f.number), snap.belt], body: ["beltBody", snap.belt] });
    }
    // said once, whatever the status was in between
    if (cancelled) {
      if (!prev.cancelTold && prev.statusKey !== "cancelled") msgs.push(cancelNote(f));
      snap.cancelTold = true;
    }

    // Real boarding status from the airport feed, if the app sent an AeroDataBox key: asked every 6 min from
    // 70 min before departure until the plane has left the gate (about 10 queries per flight).
    const depNow = Date.parse(snap.dep);
    if (adbKey && !snap.leftGate && !snap.inAir && !snap.landed && !cancelled &&
        now > depNow - 70 * MIN && now < depNow + 45 * MIN && now - (prev.adbAt || 0) >= 6 * MIN && spend(dev)) {
      snap.adbAt = now;
      fetched = true;
      const a = await airportStatus(f, adbKey);
      const st = (a?.status || "").toLowerCase();
      const key = st === "boarding" ? "boardingNow" : st === "gateclosed" ? "gateClosed" : null;
      if (key) {
        snap.statusKey = key;
        // not after the estimate below already said it (the feed came late)
        if (prev.statusKey !== key && !(key === "boardingNow" && (prev.statusKey === "gateClosed" || prev.boardingNotified))) {
          snap.boardingNotified = true;
          const gate = snap.gate || a.gate || f.gate;
          msgs.push(key === "boardingNow"
            ? { title: ["boardingNowTitle", shown(f.number)], body: gate ? ["boardingNowBodyGate", gate] : ["boardingNowBody"] }
            : { title: ["gateClosedTitle", shown(f.number)], body: ["gateClosedBody"] });
        }
      }
    }
    // keep the real status between two queries (FlightAware knows nothing about boarding)
    if (!snap.leftGate && !snap.inAir && !snap.landed && ["boardingNow", "gateClosed"].includes(prev.statusKey) &&
        !["boardingNow", "gateClosed", "cancelled"].includes(snap.statusKey)) snap.statusKey = prev.statusKey;

    // Estimated boarding (airlines don't publish boarding status in open data). With the airport feed it is the
    // fallback, a quarter of an hour later: many airports report no boarding at all, and a query can fail.
    const boardingAt = Date.parse(snap.dep) - ((f.longHaul ? 50 : 35) - (adbKey ? 15 : 0)) * MIN;
    if (!["boardingNow", "gateClosed"].includes(snap.statusKey) && !prev.boardingNotified && !snap.boardingNotified && now >= boardingAt &&
        now < Date.parse(snap.dep) && !snap.inAir && !snap.leftGate && !snap.landed && !cancelled) {
      snap.boardingNotified = true;
      snap.statusKey = "boarding";
      const when = { iso: snap.dep, tz: f.depTz };
      msgs.push({ title: ["boardingTitle", shown(f.number)], body: snap.gate ? ["boardingBodyGate", snap.gate, when] : ["boardingBody", when] });
    }

    // the free position changes every minute; it is stored every few minutes (a public page must not show an old
    // place after a restart, but not every minute is worth a write)
    if (snap.pos && snap.pos !== prev.pos && now - (prev.posSaved || 0) > 3 * MIN) { snap.posSaved = now; fetched = true; }
    remember(dev, f.id, msgs, now);
    dev.last[f.id] = snap;
    const visible = ["statusKey", "statusLabel", "dep", "arr", "gate", "terminal", "arrGate", "arrTerminal", "belt", "delay", "inAir", "landed", "final", "on"];
    const changed = msgs.length > 0 || visible.some((k) => snap[k] !== prev[k]);
    if (!changed) return fetched;
    for (const m of msgs) await alert(deviceToken, words(m.title, lang, dev.h12), words(m.body, lang, dev.h12), f.id);
    const live = dev.live?.[f.id];
    if (live) await liveUpdate(live, { ...snap, final: snap.final || snap.landed }, lang, f);
    return true;
  }

  let running = false;
  async function loop() {
    // a server that has moved watches nothing any more: the new one does, and two would notify twice
    if (cfg.movedTo) return;
    if (running) return;
    running = true;
    let dirty = false;
    try {
      const cutoff = Date.now() - 60 * 86400_000;
      for (const [token, dev] of Object.entries(state.devices)) {
        // devices that haven't synced for two months are forgotten
        if (dev.updated && Date.parse(dev.updated) < cutoff) { delete state.devices[token]; dirty = true; continue; }
        dev.last ||= {};
        for (const f of dev.flights || []) {
          try { if (await checkFlight(token, dev, f)) dirty = true; } catch { log("check failed"); }
        }
      }
    } finally { running = false; }
    if (dirty) await save();
  }

  // ---------- connector for AI assistants (MCP) with sign-in ----------
  const sha256 = async (text) => new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
  // The connector password is stored as PBKDF2 (slow on purpose, so a copy of the state does not give weak passwords
  // away quickly). Hashes from before ("plain" SHA-256) still count and are upgraded at the next good sign-in.
  const PW_ROUNDS = 100_000;
  async function pwHash(salt, password) {
    const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(password), "PBKDF2", false, ["deriveBits"]);
    const bits = await crypto.subtle.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt: new TextEncoder().encode(salt), iterations: PW_ROUNDS }, key, 256);
    return `pbkdf2:${PW_ROUNDS}:${hex(new Uint8Array(bits))}`;
  }
  async function pwGood(salt, hash, password) {
    if (!salt || typeof hash !== "string") return false;
    if (hash.startsWith("pbkdf2:")) return safeEqual(await pwHash(salt, password), hash);
    return safeEqual(hex(await sha256(salt + password)), hash);
  }
  // Sign-ins are kept under a hash of their token, so a copy of the state holds no usable bearer token.
  const tokenKey = async (t) => "h:" + hex(await sha256(String(t)));
  /** The entry for a presented token – only ever by its hash: what is written in the state is never a key itself. */
  async function grantFor(map, token) {
    if (typeof token !== "string" || !token) return null;
    const k = await tokenKey(token);
    const hit = own(map, k);
    return hit ? { key: k, entry: hit } : null;
  }
  const hex = (bytes) => [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
  const base64url = (bytes) => btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  const randomToken = (n = 32) => base64url(crypto.getRandomValues(new Uint8Array(n)));
  // Sign-ins made before November 2026 are void: until then a made-up token could pass as a real one.
  const oauth = () => {
    if (state.oauthV !== 2) { state.oauth = null; state.oauthV = 2; }
    return (state.oauth ||= { clients: {}, codes: {}, access: {}, refresh: {} });
  };
  // Only what was really stored counts: a name every object carries by nature ("constructor") is not an entry.
  const own = (map, key) => (typeof key === "string" && key && map && Object.hasOwn(map, key) && map[key] && typeof map[key] === "object" ? map[key] : null);
  const alive = (entry) => !!entry && typeof entry.exp === "number" && entry.exp > Date.now() && typeof entry.client === "string";

  /** Takes over the connector setting of a device – but only the newest one: a device where it was switched off
   *  long ago must not undo what another device set later. Returns whether it was taken. */
  async function setConnector(m) {
    // older app versions sent a secret address instead of on/off; that way of connecting no longer exists
    if (!m || typeof m.on !== "boolean") return false;
    const at = Number(m.changedAt) || 0;
    if (state.mcp && at < (state.mcp.changedAt || 0)) return false;
    const next = { on: m.on, write: m.write === true, codes: m.codes === true, changedAt: at, salt: state.mcp?.salt, hash: state.mcp?.hash };
    // the app sends the password along whenever the connector is on; only a different one counts as a change
    if (typeof m.password === "string" && m.password.length >= 8 && m.password.length <= 200 &&
        !(await pwGood(next.salt, next.hash, m.password))) {
      next.salt = randomToken(12);
      next.hash = await pwHash(next.salt, m.password);
    }
    // Hashing can outlast a later request from the owner, including turning access off.
    if (state.mcp && at < (state.mcp.changedAt || 0)) return false;
    // off, a new password or "sign everyone out": every assistant has to sign in again
    // … and so does a right that is newly granted: an assistant that signed in for reading does not silently get
    // to change things or to see personal details; it signs in again and the page says what it may do
    const more = (next.write && !state.mcp?.write) || (next.codes && !state.mcp?.codes);
    if (!next.on || !next.hash || next.hash !== state.mcp?.hash || m.revoke === true || more) state.oauth = { clients: {}, codes: {}, access: {}, refresh: {} };
    state.mcp = next;
    return true;
  }
  const connectorOn = () => !!(state.mcp?.on && state.mcp.hash && store);

  function tidyOAuth() {
    const o = oauth(), now = Date.now();
    for (const [k, v] of Object.entries(o.codes)) if (v.exp < now) delete o.codes[k];
    for (const [k, v] of Object.entries(o.access)) if (v.exp < now) delete o.access[k];
    for (const [k, v] of Object.entries(o.refresh)) if (v.exp < now) delete o.refresh[k];
    // Registering is open to everyone (that is how assistants connect), so the list is kept short – but an assistant
    // that is signed in, or signing in right now, is never the one to go: only registrations nobody used.
    const used = new Set([...Object.values(o.codes), ...Object.values(o.access), ...Object.values(o.refresh)].map((v) => v && v.client));
    const idle = Object.entries(o.clients).filter(([k]) => !used.has(k)).sort((a, b) => (a[1].at || 0) - (b[1].at || 0));
    const over = Object.keys(o.clients).length - 40;
    for (const [k] of idle.slice(0, Math.max(0, over))) delete o.clients[k];
  }

  function loginPage(q, lang, wrong) {
    const de = lang === "de", client = own(oauth().clients, q.client_id);
    const T = de
      ? { title: "Awaymate – Anmelden", lead: "möchte auf deine Reisedaten in Awaymate zugreifen.", read: "Lesen: Flüge, Reisen, Buchungen, Listen",
          write: "Ändern: eintragen, bearbeiten und löschen", pw: "Connector-Passwort", go: "Zugriff erlauben", wrong: "Das Passwort stimmt nicht.",
          hint: "Das Passwort hast du in der App unter „Mit Claude oder ChatGPT verbinden“ festgelegt." }
      : { title: "Awaymate – Sign in", lead: "wants to access your travel data in Awaymate.", read: "Read: flights, trips, bookings, lists",
          write: "Change: add, edit and delete", pw: "Connector password", go: "Allow access", wrong: "That password is not right.",
          hint: "You set the password in the app under “Connect to Claude or ChatGPT”." };
    let host = "";
    try { host = new URL(q.redirect_uri).host; } catch {}
    T.to = de ? "Nach dem Anmelden geht der Zugang an:" : "After signing in, access goes to:";
    const hidden = ["response_type", "client_id", "redirect_uri", "state", "code_challenge", "code_challenge_method", "scope", "resource"]
      .map((k) => `<input type="hidden" name="${k}" value="${esc(q[k] || "")}">`).join("");
    return `<!doctype html><html lang="${de ? "de" : "en"}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>${T.title}</title><style>
body{font:17px -apple-system,system-ui,sans-serif;background:#0b1020;color:#eef;margin:0;display:flex;min-height:100vh;align-items:center;justify-content:center}
main{max-width:22rem;padding:1.5rem}h1{font-size:1.4rem}ul{padding-left:1.1rem;color:#b9c3e6}
input[type=password]{width:100%;box-sizing:border-box;font:inherit;padding:.8rem;border-radius:.8rem;border:1px solid #334;background:#141b33;color:#fff;margin:.6rem 0}
button{width:100%;font:inherit;font-weight:600;padding:.8rem;border:0;border-radius:.8rem;background:#5c9eff;color:#001}
.e{color:#ff9d7a}.h{color:#8f9ac0;font-size:.85rem}</style></head><body><main>
<h1>${T.title}</h1><p><b>${esc(client?.name || "An assistant")}</b> ${T.lead}</p>
<p class="h">${T.to} <b>${esc(host)}</b></p>
<ul><li>${T.read}</li>${state.mcp?.write ? `<li>${T.write}</li>` : ""}${state.mcp?.codes ? `<li>${de ? "Persönliches: Buchungscodes, Notizen, Tagesplan, Profil mit Gesundheitsangaben" : "Personal details: booking codes, notes, day plan, profile with health details"}</li>` : ""}</ul>
${wrong ? `<p class="e">${T.wrong}</p>` : ""}
<form method="post" action="/oauth/authorize">${hidden}<input type="password" name="password" placeholder="${T.pw}" autocomplete="current-password" autofocus required>
<button type="submit">${T.go}</button></form><p class="h">${T.hint}</p></main></body></html>`;
  }

  /** Sign-in for assistants: OAuth 2.1 with PKCE and dynamic client registration, as MCP clients expect it. */
  async function oauthRoute(req) {
    const origin = req.origin || "";
    const form = () => Object.fromEntries(new URLSearchParams(req.body || ""));
    const query = () => Object.fromEntries(new URLSearchParams(String(req.query || "").replace(/^\?/, "")));
    if (req.path.startsWith("/.well-known/oauth-protected-resource")) {
      return { status: 200, json: { resource: origin + "/mcp", authorization_servers: [origin], bearer_methods_supported: ["header"] } };
    }
    if (req.path.startsWith("/.well-known/oauth-authorization-server") || req.path.startsWith("/.well-known/openid-configuration")) {
      return { status: 200, json: { issuer: origin, authorization_endpoint: origin + "/oauth/authorize", token_endpoint: origin + "/oauth/token",
                                    registration_endpoint: origin + "/oauth/register", response_types_supported: ["code"],
                                    grant_types_supported: ["authorization_code", "refresh_token"], code_challenge_methods_supported: ["S256"],
                                    token_endpoint_auth_methods_supported: ["none"], scopes_supported: ["awaymate"] } };
    }
    if (req.path === "/oauth/register" && req.method === "POST") {
      let b;
      try { b = JSON.parse(req.body || ""); } catch { return { status: 400, json: { error: "invalid_client_metadata" } }; }
      const uris = (Array.isArray(b?.redirect_uris) ? b.redirect_uris : []).filter((u) => typeof u === "string" && u.length < 500 &&
        (/^https:\/\//.test(u) || /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?\//.test(u))).slice(0, 5);
      if (!uris.length) return { status: 400, json: { error: "invalid_redirect_uri" } };
      // not more than a handful of registrations per address and quarter of an hour, sixty from everywhere together
      state.regs = (Array.isArray(state.regs) ? state.regs : []).filter((x) => x && Date.now() - x.at < 15 * 60_000).slice(-80);
      const from = String(req.ip || "?").slice(0, 60);
      if (state.regs.filter((x) => x.ip === from).length >= 6 || state.regs.length >= 60) return { status: 429, json: { error: "slow_down" } };
      state.regs.push({ ip: from, at: Date.now() });
      tidyOAuth();
      // full of assistants that are signed in: no room for another one
      if (Object.keys(oauth().clients).length >= 60) return { status: 429, json: { error: "slow_down" } };
      const id = randomToken(16);
      oauth().clients[id] = { redirect_uris: uris, name: String(b.client_name || "").slice(0, 80), at: Date.now() };
      await save();
      return { status: 201, json: { client_id: id, redirect_uris: uris, client_name: oauth().clients[id].name, token_endpoint_auth_method: "none",
                                    grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] } };
    }
    if (req.path === "/oauth/authorize") {
      const q = req.method === "POST" ? form() : query();
      const client = own(oauth().clients, q.client_id);
      // an unknown client or a redirect address it did not register: never send anyone there
      if (!client || !Array.isArray(client.redirect_uris) || !client.redirect_uris.includes(q.redirect_uri)) return { status: 400, json: { error: "invalid_client" } };
      if (q.response_type !== "code" || q.code_challenge_method !== "S256" || !/^[A-Za-z0-9_-]{43,128}$/.test(q.code_challenge || "")) {
        return { status: 400, json: { error: "invalid_request", error_description: "PKCE with S256 is required" } };
      }
      const lang = (req.language || "").slice(0, 2).toLowerCase();
      if (req.method !== "POST") return { status: 200, html: loginPage(q, lang, false) };
      // guessing the password: ten wrong tries, then a quarter of an hour's pause
      // Ten wrong tries from one address, then a quarter of an hour's pause for that address – so a stranger cannot
      // lock the owner out. Two hundred from everywhere together stop the door for everyone.
      if (!state.mcpFails || typeof state.mcpFails.n === "number") state.mcpFails = {};
      const book = state.mcpFails, nowMs = Date.now(), who = "ip:" + String(req.ip || "?").slice(0, 60);
      for (const [k, v] of Object.entries(book)) if (v.until < nowMs && nowMs - v.at > 15 * 60_000) delete book[k];
      if (Object.keys(book).length > 500) for (const k of Object.keys(book)) if (k !== "all") delete book[k];
      const mine = (book[who] ||= { n: 0, until: 0, at: nowMs }), all = (book.all ||= { n: 0, until: 0, at: nowMs });
      if (nowMs < mine.until || nowMs < all.until) return { status: 429, html: loginPage(q, lang, true) };
      // counted before the check: tries sent at the same moment cannot slip past the limit
      mine.n += 1; mine.at = nowMs; all.n += 1; all.at = nowMs;
      if (mine.n >= 10) { mine.n = 0; mine.until = nowMs + 15 * 60_000; }
      if (all.n >= 200) { all.n = 0; all.until = nowMs + 15 * 60_000; }
      const settings = state.mcp;
      const good = await pwGood(settings.salt, settings.hash, String(q.password || ""));
      if (!good) {
        await save();
        return { status: 401, html: loginPage(q, lang, true) };
      }
      // a password stored the old way is stored again the slow way (same password, so nobody is signed out)
      if (!String(settings.hash).startsWith("pbkdf2:")) settings.hash = await pwHash(settings.salt, String(q.password || ""));
      // Password changes, revocation and new permissions remove the original client.
      if (!connectorOn() || own(oauth().clients, q.client_id) !== client) return { status: 400, json: { error: "invalid_client" } };
      delete book[who];
      all.n = Math.max(0, all.n - 1);
      tidyOAuth();
      const code = randomToken(24);
      oauth().codes[await tokenKey(code)] = { client: q.client_id, redirect: q.redirect_uri, challenge: q.code_challenge, exp: Date.now() + 5 * 60_000 };
      await save();
      const back = new URL(q.redirect_uri);
      back.searchParams.set("code", code);
      if (q.state) back.searchParams.set("state", q.state);
      return { status: 302, redirect: back.toString() };
    }
    if (req.path === "/oauth/token" && req.method === "POST") {
      const q = form(), o = oauth();
      let client = null;
      if (q.grant_type === "authorization_code") {
        const g = await grantFor(o.codes, q.code), c = g?.entry;
        if (g) delete o.codes[g.key];
        const ok = alive(c) && c.client === q.client_id && c.redirect === q.redirect_uri &&
          base64url(await sha256(String(q.code_verifier || ""))) === c.challenge;
        if (!ok) { await save(); return { status: 400, json: { error: "invalid_grant" } }; }
        client = c.client;
      } else if (q.grant_type === "refresh_token") {
        const g = await grantFor(o.refresh, q.refresh_token), r = g?.entry;
        if (g) delete o.refresh[g.key];
        // the assistant it was given to must still be registered
        if (!alive(r) || (q.client_id && r.client !== q.client_id) || !own(o.clients, r.client)) { await save(); return { status: 400, json: { error: "invalid_grant" } }; }
        client = r.client;
      } else {
        return { status: 400, json: { error: "unsupported_grant_type" } };
      }
      tidyOAuth();
      const access = randomToken(32), refresh = randomToken(32);
      o.access[await tokenKey(access)] = { client, exp: Date.now() + 3600_000 };
      o.refresh[await tokenKey(refresh)] = { client, exp: Date.now() + 60 * 86400_000 };
      await save();
      return { status: 200, json: { access_token: access, token_type: "Bearer", expires_in: 3600, refresh_token: refresh, scope: "awaymate" },
               headers: { "cache-control": "no-store" } };
    }
    return { status: 404, json: { error: "not found" } };
  }

  // One writer at a time, also across the awaits in load/modify/save. A request racing a
  // deletion or another update must see the new revision. Reads can scrub older copies.
  let pending = Promise.resolve();
  function handle(req) {
    if (!["/data", "/move/import", "/move/export", "/mcp"].includes(req.path)) return route(req);
    const response = pending.then(() => route(req)).catch((error) => {
      if (error instanceof InvalidDocument) return { status: 400, json: { error: error.message } };
      throw error;
    });
    pending = response.then(() => {}, () => {});
    return response;
  }

  /** HTTP API shared by all platforms. `req` = { method, path, authorization, body } → { status, json }. */
  async function route(req) {
    if (cfg.movedTo) return movedAnswer(req);
    if (req.path === "/health") {
      // says only that the server is alive: how many phones it knows and what it is set up with is nobody's business
      return { status: 200, json: { ok: true } };
    }
    // Public status page: the unguessable id in the link is the key
    if (req.method === "GET" && req.path.startsWith("/s/")) return statusPage(req.path.slice(3), chosenLang(req) || req.language);
    // Public trip page: all flights and stays of a trip, with a live page per flight
    if (req.method === "GET" && req.path.startsWith("/t/")) {
      const [token, flightId] = req.path.slice(3).split("/");
      const chosen = chosenLang(req);
      return tripPage(token, flightId, chosen || req.language, chosen);
    }
    // Connector for AI assistants (MCP). Off until the owner switches it on in the app and sets a password there.
    // An assistant signs in with that password (OAuth); without a valid sign-in the address answers nothing.
    if (req.path.startsWith("/.well-known/") || req.path.startsWith("/oauth/")) {
      if (!connectorOn()) return { status: 404, json: { error: "not found" } };
      return oauthRoute(req);
    }
    if (req.path === "/mcp" || req.path.startsWith("/mcp/")) {
      if (!connectorOn() || req.path !== "/mcp") return { status: 404, json: { error: "not found" } };
      const token = (req.authorization || "").replace(/^Bearer\s+/i, "");
      const access = oauth().access;
      const grant = (await grantFor(access, token))?.entry || null;
      if (access !== oauth().access || !alive(grant)) {
        return { status: 401, json: { error: "unauthorized" },
                 headers: { "www-authenticate": `Bearer resource_metadata="${req.origin || ""}/.well-known/oauth-protected-resource"` } };
      }
      if (req.method !== "POST") return { status: 405, json: { error: "POST only" } };
      let message;
      try { message = JSON.parse(req.body || ""); } catch { return { status: 400, json: { jsonrpc: "2.0", id: null, error: { code: -32700, message: "parse error" } } }; }
      const ctx = {
        codes: !!state.mcp.codes, write: !!state.mcp.write,
        setup: { ...(state.setup || {}), guests: Object.keys(state.guests || {}).length },
        load: async () => {
          const raw = (await store.get())?.data;
          return raw == null ? null : JSON.parse(syncData(raw));
        },
        // a change is a new revision of the sync document: the phone merges it at its next sync
        save: async (doc) => { const cur = await store.get(); await store.put({ rev: (cur?.rev || 0) + 1, data: syncData(JSON.stringify(doc)) }); },
      };
      // one after the other: two changes in one batch must not overwrite each other
      const answers = [];
      for (const m of (Array.isArray(message) ? message : [message]).slice(0, 20)) {
        const a = await mcp(m, ctx);
        if (a) answers.push(a);
      }
      if (!answers.length) return { status: 202, empty: true };
      return { status: 200, json: Array.isArray(message) ? answers : answers[0] };
    }
    // Guests: the invitation code is their password, and it only opens what is under /g/
    if (req.path.startsWith("/g/")) {
      const code = (req.authorization || "").replace(/^Bearer\s+/i, "");
      const g = /^[A-Za-z0-9]{12,32}$/.test(code) ? guest(code) : null;
      if (!g) return { status: 401, json: { error: "unauthorized" } };
      if (req.method === "GET" && req.path === "/g/hello") {
        return { status: 200, json: { ok: true, name: g.name, limit: g.limit, used: g.used, fa: !!ownerKey("fa"), adb: !!ownerKey("adb") } };
      }
      const m = req.method === "GET" ? req.path.match(/^\/g\/(adb|fa)(\/[A-Za-z0-9\/_:-]{1,200})$/) : null;
      if (m) {
        // Only the lookups the app itself makes, and only the options it uses: a guest must not reach anything else
        // with the owner's key (search, paging through many results, other parts of the service).
        const target = PROXY[m[1]], path = m[2];
        if (!target.allow.some((p) => p.test(path)) || String(req.query || "").length > 400) return { status: 404, json: { error: "not found" } };
        const asked = new URLSearchParams(String(req.query || "").replace(/^\?/, "")), kept = new URLSearchParams();
        for (const k of target.query) { const v = asked.get(k); if (v !== null && /^[A-Za-z0-9:._+-]{1,40}$/.test(v)) kept.set(k, v); }
        const query = kept.size ? "?" + kept.toString() : "";
        const address = new URL(target.base + path + query);
        if (address.pathname !== new URL(target.base).pathname.replace(/\/$/, "") + path) return { status: 404, json: { error: "not found" } };
        const key = ownerKey(m[1]);
        if (!key) return { status: 503, json: { error: "no key" } };
        if (g.used >= g.limit) return { status: 429, json: { error: "limit reached" } };
        g.used += 1;
        await save();
        try {
          const r = await fetch(address, { headers: target.headers(key), signal: AbortSignal.timeout(20000) });
          return { status: r.status, text: await r.text() };
        } catch (e) {
          return { status: 502, json: { error: "upstream" } };
        }
      }
      if (req.method === "POST" && (req.path === "/g/sync" || req.path === "/g/test")) {
        let gb = {};
        try { gb = req.body ? JSON.parse(req.body) : {}; } catch { return { status: 400, json: { error: "json" } }; }
        if (req.path === "/g/sync") return syncDevice(gb, code);
        if (typeof gb?.deviceToken !== "string" || state.devices[gb.deviceToken]?.guest !== code) return { status: 400, json: { error: "deviceToken" } };
        const lang = String(gb.lang || state.devices[gb.deviceToken].lang || "de").slice(0, 2).toLowerCase();
        const r = await sendWithPass(gb.deviceToken, { aps: { alert: { title: t(lang, "testTitle"), body: t(lang, "testBody") }, sound: "default" } }, { type: "alert" });
        return { status: r.ok ? 200 : 502, json: { ok: r.ok, status: r.status, reason: r.reason || undefined } };
      }
      return { status: 404, json: { error: "not found" } };
    }
    if (!cfg.token || !safeEqual(req.authorization || "", `Bearer ${cfg.token}`)) return { status: 401, json: { error: "unauthorized" } };

    // Device sync: one opaque document per server, merged by the apps (the server only stores it)
    // Moving to another server: the owner takes everything along (the new server only accepts it while empty).
    if (req.path === "/move/export" && req.method === "GET") return moveExport();
    if (req.path === "/move/import" && req.method === "POST") {
      // Takes over what is not here yet and never overwrites: a phone that already found the new server keeps what it
      // sent, and running the move twice changes nothing.
      let m;
      try { m = JSON.parse(req.body || ""); } catch { return { status: 400, json: { error: "json" } }; }
      // Validate the whole sync payload before touching even the invitations or devices.
      if (!m || typeof m !== "object" || Array.isArray(m)) throw new InvalidDocument();
      let incoming = null;
      if (m.sync != null) {
        const { rev = 0, data } = m.sync;
        if (!Number.isSafeInteger(rev) || rev < 0 || rev >= Number.MAX_SAFE_INTEGER || (data === null && !rev)) throw new InvalidDocument();
        incoming = { rev: rev || 1, data: data === null ? null : syncData(data) };
      }
      const s = m.state && typeof m.state === "object" ? m.state : {};
      let devices = 0, guests = 0;
      state.guests ||= {};
      // an invitation taken back here or on the old server is not brought back by a (repeated) hand-over
      state.revokedGuests ||= {};
      for (const [k, v] of Object.entries(s.revokedGuests && typeof s.revokedGuests === "object" ? s.revokedGuests : {})) {
        if (typeof k === "string" && k.length <= 80 && !Object.hasOwn(state.revokedGuests, k)) state.revokedGuests[k] = Number(v) || Date.now();
      }
      for (const k of Object.keys(state.revokedGuests)) delete state.guests[k];
      // a link taken back stays taken back at the new address, whichever phone still sends it
      state.revokedShares ||= {};
      for (const [k, v] of Object.entries(s.revokedShares && typeof s.revokedShares === "object" ? s.revokedShares : {}).slice(0, 4000)) {
        if (/^[A-Za-z0-9_-]{20,64}$/.test(k) && !Object.hasOwn(state.revokedShares, k)) state.revokedShares[k] = Number(v) || Date.now();
      }
      for (const [k, v] of Object.entries(s.guests && typeof s.guests === "object" ? s.guests : {})) {
        if (!Object.hasOwn(state.guests, k) && !Object.hasOwn(state.revokedGuests, k) && v && typeof v === "object") { state.guests[k] = v; guests++; }
      }
      // devices after the guests: a guest's phone only comes along while its invitation is valid here
      for (const [k, v] of Object.entries(s.devices && typeof s.devices === "object" ? s.devices : {})) {
        if (Object.hasOwn(state.devices, k) || !v || typeof v !== "object") continue;
        if (v.guest && (Object.hasOwn(state.revokedGuests, v.guest) || !Object.hasOwn(state.guests, v.guest))) continue;
        state.devices[k] = v; devices++;
      }
      stripRevoked();
      // and a phone of an invitation taken back that is already here goes as well
      for (const [k, d] of Object.entries(state.devices)) if (d?.guest && Object.hasOwn(state.revokedGuests, d.guest)) delete state.devices[k];
      // the connector moves with its password; every assistant signs in again at the new address
      if (!state.mcp?.hash && s.mcp && typeof s.mcp === "object") state.mcp = s.mcp;
      if (!state.setup && s.setup && typeof s.setup === "object") state.setup = s.setup;
      const cur = store ? await store.get() : null;
      const sync = !!(store && incoming && !(cur?.rev > 0));
      if (sync) await store.put(incoming);
      await save();
      return { status: 200, json: { ok: true, devices, guests, sync } };
    }
    if (req.path === "/data" && store) {
      if (req.method === "GET") {
        const doc = await store.get();
        // `cleared`: the owner took the copy off the server on purpose – other devices must not put it back by themselves
        // a copy an older build left here may still hold door codes: they go at the first read
        if (doc?.data != null) {
          const clean = syncData(doc.data);
          if (clean !== doc.data) {
            await store.put({ rev: doc.rev, data: clean });
            doc.data = clean;
          }
        }
        return { status: 200, json: { rev: doc?.rev || 0, data: doc?.data ?? null, cleared: (doc && doc.data == null && (doc.rev || 0) > 0) || undefined } };
      }
      // the owner takes the copy off the server (the phone keeps everything)
      if (req.method === "DELETE") {
        const cur = await store.get();
        await store.put({ rev: (cur?.rev || 0) + 1, data: null });
        return { status: 200, json: { ok: true } };
      }
      if (req.method === "PUT") {
        let put;
        try { put = JSON.parse(req.body || ""); } catch { return { status: 400, json: { error: "json" } }; }
        if (typeof put?.data !== "string" || !Number.isSafeInteger(put.rev) || put.rev < 0) throw new InvalidDocument();
        if (put.data.length > 4_000_000) return { status: 413, json: { error: "too large" } };
        const cur = await store.get();
        // someone else wrote in between: the app must merge again
        const cleared = !!cur && cur.data == null && (cur.rev || 0) > 0;
        if ((cur?.rev || 0) !== (put.rev || 0)) {
          return { status: 409, json: { rev: cur?.rev || 0, data: typeof cur?.data === "string" ? syncData(cur.data) : null, cleared: cleared || undefined } };
        }
        // The owner took the copy off the server. It only comes back when a device says the owner asked for that
        // (switched the sync on again) – an older build or a sync that was under way cannot put it back.
        if (cleared && put.restart !== true) return { status: 409, json: { rev: cur.rev, data: null, cleared: true } };
        const rev = (cur?.rev || 0) + 1;
        // Door codes belong on the phone only. An older build of the app still sends them along: they are taken out
        // here, so they are never stored, whatever version uploads.
        await store.put({ rev, data: syncData(put.data) });
        return { status: 200, json: { rev } };
      }
    }
    let body = {};
    try { body = req.body ? JSON.parse(req.body) : {}; } catch { return { status: 400, json: { error: "json" } }; }

    if (req.method === "POST" && (!body || typeof body !== "object" || Array.isArray(body))) return { status: 400, json: { error: "json" } };

    async function syncDevice(body, guestCode) {
      if (typeof body?.deviceToken !== "string" || !/^[0-9a-f]{32,200}$/i.test(body.deviceToken)) return { status: 400, json: { error: "deviceToken" } };
      body.deviceToken = body.deviceToken.toLowerCase();
      const known = state.devices[body.deviceToken];
      // a guest can neither take over a phone that belongs to someone else nor fill the server with phones
      if (guestCode && known && known.guest !== guestCode) return { status: 409, json: { error: "device belongs to someone else" } };
      if (!known && guestCode && Object.values(state.devices).filter((d) => d.guest === guestCode).length >= 3) {
        return { status: 429, json: { error: "too many devices" } };
      }
      if (!known && Object.keys(state.devices).length >= (cfg.maxDevices || 20)) {
        // the owner always gets in: the guest phone that was heard from longest ago makes room
        const oldest = guestCode ? null : Object.entries(state.devices).filter(([, d]) => d.guest).sort((a, b) => (a[1].seen || 0) - (b[1].seen || 0))[0];
        if (!oldest) return { status: 429, json: { error: "too many devices" } };
        delete state.devices[oldest[0]];
      }
      // Flights and trips are kept as plain facts only (short texts, numbers, yes/no): nothing a caller could use to
      // fill the server's memory. A guest's phone gets a ceiling on top – all phones share one small store.
      const flightsIn = (Array.isArray(body.flights) ? body.flights : []).slice(0, guestCode ? 10 : 50).map((f) => plain(f))
        .filter((f) => f && typeof f.id === "string" && f.id.length > 0 && f.id.length <= 64 && !Object.hasOwn(Object.prototype, f.id));
      const tripsIn = !Array.isArray(body.trips) ? null : body.trips.slice(0, 5)
        .filter((x) => x && typeof x === "object" && typeof x.token === "string")
        .map((x) => ({ token: x.token, name: String(x.name || "").slice(0, 80), end: /^\d{4}-\d\d-\d\d$/.test(x.end || "") ? x.end : undefined,
                       tz: typeof x.tz === "string" && /^[A-Za-z0-9_+\/-]{1,64}$/.test(x.tz) ? x.tz : undefined,
                       items: (Array.isArray(x.items) ? x.items : []).slice(0, 60).map((i) => plain(i, false)).filter(Boolean) }));
      if (guestCode && JSON.stringify([flightsIn, tripsIn]).length > 120_000) return { status: 413, json: { error: "too large" } };
      // in the list at once: requests arriving at the same moment must not all slip past the limits above
      const dev = (state.devices[body.deviceToken] ||= { flights: [], live: {}, last: {} });
      // a device belongs to whoever synced it last: the owner (server password) or a guest (invitation code)
      dev.guest = guestCode || undefined;
      dev.seen = Date.now();
      // Links taken back: kept on the server, taken off the phones' copies, never shown again – even when an older
      // phone that missed the change sends them once more. The owner's count for every phone. A guest's count only
      // for that guest's own phones and are kept apart, so a guest can never end or crowd out a link of the owner.
      if (Array.isArray(body.revokedShares)) {
        const wanted = body.revokedShares.slice(0, 200).filter((t) => typeof t === "string" && /^[A-Za-z0-9_-]{20,64}$/.test(t));
        const trim = (map, most, at) => {
          const all = Object.entries(map);
          if (all.length > most) for (const [k] of all.sort((a, b) => at(a[1]) - at(b[1])).slice(0, all.length - most)) delete map[k];
        };
        if (!guestCode) {
          state.revokedShares ||= {};
          for (const t of wanted) state.revokedShares[t] ||= Date.now();
          trim(state.revokedShares, 2000, (v) => Number(v) || 0);
        } else {
          state.guestRevoked ||= {};
          const mine = (t) => (dev.flights || []).some((f) => f.share === t) || (dev.trips || []).some((x) => x.token === t);
          for (const t of wanted) if (mine(t) && !Object.hasOwn(state.guestRevoked, t)) state.guestRevoked[t] = { at: Date.now(), by: guestCode };
          trim(state.guestRevoked, 300, (v) => Number(v?.at) || 0);
        }
        stripRevoked();
      }
      // A link belongs to whoever made it: a guest cannot put a link that another phone already carries on a flight
      // or trip of their own (to show something else under it, or to take it back).
      const foreign = new Set();
      if (guestCode) for (const [k, d] of Object.entries(state.devices)) {
        if (k === body.deviceToken || d.guest === guestCode) continue;
        for (const f of d.flights || []) if (f.share) foreign.add(f.share);
        for (const x of d.trips || []) foreign.add(x.token);
      }
      const linkOk = (t) => typeof t === "string" && /^[A-Za-z0-9_-]{20,64}$/.test(t) && !takenBack(t, dev) && !foreign.has(t);
      const before = new Map((dev.flights || []).map((f) => [f.id, f]));
      dev.flights = flightsIn.map((f) => (f.share !== undefined && !linkOk(f.share) ? { ...f, share: undefined } : f));
      if (tripsIn) dev.trips = tripsIn.filter((x) => linkOk(x.token));
      // … and the owner's links are the owner's, should a guest's phone have claimed one before
      if (!guestCode) {
        const linksNow = new Set([...dev.flights.map((f) => f.share), ...(dev.trips || []).map((x) => x.token)].filter(Boolean));
        if (linksNow.size) for (const d of Object.values(state.devices)) if (d.guest) {
          for (const f of d.flights || []) if (f.share && linksNow.has(f.share)) f.share = undefined;
          if (Array.isArray(d.trips)) d.trips = d.trips.filter((x) => !linksNow.has(x.token));
        }
      }
      // What the phone has learnt since its last sync goes into the server's own picture of the flight – otherwise the
      // server would go on with the times and the gate of its first look. Only what changed on the phone counts, and
      // not against an answer the server just got itself. It is taken as known, not as said: with a server set up the
      // phone posts no notification of its own, so the next check announces a new time or gate (it compares with what
      // was last said – that is noted here before the newer value goes in).
      for (const f of dev.flights) {
        const old = before.get(f.id);
        // what was said about the flight this entry stood for before does not belong on the page of another one
        if (old && otherFlight(old, f)) {
          delete dev.said?.[f.id];
          delete dev.last?.[f.id];
          continue;
        }
        // The flight turned to cancelled on the phone: to be said by the next check, unless the phone did so itself
        // (a flight that comes in cancelled the first time is no news).
        if (old && f.state === "canceled" && old.state !== "canceled" && f.told !== true) {
          dev.last ||= {};
          dev.last[f.id] ||= { statusLabel: f.statusLabel, dep: f.dep, arr: f.arr, gate: f.gate, terminal: f.terminal };
          dev.last[f.id].tellCancel = true;
        }
        // The phone told its owner itself: the server says nothing, and the history of the public page notes it at
        // this moment – also for a flight the server has not looked at yet (most cancellations come days ahead).
        // It counts when the phone says so now and did not at its last sync: a cancellation from before is not
        // noted with today's time.
        if (old && f.state === "canceled" && f.told === true && !(old.state === "canceled" && old.told === true) && !cancelNoted(dev, f.id)) {
          remember(dev, f.id, [cancelNote(f)], Date.now());
        }
        const snap = (dev.last || {})[f.id];
        if (!snap || !old) continue;
        if (f.state === "canceled" && f.told === true) snap.cancelTold = true;
        const fresh = Date.now() - (snap.faAt || 0) < 15 * MIN;
        if (!fresh && typeof f.dep === "string" && f.dep !== old.dep && !Number.isNaN(Date.parse(f.dep)) && !snap.leftGate && !snap.inAir && !snap.landed) {
          if (!snap.toldDep && snap.dep) snap.toldDep = snap.dep;
          snap.dep = f.dep;
          const planned = Date.parse(f.depPlanned || "");
          if (!Number.isNaN(planned)) snap.delay = Math.round((Date.parse(f.dep) - planned) / MIN);
        }
        if (!fresh && typeof f.arr === "string" && f.arr !== old.arr && !Number.isNaN(Date.parse(f.arr)) && !snap.landed) snap.arr = f.arr;
        for (const k of ["gate", "terminal"]) if (typeof f[k] === "string" && f[k] && (!snap[k] || (!fresh && f[k] !== old[k]))) {
          if (k === "gate" && snap.toldGate === undefined) snap.toldGate = snap.gate || "";
          snap[k] = f[k];
        }
        if (typeof f.statusLabel === "string" && f.statusLabel !== old.statusLabel) snap.statusLabel = f.statusLabel;
        // a landing the phone knows of ends the flight in the server's picture too (the aircraft is not followed any more)
        if (f.state === "arrived") { snap.landed = true; snap.inAir = false; }
      }
      // only real push addresses, and not more than the phone has flights
      const live = Object.entries(body.liveTokens && typeof body.liveTokens === "object" ? body.liveTokens : {})
        .filter(([k, v]) => k.length <= 64 && typeof v === "string" && /^[0-9a-f]{32,400}$/i.test(v)).slice(0, 60);
      dev.live = Object.fromEntries([...Object.entries(dev.live || {}), ...live].slice(-60));
      if (guestCode) {
        dev.faKey = undefined;
        dev.adbKey = undefined;
      } else {
        // A key removed on the phone (empty text) also goes from the owner's other entries that hold the same key – an
        // earlier push address of this phone would otherwise keep it in use for weeks. A device that still has the
        // key sends it again at its next sync.
        for (const [field, sent] of [["faKey", body.flightawareKey], ["adbKey", body.aerodataboxKey]]) {
          if (typeof sent !== "string") continue;
          const old = dev[field];
          dev[field] = sent || undefined;
          if (!sent && old) for (const d of Object.values(state.devices)) if (!d.guest && d[field] === old) d[field] = undefined;
        }
      }
      if (typeof body.lang === "string") dev.lang = body.lang.slice(0, 2).toLowerCase();
      if (typeof body.clock12 === "boolean") dev.h12 = body.clock12;
      // the phone's pass for the push relay (it got it from the relay as a silent push); without one, ask the relay
      // to send it – at most every ten minutes per phone
      const passOk = (x) => typeof x === "string" && /^[A-Za-z0-9_-]{20,64}$/.test(x) && !isSpent(dev, x);
      if (passOk(body.relayTicket)) dev.relayTicket = body.relayTicket;
      // passes for the phone's Live Activities, each one only for a Live Activity the phone has right now
      const liveNow = new Set(Object.values(dev.live || {}));
      dev.liveTickets = Object.fromEntries(Object.entries({ ...(dev.liveTickets || {}), ...(body.liveTickets && typeof body.liveTickets === "object" ? body.liveTickets : {}) })
        .filter(([k, v]) => liveNow.has(k) && passOk(v)));
      if (cfg.pushMode === "relay") {
        if (!dev.relayTicket) await askPass(body.deviceToken, null);
        dev.liveAsked = Object.fromEntries(Object.entries(dev.liveAsked || {}).filter(([k]) => liveNow.has(k)));
        for (const lt of liveNow) if (!dev.liveTickets[lt]) await askPass(body.deviceToken, lt);
      }
      if (!guestCode) await setConnector(body.mcp);
      // what is set up on the phone, as yes/no (for the connector's setup help) – only known flags are kept
      if (!guestCode && body.setup && typeof body.setup === "object") {
        const flags = ["flightaware", "aerodatabox", "aiKey", "calendar", "deviceSync", "name", "homeAirport", "nerdMode", "reminders", "notifyChanges"];
        const setup = { at: Date.now() };
        for (const f of flags) setup[f] = body.setup[f] === true;
        setup.mailbox = ["imap", "microsoft"].includes(body.setup.mailbox) ? body.setup.mailbox : "none";
        setup.build = String(body.setup.build || "").slice(0, 12);
        // the phone's time zone: a trip's days are read in it (the connector tells an assistant the same days the app shows)
        if (typeof body.setup.tz === "string" && /^[A-Za-z0-9_+\/-]{1,64}$/.test(body.setup.tz)) setup.tz = body.setup.tz;
        state.setup = setup;
      }
      const ids = new Set(dev.flights.map((f) => f.id));
      for (const k of Object.keys(dev.last || {})) if (!ids.has(k)) delete dev.last[k];
      for (const k of Object.keys(dev.said || {})) if (!ids.has(k)) delete dev.said[k];
      for (const k of Object.keys(dev.live || {})) if (!ids.has(k)) delete dev.live[k];
      dev.updated = new Date().toISOString();
      await save();
      // notifications that waited for a new pass go out now, as long as they are still fresh
      if (cfg.pushMode === "relay" && dev.pendingPushes?.length) {
        const waiting = dev.pendingPushes.filter((x) => Date.now() - x.at < 30 * MIN);
        dev.pendingPushes = [];
        for (const x of waiting) {
          if (!relayPass(x.token).ticket) { dev.pendingPushes.push(x); continue; }
          await sendWithPass(x.token, x.payload, x.opts).catch(() => {});
        }
        await save();
      }
      // how the phone's notifications travel: straight to Apple, or through the relay with or without its pass yet.
      // `renewRelayTicket`: the pass the phone sent was taken back – the phone forgets exactly that one (not a newer one)
      const relay = cfg.pushMode !== "relay" ? cfg.pushMode : dev.relayTicket ? "ready" : "waiting";
      const renew = typeof body.relayTicket === "string" && isSpent(dev, body.relayTicket) ? body.relayTicket : null;
      // `over`: this server knows what to do with a flight the phone reports as landed or cancelled (belt, the
      // cancellation notice) – the phone only keeps sending such flights to a server that says so
      const published = {
        flights: dev.flights.filter((f) => f.share && flightShareAlive({ f, snap: dev.last?.[f.id] || {}, dev })).map((f) => f.share),
        trips: (dev.trips || []).filter((x) => tripShareAlive(x, dev)).map((x) => ({ token: x.token, count: x.items.length })),
      };
      return { status: 200, json: { ok: true, tracking: dev.flights.length, published, relay, over: true, ...(renew ? { renewRelayTicket: renew } : {}) }, after: loop };
    }
    if (req.method === "POST" && req.path === "/sync") return syncDevice(body, null);

    // Invitations (owner only)
    if (req.path === "/guests" && req.method === "GET") {
      return { status: 200, json: { guests: Object.entries(state.guests || {}).map(([code, g]) => guestView(code, g)),
                                    fa: !!ownerKey("fa"), adb: !!ownerKey("adb") } };
    }
    if (req.path === "/guests" && req.method === "POST") {
      state.guests ||= {};
      if (Object.keys(state.guests).length >= 30) return { status: 429, json: { error: "too many guests" } };
      const code = newCode();
      state.guests[code] = { name: String(body.name || "").slice(0, 60), limit: Math.max(0, Math.min(Number.isFinite(Number(body.limit)) && body.limit !== undefined && body.limit !== null && body.limit !== "" ? Number(body.limit) : 300, 5000)),
                             used: 0, month: thisMonth() };
      await save();
      return { status: 200, json: guestView(code, state.guests[code]) };
    }
    if (req.path.startsWith("/guests/") && req.method === "POST") {
      const code = req.path.slice(8), g = guest(code);
      if (!g) return { status: 404, json: { error: "not found" } };
      if (body.remove === true) {
        delete state.guests[code];
        (state.revokedGuests ||= {})[code] = Date.now();
        // their devices are no longer watched
        for (const [token, d] of Object.entries(state.devices)) if (d.guest === code) delete state.devices[token];
        for (const [k, v] of Object.entries(state.guestRevoked || {})) if (v?.by === code) delete state.guestRevoked[k];
        await save();
        return { status: 200, json: { ok: true } };
      }
      if (typeof body.name === "string") g.name = body.name.slice(0, 60);
      if (body.limit !== undefined) g.limit = Math.max(0, Math.min(Number(body.limit) || 0, 5000));
      await save();
      return { status: 200, json: guestView(code, g) };
    }
    // Connector setting on its own, so it does not depend on push notifications being allowed on the phone
    if (req.method === "POST" && req.path === "/mcp-config") {
      if (!body || typeof body.on !== "boolean") return { status: 400, json: { error: "on" } };
      const applied = await setConnector(body);
      await save();
      return { status: 200, json: { ok: true, applied, on: connectorOn(), needsPassword: !!state.mcp?.on && !state.mcp?.hash } };
    }
    if (req.method === "POST" && req.path === "/test") {
      if (typeof body.deviceToken !== "string" || !/^[0-9a-f]{32,200}$/i.test(body.deviceToken)) return { status: 400, json: { error: "deviceToken" } };
      const lang = (typeof body.lang === "string" ? body.lang : state.devices[body.deviceToken]?.lang || "de").slice(0, 2).toLowerCase();
      const r = await sendWithPass(body.deviceToken, { aps: { alert: { title: t(lang, "testTitle"), body: t(lang, "testBody") }, sound: "default" } }, { type: "alert" });
      return { status: r.ok ? 200 : 502, json: { ok: r.ok, status: r.status, reason: r.reason || undefined } };
    }
    return { status: 404, json: { error: "not found" } };
  }

  /** The first language of the browser's list that the page has (a chosen ?lang= comes as a single code); else English. */
  const pageLang = (language) => {
    const wanted = String(language || "").split(",")
      .map((part, i) => { const [tag, ...rest] = part.trim().split(";"); const q = rest.map((x) => x.trim()).find((x) => x.startsWith("q="));
                          return { code: tag.slice(0, 2).toLowerCase(), q: q ? Number(q.slice(2)) || 0 : 1, i }; })
      .filter((x) => x.q > 0).sort((a, b) => b.q - a.q || a.i - b.i);
    return (wanted.find((x) => PAGE[x.code]) || { code: "en" }).code;
  };
  // the row of languages at the foot of the public pages; the choice stays in the link (?lang=)
  const LANG_NAMES = { de: "Deutsch", en: "English", fr: "Français", it: "Italiano", es: "Español" };
  const langBar = (lang) => `<p class="langs">${Object.entries(LANG_NAMES).map(([c, n]) =>
    c === lang ? `<b>${n}</b>` : `<a href="?lang=${c}" hreflang="${c}" lang="${c}">${n}</a>`).join(" · ")}</p>`;
  const chosenLang = (req) => { const c = new URLSearchParams(String(req.query || "").replace(/^\?/, "")).get("lang"); return c && PAGE[c] ? c : null; };
  const pageText = (lang) => (k, ...a) => (PAGE[lang][k] || k).replace(/\{(\d)\}/g, (_, i) => String(a[Number(i)] ?? ""));

  // Every public link has an end: a flight's a day after its landing (or, without a landing time, a day after its
  // departure plus a day), a trip's a day after its last day. Without any date to go by, the link shows nothing.
  // A link the owner took back shows nothing either, whichever phone still sends it.
  const revoked = (token) => !!(state.revokedShares && Object.hasOwn(state.revokedShares, token));
  /** Taken back for this phone: by the owner (that counts everywhere), or by the guest the phone belongs to. */
  const takenBack = (token, d) => revoked(token) ||
    !!(d && d.guest && state.guestRevoked && Object.hasOwn(state.guestRevoked, token) && state.guestRevoked[token]?.by === d.guest);
  function stripRevoked() {
    for (const d of Object.values(state.devices)) {
      for (const f of d.flights || []) if (f.share && takenBack(f.share, d)) f.share = undefined;
      if (Array.isArray(d.trips)) d.trips = d.trips.filter((x) => !takenBack(x.token, d));
    }
  }
  /** What a phone sends is kept as plain facts: short texts, numbers, yes/no – and one level of the same below
   *  (the live position). Everything else is left out. */
  function plain(o, deep = true) {
    if (!o || typeof o !== "object" || Array.isArray(o)) return null;
    const out = {};
    for (const [k, v] of Object.entries(o).slice(0, 48)) {
      if (k.length > 32 || k === "__proto__") continue;
      if (typeof v === "string") out[k] = v.slice(0, 200);
      else if (typeof v === "number") { if (Number.isFinite(v)) out[k] = v; }
      else if (typeof v === "boolean") out[k] = v;
      else if (deep && v && typeof v === "object") { const below = plain(v, false); if (below) out[k] = below; }
    }
    return out;
  }
  /** The phone whose copy of a shared flight or trip is shown: the owner's before a guest's, and of those the one
   *  heard from last – a second device left at home or the entry of the previous phone must not win. */
  function holder(find) {
    let best = null;
    for (const dev of Object.values(state.devices)) {
      const hit = find(dev);
      if (!hit) continue;
      const rank = (dev.guest ? 0 : 1e15) + (Date.parse(dev.updated || "") || 0);
      if (!best || rank >= best.rank) best = { dev, hit, rank };
    }
    return best;
  }
  /** The histories of a flight on every phone of the party whose copy is shown (see `holder`, `saidSoFar`).
   *  `idOn`: the flight's id on a phone that has it under the link in question. */
  function historiesOf(shown, idOn) {
    const lists = [];
    for (const dev of Object.values(state.devices)) {
      if ((dev.guest || "") !== (shown.guest || "")) continue;
      const id = idOn(dev);
      if (typeof id === "string") lists.push((dev.said || {})[id]);
    }
    return lists;
  }
  function flightShareAlive({ f, snap, dev }) {
    if (takenBack(f.share, dev)) return false;
    let end = Date.parse(snap.on || snap.arr || f.arr || f.arrPlanned || "");
    if (Number.isNaN(end)) end = Date.parse(f.dep || f.depPlanned || "") + DAY_AFTER;
    return !Number.isNaN(end) && Date.now() <= end + DAY_AFTER;
  }
  function tripShareAlive(trip, dev) {
    if (takenBack(trip.token, dev)) return false;
    const ends = (trip.items || []).map((i) => (i && i.kind === "flight" ? Date.parse(i.arr || i.dep || "") : i && i.end ? Date.parse(i.end + "T23:59:59Z") : NaN))
      .concat(trip.end ? [Date.parse(trip.end + "T23:59:59Z")] : []).filter((t) => !Number.isNaN(t));
    return ends.length > 0 && Date.now() <= Math.max(...ends) + DAY_AFTER;
  }
  /** A public link that still shows something (used by a server that has moved, before it sends anyone on) */
  function shareAlive(token) {
    for (const d of Object.values(state.devices)) {
      const f = (d.flights || []).find((x) => x.share === token);
      if (f && flightShareAlive({ f, snap: (d.last || {})[f.id] || {}, dev: d })) return true;
      const t = (d.trips || []).find((x) => x.token === token);
      if (t && tripShareAlive(t, d)) return true;
    }
    return false;
  }

  /** `preset` = a flight reached through a trip link ({ f, snap, dev, back }) instead of its own share id. */
  function statusPage(id, language, preset) {
    const lang = pageLang(language);
    const P = pageText(lang);
    let found = preset || null;
    if (!found && /^[A-Za-z0-9_-]{20,64}$/.test(id || "")) {
      const h = holder((d) => (d.flights || []).find((x) => x.share === id));
      if (h) found = { f: h.hit, snap: (h.dev.last || {})[h.hit.id] || {}, dev: h.dev,
                       said: historiesOf(h.dev, (d) => (d.flights || []).find((x) => x.share === id)?.id) };
    }
    // A link is for following a flight, not for good: a day after the landing it shows nothing any more.
    if (found && !preset && !flightShareAlive(found)) found = null;
    const page = (body, refresh) => ({
      status: found ? 200 : 404,
      html: `<!doctype html><html lang="${lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">` +
        `<meta name="robots" content="noindex,nofollow">${refresh ? '<meta http-equiv="refresh" content="60">' : ""}<title>${esc(P("title"))}</title>` +
        `<style>:root{color-scheme:light dark}body{margin:0;font:16px/1.4 -apple-system,system-ui,sans-serif;background:#0b1220;color:#f2f4f8}` +
        `main{max-width:460px;margin:0 auto;padding:24px 16px}.card{background:#172033;border-radius:18px;padding:20px;margin-bottom:14px}` +
        `.top{display:flex;justify-content:space-between;align-items:center;font-weight:600}.status{color:#7fb0ff}.late{color:#ffb454}.bad{color:#ff6b6b}` +
        `.time.ok{color:#f2f4f8}.ev{display:flex;gap:14px;margin-top:14px}.ev .at{flex:none;min-width:48px;color:#93a0b8;font-size:13px;font-variant-numeric:tabular-nums;padding-top:2px}.ev b{font-weight:600}.was{font-size:14px;font-weight:500;color:#93a0b8;text-decoration:line-through}.lbl{margin-top:10px}` +
        `.route{display:flex;justify-content:space-between;align-items:flex-end;margin-top:14px}.code{font-size:34px;font-weight:800;line-height:1}` +
        `.time{font-size:22px;font-weight:700;font-variant-numeric:tabular-nums}.muted{color:#93a0b8;font-size:13px}.right{text-align:right}` +
        `.grid{display:grid;grid-template-columns:repeat(3,1fr);gap:10px}.tile{background:#172033;border-radius:14px;padding:12px}` +
        `.tile b{display:block;font-size:19px;white-space:nowrap}.tile .muted{font-size:12px}#map{height:260px;border-radius:18px;margin-bottom:8px;background:#172033}` +
        `.mapbtn{width:100%;font:600 15px -apple-system,system-ui,sans-serif;color:#cfe0ff;background:#ffffff0d;border:1px solid #ffffff1a;border-radius:16px;padding:14px;cursor:pointer;margin-bottom:6px}#mapnote{font-size:12px}.plane{font-size:26px;line-height:26px;text-align:center;color:#ffb454;text-shadow:0 0 3px #000}.apt{font:700 12px system-ui;color:#fff;text-shadow:0 0 3px #000}a{color:#7fb0ff;text-decoration:none}.it{display:flex;gap:12px;align-items:center;background:#172033;border-radius:14px;padding:12px 14px;margin-bottom:8px}.it b{display:block}.it .grow{flex:1;min-width:0}.it.past{opacity:.55}.now{font-size:20px;font-weight:700;margin:4px 0 0}h1{font-size:24px;margin:0 0 14px}.langs{font-size:13px;color:#93a0b8;margin-top:18px}.langs b{color:#f2f4f8;font-weight:600}</style></head><body><main>${body}<p class="muted">${esc(P("by"))}</p>${langBar(lang)}</main></body></html>`,
    });
    if (!found) return page(`<div class="card">${esc(P("ended"))}</div>`, false);
    const { f, snap, dev } = found;
    // Times: whoever looked last knows best – the app (at its last sync) or this server's own query
    const appNewer = Date.parse(dev.updated || 0) > (snap.faAt || 0);
    const dep = (appNewer ? f.dep : snap.dep) || snap.dep || f.dep;
    const arr = (snap.inAir && snap.arr) || (appNewer ? f.arr : snap.arr) || snap.arr || f.arr;
    // on the ground before leaving the gate? (server's view, or the app's status if that is newer)
    const moving = snap.leftGate || snap.inAir || snap.landed || ["taxiing", "departed", "enRoute", "approaching", "arrived"].includes(f.state);
    // statusKey = set by this server (translated here); otherwise the label the app sent
    // (viewer's language): the server's own status, else the app's status code, else the app's label
    const APP_STATE = { scheduled: "scheduled", unknown: "scheduled", delayed: "delayed", checkIn: "scheduled", boarding: "boardingNow", gateClosed: "gateClosed", taxiing: "leftGate",
                        departed: "inAir", enRoute: "inAir", approaching: "inAir", arrived: "landed", canceled: "cancelled", diverted: "diverted" };
    const order = ["scheduled", "delayed", "boarding", "boardingNow", "gateClosed", "leftGate", "inAir", "landed", "atGate"];
    const appKey = Object.hasOwn(APP_STATE, f.state) ? APP_STATE[f.state] : undefined;
    // take the further-along of the two views (the app may already know about the takeoff, or the server about the landing)
    let key = snap.statusKey || appKey;
    if (snap.statusKey && appKey && order.indexOf(appKey) > order.indexOf(snap.statusKey) && order.includes(snap.statusKey)) key = appKey;
    const status = key ? t(lang, key) : (snap.statusLabel || f.statusLabel || t(lang, "scheduled"));
    const mins = (a, b) => (a && b ? Math.round((Date.parse(a) - Date.parse(b)) / 60000) : 0);
    // delay against the originally planned time (the app sends it); fall back to what FlightAware reported
    const delay = Math.max(0, f.depPlanned ? mins(dep, f.depPlanned) : (snap.delay || 0));
    const arrDelay = f.arrPlanned ? mins(arr, f.arrPlanned) : 0;
    // … but never instead of "cancelled" or "diverted"
    const late = delay >= 5 && !moving && key !== "cancelled" && key !== "diverted";
    const cls = (m) => (m >= 15 ? "bad" : m >= 5 ? "late" : "ok");
    const planned = (iso, tz, m) => (iso && Math.abs(m) >= 5 ? `<span class="was">${esc(fmtTime(iso, tz, lang))}</span> ` : "");
    const gate = snap.landed || snap.inAir ? snap.arrGate : (snap.gate || f.gate);
    const terminal = snap.landed || snap.inAir ? (snap.arrTerminal || null) : (snap.terminal || f.terminal);
    // Live position: the newer of this server's own fix and the one the app sent with its last sync
    const onRoute = (p) => p && typeof p.lat === "number" && typeof p.lon === "number" && (Math.abs(p.lat) > 0.05 || Math.abs(p.lon) > 0.05) &&
      (f.fromLat == null || f.toLat == null ||
       distKm({ lat: f.fromLat, lon: f.fromLon }, p) + distKm(p, { lat: f.toLat, lon: f.toLon }) < distKm({ lat: f.fromLat, lon: f.fromLon }, { lat: f.toLat, lon: f.toLon }) * 1.6 + 400);
    // a time of its own that makes sense (not one from the future)
    const timed = (p) => p && typeof p.t === "number" && p.t <= Date.now() + 5 * MIN && Date.now() - p.t < 20 * MIN;
    const bestPos = [snap.pos, f.pos].filter((p) => onRoute(p) && !p.ground && timed(p)).sort((a, b) => b.t - a.t)[0] || null;
    // Map: route, and the plane at its live position (ADS-B) or estimated along the route while in the air
    let map = "", mapNote = "";
    if (f.fromLat != null && f.toLat != null) {
      const nowMs = Date.now(), depMs = Date.parse(dep), arrMs = Date.parse(arr);
      const livePos = bestPos;
      const airborne = snap.inAir || ["departed", "enRoute", "approaching"].includes(f.state);
      const frac = snap.landed ? 1 : airborne && arrMs > depMs ? Math.min(1, Math.max(0, (nowMs - depMs) / (arrMs - depMs))) : 0;
      const data = { from: [f.fromLat, f.fromLon], to: [f.toLat, f.toLon], pos: livePos ? [livePos.lat, livePos.lon] : null,
                     track: livePos?.track ?? null, frac, fromCode: f.from, toCode: f.to };
      if (livePos) mapNote = P("live", fmtTime(new Date(livePos.t).toISOString(), f.depTz, lang));
      else if (airborne && !snap.landed) mapNote = P("est");
      // the map comes from other hosts (map library and tiles): only when the visitor asks for it. The choice is
      // remembered for this one link in this tab, so the page that refreshes every minute keeps showing it.
      map = `<div id="map" hidden></div>${mapNote ? `<p class="muted">${esc(mapNote)}</p>` : ""}` +
        `<button id="mapbtn" class="mapbtn" type="button">🗺 ${esc(P("tripMap"))}</button><p class="muted" id="mapnote">${esc(P("tripMapNote"))}</p>` +
        `<script>(function(){var b=document.getElementById("mapbtn");function go(){b.disabled=true;try{sessionStorage.setItem("awmap:"+location.pathname,"1")}catch(e){}` +
        `var c=document.createElement("link");c.rel="stylesheet";c.href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css";c.integrity="sha384-sHL9NAb7lN7rfvG5lfHpm643Xkcjzp4jFvuavGOndn6pjVqS6ny56CAt3nsEVT4H";c.crossOrigin="anonymous";document.head.appendChild(c);` +
        `var j=document.createElement("script");j.src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js";j.integrity="sha384-cxOPjt7s7Iz04uaHJceBmS+qpjv2JkIHNVcuOrM+YHwZOmJGBXI00mdUXEq65HTH";j.crossOrigin="anonymous";` +
        `j.onload=function(){b.remove();document.getElementById("mapnote").remove();document.getElementById("map").hidden=false;var D=${JSON.stringify(data).replace(/</g, "\\u003c")};(${MAP_JS})(D);};` +
        `j.onerror=function(){b.disabled=false;};document.head.appendChild(j);}b.onclick=go;try{if(sessionStorage.getItem("awmap:"+location.pathname)==="1")go()}catch(e){}})();</script>`;
    }
    // Flight data while airborne (from the live position)
    let flightTiles = "";
    // altitude / speed may come without usable coordinates (then the place on the map is the estimate)
    const tele = [snap.pos, f.pos].filter((p) => p && !p.ground && timed(p) && (typeof p.altFt === "number" || typeof p.kt === "number")).sort((a, b) => b.t - a.t)[0] || null;
    const lp = snap.landed ? null : (bestPos || tele);
    if (lp) {
      const num = (n) => Math.round(n).toLocaleString(LOCALES[lang] || "de-CH");
      const ft = (label, value, sub) => `<div class="tile"><span class="muted">${esc(label)}</span><b>${esc(value)}</b>${sub ? `<span class="muted">${esc(sub)}</span>` : ""}</div>`;
      if (typeof lp.altFt === "number") {
        const trend = lp.fpm > 300 ? P("climb") : lp.fpm < -300 ? P("desc") : "";
        flightTiles += ft(P("alt"), `${num(lp.altFt * 0.3048)} m`, `${num(lp.altFt)} ft${trend ? " · " + trend : ""}`);
      }
      if (typeof lp.kt === "number") flightTiles += ft(P("spd"), `${num(lp.kt * 1.852)} km/h`, `${num(lp.kt)} kt`);
      if (f.toLat != null && (typeof lp.lat === "number" || f.fromLat != null)) {
        const depMs2 = Date.parse(dep), arrMs2 = Date.parse(arr);
        const done = arrMs2 > depMs2 ? Math.min(1, Math.max(0, (Date.now() - depMs2) / (arrMs2 - depMs2))) : 0;
        const km = typeof lp.lat === "number" ? distKm(lp, { lat: f.toLat, lon: f.toLon })
          : distKm({ lat: f.fromLat, lon: f.fromLon }, { lat: f.toLat, lon: f.toLon }) * (1 - done);
        const mins = Math.max(0, Math.round((Date.parse(arr) - Date.now()) / MIN));
        flightTiles += ft(P("left"), `${num(km)} km`, mins > 0 ? (mins >= 60 ? `${Math.floor(mins / 60)} h ${mins % 60} min` : `${mins} min`) : "");
      }
    }
    const tile = (label, value) => (value ? `<div class="tile"><span class="muted">${esc(label)}</span><b>${esc(value)}</b></div>` : "");
    const tiles = tile(P("terminal"), terminal) + tile(P("gate"), gate) + tile(P("belt"), snap.landed || snap.inAir ? snap.belt : null);
    const updated = fmtTime(new Date(snap.faAt || Date.parse(dev_updated(f)) || Date.now()).toISOString(), f.depTz, lang);
    // What has been said about this flight so far, the newest first: the notifications the traveller got, in the
    // reader's language. Each carries the time at the airport it is about and that airport's code (a landing in
    // another time zone would otherwise seem to lie before the take-off), and the day when that was not today.
    const dayAt = (ms, tz) => { try { return new Date(ms).toLocaleDateString("en-CA", { timeZone: tz }); } catch { return ""; } };
    const events = saidSoFar(found.said || [(dev.said || {})[f.id]]).reverse()
      .map((x) => {
        const title = words(x.t, lang);
        if (!title) return "";          // (a text this server does not know)
        const there = ["landedTitle", "beltTitle"].includes(x.t[0]);
        const tz = (there ? f.arrTz : f.depTz) || "UTC", code = there ? f.to : f.from;
        const at = new Date(x.at).toISOString();
        const day = dayAt(x.at, tz) === dayAt(Date.now(), tz) ? "" : `${esc(fmtDate(at, tz, lang))}<br>`;
        const text = words(x.b, lang);
        return `<div class="ev"><span class="at">${day}${esc(fmtTime(at, tz, lang))}${code ? `<br>${esc(code)}` : ""}</span>` +
          `<span><b>${esc(title)}</b>${text ? `<br><span class="muted">${esc(text)}</span>` : ""}</span></div>`;
      }).join("");
    const history = events ? `<div class="card"><div class="top"><span>${esc(P("history"))}</span></div>${events}</div>` : "";
    const body =
      // a delayed flight shows the delay instead of a contradicting "on time"
      `<div class="card"><div class="top"><span>${esc(shown(f.number))}</span><span class="${late ? cls(delay) : "status"}">` +
      `${late ? esc(P("delay", delay)) : esc(status)}</span></div>` +
      `<div class="route"><div><div class="code">${esc(f.from)}</div><div class="muted">${esc(f.fromCity || "")}</div>` +
      `<div class="muted lbl">${esc(P("dep"))}</div><div class="time ${cls(delay)}">${planned(f.depPlanned, f.depTz, delay)}${esc(fmtTime(dep, f.depTz, lang))}</div></div>` +
      `<div class="right"><div class="code">${esc(f.to)}</div><div class="muted">${esc(f.toCity || "")}</div>` +
      `<div class="muted lbl">${esc(P("arr"))}</div><div class="time ${cls(arrDelay)}">${planned(f.arrPlanned, f.arrTz, arrDelay)}${esc(fmtTime(arr, f.arrTz, lang))}</div></div></div>` +
      `<p class="muted">${esc(P("local"))} · ${esc(P("updated", updated))}</p></div>` +
      map + (flightTiles ? `<div class="grid">${flightTiles}</div><p></p>` : "") + (tiles ? `<div class="grid">${tiles}</div><p></p>` : "") + history + `<p class="muted">${esc(P("reload"))}</p>`;
    return page((found.back || "") + body, true);
  }

  function fmtDate(iso, tz, lang) {
    try { return new Date(iso).toLocaleDateString(LOCALES[lang] || "de-CH", { weekday: "short", day: "numeric", month: "short", timeZone: tz || "Europe/Zurich" }); }
    catch { return String(iso).slice(0, 10); }
  }

  /** Everything of one trip in the order it happens; flights the server is watching link to their live page. */
  function tripPage(token, flightId, language, chosen) {
    const lang = pageLang(language);
    const P = pageText(lang);
    let dev = null, trip = null;
    if (/^[A-Za-z0-9_-]{20,64}$/.test(token || "")) {
      const h = holder((d) => (d.trips || []).find((y) => y.token === token));
      if (h) { dev = h.dev; trip = h.hit; }
    }
    // … and a trip's link a day after its last flight has landed or its last stay has ended
    if (trip && !tripShareAlive(trip, dev)) trip = null;
    if (!trip) return statusPage("", language);
    const watched = (id) => (dev.flights || []).find((f) => f.id === id);
    const snapOf = (id) => (dev.last || {})[id] || {};
    const flights = trip.items.filter((i) => i && i.kind === "flight");
    if (flightId) {
      const f = flights.some((i) => i.id === flightId) ? watched(flightId) : null;
      if (!f) return statusPage("", language);
      const said = historiesOf(dev, (d) => ((d.trips || []).some((y) => y.token === token) && (d.flights || []).some((x) => x.id === f.id) ? f.id : null));
      return statusPage(null, language, { f, snap: snapOf(f.id), dev, said, back: `<p><a href="/t/${esc(token)}${chosen ? "?lang=" + chosen : ""}">‹ ${esc(trip.name)}</a></p>` });
    }
    const now = Date.now();
    // times: the server's own view of a watched flight is newer than what the app sent with the trip
    // … but whoever looked last knows best – the app (at its last sync) or this server's own query, as on the flight's page
    const timesOf = (i) => {
      const f = watched(i.id), s = snapOf(i.id);
      const appNewer = Date.parse(dev.updated || 0) > (s.faAt || 0);
      const cancelled = s.statusKey === "cancelled" || i.state === "canceled";
      return { dep: (appNewer ? f?.dep || i.dep : s.dep) || s.dep || f?.dep || i.dep,
               arr: (s.inAir && s.arr) || (appNewer ? f?.arr || i.arr : s.arr) || s.arr || f?.arr || i.arr,
               cancelled, landed: !cancelled && (!!s.landed || i.state === "arrived"), inAir: !cancelled && !!s.inAir && !s.landed, key: s.statusKey };
    };
    // a day written as a day, and one the calendar has
    const isDay = (d) => /^\d{4}-\d\d-\d\d$/.test(d || "") && !Number.isNaN(Date.parse(d + "T00:00:00Z"));
    const num = (v) => (typeof v === "number" && Number.isFinite(v) && Math.abs(v) <= 360 ? v : null);
    const coord = (lat, lon) => (num(lat) != null && num(lon) != null && Math.abs(lat) <= 90 ? [lat, lon] : null);
    const validTz = (tz) => { try { new Intl.DateTimeFormat("en", { timeZone: tz }); return tz; } catch { return "UTC"; } };
    const dayOf = (iso, tz) => { try { return new Date(iso).toLocaleDateString("en-CA", { timeZone: validTz(tz) }); } catch { return String(iso).slice(0, 10); } };
    // a cancelled flight is neither flown nor landed: the traveller is still where they were
    const flying = flights.find((i) => { const x = timesOf(i); return !x.cancelled && !x.landed && (x.inAir || (now >= Date.parse(x.dep) && now < Date.parse(x.arr))); });
    const lastLanded = [...flights].reverse().find((i) => { const x = timesOf(i); return !x.cancelled && (x.landed || Date.parse(x.arr) < now); });
    // "today" where the traveller is: at the last landing, else at the first departure; a trip without flights goes
    // by the time zone of the phone
    const hereTz = validTz((flying && flying.depTz) || (lastLanded && lastLanded.arrTz) || (flights[0] && flights[0].depTz) || trip.tz || "UTC");
    const today = dayOf(new Date(now).toISOString(), hereTz);
    // On the day of a move two stays hold: the one that ends today and the one that begins. Which one counts goes by
    // the time, not by the day – the old one until today's flight has left (without a flight: until noon), then the
    // new one. Taken by the day alone, the page stayed in the old place until midnight.
    const staysToday = trip.items.filter((i) => i && i.kind === "stay" && (!i.type || i.type === "hotel") && i.start <= today && today <= i.end);
    let stay = staysToday[0];
    if (staysToday.length > 1) {
      const todays = flights.filter((i) => !timesOf(i).cancelled && dayOf(timesOf(i).dep, i.depTz) === today);
      const left = todays.some((i) => { const x = timesOf(i); return x.landed || x.inAir || Date.parse(x.dep) <= now; });
      const hour = Number(new Intl.DateTimeFormat("en-GB", { timeZone: hereTz, hour: "2-digit", hourCycle: "h23" }).format(new Date(now)));
      const moved = todays.length ? left : hour >= 12;
      stay = moved ? staysToday.find((i) => i.start === today) || staysToday[staysToday.length - 1]
                   : staysToday.find((i) => i.end === today && i.start < today) || staysToday[0];
    }
    const next = flights.find((i) => !timesOf(i).cancelled && Date.parse(timesOf(i).dep) > now);
    // the trip's span
    const days = trip.items.flatMap((i) => (!i ? [] : i.kind === "flight" ? [dayOf(i.dep, i.depTz), dayOf(i.arr, i.arrTz)] : [i.start, i.end]))
      .concat(trip.end ? [trip.end] : []).filter(isDay).sort();
    const first = days[0] || today, last = days[days.length - 1] || today;
    const dn = (d) => Date.parse(d + "T00:00:00Z") / 864e5;
    const total = Math.max(1, dn(last) - dn(first) + 1), dayNo = dn(today) - dn(first) + 1;
    const day = (d) => fmtDate(d + "T12:00:00Z", "UTC", lang);
    let nowLine = flying ? P("tripFlying", shown(flying.number), flying.toCity || flying.to)
      : stay ? P("tripAt", stay.city || stay.name)
      : next ? P("tripNext", shown(next.number), fmtDate(timesOf(next).dep, next.depTz, lang))
      // nothing going on right now, but the trip's days are not over (between two stays, or its flight was cancelled)
      : dayNo <= total ? (lastLanded ? P("tripAt", lastLanded.toCity || lastLanded.to) : P("tripOn"))
      : P("tripOver");
    let progress = "";
    if (dayNo < 1) nowLine = dayNo === 0 ? P("tripTomorrow") : P("tripSoon", 1 - dayNo);
    else if (dayNo <= total) progress = `<div class="bar"><i style="width:${Math.round((dayNo / total) * 100)}%"></i></div><div class="muted">${esc(P("tripDay", dayNo, total))}</div>`;
    const dur = (m) => (m >= 60 ? (m % 60 ? P("tripH", Math.floor(m / 60), m % 60) : `${Math.floor(m / 60)} h`) : P("tripM", m));
    // numbers at a glance
    let km = 0;
    const legs = [];
    for (const i of flights) {
      const a = coord(i.fromLat, i.fromLon), b = coord(i.toLat, i.toLon);
      const x = timesOf(i), d0 = Date.parse(x.dep), d1 = Date.parse(x.arr);
      if (!a || !b || x.cancelled) continue;
      km += distKm({ lat: a[0], lon: a[1] }, { lat: b[0], lon: b[1] });
      legs.push({ a, b, ac: i.from, bc: i.to, done: x.landed || d1 < now, frac: i === flying && d1 > d0 ? Math.min(.98, Math.max(.02, (now - d0) / (d1 - d0))) : 0 });
    }
    const stays = trip.items.filter((i) => i && i.kind === "stay" && (!i.type || i.type === "hotel"));
    const nights = stays.reduce((n, i) => n + Math.max(0, dn(i.end) - dn(i.start)), 0);
    const places = new Set([...stays.map((i) => i.city || i.name), ...flights.map((i) => i.toCity || i.to)].filter(Boolean)).size;
    const stat = (n, l) => `<div class="stat"><b>${esc(String(n))}</b><span>${esc(l)}</span></div>`;
    const stats = `<div class="stats">${stat(flights.length, P("tripFlights"))}${km ? stat(Math.round(km).toLocaleString(LOCALES[lang] || "de-CH"), P("tripKm")) : ""}` +
      `${nights ? stat(nights, P("tripNights")) : ""}${places ? stat(places, P("tripPlaces")) : ""}</div>`;
    const here = flying ? null : lastLanded ? coord(lastLanded.toLat, lastLanded.toLon) : null;
    // the airports of the trip without home (where the first flight leaves and the last one lands)
    const homeCodes = flights.length > 1 ? new Set([flights[0].from, flights[flights.length - 1].to]) : new Set();
    const focus = [];
    for (const g of legs) { if (!homeCodes.has(g.ac)) focus.push(g.a); if (!homeCodes.has(g.bc)) focus.push(g.b); }
    const mapData = { legs, here, focus };
    // the map comes from other hosts (map library and tiles): only when the visitor asks for it
    const map = legs.length ? `<div id="tmap" hidden></div><button id="mapbtn" class="mapbtn" type="button">🗺 ${esc(P("tripMap"))}</button>` +
      `<p class="muted" id="mapnote">${esc(P("tripMapNote"))}</p>` +
      `<script>(function(){var b=document.getElementById("mapbtn");function go(){b.disabled=true;try{sessionStorage.setItem("awmap:"+location.pathname,"1")}catch(e){}` +
      `var c=document.createElement("link");c.rel="stylesheet";c.href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css";c.integrity="sha384-sHL9NAb7lN7rfvG5lfHpm643Xkcjzp4jFvuavGOndn6pjVqS6ny56CAt3nsEVT4H";c.crossOrigin="anonymous";document.head.appendChild(c);` +
      `var j=document.createElement("script");j.src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js";j.integrity="sha384-cxOPjt7s7Iz04uaHJceBmS+qpjv2JkIHNVcuOrM+YHwZOmJGBXI00mdUXEq65HTH";j.crossOrigin="anonymous";` +
      `j.onload=function(){b.remove();document.getElementById("mapnote").remove();var m=document.getElementById("tmap");m.hidden=false;(${TRIP_MAP_JS})(${JSON.stringify(mapData).replace(/</g, "\\u003c")});};` +
      `j.onerror=function(){b.disabled=false;};document.head.appendChild(j);}b.onclick=go;try{if(sessionStorage.getItem("awmap:"+location.pathname)==="1")go()}catch(e){}})();</script>` : "";
    // the timeline, day by day
    const card = (i) => {
      if (i.kind === "stay") {
        const hotel = !i.type || i.type === "hotel";
        const n = hotel ? Math.max(0, dn(i.end) - dn(i.start)) : 0, isHere = hotel && i === stay && !flying;
        const icon = { car: "🚗", train: "🚆", bus: "🚌", ferry: "⛴", activity: "🎟", other: "📌" }[i.type] || "🛏";
        return `<div class="ev${i.end < today ? " past" : ""}${isHere ? " here" : ""}"><div class="dot">${icon}</div><div class="box">` +
          `${isHere ? `<span class="pill live">● ${esc(P("tripHere"))}</span>` : ""}<b>${esc(i.name)}</b>` +
          `<span class="muted">${esc([i.city, i.start === i.end ? day(i.start) : `${day(i.start)} – ${day(i.end)}`, n ? (n === 1 ? P("tripNight1") : P("tripNightsN", n)) : ""].filter(Boolean).join(" · "))}</span></div></div>`;
      }
      const x = timesOf(i), d0 = Date.parse(x.dep), d1 = Date.parse(x.arr);
      const status = x.cancelled ? t(lang, "cancelled") : x.landed ? t(lang, "landed") : i === flying ? t(lang, "inAir") : x.key ? t(lang, x.key) : "";
      const soon = !x.cancelled && !x.landed && i !== flying && d0 > now && d0 - now < 36 * 3600e3 ? P("tripIn", dur(Math.round((d0 - now) / 6e4))) : "";
      const link = watched(i.id) && !x.landed && !x.cancelled ? `<a class="btn" href="/t/${esc(token)}/${esc(i.id)}${chosen ? "?lang=" + chosen : ""}">${esc(P("tripLive"))} ›</a>` : "";
      const mins = d1 > d0 ? Math.round((d1 - d0) / 6e4) : 0;
      return `<div class="ev${x.landed || x.cancelled ? " past" : ""}${i === flying ? " here" : ""}"><div class="dot">✈</div><div class="box">` +
        `<div class="row"><span class="fn">${esc(shown(i.number))}</span>${status || soon ? `<span class="pill${i === flying ? " live" : ""}">${esc(status || soon)}</span>` : ""}</div>` +
        `<div class="leg"><div><div class="code">${esc(i.from)}</div><div class="muted">${esc(i.fromCity || "")}</div><div class="tm">${esc(fmtTime(x.dep, i.depTz, lang))}</div></div>` +
        `<div class="mid"><span>${esc(mins ? dur(mins) : "")}</span><i></i></div>` +
        `<div class="right"><div class="code">${esc(i.to)}</div><div class="muted">${esc(i.toCity || "")}</div><div class="tm">${esc(fmtTime(x.arr, i.arrTz, lang))}</div></div></div>${link}</div></div>`;
    };
    const byDay = new Map();
    for (const i of trip.items) {
      if (!i || (i.kind !== "stay" && i.kind !== "flight")) continue;
      const d = i.kind === "stay" ? i.start : dayOf(i.dep, i.depTz);
      if (!isDay(d)) continue;
      if (!byDay.has(d)) byDay.set(d, []);
      byDay.get(d).push(i);
    }
    const sorted = [...byDay.keys()].sort();
    const block = ([d, items]) => `<div class="day${d === today ? " today" : ""}"><h3>${esc(day(d))}${d === today ? ` <span class="pill live">${esc(P("tripToday"))}</span>` : ""}</h3>` +
      items.map(card).join("") + `</div>`;
    // What is over folds away – piece by piece, not day by day: the day the current stay began stays open for the
    // stay, but the flight that landed that day is over and goes with the rest. Still shown from earlier days: the
    // current stay, a flight still on its way (an overnight flight left "yesterday"), a booking that still runs.
    const over = (i) => {
      if (i.kind === "flight") { const x = timesOf(i); return i !== flying && (x.landed || Date.parse(x.arr) < now || (x.cancelled && Date.parse(x.dep) < now)); }
      const hotel = !i.type || i.type === "hotel";
      return i !== stay && (i.end < today || (hotel && !!stay && i.end <= today && i.start < today));
    };
    const folded = [], open = [];
    for (const d of sorted) {
      const items = byDay.get(d);
      if (d >= today) { open.push([d, items]); continue; }
      const old = items.filter(over), live = items.filter((i) => !over(i));
      if (old.length) folded.push([d, old]);
      if (live.length) open.push([d, live]);
    }
    // the folded part as calendar days: from the first day up to the last one folded, or the day before what is shown
    const short = (d) => new Date(d + "T12:00:00Z").toLocaleDateString(LOCALES[lang] || "de-CH", { day: "numeric", month: "short", timeZone: "UTC" });
    const dayBefore = (d) => new Date(Date.parse(d + "T12:00:00Z") - 864e5).toISOString().slice(0, 10);
    const pastFrom = folded.length ? folded[0][0] : null, lastFolded = folded.length ? folded[folded.length - 1][0] : null;
    const pastTo = folded.length ? (open.length ? [dayBefore(open[0][0]), lastFolded].sort()[1] : lastFolded) : null;
    const timeline = (folded.length ? `<details class="pastdays"><summary>${esc(pastTo === pastFrom ? P("tripPast1", short(pastFrom)) : P("tripPast", short(pastFrom), short(pastTo)))}</summary>${folded.map(block).join("")}</details>` : "") +
      open.map(block).join("");
    const body = `<header class="hero"><div class="eyebrow">${esc(P("tripTitle"))} · ${esc(day(first))} – ${esc(day(last))}</div>` +
      `<h1>${esc(trip.name)}</h1><div class="nowline">${flying ? "✈" : `<span class="beat"></span>`} ${esc(nowLine)}</div>${progress}</header>` +
      stats + map + `<div class="tl">${timeline}</div><p class="muted">${esc(P("local"))} · ${esc(P("reload"))}</p>`;
    const css = `<style>body{background:radial-gradient(1200px 500px at 50% -120px,#24355e 0,#0b1220 60%) no-repeat,#0b1220}` +
      `.hero{padding:26px 4px 18px}.eyebrow{font-size:13px;letter-spacing:.06em;text-transform:uppercase;color:#9fb4e0}` +
      `.hero h1{font-size:34px;line-height:1.1;margin:6px 0 12px;letter-spacing:-.02em}.nowline{font-size:19px;font-weight:650;display:flex;align-items:center;gap:10px}` +
      `.beat{width:10px;height:10px;border-radius:50%;background:#4ade80;box-shadow:0 0 0 0 #4ade8099;animation:b 2s infinite}@keyframes b{70%{box-shadow:0 0 0 10px #4ade8000}100%{box-shadow:0 0 0 0 #4ade8000}}` +
      `.bar{height:6px;border-radius:6px;background:#ffffff1a;margin:14px 0 6px;overflow:hidden}.bar i{display:block;height:100%;border-radius:6px;background:linear-gradient(90deg,#7fb0ff,#ffcf6e)}` +
      `.stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(72px,1fr));gap:8px;margin:6px 0 14px}.stat{background:#ffffff0d;border:1px solid #ffffff12;border-radius:14px;padding:10px 12px}` +
      `.stat b{display:block;font-size:18px;font-variant-numeric:tabular-nums;white-space:nowrap}#tmap .leaflet-control-attribution{font-size:9px;background:#0b1220aa;color:#93a0b8}#tmap .leaflet-control-attribution a{color:#93a0b8}.stat span{font-size:12px;color:#93a0b8}` +
      `.mapbtn{width:100%;font:600 15px -apple-system,system-ui,sans-serif;color:#cfe0ff;background:#ffffff0d;border:1px solid #ffffff1a;border-radius:16px;padding:14px;cursor:pointer}#mapnote{margin:6px 0 16px;font-size:12px}#tmap .leaflet-tile-pane{filter:invert(1) hue-rotate(180deg) brightness(.8) contrast(.9)}#tmap{height:280px;border-radius:20px;margin-bottom:18px;background:#172033;border:1px solid #ffffff12}.pulse{width:14px;height:14px;border-radius:50%;background:#4ade80;border:2px solid #0b1220;animation:b 2s infinite}` +
      `.day h3{font-size:13px;text-transform:uppercase;letter-spacing:.05em;color:#93a0b8;margin:18px 0 8px;display:flex;gap:8px;align-items:center}.day.today h3{color:#f2f4f8}` +
      `.ev{display:flex;gap:12px;position:relative}.ev:before{content:"";position:absolute;left:17px;top:38px;bottom:-8px;width:2px;background:#ffffff14}` +
      `.dot{flex:none;width:36px;height:36px;border-radius:50%;background:#1d2a45;display:flex;align-items:center;justify-content:center;font-size:16px}` +
      `.box{flex:1;min-width:0;background:#172033;border:1px solid #ffffff0f;border-radius:16px;padding:12px 14px;margin-bottom:10px}.box b{display:block}` +
      `.ev.past{opacity:.5}.ev.here .box{border-color:#4ade8066;box-shadow:0 0 0 1px #4ade8033,0 8px 30px #4ade8014}.ev.here .dot{background:#4ade8026}` +
      `.row{display:flex;justify-content:space-between;align-items:center;gap:8px}.fn{font-weight:700}` +
      `.pill{font-size:12px;font-weight:600;padding:3px 9px;border-radius:99px;background:#7fb0ff22;color:#a9c8ff;white-space:nowrap}.pill.live{background:#4ade8022;color:#7ee2a8}` +
      `.leg{display:flex;align-items:center;gap:10px;margin-top:8px}.leg .code{font-size:26px}.tm{font-weight:700;font-variant-numeric:tabular-nums;margin-top:2px}` +
      `.mid{flex:1;text-align:center;font-size:12px;color:#93a0b8}.mid i{display:block;height:2px;margin-top:4px;background:linear-gradient(90deg,#ffffff10,#7fb0ff,#ffffff10)}` +
      `.btn{display:inline-block;margin-top:10px;font-weight:600;font-size:14px;padding:7px 12px;border-radius:10px;background:#7fb0ff1f}` +
      `.pastdays summary{cursor:pointer;color:#7fb0ff;font-weight:600;margin:10px 0;list-style:none}.pastdays summary::-webkit-details-marker{display:none}` +
      `.pastdays summary:before{content:"▸ "}.pastdays[open] summary:before{content:"▾ "}</style>`;
    const shell = statusPage("", language).html;        // same frame and styles as the flight page
    const html = shell.replace(/<main>[\s\S]*<\/main>/, () => `<main>${body}<p class="muted">${esc(P("by"))}</p>${langBar(lang)}</main>`)
      .replace(/<title>[^<]*<\/title>/, () => `<meta http-equiv="refresh" content="60"><title>${esc(trip.name)}</title>${css}`);
    return { status: 200, html };
  }
  // time of the device's last sync (shown when the server has not queried anything itself yet)
  function dev_updated(f) {
    for (const dev of Object.values(state.devices)) if ((dev.flights || []).includes(f)) return dev.updated;
    return null;
  }

  /** What a server that has moved still answers. Its own phones and guests learn the new address (they prove who they
   *  are); a valid shared link is sent on; anyone else learns nothing, not even that there is a new address. */
  async function moveExport() {
    const doc = store ? await store.get() : null;
    return { status: 200, json: { state: { devices: state.devices, guests: state.guests || {}, revokedGuests: state.revokedGuests || {},
                                           revokedShares: { ...(state.guestRevoked || {}), ...(state.revokedShares || {}) }, mcp: state.mcp, setup: state.setup },
                                  sync: doc ? { rev: doc.rev || 0, data: typeof doc.data === "string" ? syncData(doc.data) : null } : null } };
  }

  async function movedAnswer(req) {
    const to = String(cfg.movedTo).replace(/\/+$/, "");
    if (req.path === "/health") return { status: 200, json: { ok: true } };
    // the hand-over can be repeated by the owner after the move (it only ever adds what is missing over there)
    if (req.path === "/move/export" && req.method === "GET" && cfg.token && safeEqual(req.authorization || "", `Bearer ${cfg.token}`)) return moveExport();
    if (req.method === "GET" && (req.path.startsWith("/s/") || req.path.startsWith("/t/"))) {
      const token = req.path.slice(3).split("/")[0];
      // only a link that would still show something is sent on; an expired or taken-back one learns nothing
      const known = /^[A-Za-z0-9_-]{20,64}$/.test(token) && shareAlive(token);
      return known ? { status: 308, redirect: to + req.path } : { status: 404, json: { error: "not found" } };
    }
    const bearer = (req.authorization || "").replace(/^Bearer\s+/i, "");
    const owner = cfg.token && safeEqual(req.authorization || "", `Bearer ${cfg.token}`);
    const isGuest = /^[A-Za-z0-9]{12,32}$/.test(bearer) && !!guest(bearer);
    if (owner || isGuest) return { status: 410, json: { error: "moved", moved: to } };
    return { status: 404, json: { error: "not found" } };
  }

  return { loop, handle };
}

const DAY_AFTER = 24 * 3600e3;

function safeEqual(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}
