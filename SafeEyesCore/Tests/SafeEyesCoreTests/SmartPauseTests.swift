// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

/// A rig with Smart Pause and a pretend user, who is typing until told otherwise.
@MainActor private final class IdleRig {
    let rig: Rig
    let controller: BreakController
    private let smartPause: SmartPause
    private let user: User

    final class User { var lastInput: Duration?; }

    init(postponeIfActive: Bool = false) {
        let user = User()
        var smartPause: SmartPause!
        rig = Rig(features: { time in
            smartPause = SmartPause(idleTime: .seconds(5), postponeIfActive: postponeIfActive, time: time) {
                user.lastInput.map { time.uptime - $0 } ?? .zero
            }
            return [smartPause]
        })
        self.user = user
        self.smartPause = smartPause
        controller = BreakController(scheduler: rig.scheduler, time: rig.time)
        smartPause.controller = controller
        controller.enable()
        smartPause.startMonitoring()
    }

    func stopTyping() { user.lastInput = rig.time.uptime }
    func startTyping() { user.lastInput = nil }
}

@MainActor @Test func aShortIdlePeriodPushesTheBreakBack() {
    let idle = IdleRig(), rig = idle.rig
    rig.time.advance(by: 600)
    idle.stopTyping()
    rig.time.advance(by: 4)
    #expect(rig.scheduler.state == .waiting)
    rig.time.advance(by: 1)
    #expect(rig.scheduler.state == .resting)
    rig.time.advance(by: 35)
    idle.startTyping()
    rig.time.advance(by: 1)
    #expect(rig.scheduler.state == .waiting)
    // Counted from the last input, not from when the pause began.
    #expect(rig.feature.updates.last == "break 1 at 13:15:41")
}

@MainActor @Test func idleForAWholeIntervalStartsAFreshOne() {
    let idle = IdleRig(), rig = idle.rig
    rig.time.advance(by: 600)
    idle.stopTyping()
    rig.time.advance(by: 20 * 60)
    idle.startTyping()
    rig.time.advance(by: 1)
    #expect(rig.feature.updates.last == "break 1 at 13:45:01")
}

@MainActor @Test func idleDuringAWarningOrBreakDoesNotPause() {
    let idle = IdleRig(), rig = idle.rig
    rig.time.advance(by: 15 * 60 - 2)
    idle.stopTyping()
    rig.time.advance(by: 25)
    #expect(rig.feature.log.last == "13:15:10 start break 1")
    #expect(rig.scheduler.state == .onBreak)
}

@MainActor @Test func sleepWhileIdleIsOneLongPause() {
    let idle = IdleRig(), rig = idle.rig
    rig.time.advance(by: 600)
    idle.stopTyping()
    rig.time.advance(by: 10)
    idle.controller.began(.asleep)
    idle.controller.began(.locked)
    rig.time.freeze(for: 120)
    idle.controller.ended(.asleep)
    #expect(rig.scheduler.state == .resting)
    // Typing the password to unlock.
    idle.startTyping()
    rig.time.advance(by: 5)
    #expect(rig.scheduler.state == .resting)
    idle.controller.ended(.locked)
    #expect(rig.scheduler.state == .waiting)
    #expect(rig.time.pendingCount == 2)
}

@MainActor @Test func turningOffWhileIdleStaysOff() {
    let idle = IdleRig(), rig = idle.rig
    idle.stopTyping()
    rig.time.advance(by: 10)
    idle.controller.disable()
    idle.startTyping()
    rig.time.advance(by: 5)
    #expect(rig.scheduler.state == .stopped)
}

@MainActor @Test func aBreakWaitsUntilTheUserStopsTyping() {
    let idle = IdleRig(postponeIfActive: true), rig = idle.rig
    rig.time.advance(by: 15 * 60 + 20)
    #expect(rig.scheduler.state == .warning)
    idle.stopTyping()
    rig.time.advance(by: 4)
    #expect(rig.feature.log == ["13:15:00 warning break 1", "13:15:22 start break 1"])
}

@MainActor @Test func aRequestedBreakNeverWaitsForTheUserToStopTyping() {
    let idle = IdleRig(postponeIfActive: true), rig = idle.rig
    idle.controller.scheduler.takeBreak()
    #expect(rig.scheduler.state == .onBreak)
    rig.scheduler.skip()
    rig.time.advance(by: 15 * 60 + 5)
    #expect(rig.scheduler.state == .warning)
    idle.controller.scheduler.takeBreak()
    #expect(rig.scheduler.state == .onBreak)
}
