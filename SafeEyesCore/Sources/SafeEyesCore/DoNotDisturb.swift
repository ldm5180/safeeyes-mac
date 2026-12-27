// Rules ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/plugins/donotdisturb/plugin.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later

/// Skips a break that would come at a bad moment.
@MainActor public final class DoNotDisturb: Feature {
    public enum Reason: Sendable { case app, fullScreen, call, battery }

    public let id = "donotdisturb"
    public let isEnabled: Bool
    /// Lowercase bundle IDs.
    private let neverDisturb, alwaysInterrupt: Set<String>
    private let duringCalls, onBattery: Bool
    private let surroundings: () -> Surroundings
    private let onSkip: (Reason) -> Void

    /// `onSkip` is for the log.
    public init(_ config: FeatureConfig, surroundings: @escaping () -> Surroundings, onSkip: @escaping (Reason) -> Void = { _ in }) {
        isEnabled = config.enabled
        neverDisturb = Self.apps(config.settings["skip_break_windows"])
        alwaysInterrupt = Self.apps(config.settings["take_break_windows"])
        duringCalls = config.settings["while_in_call"]?.bool ?? true
        onBattery = config.settings["while_on_battery"]?.bool ?? false
        (self.surroundings, self.onSkip) = (surroundings, onSkip)
    }

    public func decide(_ b: Break, at stage: BreakStage, requestedByUser: Bool) -> BreakDecision {
        guard let reason = reason(surroundings()) else { return .proceed }
        onSkip(reason)
        return .skip
    }

    private func reason(_ now: Surroundings) -> Reason? {
        let app = now.frontBundleID?.lowercased() ?? ""
        if neverDisturb.contains(app) { return .app }
        if now.isFullScreen && !alwaysInterrupt.contains(app) { return .fullScreen }
        if duringCalls && now.isInCall { return .call }
        if onBattery && now.isOnBattery { return .battery }
        return nil
    }

    /// Separated by spaces, as in the original.
    private static func apps(_ list: JSONValue?) -> Set<String> {
        Set((list?.string ?? "").lowercased().split(whereSeparator: \.isWhitespace).map(String.init))
    }
}
