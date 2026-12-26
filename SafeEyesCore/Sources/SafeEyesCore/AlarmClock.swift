// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Runs actions at their deadlines, using a single timer that the app provides.
/// Timers can fire early, late or not at all during sleep, so every check looks at the clocks again.
@MainActor public final class AlarmClock: TimeSource {
    private let wallClock: () -> Date
    private let monotonicClock: () -> Duration
    private let setTimer: (Double?) -> Void
    private var alarms: [Alarm] = []

    /// `setTimer` must arrange one call to `check` after that many seconds, replacing the previous one. Nil stops it.
    public init(now: @escaping () -> Date, uptime: @escaping () -> Duration, setTimer: @escaping (Double?) -> Void) {
        (wallClock, monotonicClock, self.setTimer) = (now, uptime, setTimer)
    }

    public var now: Date { wallClock() }
    public var uptime: Duration { monotonicClock() }

    public func schedule(at deadline: Deadline, _ action: @escaping @MainActor () -> Void) -> any Cancellable {
        let alarm = Alarm(deadline, action) { [weak self] alarm in
            self?.alarms.removeAll { $0 === alarm }
            self?.resetTimer()
        }
        alarms.append(alarm)
        resetTimer()
        return alarm
    }

    /// Call when the timer fires, after waking, and when the system time changes.
    public func check() {
        // Only what is due now, so that an action that keeps adding alarms can't block the app.
        for alarm in alarms.filter({ delay(of: $0) <= 0 }).sorted(by: { delay(of: $0) < delay(of: $1) }) {
            // An earlier action may have cancelled it.
            guard let index = alarms.firstIndex(where: { $0 === alarm }) else { continue }
            alarms.remove(at: index)
            alarm.action()
        }
        resetTimer()
    }

    private func resetTimer() {
        setTimer(alarms.map(delay).min().map { max(0, $0) })
    }

    private func delay(of alarm: Alarm) -> Double {
        switch alarm.deadline {
        case .elapsed(let at): (at - uptime) / .seconds(1)
        case .wall(let at): at.timeIntervalSince(now)
        }
    }

    private final class Alarm: Cancellable {
        let deadline: Deadline
        let action: @MainActor () -> Void
        private let onCancel: (Alarm) -> Void

        init(_ deadline: Deadline, _ action: @escaping @MainActor () -> Void, onCancel: @escaping (Alarm) -> Void) {
            (self.deadline, self.action, self.onCancel) = (deadline, action, onCancel)
        }

        func cancel() { onCancel(self) }
    }
}
