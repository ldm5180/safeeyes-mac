// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/tests/test_core.py.
// Copyright (C) 2025 Mel Dafert
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

/// A scheduler with four short and three long breaks in order, a fake clock and a recording feature.
@MainActor final class Rig {
    let time = FakeTimeSource()
    let feature: FakeFeature
    let scheduler: BreakScheduler

    init(_ edit: (inout Config) -> Void = { _ in }, features: (FakeTimeSource) -> [any Feature] = { _ in [] }) {
        var config = Config()
        config.shortBreaks = (1...4).map { BreakConfig("break \($0)") }
        config.longBreaks = (1...3).map { BreakConfig("long break \($0)") }
        config.randomOrder = false
        edit(&config)
        feature = FakeFeature(time: time)
        scheduler = BreakScheduler(config: config, time: time, features: features(time) + [feature])
    }

    /// Breaks that ran to the end, as "13:15:25 break 1".
    var finished: [String] {
        zip(feature.log, feature.log.dropFirst()).compactMap { started, ended -> String? in
            guard ended.hasSuffix(" completed") else { return nil }
            return "\(ended.prefix(8)) \(started.dropFirst("13:00:00 start ".count))"
        }
    }
}

@MainActor @Test func startWithoutBreaksDoesNothing() {
    let rig = Rig { $0.shortBreaks = []; $0.longBreaks = [] }
    rig.scheduler.start()
    rig.scheduler.stop()
    #expect(rig.feature.updates == [])
}

@MainActor @Test func startWaitsForTheFirstBreakThenWarns() {
    let rig = Rig()
    rig.scheduler.start()
    #expect(rig.scheduler.state == .waiting)
    #expect(rig.feature.updates == ["break 1 at 13:15:00"])
    rig.time.advance(by: 15 * 60)
    #expect(rig.scheduler.state == .warning)
    #expect(rig.feature.log == ["13:15:00 warning break 1"])
    rig.scheduler.stop()
    #expect(rig.scheduler.state == .stopped)
    #expect(rig.time.pendingCount == 0)
}

@MainActor @Test func fullRunWithDefaults() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 25)
    #expect(rig.feature.log == ["13:15:00 warning break 1", "13:15:10 start break 1", "13:15:25 completed"])
    #expect(rig.feature.countdowns == Array((1...15).reversed()))
    #expect(rig.scheduler.state == .waiting)
    rig.time.advance(by: 78 * 60)
    #expect(rig.finished == [
        "13:15:25 break 1", "13:30:50 break 2", "13:46:15 break 3", "14:01:40 break 4",
        "14:17:50 long break 1", "14:33:15 break 1",
    ])
    rig.scheduler.stop()
    #expect(rig.scheduler.state == .stopped)
}

@MainActor @Test func longBreakCanBeLongerThanTheShortInterval() {
    let rig = Rig {
        $0.shortBreakDuration = 300
        $0.shortBreakInterval = 25
        $0.longBreakDuration = 1800
        $0.longBreakInterval = 100
    }
    rig.scheduler.start()
    rig.time.advance(by: 176 * 60)
    #expect(rig.finished == [
        "13:30:10 break 1", "14:00:20 break 2", "14:30:30 break 3", "15:25:40 long break 1", "15:55:50 break 4",
    ])
}

/// Pauses the scheduler as Smart Pause does, and pushes the next break back by the same time.
@MainActor private func idle(_ rig: Rig, seconds: Int) {
    rig.scheduler.stop(resting: true)
    #expect(rig.scheduler.state == .resting)
    rig.time.advance(by: Double(seconds))
    rig.scheduler.start(nextBreakAt: (rig.scheduler.nextBreakAt ?? .zero) + .seconds(seconds))
}

@MainActor @Test func shortIdlePushesTheNextBreakBack() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 25)
    idle(rig, seconds: 30)
    rig.time.advance(by: 78 * 60)
    #expect(rig.finished == [
        "13:15:25 break 1", "13:31:20 break 2", "13:46:45 break 3", "14:02:10 break 4",
        "14:18:20 long break 1", "14:33:45 break 1",
    ])
}

@MainActor @Test func idlePartWayThroughAnIntervalKeepsTheTimeAlreadyWaited() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 5 * 60)
    idle(rig, seconds: 30)
    #expect(rig.feature.updates.last == "break 1 at 13:15:30")
    rig.time.advance(by: 11 * 60)
    #expect(rig.finished == ["13:15:55 break 1"])
}

@MainActor @Test func idleLongerThanALongBreakCountsAsOne() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 25)
    idle(rig, seconds: 65)
    rig.time.advance(by: 94 * 60)
    #expect(rig.finished == [
        "13:15:25 break 1", "13:31:55 break 2", "13:47:20 break 3", "14:02:45 break 4",
        "14:18:10 break 1", "14:34:20 long break 1", "14:49:45 break 2",
    ])
}

@MainActor @Test func idleLongerThanADueLongBreakReplacesIt() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 61 * 60 + 40)
    #expect(rig.finished.last == "14:01:40 break 4")
    #expect(rig.feature.updates.last == "long break 1 at 14:16:40")
    idle(rig, seconds: 65)
    #expect(rig.feature.updates.last?.hasPrefix("break 1 ") == true)
    rig.time.advance(by: 78 * 60)
    #expect(rig.finished.dropFirst(4) == [
        "14:18:10 break 1", "14:33:35 break 2", "14:49:00 break 3", "15:04:25 break 4", "15:20:35 long break 2",
    ])
}

@MainActor @Test func aPauseByTheUserNeverCountsAsALongBreak() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 61 * 60 + 40)
    rig.scheduler.stop()
    rig.time.advance(by: 3600)
    rig.scheduler.start()
    #expect(rig.feature.updates.last?.hasPrefix("long break 1 ") == true)
}

// MARK: - Not in the original tests

@MainActor @Test func aFeatureCanSkipABreakAtTheWarning() {
    let rig = Rig()
    rig.feature.decision = { stage, _ in stage == .warning && rig.time.clock == "13:15:00" ? .skip : .proceed }
    rig.scheduler.start()
    rig.time.advance(by: 31 * 60)
    // Break 1 is used up, and a whole new interval starts.
    #expect(rig.feature.log == ["13:30:00 warning break 2", "13:30:10 start break 2", "13:30:25 completed"])
}

@MainActor @Test func aFeatureCanSkipABreakAtTheStart() {
    let rig = Rig()
    rig.feature.decision = { stage, _ in stage == .start && rig.time.clock == "13:15:10" ? .skip : .proceed }
    rig.scheduler.start()
    rig.time.advance(by: 31 * 60)
    #expect(rig.feature.log == [
        "13:15:00 warning break 1", "13:30:10 warning break 2", "13:30:20 start break 2", "13:30:35 completed",
    ])
}

@MainActor @Test func aFeatureCanPostponeTheStartWithoutAnotherWarning() {
    let rig = Rig()
    rig.feature.decision = { stage, _ in
        stage == .start && rig.time.clock < "13:15:15" ? .postpone(.seconds(2)) : .proceed
    }
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 12)
    #expect(rig.scheduler.state == .warning)
    #expect(rig.feature.updates.last == "break 1 at 13:15:04")
    rig.time.advance(by: 30)
    // Started exactly once, however many times it was postponed.
    #expect(rig.feature.log == ["13:15:00 warning break 1", "13:15:16 start break 1", "13:15:31 completed"])
}

@MainActor @Test func theFirstFeatureToObjectWins() {
    var asked = 0
    var first: FakeFeature?
    let rig = Rig(features: { time in
        let feature = FakeFeature(id: "first", time: time)
        feature.decision = { _, _ in time.clock == "13:15:00" ? .skip : .proceed }
        first = feature
        return [feature]
    })
    rig.feature.decision = { _, _ in asked += 1; return .proceed }
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60)
    #expect(asked == 0)
    #expect(first?.log == [])
    #expect(rig.feature.log == [])
}

@MainActor @Test func theUserCanSkipABreak() {
    let rig = Rig()
    rig.scheduler.start()
    rig.scheduler.skip()  // Ignored: no break yet.
    rig.time.advance(by: 15 * 60 + 14.5)
    rig.scheduler.skip()
    // Takes effect at once, not at the next second.
    #expect(rig.feature.log.last == "13:15:14 skipped")
    #expect(rig.scheduler.state == .waiting)
    #expect(rig.feature.updates.last?.hasPrefix("break 2 ") == true)
    #expect(rig.time.pendingCount == 1)
}

@MainActor @Test func theUserCanPostponeABreak() {
    let rig = Rig()
    rig.scheduler.start()
    rig.scheduler.postpone()  // Ignored: no break yet.
    rig.time.advance(by: 15 * 60 + 20)
    rig.scheduler.postpone()
    #expect(rig.feature.updates.last == "break 1 at 13:20:20")
    rig.time.advance(by: 6 * 60)
    // The same break again, with its warning.
    #expect(rig.feature.log.dropFirst(2) == [
        "13:15:20 postponed", "13:20:20 warning break 1", "13:20:30 start break 1", "13:20:45 completed",
    ])
}

@MainActor @Test func postponeTimeCanBeInSecondsOrChosenByTheCaller() {
    let rig = Rig { $0.postponeDuration = 90; $0.postponeUnit = .seconds }
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 10)
    rig.scheduler.postpone()
    #expect(rig.feature.updates.last == "break 1 at 13:16:40")
    rig.time.advance(by: 100)
    rig.scheduler.postpone(for: .seconds(30))
    #expect(rig.feature.updates.last == "break 1 at 13:17:20")
}

@MainActor @Test func aBreakCanBeTakenNowWhileWaiting() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 60)
    rig.scheduler.takeBreak()
    #expect(rig.feature.log == ["13:01:00 start break 1"])
    rig.scheduler.takeBreak()  // Ignored: already on a break.
    rig.time.advance(by: 15)
    #expect(rig.feature.log.last == "13:01:15 completed")
    #expect(rig.feature.updates.last == "break 2 at 13:16:15")
}

@MainActor @Test func aBreakCanBeTakenNowDuringTheWarning() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 5)
    rig.scheduler.takeBreak()
    #expect(rig.feature.log == ["13:15:00 warning break 1", "13:15:05 start break 1"])
    rig.time.advance(by: 15)
    #expect(rig.feature.log.last == "13:15:20 completed")
}

@MainActor @Test func aTypeOfBreakCanBeTakenNow() {
    let rig = Rig()
    rig.scheduler.start()
    rig.scheduler.takeBreak(.short)
    #expect(rig.feature.log.last == "13:00:00 start break 1")
    rig.scheduler.skip()
    rig.scheduler.takeBreak(.long)
    #expect(rig.feature.log.last == "13:00:00 start long break 1")
}

@MainActor @Test func noBreakIsTakenWhileStoppedOrResting() {
    let rig = Rig()
    rig.scheduler.takeBreak()
    rig.scheduler.start()
    rig.scheduler.stop(resting: true)
    rig.scheduler.takeBreak()
    #expect(rig.feature.log == [])
    #expect(rig.scheduler.state == .resting)
}

@MainActor @Test func featuresKnowWhetherTheUserAskedForTheBreak() {
    let rig = Rig()
    var asked: [Bool] = []
    // Postpones once, to check that the request is remembered.
    rig.feature.decision = { _, requested in asked.append(requested); return asked.count == 1 ? .postpone(.seconds(2)) : .proceed }
    rig.scheduler.start()
    rig.scheduler.takeBreak()
    #expect(rig.scheduler.state == .warning)
    rig.time.advance(by: 20)
    #expect(asked == [true, true])
    rig.time.advance(by: 16 * 60)
    #expect(asked == [true, true, false, false])
}

@MainActor @Test func stoppingDuringTheWarningKeepsTheBreak() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 5)
    rig.scheduler.stop(resting: true)
    #expect(rig.time.pendingCount == 0)
    rig.time.advance(by: 30)
    rig.scheduler.start()
    #expect(rig.feature.updates.last == "break 1 at 13:30:35")
    #expect(rig.feature.log == ["13:15:00 warning break 1"])
}

@MainActor @Test func stoppingDuringABreakEndsIt() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 15)
    rig.scheduler.stop(resting: true)
    // Counts as completed and uses up the break, as in the original.
    #expect(rig.feature.log.last == "13:15:15 completed")
    #expect(rig.scheduler.state == .resting)
    #expect(rig.time.pendingCount == 0)
    rig.time.advance(by: 30)
    rig.scheduler.start()
    #expect(rig.feature.updates.last == "break 2 at 13:30:45")
}

@MainActor @Test func startAndStopTwiceDoNothingMore() {
    let rig = Rig()
    rig.scheduler.start()
    rig.scheduler.start()
    #expect(rig.time.pendingCount == 1)
    #expect(rig.feature.updates.count == 1)
    rig.time.advance(by: 60)
    rig.scheduler.stop()
    rig.scheduler.stop(resting: true)
    #expect(rig.scheduler.state == .stopped)
}

@MainActor @Test func aLateTimerDoesNotLengthenABreak() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 12)
    rig.time.freeze(for: 5.3)
    #expect(rig.feature.countdowns == [15, 14, 13, 8])
    rig.time.advance(by: 1)
    // Back in step with whole seconds.
    #expect(rig.feature.countdowns == [15, 14, 13, 8, 7])
    rig.time.advance(by: 7)
    #expect(rig.feature.log.last == "13:15:25 completed")
}

@MainActor @Test func aVeryLateTimerEndsTheBreakAtOnce() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 12)
    rig.time.freeze(for: 100)
    #expect(rig.feature.countdowns == [15, 14, 13])
    #expect(rig.feature.log.last == "13:16:52 completed")
}

@MainActor @Test(arguments: [3600.0, -3600.0]) func changingTheSystemClockDoesNotMoveABreak(change: Double) {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 60)
    rig.time.changeClock(by: change)
    rig.time.advance(by: 14 * 60 + 9)
    #expect(rig.scheduler.state == .warning)
    rig.time.advance(by: 6)
    rig.time.changeClock(by: change)
    #expect(rig.feature.countdowns.last == 10)
    rig.time.advance(by: 1)
    #expect(rig.feature.countdowns.last == 9)
}

/// Stops the scheduler from inside a callback.
@MainActor private final class Stopper: Feature {
    let id = "stopper"
    let moment: String
    var stop: () -> Void = {}
    init(at moment: String) { self.moment = moment }
    func nextBreakUpdated(_ b: Break, at date: Date) { if moment == "update" { stop() } }
    func warningStarted(_ b: Break) { if moment == "warning" { stop() } }
    func breakStarted(_ b: Break) { if moment == "start" { stop() } }
    func countdown(remaining: Int, elapsed: Int) { if moment == "countdown" { stop() } }
    func stopBreak(_ outcome: BreakOutcome) { if moment == "stop" { stop() } }
}

@MainActor @Test(arguments: ["update", "warning", "start", "countdown", "stop"])
func aFeatureCanStopTheSchedulerInACallback(moment: String) {
    let stopper = Stopper(at: moment)
    let rig = Rig(features: { _ in [stopper] })
    stopper.stop = { [scheduler = rig.scheduler] in scheduler.stop() }
    rig.scheduler.start()
    rig.time.advance(by: 3600)
    #expect(rig.scheduler.state == .stopped)
    #expect(rig.time.pendingCount == 0)
    #expect(rig.feature.log.filter { $0.hasSuffix("completed") }.count <= 1)
}

@MainActor @Test func aDayOfDefaults() {
    let rig = Rig()
    rig.scheduler.start()
    rig.time.advance(by: 24 * 3600 - 1)
    // One round is 4 short breaks and a long one: 4 x 15:25 + 16:10 = 77:50, so 18 rounds and a bit.
    let round = 77 * 60 + 50
    var expected: [String] = []
    for i in 0..<92 {
        let isLong = i % 5 == 4
        let end = 13 * 3600 + i / 5 * round + (isLong ? round : (i % 5 + 1) * 925)
        let clock = [end / 3600 % 24, end / 60 % 60, end % 60].map { ($0 < 10 ? "0" : "") + "\($0)" }.joined(separator: ":")
        expected.append("\(clock) \(isLong ? "long break \(i / 5 % 3 + 1)" : "break \(i % 5 + 1)")")
    }
    #expect(rig.finished == expected)
}

@MainActor @Test func aBreakCanChooseItsFeatures() {
    var features: [FakeFeature] = []
    let rig = Rig({
        $0.shortBreaks = [BreakConfig("plain"), BreakConfig("custom", plugins: ["off", "fixed-off"])]
        $0.longBreaks = []
    }, features: { time in
        features = ["on", "off", "fixed-on", "fixed-off"].map { FakeFeature(id: $0, time: time) }
        for feature in features {
            feature.isEnabled = feature.id.hasSuffix("on")
            feature.allowsBreakOverride = !feature.id.hasPrefix("fixed")
        }
        return features
    })
    rig.scheduler.start()
    rig.scheduler.takeBreak()
    rig.scheduler.skip()
    func heard() -> [String] { features.filter { !$0.log.isEmpty }.map(\.id) }
    #expect(heard() == ["on", "fixed-on"])
    features.forEach { $0.log = []; $0.countdowns = [] }
    rig.scheduler.takeBreak()
    rig.scheduler.skip()
    #expect(heard() == ["off", "fixed-on"])
    // Whoever hears about the start also hears the countdown and the end.
    #expect(features.filter { !$0.countdowns.isEmpty }.map(\.id) == ["off", "fixed-on"])
    #expect(features[1].log == ["13:00:00 start custom", "13:00:00 skipped"])
}

@MainActor @Test func theNextBreakOfEachTypeHasATime() {
    let rig = Rig()
    #expect(rig.scheduler.nextBreakDate(.short) == nil)
    rig.scheduler.start()
    let start = rig.time.now
    #expect(rig.scheduler.nextBreakDate(.short) == start + 15 * 60)
    // As in the original, the long break's remaining time, not counting how long the breaks between take.
    #expect(rig.scheduler.nextBreakDate(.long) == start + 75 * 60)
    rig.time.advance(by: 15 * 60 + 25)
    #expect(rig.scheduler.nextBreakDate(.short) == start + 30 * 60 + 25)
    #expect(rig.scheduler.nextBreakDate(.long) == start + 75 * 60 + 25)
    rig.scheduler.stop()
    #expect(rig.scheduler.nextBreakDate(.short) == nil)
}

@MainActor @Test func aTypeWithoutBreaksHasNoTimeAndCannotBeTaken() {
    let rig = Rig { $0.longBreaks = [] }
    rig.scheduler.start()
    #expect(rig.scheduler.nextBreakDate(.long) == nil)
    #expect(rig.scheduler.nextBreakDate(.short) != nil)
    rig.scheduler.takeBreak(.long)
    #expect(rig.scheduler.state == .waiting)
    #expect(rig.time.pendingCount == 1)
    #expect(rig.feature.log == [])
}
