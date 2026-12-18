import UIKit

/// Small guards for values that come from outside (servers, files, mails).
enum Safe {
    /// A whole number from any decimal number. Swift stops the app on "not a number" or on absurdly large values –
    /// a broken answer from a server must not be able to do that.
    static func int(_ v: Double) -> Int {
        guard v.isFinite else { return 0 }
        return Int(max(-1e12, min(1e12, v)))
    }

    /// Only ordinary web links may be opened from text that others can write (a booking's link, notes).
    static func web(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && !(url.host ?? "").isEmpty && url.user == nil && url.password == nil
    }

    /// Copies something private (a booking code): it stays on this phone and is gone from the clipboard after ten minutes.
    static func copyPrivate(_ text: String) {
        UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: text]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)])
    }
}
