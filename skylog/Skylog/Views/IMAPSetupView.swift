import SwiftUI

/// Connect a mailbox by address and password (IMAP). The app then looks through new mails for flights.
struct IMAPSetupView: View {
    @State private var user = IMAPAccount.user
    @State private var password = ""
    @State private var host = IMAPAccount.host
    @State private var port = IMAPAccount.port
    @State private var connected = IMAPAccount.isConnected
    @State private var busy = false
    @State private var message: String?
    @State private var failed = false
    @State private var outlook = OutlookAuth.shared.isConnected

    private var provider: (host: String, kind: IMAPAccount.Kind)? { IMAPAccount.provider(for: user) }

    var body: some View {
        Form {
            if connected {
                Section {
                    LabeledContent("Postfach", value: IMAPAccount.user)
                    LabeledContent("Server", value: IMAPAccount.host)
                    Button("Postfach trennen", role: .destructive) {
                        guard IMAPAccount.disconnect() else {
                            failed = true
                            message = PersistenceFailure.keychainMessage
                            return
                        }
                        connected = false
                        password = ""
                        message = nil
                    }
                } footer: {
                    Text("Die App schaut beim Öffnen und ab und zu im Hintergrund in neue Mails und schlägt gefundene Flüge vor. Es wird nichts als gelesen markiert und nichts verändert.")
                }
            } else {
                Section {
                    TextField("E-Mail-Adresse", text: $user)
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onChange(of: user) { _, _ in
                            if let p = provider, !p.host.isEmpty { host = p.host }
                        }
                    SecureField("Passwort", text: $password)
                } header: {
                    Text("Postfach")
                } footer: {
                    hint
                }
                Section {
                    TextField("Mailserver (IMAP), z.B. imap.gmail.com", text: $host)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    Stepper("Port \(port)", value: $port, in: 1...65535)
                } header: {
                    Text("Server")
                } footer: {
                    Text("Bei bekannten Anbietern trägt die App den Server selbst ein. Sonst steht er in der Hilfe deines Anbieters unter „IMAP“. Der Port ist fast immer 993.")
                }
                Section {
                    Button {
                        connect()
                    } label: {
                        HStack {
                            Text("Verbinden und testen")
                            if busy { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(busy || user.isEmpty || password.isEmpty || host.isEmpty)
                }
            }
            Section {
                if outlook {
                    Label("Mit Outlook verbunden", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    Button("Outlook trennen", role: .destructive) {
                        guard OutlookAuth.shared.signOut() else {
                            failed = true
                            message = PersistenceFailure.keychainMessage
                            return
                        }
                        outlook = false
                    }
                } else {
                    Button {
                        busy = true
                        message = nil
                        Task {
                            do {
                                try await OutlookAuth.shared.signIn()
                                outlook = true
                                failed = false
                                await MailWatcher.check(store: FlightStore.shared, force: true)
                            } catch {
                                failed = true
                                message = String(localized: "Verbinden hat nicht geklappt: \(error.localizedDescription)")
                            }
                            busy = false
                        }
                    } label: { Label("Mit Outlook anmelden", systemImage: "person.badge.key") }
                    .disabled(busy)
                }
            } header: {
                Text("Outlook, Hotmail, MSN")
            } footer: {
                Text("Für Microsoft-Postfächer: Du meldest dich direkt bei Microsoft an, ein Passwort gibst du hier nicht ein. Ist beides verbunden, liest die App das Postfach oben.")
            }
            if let message {
                Section { Text(message).foregroundStyle(failed ? Color.orange : Color.secondary) }
            }
            Section {} footer: {
                if AIClient.hasKey {
                    Text("Mit KI-Key gehen Reise-Mails mit Betreff und Text an deinen gewählten KI-Anbieter (Anthropic oder OpenAI) – auch darin stehende Türcodes und Buchungscodes.")
                }
                Text("Das Passwort bleibt im Schlüsselbund deines iPhones und geht nur verschlüsselt an deinen Mailanbieter.")
            }
        }
        .navigationTitle("Postfach verbinden")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// What the provider of this address needs, in a sentence.
    @ViewBuilder
    private var hint: some View {
        switch provider?.kind {
        case .appPassword:
            Text("Dieser Anbieter verlangt ein eigenes „App-Passwort“ statt deines normalen Passworts. Du erzeugst es in den Sicherheits-Einstellungen deines Kontos (bei Google und Apple nur mit eingeschalteter Zwei-Faktor-Anmeldung) und fügst es hier ein.")
        case .enableFirst:
            Text("Bei diesem Anbieter musst du den Abruf über IMAP zuerst in den Einstellungen des Postfachs einschalten (unter „POP3/IMAP“). Danach gilt dein normales Passwort.")
        case .microsoft:
            Text("Outlook-, Hotmail- und MSN-Postfächer lassen diesen Zugang mit Passwort nicht mehr zu. Nimm dafür unten „Mit Outlook anmelden“.")
        case .plain:
            Text("Hier gilt dein normales Passwort für das Postfach.")
        case nil:
            Text("Dein normales Passwort – oder ein „App-Passwort“, falls dein Anbieter eines verlangt.")
        }
    }

    private func connect() {
        busy = true
        message = nil
        let u = user.trimmingCharacters(in: .whitespaces), h = host.trimmingCharacters(in: .whitespaces), p = password
        let testedPort = port
        Task {
            do {
                let count = try await IMAPMail.test(user: u, password: p, host: h, port: testedPort)
                guard IMAPAccount.save(user: u, password: p, host: h, port: testedPort) else {
                    throw IMAPError(message: PersistenceFailure.keychainMessage)
                }
                password = ""
                connected = true
                failed = false
                message = String(localized: "Verbunden. \(count) Mails im Posteingang.")
                await MailWatcher.check(store: FlightStore.shared, force: true)
            } catch {
                failed = true
                message = String(localized: "Verbinden hat nicht geklappt: \(error.localizedDescription)")
            }
            busy = false
        }
    }
}
