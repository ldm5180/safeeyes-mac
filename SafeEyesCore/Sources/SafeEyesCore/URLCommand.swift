// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public extension MenuAction {
    /// What a `safeeyesmac:` link asks for, such as `safeeyesmac://disable?minutes=30`. Nil if it isn't valid.
    /// Any app or web page can open a link, so there is none for quitting, and the menu's own rules still apply.
    init?(url: URL) {
        guard url.scheme?.lowercased() == "safeeyesmac", url.path().isEmpty,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        func value(_ name: String) -> String? { parts.queryItems?.first { $0.name == name }?.value }

        switch (parts.host?.lowercased(), value("type"), value("minutes")) {
        case ("take-break", nil, nil): self = .takeBreak(nil)
        case ("take-break", "short", nil): self = .takeBreak(.short)
        case ("take-break", "long", nil): self = .takeBreak(.long)
        case ("enable", nil, nil): self = .enable
        case ("disable", nil, nil): self = .disable(seconds: nil)
        case ("disable", nil, let minutes?):
            // At most a day.
            guard let minutes = Int(minutes), (1...1440).contains(minutes) else { return nil }
            self = .disable(seconds: minutes * 60)
        case ("settings", nil, nil): self = .settings
        default: return nil
        }
    }
}
