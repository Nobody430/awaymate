import Foundation
import PDFKit

struct FlightCandidate: Identifiable, Hashable {
    var id: String { number + "|" + Fmt.apiDate.string(from: date) }
    let number: String
    let date: Date
    let source: String
    let airports: [String]
    /// Filled by the AI extraction
    var departureTime: String? = nil
    var arrivalTime: String? = nil
    var arrivalDayOffset: Int = 0
    var bookingReference: String? = nil
    var aiVerified = false
    var cancelled = false
}

/// Finds flight numbers + dates in free text (booking confirmations, boarding passes, itineraries).
enum FlightTextParser {
    static let airlines: Set<String> = [
        "LX", "WK", "2L", "GM", "DS", "LH", "OS", "SN", "EW", "4U", "EN", "DE", "X3", "U2", "FR", "RK", "W6", "W4", "W9",
        "VY", "IB", "I2", "UX", "V7", "AF", "KL", "HV", "TO", "BA", "VS", "EI", "LS", "BY", "AZ", "TP", "SK", "AY", "DY",
        "D8", "LO", "OK", "A3", "OA", "TK", "PC", "XQ", "EK", "QR", "EY", "SV", "MS", "RJ", "LY", "GF", "WY", "KU", "FZ",
        "G9", "ET", "KQ", "SA", "AT", "UA", "AA", "DL", "AC", "WS", "B6", "AS", "WN", "NK", "F9", "AM", "LA", "AV", "CM",
        "G3", "AD", "CX", "SQ", "TR", "MH", "AK", "TG", "VN", "GA", "PR", "5J", "CI", "BR", "JL", "NH", "KE", "OZ", "CA",
        "MU", "CZ", "HU", "QF", "VA", "NZ", "JQ", "AI", "6E", "BT", "OU", "JU", "FB", "RO", "PS", "KM", "TU", "AH", "3O",
        "MK", "HM", "XR", "XC", "SM", "TB", "OR", "6B", "BJ", "WF", "LG", "FI", "OG", "VL", "EB", "HF", "QS", "Y4", "TS",
        "UL", "PK", "SU", "AR", "JA", "H2", "FO", "JJ", "4M", "XL", "VB", "WM", "Z8", "OB", "5Z", "SY", "WN", "G4", "MX", "S7", "HY", "KC", "J2", "A9", "ZF", "4Y", "DX", "N0", "H4", "8Q", "XY", "J9", "OV", "IZ", "NO",
    ]

    static let keywords = ["flug", "flight", "vol ", "flt", "abflug", "departure", "boarding", "carrier", "vuelo", "volo", "voo",
                           "embarque", "imbarco", "embarquement", "partenza", "salida", "partida", "départ"]

    static let notAirports: Set<String> = [
        "THE", "AND", "FOR", "EUR", "CHF", "USD", "GBP", "GMT", "UTC", "CET", "CEST", "PNR", "MON", "TUE", "WED", "THU",
        "FRI", "SAT", "SUN", "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC", "VON",
        "UND", "DER", "DIE", "DAS", "NUR", "BEI", "MIT", "ZUM", "ZUR", "PDF", "APP", "WEB", "FAQ", "TAX", "VAT", "ETA",
        "ETD", "STD", "STA", "ATD", "ATA", "NEW", "ALL", "NOT", "YOU", "ARE", "OUR", "ADT", "CHD", "INF", "MRS", "MR",
        "OKT", "DEZ", "MAI", "MÄR", "HTML", "WWW", "COM", "SEQ", "PAX", "BAG", "GATE", "FLT", "VIA", "NON", "REF", "TKT",
        "QR", "ECO", "BUS", "FIR", "OPS", "INFO", "NET", "ORG", "API", "SMS", "IBAN",
    ]

    private static let monthPattern = "(jan|feb|f[eé]v|m[aä]r|apr|avr|ma[iy]|jun|jul|aug|ao[uû]|sep|o[ck]t|nov|d[eé][cz]|ene|gen|abr|mag|giu|lug|ago|set|ott|out|dic)"

    private static func month(_ s: String) -> Int? {
        let p = String(s.lowercased().prefix(3))
        let map: [String: Int] = [
            "jan": 1, "feb": 2, "fév": 2, "fev": 2, "mar": 3, "mär": 3, "apr": 4, "avr": 4, "mai": 5, "may": 5,
            "jun": 6, "jul": 7, "aug": 8, "aoû": 8, "aou": 8, "sep": 9, "okt": 10, "oct": 10, "nov": 11,
            "dez": 12, "dec": 12, "déc": 12,
            "ene": 1, "gen": 1, "abr": 4, "mag": 5, "giu": 6, "lug": 7, "ago": 8, "set": 9, "ott": 10, "out": 10, "dic": 12,
        ]
        return map[p]
    }

    private static let monthNames = [
        "january", "januar", "janvier", "february", "februar", "février", "fevrier", "march", "märz", "maerz", "mars",
        "april", "avril", "may", "mai", "june", "juni", "july", "juli", "august", "août", "aout", "september", "septembre",
        "october", "oktober", "octobre", "november", "novembre", "december", "dezember", "décembre", "decembre",
        "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "setiembre", "octubre",
        "noviembre", "diciembre", "gennaio", "febbraio", "aprile", "maggio", "giugno", "luglio", "settembre", "ottobre",
        "dicembre", "janeiro", "fevereiro", "março", "marco", "maio", "junho", "julho", "setembro", "outubro", "novembro",
        "dezembro",
    ]

    private static func isMonthWord(_ word: String) -> Bool {
        let w = word.lowercased()
        // "out" and "set" are also ordinary English words: only taken as months when written out further
        return w.count >= 3 && !["out", "set"].contains(w) && monthNames.contains { $0.hasPrefix(w) }
    }

    static func parse(_ raw: String, source: String, reference: Date = Date()) -> [FlightCandidate] {
        // Text from outside (a mail, a file) is cut to a size every step below handles in a moment, whatever it
        // contains: no mail can make the app hang.
        let text = DocumentText.bounded(raw, 200_000).replacingOccurrences(of: "\u{00A0}", with: " ")
        let ns = text as NSString
        // in the order of the text, so the date closest to a flight number is found without going through all of them
        let dates = findDates(text, reference: reference).sorted { $0.location < $1.location }
        guard !dates.isEmpty else { return [] }

        let flightRegex = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9])([A-Z][A-Z0-9]|[0-9][A-Z])[ -]?(\\d{1,4})(?![0-9])")
        var result: [String: FlightCandidate] = [:]

        for m in flightRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let code = ns.substring(with: m.range(at: 1))
            let digits = ns.substring(with: m.range(at: 2))
            let contextStart = max(0, m.range.location - 60)
            let context = ns.substring(with: NSRange(location: contextStart, length: m.range.location - contextStart)).lowercased()
            let known = airlines.contains(code)
            guard known || keywords.contains(where: { context.contains($0) }) else { continue }

            var low = 0, high = dates.count
            while low < high {
                let mid = (low + high) / 2
                if dates[mid].location < m.range.location { low = mid + 1 } else { high = mid }
            }
            // the last date before the flight number and the first one after it
            let nearest = [low - 1, low].filter { dates.indices.contains($0) }.map { dates[$0] }
                .min { abs($0.location - m.range.location) < abs($1.location - m.range.location) }
            guard let date = nearest, abs(date.location - m.range.location) < 700 else { continue }

            let number = code + String(Int(digits) ?? 0)
            let candidate = FlightCandidate(number: number, date: date.date, source: source,
                                            airports: airports(near: m.range.location, in: ns))
            if result[candidate.id] == nil { result[candidate.id] = candidate }
        }
        return result.values.sorted { $0.date < $1.date }
    }

    private static let airportRegex = try! NSRegularExpression(pattern: "(?<![A-Za-z])([A-Z]{3})(?![A-Za-z])")

    private static func airports(near location: Int, in ns: NSString) -> [String] {
        let start = max(0, location - 200)
        let length = min(ns.length - start, 450)
        let snippet = ns.substring(with: NSRange(location: start, length: length))
        let regex = airportRegex
        let sns = snippet as NSString
        var codes: [String] = []
        for m in regex.matches(in: snippet, range: NSRange(location: 0, length: sns.length)) {
            let c = sns.substring(with: m.range(at: 1))
            if !notAirports.contains(c) && !codes.contains(c) { codes.append(c) }
            if codes.count == 2 { break }
        }
        return codes
    }

    private struct FoundDate { let date: Date; let location: Int }

    private static func findDates(_ text: String, reference: Date) -> [FoundDate] {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        var found: [FoundDate] = []
        // dates in mails are Gregorian – also on a phone whose own calendar counts years differently
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current

        func make(_ d: Int, _ m: Int, _ y: Int?, at loc: Int) {
            guard (1...31).contains(d), (1...12).contains(m) else { return }
            var year = y ?? cal.component(.year, from: reference)
            if year < 100 { year += 2000 }
            guard (2000...2100).contains(year) else { return }
            guard var date = cal.date(from: DateComponents(year: year, month: m, day: d, hour: 12)) else { return }
            if y == nil, date < reference.addingTimeInterval(-60 * 86400),
               let next = cal.date(byAdding: .year, value: 1, to: date) { date = next }
            // Calendar.date normalizes impossible dates such as 30 February to a day in March.
            guard cal.component(.month, from: date) == m, cal.component(.day, from: date) == d else { return }
            found.append(FoundDate(date: date, location: loc))
        }

        func each(_ pattern: String, _ handler: (NSTextCheckingResult) -> Void) {
            let regex = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
            regex.matches(in: text, range: full).forEach(handler)
        }
        func group(_ m: NSTextCheckingResult, _ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }

        // 12.11.2026, 12/11/26
        // with slashes, US mails write month/day: 11/25/2026. Taken that way when the day cannot be the first number,
        // or when the iPhone is set to the US and both readings are possible.
        let usFirst = Locale.current.region?.identifier == "US"
        each("(?<![0-9])([0-9]{1,2})[./]([0-9]{1,2})[./]([0-9]{4}|[0-9]{2})(?![0-9])") { m in
            let a = group(m, 1).flatMap { Int($0) } ?? 0, b = group(m, 2).flatMap { Int($0) } ?? 0
            let slash = ns.substring(with: m.range).contains("/")
            let monthFirst = slash && a <= 12 && (b > 12 || usFirst)
            make(monthFirst ? b : a, monthFirst ? a : b, group(m, 3).flatMap { Int($0) }, at: m.range.location)
        }
        // 2026-11-12
        each("(?<![0-9])([0-9]{4})-([0-9]{2})-([0-9]{2})(?![0-9])") { m in
            make((group(m, 3).flatMap { Int($0) } ?? 0), (group(m, 2).flatMap { Int($0) } ?? 0), group(m, 1).flatMap { Int($0) }, at: m.range.location)
        }
        // 12. November 2026, 12 Nov 26, 12NOV
        // also "12 de noviembre de 2026"
        each("(?<![0-9.])([0-9]{1,2})\\.?\\s?(?:de\\s+)?(\(monthPattern)[a-zäéûç]{0,9})\\.?,?\\s?(?:de\\s+)?([0-9]{4}|[0-9]{2})?(?![0-9:])") { m in
            guard let word = group(m, 2), isMonthWord(word), let mo = month(word) else { return }
            make((group(m, 1).flatMap { Int($0) } ?? 0), mo, group(m, 4).flatMap { Int($0) }, at: m.range.location)
        }
        // November 12, 2026
        // Only where a word begins, and no longer than a month name is: without both, a long run of letters made
        // the search start over at every "jan" inside it and took minutes.
        each("(?<![a-zäéû])(\(monthPattern)[a-zäéû]{0,9})\\.?\\s([0-9]{1,2}),?\\s([0-9]{4})") { m in
            guard let word = group(m, 1), isMonthWord(word), let mo = month(word) else { return }
            make((group(m, 3).flatMap { Int($0) } ?? 0), mo, group(m, 4).flatMap { Int($0) }, at: m.range.location)
        }
        return found
    }
}

/// Extracts readable text from PDFs, .eml and HTML files.
enum DocumentText {
    static func extract(from url: URL) -> String? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        if ext == "pdf" { return PDFDocument(url: url)?.string }
        guard let data = try? Data(contentsOf: url) else { return nil }
        var text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        if ext == "eml" || text.contains("Content-Transfer-Encoding") { text = decodeMIME(text) }
        return stripHTML(text)
    }

    /// Text from outside is cut to a size that every step here handles quickly, whatever it contains.
    static func bounded(_ s: String, _ max: Int = 400_000) -> String {
        guard max > 0 else { return "" }
        guard s.utf16.count > max else { return s }
        return String(decoding: s.utf16.prefix(max), as: UTF16.self)
    }

    /// Removes <style>…</style> and <script>…</script> in one pass (a pattern would crawl on a mail made to slow it down).
    private static func withoutBlocks(_ s: String) -> String {
        let ns = s as NSString
        var out = "", at = 0
        while at < ns.length {
            let open = ns.range(of: "<(style|script)\\b", options: [.regularExpression, .caseInsensitive], range: NSRange(location: at, length: ns.length - at))
            guard open.location != NSNotFound else { break }
            let tag = ns.substring(with: NSRange(location: open.location + 1, length: open.length - 1))
            let close = ns.range(of: "</" + tag, options: .caseInsensitive, range: NSRange(location: open.location, length: ns.length - open.location))
            guard close.location != NSNotFound else { break }
            out += ns.substring(with: NSRange(location: at, length: open.location - at)) + " "
            let end = ns.range(of: ">", range: NSRange(location: close.location, length: ns.length - close.location))
            at = end.location == NSNotFound ? ns.length : end.location + 1
        }
        return out + (at < ns.length ? ns.substring(from: at) : "")
    }

    private static let tagWithAttribute = try! NSRegularExpression(pattern: "<[a-zA-Z][a-zA-Z0-9]{0,20}\\s{1,20}[a-zA-Z:-]{1,40}\\s{0,5}=")

    /// Tags with attributes, however long – also a link with a very long address or a picture written into the mail
    /// itself, which the bounded patterns do not reach – cut out in one pass from the front. Left in, such a tag used
    /// up the room the mail's real text gets when it is read. Only what clearly is a tag (a name followed by an
    /// attribute) is cut, up to its ">". It has to run while every tag still has its own ">": afterwards the next
    /// ">" could be any later one in the text, and real text would go with the tag.
    private static func withoutLongTags(_ s: String) -> String {
        let ns = s as NSString
        var out = "", at = 0
        while at < ns.length {
            let open = tagWithAttribute.rangeOfFirstMatch(in: s, options: [], range: NSRange(location: at, length: ns.length - at))
            guard open.location != NSNotFound else { break }
            let end = ns.range(of: ">", range: NSRange(location: open.location, length: ns.length - open.location))
            guard end.location != NSNotFound else { break }
            out += ns.substring(with: NSRange(location: at, length: open.location - at)) + " "
            at = end.location + 1
        }
        return out + (at < ns.length ? ns.substring(from: at) : "")
    }

    static func decodeMIME(_ whole: String) -> String {
        let raw = bounded(whole, 4_000_000)
        var out = decodeQuotedPrintable(raw)
        let regex = try! NSRegularExpression(
            pattern: "Content-Transfer-Encoding:\\s*base64[^\\n]*\\n(?:[ \\t]*[^\\s][^\\n]*\\n){0,40}?\\s*\\n([A-Za-z0-9+/=\\r\\n]+)",
            options: [.caseInsensitive])
        let ns = raw as NSString
        for m in regex.matches(in: raw, range: NSRange(location: 0, length: ns.length)) {
            let blob = ns.substring(with: m.range(at: 1)).components(separatedBy: .whitespacesAndNewlines).joined()
            if let data = Data(base64Encoded: blob),
               let s = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
                out += "\n" + s
            }
        }
        return out
    }

    static func decodeQuotedPrintable(_ s: String) -> String {
        let joined = s.replacingOccurrences(of: "=\r\n", with: "").replacingOccurrences(of: "=\n", with: "")
        var bytes: [UInt8] = []
        let chars = Array(joined.utf8)
        var i = 0
        while i < chars.count {
            if chars[i] == UInt8(ascii: "="), i + 2 < chars.count,
               let v = UInt8(String(bytes: chars[(i + 1)...(i + 2)], encoding: .ascii) ?? "", radix: 16) {
                bytes.append(v)
                i += 3
            } else {
                bytes.append(chars[i])
                i += 1
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    static func stripHTML(_ whole: String) -> String {
        let s = bounded(whole, 1_500_000)
        // Every pattern here stops at the next "<" and after a bounded length: an unclosed "<" must not make the
        // search run to the end of the text again and again (one such mail stalled every mail check).
        guard s.range(of: "<[a-zA-Z/][^<>]{0,2000}>", options: .regularExpression) != nil else { return s }
        var t = withoutBlocks(s)
        t = t.replacingOccurrences(of: "(?i)<br\\s*/?>|</p>|</tr>|</div>|</h\\d>|</li>", with: "\n", options: .regularExpression)
        t = withoutLongTags(t)
        t = t.replacingOccurrences(of: "<[^<>]{1,2000}>", with: " ", options: .regularExpression)
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'",
                        "&ndash;": "–", "&mdash;": "—", "&rarr;": "→", "&auml;": "ä", "&ouml;": "ö", "&uuml;": "ü",
                        "&Auml;": "Ä", "&Ouml;": "Ö", "&Uuml;": "Ü", "&szlig;": "ß"]
        for (k, v) in entities { t = t.replacingOccurrences(of: k, with: v) }
        return t.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
    }
}
