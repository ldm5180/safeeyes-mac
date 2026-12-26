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
