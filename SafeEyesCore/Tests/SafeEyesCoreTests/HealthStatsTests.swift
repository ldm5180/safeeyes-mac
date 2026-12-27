// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

/// Starts at 13:00 UTC, with breaks of 15 seconds.
@MainActor private final class StatsRig {
    let time = FakeTimeSource()
    var saved: [Statistics] = []
    private(set) var stats: HealthStats!
    private let someBreak = Break(type: .short, name: "Blink", time: 15, duration: 15)

    init(saved: Statistics? = nil, cron: String? = nil) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let config = FeatureConfig("healthstats", settings: cron.map { ["statistics_reset_cron": .string($0)] } ?? [:])
        stats = HealthStats(config, saved: saved, time: time, calendar: calendar) { [unowned self] in self.saved.append($0) }
        stats.started()
    }

    func work(minutes: Double) { time.advance(by: minutes * 60) }

    func takeBreak(_ outcome: BreakOutcome = .completed) {
        stats.breakStarted(someBreak)
        time.advance(by: 15)
        stats.stopBreak(outcome)
    }

    /// What the next break screen would say.
    var notes: [String] {
        stats.breakStarted(someBreak)
        var model = BreakScreenModel(someBreak, config: Config())
        stats.prepare(&model)
        return model.notes
    }
}

@MainActor @Test func breaksAndScreenTimeAreCounted() {
    let rig = StatsRig()
    rig.work(minutes: 15)
    rig.takeBreak()
    rig.work(minutes: 15)
    rig.takeBreak(.skipped)
    rig.work(minutes: 40)
    #expect(rig.notes == ["Today: 2 breaks, 1 skipped, 1:10 screen time"])
}

@MainActor @Test func aPostponedBreakIsCountedOnlyWhenItIsTaken() {
    let rig = StatsRig()
    rig.takeBreak(.postponed)
    rig.takeBreak(.postponed)
    rig.takeBreak()
    #expect(rig.notes == ["Today: 1 break, 0 skipped, 0:00 screen time"])
}

@MainActor @Test func timeAwayIsNotScreenTime() {
    let rig = StatsRig()
    rig.work(minutes: 10)
    rig.stats.stopped()
    rig.time.advance(by: 3600)
    rig.stats.started()
    rig.work(minutes: 5)
    #expect(rig.notes == ["Today: 0 breaks, 0 skipped, 0:15 screen time"])
}

@MainActor @Test func aNewDayStartsAtMidnight() {
    let rig = StatsRig()
    rig.work(minutes: 10 * 60)
    rig.takeBreak()
    // An hour before midnight, less the break, and two after it.
    rig.work(minutes: 3 * 60)
    #expect(rig.notes == ["Today: 0 breaks, 0 skipped, 2:00 screen time", "Daily average: 1 break, 0 skipped, 10:59 screen time"])
}

@MainActor @Test func averagesCoverTheDaysOnWhichTheAppWasUsed() {
    let rig = StatsRig()
    rig.takeBreak()
    rig.takeBreak(.skipped)
    rig.stats.stopped()
    rig.time.advance(by: 5 * 24 * 3600)
    rig.stats.started()
    rig.takeBreak()
    rig.time.advance(by: 24 * 3600)
    rig.takeBreak()
    #expect(rig.stats.statistics.days == 2)
    #expect(rig.notes.last?.hasPrefix("Daily average: 1.5 breaks, 0.5 skipped, ") == true)
}

@MainActor @Test func theDayCanStartAtAnotherTime() {
    for (cron, hours) in [("30 4 * * *", 15.5), ("0 0 * * *", 11), ("nonsense", 11), ("*/5 * * * *", 11), ("0 25 * * *", 11)] {
        let rig = StatsRig(cron: cron)
        rig.takeBreak()
        rig.time.advance(by: hours * 3600 - 60)
        rig.takeBreak()
        #expect(rig.stats.statistics.days == 0)
        rig.time.advance(by: 60)
        rig.takeBreak()
        #expect(rig.stats.statistics.days == 1 && rig.stats.statistics.breaks == 1)
    }
}

@MainActor @Test func statisticsSurviveARestart() throws {
    let rig = StatsRig()
    rig.work(minutes: 15)
    rig.takeBreak()
    rig.work(minutes: 5)
    rig.stats.stopped()
    let saved = try #require(rig.saved.last)
    let copy = try JSONDecoder().decode(Statistics.self, from: JSONEncoder().encode(saved))
    #expect(copy == saved)
    #expect(StatsRig(saved: copy).notes == ["Today: 1 break, 0 skipped, 0:20 screen time"])

    // Yesterday's become the average, even if the app wasn't running at midnight.
    var old = saved
    old.nextReset = rig.time.now - 24 * 3600
    #expect(StatsRig(saved: old).notes == ["Today: 0 breaks, 0 skipped, 0:00 screen time", "Daily average: 1 break, 0 skipped, 0:20 screen time"])
}

@MainActor @Test func changingTheSystemTimeDoesNotAddScreenTime() {
    let rig = StatsRig()
    rig.work(minutes: 10)
    rig.time.changeClock(by: 3600)
    #expect(rig.notes == ["Today: 0 breaks, 0 skipped, 0:10 screen time"])
}

@Test(arguments: [(0, 0), (4, 30), (23, 59)]) func theStartOfTheDayCanBeWrittenAndRead(hour: Int, minute: Int) {
    let time = HealthStats.dayStart(HealthStats.cron(hour: hour, minute: minute))
    #expect(time.hour == hour && time.minute == minute)
}

@MainActor @Test func unusedDaysAreNotPartOfTheAverage() {
    var empty = Statistics()
    empty.nextReset = StatsRig().time.now - 3600
    #expect(StatsRig(saved: empty).stats.statistics.days == 0)
}
