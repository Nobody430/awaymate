import SwiftUI

// MARK: - Review to share (a picture in the look of the board)

struct ReviewShare: View {
    let stats: FlightStats
    let title: String
    @State private var shared: SharedFile?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ReviewPoster(stats: stats, title: title)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Board.rule, lineWidth: 1))
            Button {
                let renderer = ImageRenderer(content: ReviewPoster(stats: stats, title: title).frame(width: 360))
                renderer.scale = 3
                guard let img = renderer.uiImage, let data = img.pngData() else { return }
                guard let url = try? TripExport.url(title: "Awaymate-Rueckblick", suffix: "png") else { return }
                if (try? data.write(to: url, options: [.atomic, .completeFileProtection])) != nil { shared = SharedFile(url: url) }
            } label: {
                Label(String(localized: "Als Bild teilen"), systemImage: "square.and.arrow.up")
                    .font(Board.mono(13, .semibold)).textCase(.uppercase)
                    .foregroundStyle(Board.bg)
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .background(Board.accent, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
        }
        .sheet(item: $shared) { file in
            ShareSheet(items: [file.url]).presentationDetents([.medium, .large])
        }
    }
}

struct ReviewPoster: View {
    let stats: FlightStats
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: title).font(Board.mono(13, .semibold)).tracking(3).textCase(.uppercase).foregroundStyle(Board.accent)
            FlapNumber(text: String(stats.count), size: 44)
            Text(verbatim: String(localized: "Flüge")).font(Board.mono(10)).tracking(3).textCase(.uppercase).foregroundStyle(Board.dim)
            VStack(spacing: 0) {
                BoardRow(label: String(localized: "Distanz"), value: Fmt.km(stats.distance))
                BoardRow(label: String(localized: "Um die Erde"), value: (stats.distance / 40_075).formatted(.number.precision(.fractionLength(1))) + " ×")
                BoardRow(label: String(localized: "In der Luft"), value: Fmt.countdown(Double(stats.minutes) * 60))
                BoardRow(label: String(localized: "Länder"), value: String(stats.countries.count))
                BoardRow(label: String(localized: "Flughäfen"), value: String(stats.airports.count))
                if let l = stats.longest, l.computedDistanceKm != nil {
                    BoardRow(label: String(localized: "Längster Flug"), value: "\(l.departure.code)–\(l.arrival.code)")
                }
                if let top = stats.top({ [$0.airlineName] }, limit: 1).first {
                    BoardRow(label: String(localized: "Meistens mit"), value: top.0)
                }
            }
            Text(verbatim: "AWAYMATE").font(Board.mono(10)).tracking(4).foregroundStyle(Board.dim)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Board.bg)
    }
}
