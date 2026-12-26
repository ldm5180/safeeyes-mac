// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

/// An alarm clock whose clocks and timer are set by hand.
@MainActor private final class ClockRig {
    var now = Date(timeIntervalSince1970: 1_000_000)
    var uptime = Duration.seconds(500)
    var timer: Double?
    var log: [String] = []
    private(set) var clock: AlarmClock!

    init() {
        clock = AlarmClock(now: { [unowned self] in now }, uptime: { [unowned self] in uptime }, setTimer: { [unowned self] in timer = $0 })
    }

    @discardableResult func alarm(_ name: String, in seconds: Double, wall: Bool = false) -> any Cancellable {
        clock.schedule(at: wall ? .wall(now + seconds) : .elapsed(uptime + .seconds(seconds))) { [unowned self] in log.append(name) }
    }

    func pass(_ seconds: Double) {
        now += seconds
        uptime += .seconds(seconds)
        clock.check()
    }
}

@MainActor @Test func theTimerIsSetForTheNearestAlarm() {
    let rig = ClockRig()
    rig.alarm("late", in: 20)
    #expect(rig.timer == 20)
    let soon = rig.alarm("soon", in: 5, wall: true)
    #expect(rig.timer == 5)
    soon.cancel()
    #expect(rig.timer == 20)
    rig.pass(20)
    #expect(rig.log == ["late"])
    #expect(rig.timer == nil)
}

@MainActor @Test func anEarlyTimerWaitsForTheRest() {
    let rig = ClockRig()
    rig.alarm("a", in: 10)
    rig.pass(9.5)
    #expect(rig.log == [])
    #expect(rig.timer == 0.5)
}

@MainActor @Test func everythingDueAfterSleepRunsOnceInOrder() {
    let rig = ClockRig()
    rig.alarm("b", in: 20)
    rig.alarm("a", in: 10, wall: true)
    rig.alarm("later", in: 7200)
    rig.pass(3600)
    rig.clock.check()
    #expect(rig.log == ["a", "b"])
    #expect(rig.timer == 3600)
}

@MainActor @Test func aClockChangeMovesOnlyWallClockAlarms() {
    let rig = ClockRig()
    rig.alarm("wall", in: 3600, wall: true)
    rig.alarm("elapsed", in: 7200)
    rig.now += 3600
    rig.clock.check()
    #expect(rig.log == ["wall"])
    #expect(rig.timer == 7200)
}

@MainActor @Test func alarmsCanCancelAndAddOthersWhileRunning() {
    let rig = ClockRig()
    var second: (any Cancellable)?
    _ = rig.clock.schedule(at: .elapsed(rig.uptime + .seconds(1))) {
        rig.log.append("first")
        second?.cancel()
        rig.alarm("new", in: 3)
    }
    second = rig.alarm("second", in: 2)
    rig.pass(5)
    #expect(rig.log == ["first"])
    #expect(rig.timer == 3)
}

@MainActor @Test func aPastDeadlineRunsFromTheTimerNotAtOnce() {
    let rig = ClockRig()
    rig.alarm("past", in: -5)
    #expect(rig.log == [])
    #expect(rig.timer == 0)
}
