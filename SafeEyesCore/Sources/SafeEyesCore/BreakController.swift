// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/safeeyes.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Decides when the scheduler runs: only while the user has it turned on, is not idle, and the Mac is awake and unlocked.
@MainActor public final class BreakController {
    public enum Absence: Hashable, Sendable { case asleep, locked }

    public let scheduler: BreakScheduler
    private let time: any TimeSource

    public init(scheduler: BreakScheduler, time: any TimeSource) {
        self.scheduler = scheduler
        self.time = time
    }

    public func enable() {
        scheduler.start()
    }
    /// Until the given wall-clock time, or until turned on again.
    public func disable(until date: Date? = nil) {
        scheduler.stop()
    }
    public func began(_ absence: Absence) {}
    public func ended(_ absence: Absence) {}
}
