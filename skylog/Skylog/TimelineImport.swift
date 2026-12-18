import SwiftUI
import UniformTypeIdentifiers

/// Reads an export of the Google Maps Timeline and finds the countries one has been in.
/// Everything happens on the phone; the file is read once and not kept.
enum TimelineImport {
    struct Result: Sendable {
        var countries: [String: Int] = [:]
        var places = 0
    }

    /// Parts of the export that describe the way between places – a flight path crosses countries nobody set foot in.
    private static let onTheWay: Set<String> = ["timelinePath", "activity", "activitySegment", "waypointPath", "simplifiedRawPath",
                                                "rawSignals", "rawPath", "roadSegment", "transitPath", "timelineMemory"]

    /// Small countries the bundled outlines leave out: centre and radius in kilometres. Checked first, or a visit to
    /// Singapore would count as Malaysia.
    private static let small: [(code: String, lat: Double, lon: Double, km: Double)] = [
        ("SG", 1.35, 103.82, 26), ("HK", 22.32, 114.17, 32), ("MO", 22.16, 113.56, 8), ("MC", 43.738, 7.424, 1.6),
        ("LI", 47.16, 9.55, 5), ("AD", 42.55, 1.58, 16), ("SM", 43.94, 12.46, 5), ("VA", 41.903, 12.453, 0.6),
        ("MT", 35.94, 14.38, 24), ("BH", 26.03, 50.55, 30), ("MV", 3.2, 73.22, 420), ("MU", -20.28, 57.55, 40),
        ("SC", -4.68, 55.49, 60), ("BB", 13.19, -59.54, 20), ("AG", 17.2, -61.8, 45), ("LC", 13.9, -60.97, 26),
        ("GD", 12.12, -61.68, 24), ("DM", 15.42, -61.35, 26), ("KN", 17.3, -62.72, 26), ("VC", 13.1, -61.2, 45),
        ("CV", 16.0, -24.0, 190), ("MQ", 14.64, -61.02, 36), ("GP", 16.2, -61.5, 50), ("RE", -21.12, 55.53, 40),
    ]

    private static func smallCountry(_ lat: Double, _ lon: Double) -> String? {
        small.first { place in
            let dLat = (lat - place.lat) * 111.0, dLon = (lon - place.lon) * 111.0 * cos(place.lat * .pi / 180)
            return dLat * dLat + dLon * dLon <= place.km * place.km
        }?.code
    }

    private struct Ring {
        let code: String
        let points: [Double]
        let south: Double, north: Double, west: Double, east: Double
    }

    static func scan(_ url: URL, outlines: [String: [[Double]]]) throws -> Result {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let json = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        var found: [(Double, Double)] = []
        collect(json, into: &found)

        var rings: [Ring] = []
        for (code, list) in outlines {
            for ring in list where ring.count >= 6 {
                var south = 90.0, north = -90.0, west = 180.0, east = -180.0
                var i = 0
                while i + 1 < ring.count {
                    south = min(south, ring[i]); north = max(north, ring[i])
                    west = min(west, ring[i + 1]); east = max(east, ring[i + 1])
                    i += 2
                }
                rings.append(Ring(code: code, points: ring, south: south, north: north, west: west, east: east))
            }
        }
        var result = Result()
        // The coarse cells count places. Two visits in the same cell may be on opposite sides of a border.
        var cells: [String: (lat: Double, lon: Double, code: String)] = [:]
        for (lat, lon) in found {
            let cell = "\(Int((lat * 20).rounded()))/\(Int((lon * 20).rounded()))"
            let code: String
            if let known = cells[cell], known.lat == lat, known.lon == lon { code = known.code } else {
                if let tiny = smallCountry(lat, lon) { code = tiny } else {
                    let ring = rings.first { lat >= $0.south && lat <= $0.north && lon >= $0.west && lon <= $0.east && inside($0.points, lat, lon) }
                    code = ring?.code ?? ""
                }
                cells[cell] = (lat, lon, code)
            }
            if !code.isEmpty { result.countries[code, default: 0] += 1 }
        }
        result.places = cells.count
        // an export of raw position pings (not visits) is noisy: a country needs several of them
        if found.count > 50_000 { result.countries = result.countries.filter { $0.value >= 5 } }
        return result
    }

    private static func collect(_ node: Any, into found: inout [(Double, Double)]) {
        if let dict = node as? [String: Any] {
            if let lat = dict["latitudeE7"] as? Double, let lon = dict["longitudeE7"] as? Double {
                add(lat / 1e7, lon / 1e7, &found)
            }
            for (key, value) in dict where !onTheWay.contains(key) {
                if let text = value as? String { parse(text, &found) } else { collect(value, into: &found) }
            }
        } else if let list = node as? [Any] {
            for item in list { collect(item, into: &found) }
        }
    }

    /// "geo:47.37,8.54" (iPhone) or "47.37°, 8.54°" (Android).
    private static func parse(_ text: String, _ found: inout [(Double, Double)]) {
        var body = text
        if body.hasPrefix("geo:") { body.removeFirst(4) } else if !body.contains("°") { return }
        let parts = body.replacingOccurrences(of: "°", with: "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2, let lat = Double(parts[0]), let lon = Double(parts[1]) else { return }
        add(lat, lon, &found)
    }

    private static func add(_ lat: Double, _ lon: Double, _ found: inout [(Double, Double)]) {
        guard abs(lat) <= 90, abs(lon) <= 180, !(lat == 0 && lon == 0) else { return }
        found.append((lat, lon))
    }

    private static func inside(_ ring: [Double], _ lat: Double, _ lon: Double) -> Bool {
        var hit = false
        let n = ring.count / 2
        var j = n - 1
        for i in 0..<n {
            let yi = ring[2 * i], xi = ring[2 * i + 1], yj = ring[2 * j], xj = ring[2 * j + 1]
            if (yi > lat) != (yj > lat), lon < (xj - xi) * (lat - yi) / (yj - yi) + xi { hit.toggle() }
            j = i
        }
        return hit
    }
}

/// Explains how to get the file out of Google Maps, reads it and offers the countries found.
struct TimelineImportView: View {
    /// Countries that are lit already, to tell the new ones apart
    let known: Set<String>
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var working = false
    @State private var result: TimelineImport.Result?
    @State private var failure: String?

    private var fresh: [String] { (result?.countries.keys.map { $0 } ?? []).filter { !known.contains($0) }.sorted() }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("1. Google Maps öffnen und oben rechts dein Profilbild antippen.")
                    Text("2. Einstellungen → Persönliche Inhalte → Zeitachsendaten exportieren.")
                    Text("3. „In Dateien sichern“ wählen.")
                    Text("4. Hier die gesicherte Datei auswählen.")
                } header: {
                    Text("So kommst du an die Datei")
                } footer: {
                    Text("Die Datei wird nur auf diesem iPhone gelesen und nicht gespeichert. Übernommen werden allein die Länder, in denen du dich aufgehalten hast, nicht die einzelnen Orte. Die Menüpunkte in Google Maps können leicht anders heissen.")
                }
                Section {
                    Button { picking = true } label: { Label("Datei auswählen", systemImage: "doc.badge.plus") }.disabled(working)
                    if working { HStack { ProgressView(); Text("Datei wird gelesen …").foregroundStyle(.secondary) } }
                    if let failure { Text(failure).foregroundStyle(.orange) }
                }
                if let result {
                    Section("Gefunden") {
                        LabeledContent("Orte", value: String(result.places))
                        LabeledContent("Länder", value: String(result.countries.count))
                        if fresh.isEmpty {
                            Text("Alle diese Länder leuchten auf deiner Karte schon.").foregroundStyle(.secondary)
                        } else {
                            Text("Neu: \(fresh.map { CountryInfo.name($0) }.joined(separator: ", "))")
                            Button {
                                Scratched.countries = Scratched.countries.union(fresh)
                                dismiss()
                            } label: { Label("\(fresh.count) Länder auf der Karte markieren", systemImage: "checkmark.circle.fill") }
                        }
                    }
                }
            }
            .navigationTitle("Aus Google Maps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schliessen") { dismiss() } } }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.json, .data]) { picked in
                guard case .success(let url) = picked else { return }
                read(url)
            }
        }
    }

    private func read(_ url: URL) {
        working = true
        failure = nil
        result = nil
        let outlines = CountryShapes.all
        Task {
            let scoped = url.startAccessingSecurityScopedResource()
            let found = await Task.detached(priority: .userInitiated) { try? TimelineImport.scan(url, outlines: outlines) }.value
            if scoped { url.stopAccessingSecurityScopedResource() }
            working = false
            if let found, found.places > 0 { result = found } else {
                failure = String(localized: "In dieser Datei wurden keine Orte gefunden. Es muss der Export der Zeitachse aus Google Maps sein (eine .json-Datei).")
            }
        }
    }
}
