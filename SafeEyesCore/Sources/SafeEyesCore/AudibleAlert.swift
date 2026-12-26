// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/plugins/audiblealert/plugin.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later

public enum AlertSound: Sendable { case beforeBreak, afterBreak }

/// Plays a sound at the warning and when a break has run its course.
@MainActor public final class AudibleAlert: Feature {
    public let id = "audiblealert"
    public let isEnabled: Bool
    private let before, after: Bool
    private let volume: Double
    private let play: (AlertSound, Double) -> Void

    /// `play` gets the sound and its volume, from 0 to 1.
    public init(_ config: FeatureConfig, play: @escaping (AlertSound, Double) -> Void) {
        isEnabled = config.enabled
        before = config.settings["pre_break_alert"]?.bool ?? true
        after = config.settings["post_break_alert"]?.bool ?? true
        volume = Double(min(100, max(0, config.settings["volume"]?.int(from: -1_000_000) ?? 100))) / 100
        self.play = play
    }

    public func warningStarted(_ b: Break) {
        if before { playSound(.beforeBreak) }
    }

    public func stopBreak(_ outcome: BreakOutcome) {
        if after && outcome == .completed { playSound(.afterBreak) }
    }

    private func playSound(_ sound: AlertSound) {
        if volume > 0 { play(sound, volume) }
    }
}
