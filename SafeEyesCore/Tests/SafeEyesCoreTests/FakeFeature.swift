// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
@testable import SafeEyesCore

/// Records what the scheduler tells it, with the time.
@MainActor final class FakeFeature: Feature {
    let id: String
    let time: FakeTimeSource
    var isEnabled = true
    var allowsBreakOverride = true
    var log: [String] = []
    var updates: [String] = []
    var countdowns: [Int] = []
    var decision: (BreakStage, Bool) -> BreakDecision = { _, _ in .proceed }

    init(id: String = "fake", time: FakeTimeSource) { (self.id, self.time) = (id, time) }

    func nextBreakUpdated(_ b: Break, at date: Date) {
        updates.append("\(b.name) at \(date.formatted(Date.ISO8601FormatStyle().time(includingFractionalSeconds: false)).replacing("Z", with: ""))")
    }
    func decide(_ b: Break, at stage: BreakStage, requestedByUser: Bool) -> BreakDecision { decision(stage, requestedByUser) }
    func warningStarted(_ b: Break) { log.append("\(time.clock) warning \(b.name)") }
    func breakStarted(_ b: Break) { log.append("\(time.clock) start \(b.name)") }
    func countdown(remaining: Int, elapsed: Int) { countdowns.append(remaining) }
    func stopBreak(_ outcome: BreakOutcome) { log.append("\(time.clock) \(outcome)") }
}
