import SwiftUI

/// Ten questions about the traveller, answered by typing or talking. The answers shape every packing list.
struct TravelQuizView: View {
    @State private var answers = TravelProfile.answers
    @State private var essentials = TravelProfile.essentials
    @State private var step = 0
    @State private var dictation = Dictation()
    @State private var busy = false
    @State private var message: String?

    private let questions = TravelProfile.questions

    var body: some View {
        Form {
            if step < questions.count {
                let q = questions[step]
                Section {
                    Text(q.title).font(.title3.weight(.semibold))
                    TextField(q.hint, text: binding(q.id), axis: .vertical)
                        .lineLimit(4...10)
                    Button {
                        Task { await toggleDictation(q.id) }
                    } label: {
                        Label(dictation.recording ? String(localized: "Aufnahme beenden") : String(localized: "Antwort sprechen"),
                              systemImage: dictation.recording ? "stop.circle.fill" : "mic.fill")
                    }
                    .tint(dictation.recording ? .red : Theme.accent)
                    if let e = dictation.error { Text(e).font(.caption).foregroundStyle(.orange) }
                } header: {
                    Text("Frage \(step + 1) von \(questions.count)")
                } footer: {
                    Text("Du kannst jede Frage leer lassen. Die Antworten bleiben auf deinem iPhone und gehen nur an die KI, wenn du eine Packliste oder einen Reiseplan erstellen lässt.")
                    Text("Gesprochenes wandelt das iPhone selbst in Text um, wenn es das für deine Sprache kann. Sonst hilft Apples Spracherkennung dabei, und die Aufnahme geht dafür an Apple.")
                }
                Section {
                    HStack {
                        Button("Zurück") { go(step - 1) }.disabled(step == 0)
                        Spacer()
                        Button(step + 1 == questions.count ? String(localized: "Fertig") : String(localized: "Weiter")) { go(step + 1) }
                            .buttonStyle(.borderedProminent)
                    }
                    .buttonStyle(.borderless)
                }
            } else {
                Section {
                    ForEach(questions.indices, id: \.self) { index in
                        let q = questions[index]
                        Button { go(index) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(q.title).font(.caption).foregroundStyle(.secondary)
                                Text(answers[q.id] ?? "–").foregroundStyle(.primary)
                            }
                        }
                    }
                } header: {
                    Text("Deine Antworten")
                } footer: {
                    Text("Tippe auf eine Antwort, um sie zu ändern.")
                }
                Section {
                    Button {
                        Task { await derive() }
                    } label: {
                        HStack {
                            Label(essentials.isEmpty ? String(localized: "Meine Dinge mit KI ableiten") : String(localized: "Neu ableiten"), systemImage: "sparkles")
                            if busy { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(busy || !AIClient.hasKey || answers.isEmpty)
                    ForEach(essentials, id: \.self) { e in
                        Label(e.name, systemImage: (PackCategory(rawValue: e.category) ?? .other).icon)
                    }
                    .onDelete { idx in
                        essentials.remove(atOffsets: idx)
                        TravelProfile.essentials = essentials
                    }
                    if let message { Text(message).font(.caption).foregroundStyle(.orange) }
                } header: {
                    Text("Kommt auf jede Packliste")
                } footer: {
                    Text(AIClient.hasKey
                         ? String(localized: "Die KI liest deine Antworten einmal und leitet ab, was du immer brauchst. Diese Dinge stehen auf jeder neuen Packliste; bei bestehenden Reisen ergänzt du sie mit einem Tipp. Zum Entfernen nach links wischen.")
                         : String(localized: "Dafür braucht es einen KI-Key (Einstellungen → KI-Erkennung). Deine Antworten sind gespeichert und werden auch ohne diese Liste für die persönliche Packliste genutzt."))
                }
            }
        }
        .navigationTitle("Reiseprofil")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if !answers.isEmpty { step = questions.count } }
        .onDisappear { dictation.stop(); TravelProfile.answers = answers }
    }

    private func binding(_ id: String) -> Binding<String> {
        Binding(get: { answers[id] ?? "" }, set: { answers[id] = $0 })
    }

    private func go(_ to: Int) {
        dictation.stop()
        TravelProfile.answers = answers
        step = min(max(to, 0), questions.count)
    }

    private func toggleDictation(_ id: String) async {
        if dictation.recording { dictation.stop(); return }
        let before = (answers[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        await dictation.start { text in
            answers[id] = before.isEmpty ? text : before + " " + text
        }
    }

    private func derive() async {
        busy = true
        defer { busy = false }
        TravelProfile.answers = answers
        do {
            try await TravelProfile.derive()
            essentials = TravelProfile.essentials
            message = essentials.isEmpty ? String(localized: "Aus den Antworten ergibt sich nichts Besonderes.") : nil
        } catch {
            message = error.localizedDescription
        }
    }
}
