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
