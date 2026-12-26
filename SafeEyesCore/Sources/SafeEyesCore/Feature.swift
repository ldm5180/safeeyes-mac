// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum BreakDecision: Equatable, Sendable { case proceed, skip, postpone(Duration) }
public enum BreakStage: Sendable { case warning, start }
public enum BreakOutcome: Sendable { case completed, skipped, postponed }

/// Takes part in breaks. Replaces the original's plugins.
@MainActor public protocol Feature: AnyObject {
    /// The same id as the Safe Eyes plugin.
    var id: String { get }
    func nextBreakUpdated(_ b: Break, at date: Date)
    /// Decides only; must have no side effects. Postpone is valid only at `.start`.
    func decide(_ b: Break, at stage: BreakStage, requestedByUser: Bool) -> BreakDecision
    /// Every feature agreed to the warning.
    func warningStarted(_ b: Break)
    /// Every feature agreed to the break.
    func breakStarted(_ b: Break)
    func countdown(remaining: Int, elapsed: Int)
    func stopBreak(_ outcome: BreakOutcome)
}

public extension Feature {
    func nextBreakUpdated(_ b: Break, at date: Date) {}
    func decide(_ b: Break, at stage: BreakStage, requestedByUser: Bool) -> BreakDecision { .proceed }
    func warningStarted(_ b: Break) {}
    func breakStarted(_ b: Break) {}
    func countdown(remaining: Int, elapsed: Int) {}
    func stopBreak(_ outcome: BreakOutcome) {}
}
