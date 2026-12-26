// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

@MainActor @Test func theUserCanTurnBreaksOffAndOn() {
    let rig = Rig(), controller = BreakController(scheduler: rig.scheduler, time: rig.time)
    controller.enable()
    #expect(rig.scheduler.state == .waiting)
    controller.disable()
    #expect(rig.scheduler.state == .stopped)
    rig.time.advance(by: 24 * 3600)
    #expect(rig.scheduler.state == .stopped)
    controller.enable()
    #expect(rig.feature.updates.last == "break 1 at 13:15:00")
}

@MainActor @Test func breaksComeBackAtTheChosenWallClockTime() {
    let rig = Rig(), controller = BreakController(scheduler: rig.scheduler, time: rig.time)
    controller.enable()
    controller.disable(until: rig.time.now + 3600)
    rig.time.advance(by: 1800)
    rig.time.changeClock(by: 900)
    rig.time.advance(by: 899)
    #expect(rig.scheduler.state == .stopped)
    rig.time.advance(by: 1)
    #expect(rig.scheduler.state == .waiting)
    #expect(rig.time.pendingCount == 1)
}

@MainActor @Test func turningBreaksOnEarlyOrOffAgainCancelsTheOldTime() {
    let rig = Rig(), controller = BreakController(scheduler: rig.scheduler, time: rig.time)
    controller.disable(until: rig.time.now + 60)
    controller.disable()
    rig.time.advance(by: 120)
    #expect(rig.scheduler.state == .stopped)
    controller.disable(until: rig.time.now + 60)
    controller.enable()
    #expect(rig.time.pendingCount == 1)
}

@MainActor @Test func sleepPausesAndWakingStartsAFreshInterval() {
    let rig = Rig(), controller = BreakController(scheduler: rig.scheduler, time: rig.time)
    controller.enable()
    rig.time.advance(by: 600)
    controller.began(.asleep)
    #expect(rig.scheduler.state == .resting)
    rig.time.freeze(for: 30)
    controller.ended(.asleep)
    #expect(rig.feature.updates.last == "break 1 at 13:25:30")
}

@MainActor @Test func sleepAndLockTogetherResumeOnceBothHaveEnded() {
    let rig = Rig(), controller = BreakController(scheduler: rig.scheduler, time: rig.time)
    controller.enable()
    controller.ended(.locked)  // Ignored: it never began.
    controller.began(.locked)
    controller.began(.asleep)
    controller.began(.asleep)
    controller.ended(.asleep)
    #expect(rig.scheduler.state == .resting)
    controller.ended(.locked)
    controller.ended(.locked)
    #expect(rig.scheduler.state == .waiting)
    #expect(rig.feature.updates.count == 2)
}

@MainActor @Test(arguments: [15 * 60 + 5.0, 15 * 60 + 15.0]) func sleepDuringAWarningOrBreakLeavesNothingRunning(at moment: Double) {
    let rig = Rig(), controller = BreakController(scheduler: rig.scheduler, time: rig.time)
    controller.enable()
    rig.time.advance(by: moment)
    controller.began(.asleep)
    #expect(rig.time.pendingCount == 0)
    controller.ended(.asleep)
    #expect(rig.scheduler.state == .waiting)
}

@MainActor @Test func turnedOffSurvivesSleep() {
    let rig = Rig(), controller = BreakController(scheduler: rig.scheduler, time: rig.time)
    controller.enable()
    controller.disable(until: rig.time.now + 3600)
    controller.began(.asleep)
    rig.time.freeze(for: 1800)
    controller.ended(.asleep)
    #expect(rig.scheduler.state == .stopped)
    rig.time.advance(by: 1800)
    #expect(rig.scheduler.state == .waiting)
}

@MainActor @Test func breaksDueBackDuringSleepWaitForWaking() {
    let rig = Rig(), controller = BreakController(scheduler: rig.scheduler, time: rig.time)
    controller.disable(until: rig.time.now + 3600)
    controller.began(.asleep)
    rig.time.freeze(for: 7200)
    #expect(rig.scheduler.state != .waiting)
    controller.ended(.asleep)
    #expect(rig.feature.updates == ["break 1 at 15:15:00"])
}

@MainActor @Test func turningOffWhilePausedIsRemembered() {
    let rig = Rig(), controller = BreakController(scheduler: rig.scheduler, time: rig.time)
    controller.enable()
    controller.began(.locked)
    controller.disable()
    #expect(rig.scheduler.state == .stopped)
    controller.ended(.locked)
    #expect(rig.scheduler.state == .stopped)
}

@MainActor @Test func timeTurnedOffNeverCountsAsALongBreakEvenAfterSleep() {
    let rig = Rig(), controller = BreakController(scheduler: rig.scheduler, time: rig.time)
    controller.enable()
    rig.time.advance(by: 61 * 60 + 40)
    controller.began(.locked)
    controller.disable()
    controller.ended(.locked)
    rig.time.advance(by: 3600)
    controller.enable()
    #expect(rig.feature.updates.last?.hasPrefix("long break 1 ") == true)
}
