import SwiftUI

/// Ten questions about the traveller, answered by typing or talking. The answers shape every packing list.
struct TravelQuizView: View {
    @State private var answers = TravelProfile.answers
    /// The answers as they were stored when this page last read them: only what was typed here is written back.
    @State private var loadedAnswers = TravelProfile.answers
    @State private var essentials = TravelProfile.essentials
    @State private var step = 0
    @State private var dictation = Dictation()
    @State private var newEssential = ""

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
                    Text("Du kannst jede Frage leer lassen. Nur mit Profilabgleich gelangen deine Antworten auf deinen Server. Ein verbundener Assistent kann sie dort lesen, wenn „Persönliches mitgeben“ aktiv ist.")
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
                    ForEach(essentials, id: \.self) { e in
                        Label(e.name, systemImage: (PackCategory(rawValue: e.category) ?? .other).icon)
                    }
                    .onDelete { idx in
                        // taken out of the list as it is stored now, not out of this page's copy of it
                        let gone = Set(idx.map { essentials[$0] })
                        TravelProfile.essentials = TravelProfile.essentials.filter { !gone.contains($0) }
                        essentials = TravelProfile.essentials
                    }
                    HStack {
                        TextField("Hinzufügen …", text: $newEssential).onSubmit(addEssential)
                        Button("Hinzufügen", action: addEssential).disabled(newEssential.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    Text("Kommt auf jede Packliste")
                } footer: {
                    Text("Diese Dinge stehen auf jeder neuen Packliste. Trag sie selbst ein, oder bitte deinen Assistenten im Chat, sie aus deinen Antworten abzuleiten. Zum Entfernen nach links wischen.")
                }
            }
        }
        .navigationTitle("Reiseprofil")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            reload()
            if !answers.isEmpty { step = questions.count }
        }
        // a newer profile from another device or an assistant arrived while this page is open
        .onReceive(NotificationCenter.default.publisher(for: .profileApplied)) { _ in reload() }
        .onDisappear {
            dictation.stop()
            saveAnswers()
        }
    }

    private func binding(_ id: String) -> Binding<String> {
        Binding(get: { answers[id] ?? "" }, set: { answers[id] = $0 })
    }

    private func go(_ to: Int) {
        dictation.stop()
        saveAnswers()
        step = min(max(to, 0), questions.count)
    }

    /// Writes the answers typed on this page into the profile as it is stored now. The page used to write its whole
    /// copy back – also over a newer profile another device or an assistant had stored in the meantime.
    private func saveAnswers() {
        var stored = TravelProfile.answers
        var typed = false
        for key in Set(answers.keys).union(loadedAnswers.keys) where (answers[key] ?? "") != (loadedAnswers[key] ?? "") {
            stored[key] = answers[key]
            typed = true
        }
        if typed { TravelProfile.answers = stored }
        reload()
    }

    /// Reads the stored profile again; an answer being typed on this page stays as typed.
    private func reload() {
        let stored = TravelProfile.answers
        for key in Set(stored.keys).union(answers.keys) where (answers[key] ?? "") == (loadedAnswers[key] ?? "") {
            answers[key] = stored[key]
        }
        loadedAnswers = stored
        essentials = TravelProfile.essentials
    }

    private func toggleDictation(_ id: String) async {
        if dictation.recording { dictation.stop(); return }
        let before = (answers[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        await dictation.start { text in
            answers[id] = before.isEmpty ? text : before + " " + text
        }
    }

    private func addEssential() {
        let name = newEssential.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        // added to the list as it is stored now, not to this page's copy of it
        var stored = TravelProfile.essentials
        guard !stored.contains(where: { $0.name.lowercased() == name.lowercased() }) else {
            essentials = stored
            return
        }
        stored.append(TravelProfile.Essential(name: name, category: PackCategory.guess(name).rawValue, perDay: false))
        TravelProfile.essentials = stored
        essentials = TravelProfile.essentials
        if essentials == stored { newEssential = "" }
    }
}
