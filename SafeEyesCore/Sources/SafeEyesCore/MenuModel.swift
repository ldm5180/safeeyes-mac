// Rules ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/plugins/trayicon/plugin.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum MenuAction: Equatable, Sendable {
    case enable
    /// Nil means until turned on again or restarted.
    case disable(seconds: Int?)
    /// Nil means whichever type is next.
    case takeBreak(BreakType?)
    case openAtLogin, settings, about, quit
}

public struct MenuItem: Equatable, Sendable {
    public var title: String
    public var action: MenuAction?
    public var isEnabled = true
    public var isChecked = false
    public var children: [MenuItem] = []

    public static let separator = MenuItem(title: "-")
    public var isSeparator: Bool { self == .separator }
}

public struct MenuStatus: Sendable {
    public var state = BreakScheduler.State.waiting
    public var isEnabled = true
    public var disabledUntil: Date?
    public var hasShortBreaks = true
    public var hasLongBreaks = true
    public var nextShort: Date?
    public var nextLong: Date?
    public var opensAtLogin = false

    public init() {}
}

/// What the menu bar item shows, and what can be chosen in it.
public struct MenuModel {
    public let items: [MenuItem]
    /// The time beside the icon. Empty if turned off.
    public let title: String

    /// `settings` are those of the `trayicon` feature.
    public init(_ status: MenuStatus, settings: [String: JSONValue] = [:], formatTime: (Date) -> String) {
        let hasBreaks = status.hasShortBreaks || status.hasLongBreaks
        let isLocked = status.state == .warning || status.state == .onBreak
        let canTakeBreak = status.state == .waiting
        let allowsDisabling = settings["allow_disabling"]?.bool ?? true

        var items = [MenuItem(title: Self.summary(status, formatTime), isEnabled: false), .separator]
        if allowsDisabling {
            items += [
                MenuItem(title: "Enable", action: .enable, isEnabled: hasBreaks && !status.isEnabled),
                MenuItem(title: "Disable", isEnabled: hasBreaks && status.isEnabled && !isLocked, children: Self.disableItems(settings)),
            ]
        }
        items += [
            MenuItem(title: "Take a Break Now", isEnabled: hasBreaks && canTakeBreak, children: [
                MenuItem(title: "Any Break", action: .takeBreak(nil)),
                MenuItem(title: "Short Break", action: .takeBreak(.short), isEnabled: status.hasShortBreaks),
                MenuItem(title: "Long Break", action: .takeBreak(.long), isEnabled: status.hasLongBreaks),
            ]),
            .separator,
            MenuItem(title: "Open at Login", action: .openAtLogin, isChecked: status.opensAtLogin),
            MenuItem(title: "Settings…", action: .settings, isEnabled: !isLocked),
            MenuItem(title: "About", action: .about),
        ]
        if allowsDisabling { items.append(MenuItem(title: "Quit", action: .quit, isEnabled: !isLocked)) }
        self.items = items

        let shown = settings["show_long_time_in_tray"]?.bool == true ? status.nextLong ?? status.nextShort : status.next
        title = settings["show_time_in_tray"]?.bool == true ? shown.map(formatTime) ?? "" : ""
    }

    /// Whether an action can be chosen now. Check before acting: the menu may have been open for a while.
    public func allows(_ action: MenuAction) -> Bool {
        // A link can ask for any length of time, not only those in the menu.
        if case .disable(.some) = action { return allows(.disable(seconds: nil)) }
        return items.contains { item in
            item.isEnabled && (item.action == action || item.children.contains { $0.isEnabled && $0.action == action })
        }
    }

    private static func summary(_ status: MenuStatus, _ formatTime: (Date) -> String) -> String {
        guard status.hasShortBreaks || status.hasLongBreaks else { return "No breaks available" }
        guard status.isEnabled else {
            return "Disabled until " + (status.disabledUntil.map(formatTime) ?? "restart")
        }
        if status.state == .onBreak { return "On a break" }
        if status.state == .resting { return "Paused while you're away" }
        guard let next = status.next else { return "No breaks available" }
        guard let long = status.nextLong else { return "Next break at \(formatTime(next))" }
        // A long break replaces a short one that is due at the same time.
        if long == next { return "Next long break at \(formatTime(long))" }
        return "Next breaks at \(formatTime(next))/\(formatTime(long))"
    }

    private static func disableItems(_ settings: [String: JSONValue]) -> [MenuItem] {
        let options = settings["disable_options"]?.array?.compactMap(DisableOption.init) ?? DisableOption.defaults
        return options.map { MenuItem(title: $0.title, action: .disable(seconds: $0.seconds)) }
            + [MenuItem(title: "Until Restart", action: .disable(seconds: nil))]
    }
}

private extension MenuStatus {
    var next: Date? { [nextShort, nextLong].compactMap(\.self).min() }
}

private struct DisableOption {
    let count: Int
    let unit: String
    let secondsPerUnit: Int

    static let defaults = [DisableOption(30, "minute"), DisableOption(1, "hour"), DisableOption(2, "hour"), DisableOption(3, "hour")]
        .compactMap(\.self)

    init?(_ count: Int, _ unit: String) {
        let units = ["second": 1, "minute": 60, "hour": 3600]
        let singular = unit.lowercased().hasSuffix("s") ? String(unit.lowercased().dropLast()) : unit.lowercased()
        guard let secondsPerUnit = units[singular] else { return nil }
        (self.count, self.unit, self.secondsPerUnit) = (count, singular.capitalized, secondsPerUnit)
    }

    init?(_ value: JSONValue) {
        guard let object = value.object, let count = object["time"]?.int(from: 1), let unit = object["unit"]?.string else { return nil }
        self.init(count, unit)
    }

    var seconds: Int { count * secondsPerUnit }
    var title: String { "For \(count) \(unit)\(count == 1 ? "" : "s")" }
}
