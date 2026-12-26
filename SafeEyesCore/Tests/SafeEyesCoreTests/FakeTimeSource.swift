// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

/// Runs a day of timers instantly. Starts at 13:00:00 UTC, like the original tests.
@MainActor final class FakeTimeSource: TimeSource {
    final class Timer: Cancellable {
        let deadline: Deadline
        let action: @MainActor () -> Void
        var isDone = false
        init(_ deadline: Deadline, _ action: @escaping @MainActor () -> Void) { (self.deadline, self.action) = (deadline, action) }
        func cancel() { isDone = true }
    }

    var now = Date(timeIntervalSince1970: 1_724_590_800)  // 2024-08-25 13:00:00 UTC
    var uptime = Duration.seconds(1000)
    private var timers: [Timer] = []
    var pendingCount: Int { timers.count { !$0.isDone } }

    func schedule(at deadline: Deadline, _ action: @escaping @MainActor () -> Void) -> any Cancellable {
        let timer = Timer(deadline, action)
        timers.append(timer)
        return timer
    }

    func advance(by seconds: Double) {
        var left = seconds
        while let next = timers.filter({ !$0.isDone }).min(by: { delay(of: $0) < delay(of: $1) }), delay(of: next) <= left {
            let wait = delay(of: next)
            pass(wait)
            left -= wait
            timers.removeAll { $0 === next }
            next.action()
        }
        timers.removeAll(where: \.isDone)
        pass(left)
    }

    /// Time passes but timers don't run until afterwards, as when the Mac sleeps or is busy.
    func freeze(for seconds: Double) {
        pass(seconds)
        advance(by: 0)
    }

    func changeClock(by seconds: Double) { now += seconds }

    var clock: String { now.formatted(Date.ISO8601FormatStyle().time(includingFractionalSeconds: false)).replacing("Z", with: "") }

    private func pass(_ seconds: Double) {
        now += seconds
        uptime += .seconds(seconds)
    }

    private func delay(of timer: Timer) -> Double {
        switch timer.deadline {
        case .elapsed(let at): max(0, (at - uptime) / .seconds(1))
        case .wall(let at): max(0, at.timeIntervalSince(now))
        }
    }
}

@MainActor @Test func fakeTimeRunsTimersInOrderAtTheirDeadlines() {
    let time = FakeTimeSource()
    let start = time.uptime
    var log: [String] = []
    _ = time.schedule(at: .elapsed(start + .seconds(20))) { log.append("b \(time.clock)") }
    _ = time.schedule(at: .wall(time.now + 10)) {
        log.append("a \(time.clock)")
        _ = time.schedule(at: .elapsed(time.uptime + .seconds(5))) { log.append("nested \(time.clock)") }
    }
    time.schedule(at: .elapsed(start + .seconds(12))) { log.append("cancelled") }.cancel()
    time.advance(by: 30)
    #expect(log == ["a 13:00:10", "nested 13:00:15", "b 13:00:20"])
    #expect(time.clock == "13:00:30")
    #expect(time.pendingCount == 0)
}
