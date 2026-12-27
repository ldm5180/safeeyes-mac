// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/plugins/limitconsecutiveskipping/plugin.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later

/// Takes Skip and Postpone away after too many breaks in a row were cut short.
@MainActor public final class SkipLimit: Feature {
    public let id = "limitconsecutiveskipping"
    public let isEnabled: Bool
    /// How many breaks in a row were cut short.
    public private(set) var skipped = 0
    private let allowed: Int

    /// `skipped` continues an earlier count.
    public init(_ config: FeatureConfig, skipped: Int = 0) {
        self.skipped = max(0, skipped)
        isEnabled = config.enabled
        allowed = config.settings["number_of_allowed_skips_in_a_row"]?.int(from: 0) ?? 2
    }

    public func prepare(_ screen: inout BreakScreenModel) {
        if skipped >= allowed { screen.canEndEarly = false }
        if skipped > 0 { screen.notes.append("Skipped or postponed \(skipped) of \(allowed) breaks in a row") }
    }

    public func stopBreak(_ outcome: BreakOutcome) {
        skipped = outcome == .completed ? 0 : skipped + 1
    }
}
