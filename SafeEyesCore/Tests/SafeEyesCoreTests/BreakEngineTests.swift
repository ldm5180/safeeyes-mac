// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

/// The whole app with a pretend Mac.
@MainActor final class EngineRig: BreakScreen, Notifier {
    let time = FakeTimeSource()
    var log: [String] = []
    var lastInput: Duration?
    var changes = 0
    var surroundings = Surroundings()
    private(set) var host: EngineHost!
    var engine: BreakEngine { host.engine }

    var saved: [Session] = []

    init(resuming session: Session? = nil, _ edit: (inout Config) -> Void = { _ in }) throws {
        var config = Config()
        let url = try #require(Bundle.module.url(forResource: "Fixtures/safeeyes-3.7.1", withExtension: "json"))
        _ = try config.apply(json: Data(contentsOf: url))
        edit(&config)
        host = EngineHost(config: config, session: session, services: SystemServices(
            time: time, screen: self, notifier: self,
            play: { [unowned self] sound, volume in log.append("\(time.clock) \(sound) \(volume)") },
            timeSinceInput: { [unowned self] in lastInput.map { time.uptime - $0 } ?? .zero },
            surroundings: { [unowned self] in surroundings },
            breakSkipped: { [unowned self] in log.append("\(time.clock) skipped: \($0)") },
            save: { [unowned self] in saved.append($0) }))
        host.onChange = { [unowned self] in changes += 1 }
        host.start()
    }

    var screen: BreakScreenModel?
    func show(_ model: BreakScreenModel) {
        screen = model
        log.append("\(time.clock) show")
    }
    func update(_ model: BreakScreenModel) {}
    func close() { log.append("\(time.clock) close") }
    func show(_ text: String) { log.append("\(time.clock) \(text)") }
    func remove() {}

    func menu() -> MenuModel { engine.menu(opensAtLogin: true) { Int($0.timeIntervalSince(self.time.now) / 60).description } }
}

@MainActor func turnOff(_ id: String) -> (inout Config) -> Void {
    { config in for i in config.features.indices where config.features[i].id == id { config.features[i].enabled = false } }
}

@MainActor @Test func aWholeBreakWithTheOriginalSettings() throws {
    let rig = try EngineRig()
    rig.time.advance(by: 16 * 60)
    #expect(rig.log == [
        "13:15:00 Ready for a short break in 10 seconds", "13:15:00 beforeBreak 1.0",
        "13:15:10 show", "13:15:25 afterBreak 1.0", "13:15:25 close",
    ])
}

@MainActor @Test func featuresCanBeTurnedOffInTheSettings() throws {
    let quiet = try EngineRig { turnOff("audiblealert")(&$0); turnOff("notification")(&$0) }
    quiet.time.advance(by: 16 * 60)
    #expect(quiet.log == ["13:15:10 show", "13:15:25 close"])
    let missing = try EngineRig { $0.features = [] }
    missing.time.advance(by: 16 * 60)
    #expect(missing.log == ["13:15:10 show", "13:15:25 close"])
}

@MainActor @Test func smartPauseFollowsTheSettings() throws {
    let rig = try EngineRig()
    rig.lastInput = rig.time.uptime
    rig.time.advance(by: 3600)
    #expect(rig.engine.controller.scheduler.state == .resting)
    #expect(rig.log == [])

    let off = try EngineRig(turnOff("smartpause"))
    off.lastInput = off.time.uptime
    off.time.advance(by: 16 * 60)
    #expect(off.log.contains("13:15:10 show"))

    let patient = try EngineRig { config in
        for i in config.features.indices where config.features[i].id == "smartpause" { config.features[i].settings = ["idle_time": .int(60), "postpone_if_active": .bool(true)] }
    }
    patient.lastInput = patient.time.uptime
    patient.time.advance(by: 59)
    #expect(patient.engine.controller.scheduler.state == .waiting)
    patient.lastInput = nil
    patient.time.advance(by: 20 * 60)
    #expect(patient.engine.controller.scheduler.state == .warning)
}

@MainActor @Test func theMenuFollowsTheEngine() throws {
    let rig = try EngineRig()
    #expect(rig.menu().items[0].title == "Next breaks at 15/75")
    #expect(rig.menu().items.contains { $0.title == "Open at Login" && $0.isChecked })
    rig.engine.perform(.disable(seconds: 1800))
    #expect(rig.menu().items[0].title == "Disabled until 30")
    rig.time.advance(by: 1800)
    #expect(rig.menu().items[0].title == "Next breaks at 15/75")
    rig.engine.perform(.disable(seconds: nil))
    #expect(rig.menu().items[0].title == "Disabled until restart")
    rig.engine.perform(.enable)
    rig.engine.perform(.takeBreak(.long))
    #expect(rig.menu().items[0].title == "On a break")
}

@MainActor @Test func theMenuUsesTheTrayIconSettings() throws {
    let rig = try EngineRig { config in
        for i in config.features.indices where config.features[i].id == "trayicon" { config.features[i].settings["show_time_in_tray"] = .bool(true) }
    }
    #expect(rig.menu().title == "15")
}

@MainActor @Test func theEngineRefusesActionsThatAreNotAllowedNow() throws {
    let rig = try EngineRig()
    rig.time.advance(by: 15 * 60 + 5)
    rig.engine.perform(.disable(seconds: nil))
    #expect(rig.engine.controller.scheduler.state == .warning)
    #expect(!rig.engine.perform(.quit))
}

@MainActor @Test func theAppIsToldWhenTheMenuChanges() throws {
    let rig = try EngineRig()
    func changes(_ action: () -> Void) -> Bool { rig.changes = 0; action(); return rig.changes > 0 }
    #expect(changes { rig.time.advance(by: 15 * 60) })
    #expect(changes { rig.time.advance(by: 10) })
    #expect(changes { rig.time.advance(by: 15) })
    #expect(changes { rig.engine.perform(.disable(seconds: nil)) })
    #expect(changes { rig.engine.perform(.enable) })
}

@MainActor @Test func withoutBreaksTheEngineDoesNothing() throws {
    let rig = try EngineRig { ($0.shortBreaks, $0.longBreaks) = ([], []) }
    rig.time.advance(by: 24 * 3600)
    #expect(rig.log == [])
    #expect(rig.menu().items[0].title == "No breaks available")
    #expect(!rig.menu().allows(.disable(seconds: nil)))
}

@MainActor @Test func aCallSkipsTheBreakBeforeAnythingIsAnnounced() throws {
    let rig = try EngineRig(turnOff("smartpause"))
    rig.surroundings.isCameraInUse = true
    rig.time.advance(by: 16 * 60)
    #expect(rig.log == ["13:15:00 skipped: call"])
    rig.surroundings.isCameraInUse = false
    rig.time.advance(by: 15 * 60)
    #expect(rig.log.contains("13:30:10 show"))
}

@MainActor @Test func aCallThatStartsDuringTheWarningSkipsTheBreak() throws {
    let rig = try EngineRig()
    rig.time.advance(by: 15 * 60 + 5)
    rig.surroundings.isCameraInUse = true
    rig.time.advance(by: 60)
    #expect(rig.log.last == "13:15:10 skipped: call")
    #expect(!rig.log.contains("13:15:10 show"))
}

/// Takes a break and tries to skip it.
@MainActor func skipBreak(_ rig: EngineRig) {
    rig.engine.perform(.takeBreak(.short))
    rig.time.advance(by: 3)
    rig.engine.breakScreen.press(.escape)
}

@MainActor @Test func theThirdBreakInARowCannotBeSkipped() throws {
    let rig = try EngineRig(turnOff("smartpause"))
    skipBreak(rig)
    skipBreak(rig)
    #expect(rig.engine.controller.scheduler.state == .waiting)
    skipBreak(rig)
    #expect(rig.engine.controller.scheduler.state == .onBreak)
    #expect(rig.screen?.showsSkip == false)
    #expect(rig.screen?.notes.count == 1)
    rig.time.advance(by: 15)
    skipBreak(rig)
    #expect(rig.engine.controller.scheduler.state == .waiting)
}

@MainActor @Test func theSkipLimitCanBeOffInTheSettingsOrForABreak() throws {
    let off = try EngineRig { turnOff("limitconsecutiveskipping")(&$0) }
    let elsewhere = try EngineRig { $0.shortBreaks = [BreakConfig("Blink", plugins: ["notification"])] }
    for rig in [off, elsewhere] {
        for _ in 1...4 { skipBreak(rig) }
        #expect(rig.engine.controller.scheduler.state == .waiting)
        #expect(rig.screen?.showsSkip == true)
    }
}

@MainActor private func remember(_ config: inout Config) {
    config.persistState = true
    turnOff("smartpause")(&config)
}

@MainActor @Test func aRestartContinuesWhereItLeftOff() throws {
    let before = try EngineRig(remember)
    before.time.advance(by: 16 * 60)
    skipBreak(before)
    skipBreak(before)
    let session = try #require(before.saved.last)
    #expect(session.minutesToLongBreak == 30 && session.skipped == 2)

    let after = try EngineRig(resuming: session, remember)
    #expect(after.menu().items[0].title == "Next breaks at 15/30")
    skipBreak(after)
    #expect(after.screen?.message == session.nextBreak)
    #expect(after.screen?.showsSkip == false)
}

@MainActor @Test func nothingIsRememberedUnlessTurnedOn() throws {
    let rig = try EngineRig(turnOff("smartpause"))
    rig.time.advance(by: 32 * 60)
    #expect(rig.saved == [])
    let after = try EngineRig(resuming: Session(nextBreak: "Blink your eyes", minutesToLongBreak: 30, skipped: 2))
    #expect(after.menu().items[0].title == "Next breaks at 15/75")
    skipBreak(after)
    #expect(after.screen?.showsSkip == true)
}

@MainActor @Test func theSessionIsOnlySavedWhenItChanges() throws {
    let rig = try EngineRig(remember)
    #expect(rig.saved.count == 1)
    rig.engine.perform(.disable(seconds: nil))
    rig.engine.perform(.enable)
    #expect(rig.saved.count == 1)
    rig.time.advance(by: 16 * 60)
    #expect(rig.saved.count == 2)
}
