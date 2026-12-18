import SwiftUI

/// The chat assistant the traveller talks a trip over with. The app has no chat of its own: it opens the assistant's
/// own app (or web page) with a short summary of the trip, so the traveller's existing login there is used.
enum TripAssistant: String, CaseIterable, Identifiable {
    case claude, chatgpt, gemini

    static let key = "tripAssistant"
    var id: String { rawValue }

    var label: String {
        switch self {
        case .claude: "Claude"
        case .chatgpt: "ChatGPT"
        case .gemini: "Gemini"
        }
    }

    /// Where a chat of this assistant lives: only links there are kept as "the chat of this trip".
    private var hosts: [String] {
        switch self {
        case .claude: ["claude.ai"]
        case .chatgpt: ["chatgpt.com", "chat.openai.com"]
        case .gemini: ["gemini.google.com", "g.co"]
        }
    }

    /// A new chat. Claude and ChatGPT take the first message with the link; Gemini does not – there the text is
    /// only in the clipboard.
    func newChat(_ text: String) -> URL? {
        let short = String(text.prefix(3000))
        var c = URLComponents()
        c.scheme = "https"
        switch self {
        case .claude:
            c.host = "claude.ai"; c.path = "/new"; c.queryItems = [URLQueryItem(name: "q", value: short)]
        case .chatgpt:
            c.host = "chatgpt.com"; c.path = "/"; c.queryItems = [URLQueryItem(name: "q", value: short)]
        case .gemini:
            c.host = "gemini.google.com"; c.path = "/app"
        }
        return c.url
    }

    /// The link the traveller stored for this trip, if it is an ordinary web link to this assistant.
    func chat(_ raw: String) -> URL? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.count <= 500, let url = URL(string: s), Safe.web(url), let host = url.host?.lowercased() else { return nil }
        return hosts.contains { host == $0 || host.hasSuffix("." + $0) } ? url : nil
    }

    // The chat links stay on this phone: one per trip and assistant.
    private static let linksKey = "tripAssistantChats"
    func storedLink(_ trip: UUID) -> String {
        (UserDefaults.standard.dictionary(forKey: Self.linksKey) as? [String: String])?[trip.uuidString + "|" + rawValue] ?? ""
    }
    func store(_ link: String, for trip: UUID) {
        var all = (UserDefaults.standard.dictionary(forKey: Self.linksKey) as? [String: String]) ?? [:]
        let s = String(link.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        all[trip.uuidString + "|" + rawValue] = s.isEmpty ? nil : s
        UserDefaults.standard.set(all, forKey: Self.linksKey)
    }

    /// What the assistant is told about the trip: dates, flights, and the bookings' names and places.
    /// Never door codes, booking codes, addresses or notes.
    static func summary(trip: Trip, flights: [Flight], bookings: [TravelBooking], connected: Bool) -> String {
        let from = trip.startDay.formatted(date: .abbreviated, time: .omitted)
        let to = trip.endDay.formatted(date: .abbreviated, time: .omitted)
        var lines = [String(localized: "Ich plane mit der App Awaymate die Reise «\(trip.name)» (\(from) bis \(to)). Hilf mir dabei.")]
        if connected {
            lines.append(String(localized: "Wenn du mit Awaymate verbunden bist, lies die Reise dort nach und trage Änderungen direkt ein."))
        }
        let legs = flights.prefix(20).map { f in
            "– " + [f.number, f.date, (f.departure.iata ?? "?") + " → " + (f.arrival.iata ?? "?")].joined(separator: " · ")
        }
        if !legs.isEmpty { lines.append(""); lines.append(String(localized: "Flüge:")); lines.append(contentsOf: legs) }
        let stays = bookings.filter { !$0.cancelled }.sorted { $0.start < $1.start }.prefix(25).map { b in
            let days = b.startDay.formatted(date: .abbreviated, time: .omitted) + " – " + b.endDay.formatted(date: .abbreviated, time: .omitted)
            return "– " + [b.kind.label, b.name, b.city, days].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        if !stays.isEmpty { lines.append(""); lines.append(String(localized: "Unterkünfte und Buchungen:")); lines.append(contentsOf: stays) }
        return lines.joined(separator: "\n")
    }
}

/// "Talk this trip over" on the trip's page: opens the chosen assistant, with the trip's own chat if one is stored.
struct TripAssistantSection: View {
    let trip: Trip
    let flights: [Flight]
    let bookings: [TravelBooking]

    @AppStorage(TripAssistant.key) private var choice = TripAssistant.claude.rawValue
    @State private var link = ""
    @State private var copied = false
    @Environment(\.openURL) private var openURL

    private var assistant: TripAssistant { TripAssistant(rawValue: choice) ?? .claude }

    private func start(new: Bool) {
        let a = assistant
        if !new, let chat = a.chat(link) {
            openURL(chat)
            return
        }
        let text = TripAssistant.summary(trip: trip, flights: flights, bookings: bookings,
                                         connected: a == .claude && AssistantConnector.enabled)
        Safe.copyPrivate(text)
        copied = true
        if let url = a.newChat(text) { openURL(url) }
    }

    var body: some View {
        Section {
            Button { start(new: false) } label: {
                Label(String(localized: "Mit \(assistant.label) besprechen"), systemImage: "bubble.left.and.bubble.right")
            }
            if assistant.chat(link) != nil {
                Button { start(new: true) } label: { Label("Neuen Chat beginnen", systemImage: "plus.bubble") }
            }
            Picker("Assistent", selection: $choice) {
                ForEach(TripAssistant.allCases) { Text(verbatim: $0.label).tag($0.rawValue) }
            }
            TextField("Link zum Chat dieser Reise (optional)", text: $link)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        } header: {
            Text("Assistent")
        } footer: {
            if !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, assistant.chat(link) == nil {
                Text("Das ist kein Link zu einem Chat bei \(assistant.label).")
            } else if copied {
                Text("Die Zusammenfassung der Reise liegt in der Zwischenablage: Falls sie im Chat fehlt, dort einfügen.")
            } else {
                Text("Öffnet einen Chat mit einer kurzen Zusammenfassung der Reise (Daten, Flüge, Namen und Orte der Buchungen – keine Codes, Adressen oder Notizen). Füge hier den Link des Chats ein, dann öffnet der Knopf beim nächsten Mal denselben Chat.")
            }
        }
        .onAppear { link = assistant.storedLink(trip.id) }
        .onChange(of: choice) { _, _ in
            copied = false
            link = assistant.storedLink(trip.id)
        }
        .onChange(of: link) { _, new in
            // an empty field forgets the link; anything else is kept only once it is a chat link of this assistant
            let s = new.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.isEmpty || assistant.chat(s) != nil { assistant.store(s, for: trip.id) }
        }
    }
}
