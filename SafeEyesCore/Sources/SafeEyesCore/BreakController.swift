// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/safeeyes.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Decides when the scheduler runs: only while the user has it turned on, is not idle, and the Mac is awake and unlocked.
@MainActor public final class BreakController {
    public enum Absence: Hashable, Sendable { case asleep, locked }

    public let scheduler: BreakScheduler
    private let time: any TimeSource
    private var isEnabled = false
    private var absences: Set<Absence> = []
    private var reenable: (any Cancellable)?

    public init(scheduler: BreakScheduler, time: any TimeSource) {
        self.scheduler = scheduler
        self.time = time
    }

    public func enable() {
        reenable?.cancel()
        isEnabled = true
        startIfPossible()
    }
    /// Until the given wall-clock time, or until turned on again.
    public func disable(until date: Date? = nil) {
        reenable?.cancel()
        isEnabled = false
        scheduler.stop()
        reenable = date.map { time.schedule(at: .wall($0)) { [weak self] in self?.enable() } }
    }
    public func began(_ absence: Absence) {
        absences.insert(absence)
        scheduler.stop(resting: true)
    }
    public func ended(_ absence: Absence) {
        // Waking and unlocking often both arrive, in either order and more than once.
        guard absences.remove(absence) != nil else { return }
        startIfPossible()
    }

    /// Pauses while the user is idle. Only possible while waiting; returns whether it did.
    func idleBegan() -> Bool {
        guard scheduler.state == .waiting else { return false }
        scheduler.stop(resting: true)
        return true
    }

    func idleEnded(after period: Duration) {
        scheduler.start(nextBreakAt: scheduler.nextBreakAt.map { $0 + period })
    }

    private func startIfPossible() {
        if isEnabled && absences.isEmpty { scheduler.start() }
    }
}
