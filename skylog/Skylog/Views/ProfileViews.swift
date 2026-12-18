import SwiftUI

/// Passport and the free text about oneself.
struct ProfileSettingsView: View {
    @Secret("aboutMe") private var aboutMe = ""
    @State private var passport = Passport.expiry

    var body: some View {
        Form {
            Section {
                Toggle("Ablaufdatum eingetragen", isOn: Binding(
                    get: { passport != nil },
                    set: { passport = $0 ? (Calendar.current.date(byAdding: .year, value: 5, to: Date()) ?? Date()) : nil }))
                if let date = passport {
                    DatePicker("Gültig bis", selection: Binding(get: { date }, set: { passport = $0 }), displayedComponents: .date)
                }
            } header: {
                Text("Reisepass")
            } footer: {
                Text("Die App warnt bei einer Reise ins Ausland, wenn der Pass dann weniger als 6 Monate gültig ist.")
            }
            .onChange(of: passport) { _, new in Passport.expiry = new }

            if AppMode.nerd {
                Section {
                    TextEditor(text: Binding(get: { aboutMe }, set: { value in
                        if value != aboutMe, Secrets.set(value, for: "aboutMe") { DeviceSync.Profile.touch() }
                    })).frame(minHeight: 200).font(.footnote)
                } header: {
                    Text("Über mich")
                } footer: {
                    Text("Nur mit Profilabgleich gelangt dieser Text auf deinen Server. Mit „Persönliches mitgeben“ kann dein Assistent ihn lesen und mit Schreibzugriff ergänzen.")
                }
            }
        }
        .navigationTitle("Persönliches Profil")
    }
}
