// SPDX-License-Identifier: GPL-3.0-or-later
import Testing
@testable import SafeEyesCore

@MainActor private final class FakeScreen: BreakScreen, Notifier {
    var log: [String] = []
    func show(_ model: BreakScreenModel) { log.append("show \(model.message) \(model.countdown)") }
    func update(_ model: BreakScreenModel) { log.append(model.countdown) }
    func close() { log.append("close") }
    func show(_ text: String) { log.append(text) }
    func remove() { log.append("remove") }
}

/// A rig whose break screen can be used, five seconds into the first break unless told otherwise.
@MainActor private func screenRig(at seconds: Double = 15 * 60 + 15, _ edit: (inout Config) -> Void = { _ in })
    -> (rig: Rig, screen: FakeScreen, feature: BreakScreenFeature) {
    var config = Config()
    edit(&config)
    let screen = FakeScreen(), feature = BreakScreenFeature(config: config, screen: screen)
    let rig = Rig(features: { _ in [feature] })
    feature.scheduler = rig.scheduler
    rig.scheduler.start()
    rig.time.advance(by: seconds)
    return (rig, screen, feature)
}

@MainActor @Test func theScreenCountsDownAndClosesAtTheEnd() {
    let (rig, screen, _) = screenRig(at: 15 * 60 + 9)
    #expect(screen.log == [])
    rig.time.advance(by: 3)
    #expect(screen.log == ["show break 1 00:15", "00:15", "00:14", "00:13"])
    rig.time.advance(by: 60)
    #expect(screen.log.suffix(2) == ["00:01", "close"])
}

@MainActor @Test(arguments: ["skip", "postpone", "disable", "sleep"]) func theScreenClosesOnEveryWayOutOfABreak(way: String) {
    let (rig, screen, _) = screenRig()
    switch way {
    case "skip": rig.scheduler.skip()
    case "postpone": rig.scheduler.postpone()
    case "disable": rig.scheduler.stop()
    default: rig.scheduler.stop(resting: true)
    }
    #expect(screen.log.last == "close")
    #expect(screen.log.count { $0 == "close" } == 1)
    rig.time.advance(by: 60)
    #expect(screen.log.last == "close")
}

@MainActor @Test func theScreenSkipsAndPostponesOnlyWhenAllowed() {
    let normal = screenRig()
    normal.feature.press(.space)
    normal.feature.perform(.postpone)
    #expect(normal.rig.scheduler.state == .onBreak)
    normal.feature.press(.escape)
    #expect(normal.rig.feature.log.last == "13:15:15 skipped")

    let early = screenRig(at: 15 * 60 + 11)
    early.feature.press(.escape)
    early.feature.perform(.skip)
    #expect(early.rig.scheduler.state == .onBreak)

    let postponable = screenRig { $0.allowPostpone = true }
    postponable.feature.perform(.postpone)
    #expect(postponable.rig.feature.log.last == "13:15:15 postponed")
}

@MainActor @Test func theScreenIgnoresKeysOutsideABreak() {
    let (rig, _, feature) = screenRig()
    rig.scheduler.skip()
    rig.scheduler.takeBreak()
    // A press left over from the last break must not count for this one.
    feature.press(.escape)
    #expect(rig.scheduler.state == .onBreak)
}

@MainActor private func sounds(_ config: FeatureConfig, _ way: BreakOutcome) -> [String] {
    var log: [String] = []
    let alert = AudibleAlert(config) { log.append("\($0) \($1)") }
    let b = Break(type: .short, name: "a", time: 15, duration: 15)
    alert.warningStarted(b)
    alert.stopBreak(way)
    return log
}

@MainActor @Test func soundsPlayAtTheWarningAndAfterACompletedBreak() {
    let config = FeatureConfig("audiblealert")
    #expect(sounds(config, .completed) == ["beforeBreak 1.0", "afterBreak 1.0"])
    #expect(sounds(config, .skipped) == ["beforeBreak 1.0"])
    #expect(sounds(config, .postponed) == ["beforeBreak 1.0"])
}

@MainActor @Test func soundsCanBeTurnedOffOneByOneAndTheVolumeIsClamped() {
    func alert(_ settings: [String: JSONValue]) -> [String] { sounds(FeatureConfig("audiblealert", settings: settings), .completed) }
    #expect(alert(["pre_break_alert": .bool(false)]) == ["afterBreak 1.0"])
    #expect(alert(["post_break_alert": .bool(false), "volume": .int(25)]) == ["beforeBreak 0.25"])
    #expect(alert(["post_break_alert": .bool(false), "volume": .int(900)]) == ["beforeBreak 1.0"])
    #expect(alert(["volume": .int(-5)]) == [])
}

@MainActor @Test func theNotificationShowsAtTheWarningAndGoesWhenTheBreakStarts() {
    let center = FakeScreen()
    let rig = Rig(features: { _ in [BreakNotification(FeatureConfig("notification"), warningTime: 10, notifier: center)] })
    rig.scheduler.start()
    center.log = []
    rig.time.advance(by: 15 * 60 + 9)
    #expect(center.log == ["Ready for a short break in 10 seconds"])
    rig.time.advance(by: 1)
    #expect(center.log.last == "remove")
}

@MainActor @Test func theNotificationNamesALongBreak() {
    let center = FakeScreen()
    let feature = BreakNotification(FeatureConfig("notification"), warningTime: 1, notifier: center)
    feature.warningStarted(Break(type: .long, name: "a", time: 75, duration: 60))
    #expect(center.log == ["Ready for a long break in 1 second"])
}

@MainActor @Test func theNotificationGoesWhenTheBreakIsCalledOff() {
    let center = FakeScreen()
    let rig = Rig(features: { _ in [BreakNotification(FeatureConfig("notification"), warningTime: 10, notifier: center)] })
    rig.scheduler.start()
    rig.time.advance(by: 15 * 60 + 5)
    rig.scheduler.stop(resting: true)
    rig.time.advance(by: 60)
    rig.scheduler.start()
    #expect(center.log.last == "remove")
}
