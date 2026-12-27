// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/safeeyes.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Decides when the scheduler runs: only while the user has it turned on, is not idle, and the Mac is awake and unlocked.
@MainActor public final class BreakController {
    public enum Absence: Hashable, Sendable { case asleep, locked }

    public let scheduler: BreakScheduler
    private let time: any TimeSource
    public private(set) var isEnabled = false
    /// When breaks come back by themselves after being turned off.
    public private(set) var disabledUntil: Date?
    private var isIdle = false
    private var absences: Set<Absence> = []
    private var reenable: (any Cancellable)?

    public init(scheduler: BreakScheduler, time: any TimeSource) {
        self.scheduler = scheduler
        self.time = time
    }

    /// `nextBreakAt` is a value of `TimeSource.uptime`. Without it, a full interval starts.
    public func enable(nextBreakAt: Duration? = nil) {
        reenable?.cancel()
        isEnabled = true
        disabledUntil = nil
        isIdle = false
        startIfPossible(nextBreakAt: nextBreakAt)
    }

    /// Until the given wall-clock time, or until turned on again.
    public func disable(until date: Date? = nil) {
        reenable?.cancel()
        isEnabled = false
        disabledUntil = date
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
        isIdle = true
        scheduler.stop(resting: true)
        return true
    }

    func idleEnded(after period: Duration) {
        isIdle = false
        if isEnabled && absences.isEmpty { scheduler.start(afterIdle: period) }
    }

    private func startIfPossible(nextBreakAt: Duration? = nil) {
        // While idle, Smart Pause resumes instead, once the user is back.
        if isEnabled && !isIdle && absences.isEmpty { scheduler.start(nextBreakAt: nextBreakAt) }
    }
}
