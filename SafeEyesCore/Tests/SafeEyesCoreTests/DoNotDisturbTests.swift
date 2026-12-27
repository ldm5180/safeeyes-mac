// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import Testing
@testable import SafeEyesCore

private let someBreak = Break(type: .short, name: "Blink", time: 15, duration: 15)

/// The reason for skipping a break now, or nil if it goes ahead.
@MainActor private func reason(
    _ settings: [String: JSONValue] = [:], stage: BreakStage = .start, requested: Bool = false, during edit: (inout Surroundings) -> Void
) -> DoNotDisturb.Reason? {
    var now = Surroundings()
    now.frontApp = 7
    now.frontBundleID = "com.example.Player"
    now.displays = [.init(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))]
    edit(&now)
    var reason: DoNotDisturb.Reason?
    let feature = DoNotDisturb(FeatureConfig("donotdisturb", settings: settings), surroundings: { now }, onSkip: { reason = $0 })
    let decision = feature.decide(someBreak, at: stage, requestedByUser: requested)
    #expect(decision == (reason == nil ? .proceed : .skip))
    return reason
}

private func fillScreen(_ now: inout Surroundings) {
    now.windows = [.init(app: 7, layer: 0, frame: now.displays[0].frame)]
}

@MainActor @Test func breaksGoAheadWhenNothingIsGoingOn() {
    #expect(reason { _ in } == nil)
}

@MainActor @Test func fullScreenAppsAreNotDisturbed() {
    #expect(reason(during: fillScreen) == .fullScreen)
    #expect(reason(stage: .warning, during: fillScreen) == .fullScreen)
    #expect(reason(requested: true, during: fillScreen) == .fullScreen)
}

@MainActor @Test func callsAreNotDisturbedUnlessTurnedOff() {
    #expect(reason { $0.isInCall = true } == .call)
    #expect(reason(["while_in_call": .bool(true)]) { $0.isInCall = true } == .call)
    #expect(reason(["while_in_call": .bool(false)]) { $0.isInCall = true } == nil)
}

@MainActor @Test func batteryOnlyCountsIfTurnedOn() {
    #expect(reason { $0.isOnBattery = true } == nil)
    #expect(reason(["while_on_battery": .bool(true)]) { $0.isOnBattery = true } == .battery)
    #expect(reason(["while_on_battery": .bool(true)]) { _ in } == nil)
}

@MainActor @Test func listedAppsAreNeverDisturbed() {
    let settings: [String: JSONValue] = ["skip_break_windows": .string("com.example.other  COM.example.player")]
    #expect(reason(settings) { _ in } == .app)
    #expect(reason(settings) { $0.frontBundleID = "com.example.Play" } == nil)
    #expect(reason(settings) { $0.frontBundleID = nil } == nil)
}

@MainActor @Test func listedAppsCanBeInterruptedInFullScreenButNotInACall() {
    let settings: [String: JSONValue] = ["take_break_windows": .string("com.example.player")]
    #expect(reason(settings, during: fillScreen) == nil)
    #expect(reason(settings) { fillScreen(&$0); $0.isInCall = true } == .call)
    #expect(reason(settings) { fillScreen(&$0); $0.frontBundleID = "com.example.other" } == .fullScreen)
    // An app in both lists isn't disturbed, as in the original.
    #expect(reason(settings.merging(["skip_break_windows": .string("com.example.player")]) { $1 }) { _ in } == .app)
}
