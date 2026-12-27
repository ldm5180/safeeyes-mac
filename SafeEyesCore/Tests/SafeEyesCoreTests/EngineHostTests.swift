// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

/// Runs the app for some minutes. Someone is always at the keyboard.
@MainActor private func rig(after minutes: Double, _ edit: (inout Config) -> Void = { _ in }) throws -> EngineRig {
    let rig = try EngineRig(edit)
    rig.time.advance(by: minutes * 60)
    return rig
}

@MainActor private func change(_ rig: EngineRig, _ edit: (inout Config) -> Void) {
    var config = rig.host.config
    edit(&config)
    rig.host.apply(config)
}

@MainActor @Test func aNewSettingAppliesWithoutStartingTheWaitAgain() throws {
    let rig = try rig(after: 5)
    change(rig) { $0.strictBreak = true }
    #expect(rig.host.config.strictBreak)
    #expect(rig.menu().items[0].title == "Next breaks at 10/70")
    rig.time.advance(by: 10 * 60 + 10)
    #expect(rig.screen?.isStrict == true)
    // The old engine is gone: one break, not two.
    #expect(rig.log.filter { $0.hasSuffix("show") } == ["13:15:10 show"])
}

@MainActor @Test func newIntervalsStartFromNow() throws {
    let rig = try rig(after: 5)
    change(rig) { $0.shortBreakInterval = 20; $0.longBreakInterval = 100 }
    #expect(rig.menu().items[0].title == "Next breaks at 20/100")
    let later = try EngineRig()
    later.time.advance(by: 16 * 60)
    change(later) { $0.longBreakInterval = 30 }
    #expect(later.menu().items[0].title == "Next breaks at 15/30")
}

@MainActor @Test func thePlaceAndTheSkipsSurviveAChange() throws {
    let rig = try rig(after: 16)
    skipBreak(rig)
    skipBreak(rig)
    let before = rig.menu().items[0].title
    let next = rig.engine.controller.scheduler.session.nextBreak
    change(rig) { $0.allowPostpone = true }
    #expect(rig.host.config.allowPostpone)
    #expect(rig.menu().items[0].title == before)
    skipBreak(rig)
    #expect(rig.screen?.message == next)
    #expect(rig.screen?.showsSkip == false && rig.screen?.notes.count == 1)
}

@MainActor @Test func aChangeCannotCallOffABreakThatWasAnnounced() throws {
    for seconds in [5.0, 15] {
        let rig = try rig(after: 15)
        rig.time.advance(by: seconds)
        let state = rig.engine.controller.scheduler.state
        change(rig) { $0.shortBreakInterval = 20; $0.longBreakInterval = 100 }
        #expect(rig.engine.controller.scheduler.state == state)
        rig.time.advance(by: 25 - seconds)
        #expect(rig.log.contains("13:15:10 show") && rig.log.last == "13:15:25 close")
        rig.time.advance(by: 0)
        #expect(rig.menu().items[0].title == "Next breaks at 20/100")
    }
}

@MainActor @Test func breaksStayTurnedOffAfterAChange() throws {
    let rig = try rig(after: 5)
    rig.engine.perform(.disable(seconds: 1800))
    change(rig) { $0.shortBreakInterval = 20 }
    #expect(rig.menu().items[0].title == "Disabled until 30")
    rig.time.advance(by: 1800)
    #expect(rig.menu().items[0].title == "Next breaks at 20/75")
}

@MainActor @Test func aChangeWhileAwayWaitsUntilTheUserIsBack() throws {
    let rig = try rig(after: 5)
    rig.lastInput = rig.time.uptime
    rig.time.advance(by: 60)
    #expect(rig.engine.controller.scheduler.state == .resting)
    change(rig) { $0.strictBreak = true }
    #expect(rig.engine.controller.scheduler.state == .resting)
    rig.lastInput = nil
    rig.time.advance(by: 1)
    #expect(rig.host.config.strictBreak)
    #expect(rig.engine.controller.scheduler.state == .waiting)
    // Ten minutes were left when the user went away.
    #expect(rig.menu().items[0].title == "Next breaks at 10/70")
}

@MainActor @Test func changesLeaveNoTimersBehind() throws {
    let rig = try rig(after: 5)
    let timers = rig.time.pendingCount
    for interval in 16...30 { change(rig) { $0.shortBreakInterval = interval } }
    #expect(rig.time.pendingCount == timers)
}

@MainActor @Test func theLastOfSeveralChangesCounts() throws {
    let rig = try rig(after: 15)
    rig.time.advance(by: 5)
    for interval in [20, 25, 30] { change(rig) { $0.shortBreakInterval = interval } }
    rig.time.advance(by: 30)
    #expect(rig.host.config.shortBreakInterval == 30)
}

@MainActor @Test func aChangeWhileLockedWaitsForTheUnlock() throws {
    let rig = try rig(after: 5)
    rig.engine.controller.began(.locked)
    change(rig) { $0.strictBreak = true }
    rig.time.advance(by: 3600)
    #expect(rig.engine.controller.scheduler.state == .resting)
    #expect(rig.log == [])
    rig.engine.controller.ended(.locked)
    rig.time.advance(by: 1)
    #expect(rig.host.config.strictBreak)
    #expect(rig.engine.controller.scheduler.state == .waiting)
}
