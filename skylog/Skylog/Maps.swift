import SwiftUI
import MapKit

/// Opens places and routes in the map app the user prefers – everywhere the same one.
@MainActor
enum Maps {
    enum App: String, CaseIterable, Identifiable {
        case apple, google
        var id: String { rawValue }
        var label: String { self == .apple ? String(localized: "Apple Karten") : "Google Maps" }
    }

    enum Mode { case transit, driving, any }

    static let key = "mapsApp"

    /// The chosen app. Before anyone chose: Google Maps when it is installed, Apple's otherwise.
    static var app: App {
        if let raw = UserDefaults.standard.string(forKey: key), let app = App(rawValue: raw) { return app }
        if let probe = URL(string: "comgooglemaps://"), UIApplication.shared.canOpenURL(probe) { return .google }
        return .apple
    }

    /// What Google Maps should search for: name and address when there are some, otherwise the coordinates.
    private static func text(_ item: MKMapItem) -> String {
        let parts = [item.name, item.placemark.title].compactMap { $0 }.filter { !$0.isEmpty }
        if !parts.isEmpty, item.placemark.title != nil { return parts.joined(separator: ", ") }
        let c = item.placemark.coordinate
        return "\(c.latitude),\(c.longitude)"
    }

    /// Route to a place. `from: nil` starts where the phone is.
    static func route(from: MKMapItem? = nil, to: MKMapItem, mode: Mode = .any) {
        switch app {
        case .apple:
            let key = mode == .transit ? MKLaunchOptionsDirectionsModeTransit : mode == .driving ? MKLaunchOptionsDirectionsModeDriving
                : MKLaunchOptionsDirectionsModeDefault
            if let from {
                MKMapItem.openMaps(with: [from, to], launchOptions: [MKLaunchOptionsDirectionsModeKey: key])
            } else {
                to.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: key])
            }
        case .google:
            var c = URLComponents(string: "https://www.google.com/maps/dir/")!
            var items = [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "destination", value: text(to))]
            if let from { items.append(URLQueryItem(name: "origin", value: text(from))) }
            if mode != .any { items.append(URLQueryItem(name: "travelmode", value: mode == .transit ? "transit" : "driving")) }
            c.queryItems = items
            if let url = c.url { UIApplication.shared.open(url) }
        }
    }

    /// Opens Google Maps on a place by its name – in the Google Maps app when it is installed, otherwise in the
    /// browser. That is where the photos, opening hours and reviews are: a quick look at what the place is.
    static func look(_ parts: [String?]) {
        let text = parts.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: ", ")
        guard !text.isEmpty else { return }
        var c = URLComponents(string: "https://www.google.com/maps/search/")!
        c.queryItems = [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "query", value: text)]
        if let url = c.url { UIApplication.shared.open(url) }
    }

    /// Shows a place on the map.
    static func show(_ item: MKMapItem) {
        switch app {
        case .apple:
            item.openInMaps(launchOptions: [MKLaunchOptionsMapSpanKey: NSValue(mkCoordinateSpan: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01))])
        case .google:
            var c = URLComponents(string: "https://www.google.com/maps/search/")!
            c.queryItems = [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "query", value: text(item))]
            if let url = c.url { UIApplication.shared.open(url) }
        }
    }
}
