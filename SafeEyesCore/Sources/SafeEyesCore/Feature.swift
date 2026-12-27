// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum BreakDecision: Equatable, Sendable { case proceed, skip, postpone(Duration) }
public enum BreakStage: Sendable { case warning, start }
public enum BreakOutcome: Sendable { case completed, skipped, postponed }

/// Takes part in breaks. Replaces the original's plugins.
@MainActor public protocol Feature: AnyObject {
    /// The same id as the Safe Eyes plugin.
    var id: String { get }
    /// Turned on in the settings.
    var isEnabled: Bool { get }
    /// Whether a break's own `plugins` list can turn this feature on or off for that break.
    var allowsBreakOverride: Bool { get }
    /// Breaks are running again, after a start, or after the user was away.
    func started()
    /// Turned off, or paused while the user is away.
    func stopped()
    func nextBreakUpdated(_ b: Break, at date: Date)
    /// Decides only; must have no side effects. Postpone is valid only at `.start`.
    func decide(_ b: Break, at stage: BreakStage, requestedByUser: Bool) -> BreakDecision
    /// Every feature agreed to the warning.
    func warningStarted(_ b: Break)
    /// Changes what the break screen shows, just before it appears.
    func prepare(_ screen: inout BreakScreenModel)
    /// Every feature agreed to the break.
    func breakStarted(_ b: Break)
    func countdown(remaining: Int, elapsed: Int)
    func stopBreak(_ outcome: BreakOutcome)
}

public extension Feature {
    var isEnabled: Bool { true }
    var allowsBreakOverride: Bool { true }
    func started() {}
    func stopped() {}
    func nextBreakUpdated(_ b: Break, at date: Date) {}
    func decide(_ b: Break, at stage: BreakStage, requestedByUser: Bool) -> BreakDecision { .proceed }
    func warningStarted(_ b: Break) {}
    func prepare(_ screen: inout BreakScreenModel) {}
    func breakStarted(_ b: Break) {}
    func countdown(remaining: Int, elapsed: Int) {}
    func stopBreak(_ outcome: BreakOutcome) {}
}
