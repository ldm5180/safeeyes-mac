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
