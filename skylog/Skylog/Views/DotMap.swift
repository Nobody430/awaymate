import SwiftUI
import CoreLocation

/// The land of the world as a grid of dots, each knowing its country. Built once from the bundled outlines.
struct DotGrid: Sendable {
    struct Dot: Sendable {
        let lat: Double
        let lon: Double
        let code: String
    }

    static let step = 2.2
    let dots: [Dot]

    @MainActor private static var cached: DotGrid?

    @MainActor
    static func load() async -> DotGrid {
        if let cached { return cached }
        let outlines = CountryShapes.all
        let grid = await Task.detached(priority: .userInitiated) { DotGrid.build(outlines) }.value
        cached = grid
        return grid
    }

    private struct Ring {
        let code: String
        let points: [Double]            // latitude, longitude, latitude, longitude …
        let south: Double, north: Double, west: Double, east: Double
    }

    static func build(_ outlines: [String: [[Double]]]) -> DotGrid {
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
        var dots: [Dot] = []
        var lat = 82.0
        while lat >= -58 {
            var lon = -179.0
            while lon <= 180 {
                for ring in rings where lat >= ring.south && lat <= ring.north && lon >= ring.west && lon <= ring.east {
                    if inside(ring.points, lat, lon) { dots.append(Dot(lat: lat, lon: lon, code: ring.code)); break }
                }
                lon += step
            }
            lat -= step
        }
        return DotGrid(dots: dots)
    }

    /// Is the point inside the ring? (a ray to the east crosses the outline an odd number of times)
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

/// The world in the look of the departure board: land as dim dots, the countries one has been to lit in the app's blue,
/// routes as dotted lines. Shows the part of the world the data lies in; a double tap shows the whole world.
struct DotWorldMap: View {
    var lit: Set<String>
    var routes: [MapRoute] = []
    var airports: [CLLocationCoordinate2D] = []
    /// Places stayed at (stays logged with a position)
    var places: [CLLocationCoordinate2D] = []
    var planes: [CLLocationCoordinate2D] = []
    /// Start with the whole world instead of the part the data lies in.
    var wholeWorld = false
    /// The country that was tapped, drawn brighter; with `onPick` the map answers taps.
    var picked: String? = nil
    var onPick: ((String) -> Void)? = nil
    /// The land, handed in by a view that has it already. A picture made of the map (to share) cannot wait for the
    /// map to load it by itself.
    var ready: DotGrid? = nil

    @State private var grid: DotGrid?
    @State private var flipped = false
    private var whole: Bool { wholeWorld != flipped }

    static func routes(_ flights: [Flight]) -> [MapRoute] {
        var byKey: [String: MapRoute] = [:]
        for f in flights {
            guard let a = f.departure.coordinate, let b = f.arrival.coordinate else { continue }
            let key = [f.departure.code, f.arrival.code].sorted().joined(separator: "-")
            var r = byKey[key] ?? MapRoute(id: key, from: a, to: b, count: 0)
            r.count += 1
            if !f.isPast { r.upcoming = true }
            byKey[key] = r
        }
        return Array(byKey.values)
    }

    static func airports(_ flights: [Flight]) -> [CLLocationCoordinate2D] {
        var seen: [String: CLLocationCoordinate2D] = [:]
        for f in flights { for e in [f.departure, f.arrival] { if let c = e.coordinate { seen[e.code] = c } } }
        return Array(seen.values)
    }

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                draw(&context, size)
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture(count: 2).exclusively(before: SpatialTapGesture()).onEnded { value in
                switch value {
                case .first: flipped.toggle()
                case .second(let tap):
                    guard let onPick, let code = country(at: tap.location, in: geo.size) else { return }
                    onPick(code)
                }
            })
        }
        .task { if grid == nil { grid = await DotGrid.load() } }
    }

    /// Scale and centre of the map for a view of this size.
    private func layout(_ size: CGSize) -> (scale: Double, midLon: Double, midLat: Double) {
        let b = bounds()
        let width = Double(size.width), height = Double(size.height)
        return (min(width / (b.east - b.west), height / (b.north - b.south)), (b.west + b.east) / 2, (b.south + b.north) / 2)
    }

    /// The country of the dot nearest to a tap (within a finger's width).
    private func country(at tap: CGPoint, in size: CGSize) -> String? {
        guard let grid else { return nil }
        let l = layout(size)
        let width = Double(size.width), height = Double(size.height), tx = Double(tap.x), ty = Double(tap.y)
        var best: (code: String, distance: Double)?
        for dot in grid.dots {
            let x: Double = width / 2 + (dot.lon - l.midLon) * l.scale
            let y: Double = height / 2 - (dot.lat - l.midLat) * l.scale
            let d: Double = (x - tx) * (x - tx) + (y - ty) * (y - ty)
            if d < (best?.distance ?? 484.0) { best = (dot.code, d) }
        }
        return best?.code
    }

    /// West, east, south, north of what is shown.
    func bounds() -> (west: Double, east: Double, south: Double, north: Double) {
        let all = (airports + places + planes).filter { CLLocationCoordinate2DIsValid($0) }
        guard !whole, !all.isEmpty else { return (-180, 180, -90, 90) }
        var west = all.map(\.longitude).min() ?? -170, east = all.map(\.longitude).max() ?? 180
        var south = all.map(\.latitude).min() ?? -58, north = all.map(\.latitude).max() ?? 80
        west -= 12; east += 12; south -= 10; north += 10
        if east - west < 50 { let mid = (east + west) / 2; west = mid - 25; east = mid + 25 }
        if north - south < 34 { let mid = (north + south) / 2; south = mid - 17; north = mid + 17 }
        return (max(west, -180), min(east, 180), max(south, -90), min(north, 90))
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        guard size.width > 10, size.height > 10 else { return }
        // one scale for both directions; the smaller side of the data is centred and the view filled around it
        let l = layout(size)
        let scale = l.scale, midLon = l.midLon, midLat = l.midLat
        let width = Double(size.width), height = Double(size.height)
        func point(_ lat: Double, _ lon: Double) -> CGPoint {
            CGPoint(x: width / 2 + (lon - midLon) * scale, y: height / 2 - (lat - midLat) * scale)
        }
        let frame = CGRect(origin: .zero, size: size).insetBy(dx: -4, dy: -4)

        if let grid = grid ?? ready {
            let r = min(3.2, max(0.9, scale * DotGrid.step * 0.3))
            var land = Path(), mine = Path(), chosen = Path()
            for dot in grid.dots {
                let p = point(dot.lat, dot.lon)
                guard frame.contains(p) else { continue }
                if dot.code == picked {
                    chosen.addEllipse(in: CGRect(x: p.x - r * 1.4, y: p.y - r * 1.4, width: r * 2.8, height: r * 2.8))
                } else if lit.contains(dot.code) {
                    mine.addEllipse(in: CGRect(x: p.x - r * 1.25, y: p.y - r * 1.25, width: r * 2.5, height: r * 2.5))
                } else {
                    land.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                }
            }
            context.fill(land, with: .color(Board.land))
            context.fill(mine, with: .color(Board.accent))
            context.fill(chosen, with: .color(Board.fg))
        }

        for route in routes {
            var path = Path()
            var last: CGPoint?
            for c in Self.arc(route.from, route.to) {
                let p = point(c.latitude, c.longitude)
                // a route across the date line would be drawn straight across the whole map: lift the pen instead
                if let last, abs(Double(p.x - last.x)) < width / 2 { path.addLine(to: p) } else { path.move(to: p) }
                last = p
            }
            context.stroke(path, with: .color(route.upcoming ? Board.accent : Board.fg.opacity(0.85)),
                           style: StrokeStyle(lineWidth: 1.1, lineCap: .round, dash: [1, 4]))
        }
        for c in airports {
            let p = point(c.latitude, c.longitude)
            context.fill(Path(CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)), with: .color(Board.fg))
        }
        for c in places where CLLocationCoordinate2DIsValid(c) {
            let p = point(c.latitude, c.longitude)
            context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(Board.bg))
            context.stroke(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(Board.fg), lineWidth: 1.5)
        }
        for c in planes where CLLocationCoordinate2DIsValid(c) {
            let p = point(c.latitude, c.longitude)
            context.fill(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(Board.accent))
            context.stroke(Path(ellipseIn: CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16)), with: .color(Board.accent.opacity(0.5)), lineWidth: 1)
        }
    }

    /// Points along the shortest way over the globe from one place to another.
    private static func arc(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D, steps: Int = 40) -> [CLLocationCoordinate2D] {
        func vector(_ c: CLLocationCoordinate2D) -> (Double, Double, Double) {
            let lat = c.latitude * .pi / 180, lon = c.longitude * .pi / 180
            return (cos(lat) * cos(lon), cos(lat) * sin(lon), sin(lat))
        }
        let p = vector(a), q = vector(b)
        let angle = acos(min(1, max(-1, p.0 * q.0 + p.1 * q.1 + p.2 * q.2)))
        guard angle > 0.0001 else { return [a, b] }
        return (0...steps).map { i in
            let t = Double(i) / Double(steps)
            let s1 = sin((1 - t) * angle) / sin(angle), s2 = sin(t * angle) / sin(angle)
            let x = s1 * p.0 + s2 * q.0, y = s1 * p.1 + s2 * q.1, z = s1 * p.2 + s2 * q.2
            return CLLocationCoordinate2D(latitude: atan2(z, (x * x + y * y).squareRoot()) * 180 / .pi, longitude: atan2(y, x) * 180 / .pi)
        }
    }
}
