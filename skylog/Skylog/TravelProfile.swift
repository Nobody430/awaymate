import Foundation
import Speech
import AVFoundation
import Observation

/// What the traveller told the app about themselves in the short interview (settings → travel profile).
/// Everything stays on the device; it is only sent to the AI for the packing list and the trip plan.
enum TravelProfile {
    struct Question: Identifiable {
        let id: String
        let title: String
        let hint: String
    }

    static var questions: [Question] {
        [
            Question(id: "meds", title: String(localized: "Welche Medikamente nimmst du regelmässig?"),
                     hint: String(localized: "Name und wie oft am Tag, z.B. «Blutdrucktablette, 1× morgens»")),
            Question(id: "allergies", title: String(localized: "Hast du Allergien oder Unverträglichkeiten?"),
                     hint: String(localized: "Lebensmittel, Medikamente, Pollen, Insektenstiche …")),
            Question(id: "aids", title: String(localized: "Brauchst du Brille, Kontaktlinsen oder andere Hilfsmittel?"),
                     hint: String(localized: "z.B. Linsen und Pflegemittel, Hörgerät, Schienen")),
            Question(id: "devices", title: String(localized: "Welche Geräte nimmst du auf Reisen mit?"),
                     hint: String(localized: "Handy-Modell, Uhr, Laptop, Kamera, Kopfhörer …")),
            Question(id: "must", title: String(localized: "Was darf auf keiner Reise fehlen?"),
                     hint: String(localized: "Dinge, ohne die du nicht losgehst")),
            Question(id: "forgot", title: String(localized: "Was hast du schon einmal vergessen?"),
                     hint: String(localized: "Damit es nicht nochmals passiert")),
            Question(id: "luggage", title: String(localized: "Wie reist du meistens?"),
                     hint: String(localized: "Nur Handgepäck, Koffer, Rucksack; allein oder mit jemandem")),
            Question(id: "sleep", title: String(localized: "Was brauchst du, um unterwegs gut zu schlafen?"),
                     hint: String(localized: "Ohrstöpsel, Schlafmaske, Nackenkissen …")),
            Question(id: "hobbies", title: String(localized: "Was machst du unterwegs gern?"),
                     hint: String(localized: "Sport, Wandern, Schwimmen, Fotografieren, Arbeiten …")),
            Question(id: "other", title: String(localized: "Was sollte die App sonst über dich wissen?"),
                     hint: String(localized: "Ernährung, Gesundheit, Gewohnheiten, Dokumente …")),
        ]
    }

    struct Essential: Codable, Hashable {
        let name: String
        let category: String
        /// Needed once per day of the trip (medication, lenses …)
        let perDay: Bool
    }

    private static func json<T: Decodable>(_ key: String, _ type: T.Type) -> T? {
        UserDefaults.standard.string(forKey: key).flatMap { try? JSONDecoder().decode(type, from: Data($0.utf8)) }
    }

    private static func store<T: Encodable>(_ value: T, _ key: String) {
        UserDefaults.standard.set((try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) }, forKey: key)
    }

    static var answers: [String: String] {
        get { json("travelQuiz", [String: String].self) ?? [:] }
        set {
            let clean = newValue.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            guard clean != answers else { return }
            store(clean, "travelQuiz")
            DeviceSync.Profile.touch()
        }
    }

    /// Things the AI derived from the answers that belong on every packing list.
    static var essentials: [Essential] {
        get { json("personalPacking", [Essential].self) ?? [] }
        set {
            guard newValue != essentials else { return }
            store(newValue, "personalPacking")
            DeviceSync.Profile.touch()
        }
    }

    static var isEmpty: Bool { answers.isEmpty }

    /// The answers as text for the AI.
    static var text: String {
        let a = answers
        return questions.compactMap { q in a[q.id].map { "\(q.title) \($0)" } }.joined(separator: "\n")
    }

    /// The essentials as packing items; things needed daily carry the number of days.
    static var packItems: [PackItem] {
        essentials.map { PackItem(name: $0.name, category: $0.category, perDay: $0.perDay ? true : nil, personal: true) }
    }

    private struct Response: Codable { let items: [Essential] }

    /// Lets the AI turn the answers into the list of things that must never be missing.
    static func derive() async throws {
        let item: [String: Any] = [
            "type": "object", "additionalProperties": false, "required": ["name", "category", "perDay"],
            "properties": ["name": ["type": "string"], "category": ["type": "string", "enum": PackCategory.allCases.map(\.rawValue)],
                           "perDay": ["type": "boolean"]],
        ]
        let schema: [String: Any] = ["type": "object", "additionalProperties": false, "required": ["items"],
                                     "properties": ["items": ["type": "array", "items": item]]]
        let system = """
        Aus den Antworten einer Person leitest du ab, was auf JEDER ihrer Reisen eingepackt werden muss. Schreibe auf \(AIClient.outputLanguage).
        Höchstens 30 kurze, konkrete Dinge (2–5 Wörter), z.B. «Kontaktlinsen und Pflegemittel», «Ladekabel USB-C», «Notfallset Allergie».
        Denke jedes genannte Ding zu Ende und nenne auch, was es zum Funktionieren braucht: zu jedem Gerät das passende Ladegerät und Kabel als eigenen Punkt (z.B. «Laptop» und «Laptop-Netzteil», «Handy-Ladekabel» mit dem zum Modell passenden Anschluss, «Ladekabel Uhr», «Kamera-Akku und Ladegerät», «Speicherkarte»), zu Linsen das Pflegemittel und eine Ersatzbrille, zu Medikamenten bei Bedarf Rezept oder Arztzeugnis.
        Nur was aus den Antworten folgt. Die Antworten wurden teils diktiert: Hörfehler sinngemäss korrigieren.
        Diese Dinge stehen schon auf jeder Liste, wiederhole sie nicht und nenne nichts Gleichbedeutendes: \(PackCategory.defaults.map { $0.0 }.joined(separator: ", ")).
        perDay = true, wenn es pro Reisetag gebraucht wird und abgezählt werden muss (Medikamente, Tageslinsen).
        category: documents, clothes, hygiene, health, tech oder other.
        """
        let text = try await AIClient.send(system: system, user: self.text, schema: schema, effort: "low", maxTokens: 4000)
        essentials = try JSONDecoder().decode(Response.self, from: Data(text.utf8)).items
        await TripStore.shared.addEssentials(packItems)
    }
}

/// Speech to text on the device, so the questions can be answered by talking.
@MainActor
@Observable
final class Dictation {
    private(set) var recording = false
    var error: String?
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?

    // The callbacks below arrive on other threads; they are built outside the main actor on purpose.
    private nonisolated static func speechAllowed() async -> Bool {
        await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }

    private nonisolated static func tap(_ node: AVAudioInputNode, into request: SFSpeechAudioBufferRecognitionRequest) {
        node.removeTap(onBus: 0)
        node.installTap(onBus: 0, bufferSize: 1024, format: node.outputFormat(forBus: 0)) { buffer, _ in request.append(buffer) }
    }

    private nonisolated static func recognise(_ recognizer: SFSpeechRecognizer, _ request: SFSpeechAudioBufferRecognitionRequest,
                                              update: @escaping @Sendable (String?, Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            update(result?.bestTranscription.formattedString, (result?.isFinal ?? false) || error != nil)
        }
    }

    /// Counts every start and stop, so the late answer of an earlier recording cannot touch the current one.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var active = false

    /// Starts listening; `onText` receives everything understood so far, again and again.
    func start(onText: @escaping @MainActor (String) -> Void) async {
        error = nil
        generation += 1
        let mine = generation
        guard await Self.speechAllowed(), await AVAudioApplication.requestRecordPermission() else {
            error = String(localized: "Mikrofon und Spracherkennung sind nicht erlaubt (iPhone-Einstellungen → Awaymate).")
            return
        }
        // stopped, or the page was left, while iOS was asking for permission
        guard mine == generation else { return }
        guard let recognizer = SFSpeechRecognizer() ?? SFSpeechRecognizer(locale: Locale(identifier: "de-CH")), recognizer.isAvailable else {
            error = String(localized: "Die Spracherkennung ist gerade nicht verfügbar. Du kannst auch das Mikrofon der Tastatur nutzen.")
            return
        }
        do {
            active = true
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            // without a usable microphone the audio engine would raise an exception instead of an error
            guard engine.inputNode.outputFormat(forBus: 0).sampleRate > 0 else {
                error = String(localized: "Die Spracherkennung ist gerade nicht verfügbar. Du kannst auch das Mikrofon der Tastatur nutzen.")
                stop()
                return
            }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            // keep the audio on the phone wherever the phone can recognise this language by itself
            request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
            self.request = request
            Self.tap(engine.inputNode, into: request)
            engine.prepare()
            try engine.start()
            recording = true
            task = Self.recognise(recognizer, request) { [weak self] text, finished in
                Task { @MainActor in
                    guard let self, self.generation == mine else { return }
                    if let text { onText(text) }
                    if finished { self.stop() }
                }
            }
        } catch {
            self.error = error.localizedDescription
            stop()
        }
    }

    func stop() {
        generation += 1
        // never started: leave the audio of other apps alone
        guard active else { return }
        active = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        task = nil
        request = nil
        recording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
