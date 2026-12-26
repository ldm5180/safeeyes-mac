// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import Testing
@testable import SafeEyesCore

private func model(duration: Int = 15, elapsed: Int = 5, _ edit: (inout Config) -> Void = { _ in }) -> BreakScreenModel {
    var config = Config()
    edit(&config)
    var model = BreakScreenModel(Break(type: .short, name: "Blink", time: 15, duration: duration, image: "a.png"), config: config)
    model.update(remaining: duration - elapsed, elapsed: elapsed)
    return model
}

@Test func theScreenStartsWithTheWholeBreakLeft() {
    let model = BreakScreenModel(Break(type: .short, name: "Blink", time: 15, duration: 15, image: "a.png"), config: Config())
    #expect(model.message == "Blink")
    #expect(model.image == "a.png")
    #expect(model.countdown == "00:15")
    #expect(!model.buttonsWork)
}

@Test(arguments: [(9, "00:09"), (60, "01:00"), (754, "12:34"), (3600, "60:00")])
func theCountdownShowsMinutesAndSeconds(seconds: Int, text: String) {
    #expect(model(duration: seconds, elapsed: 0).countdown == text)
}

@Test func strictModeHidesSkipAndPostponeHasItsOwnSetting() {
    #expect(model().showsSkip && !model().showsPostpone && !model().isStrict)
    let strict = model { $0.strictBreak = true; $0.allowPostpone = true }
    #expect(!strict.showsSkip && strict.showsPostpone && strict.isStrict)
}

@Test func buttonsAndKeysWaitForTheDisableTime() {
    let early = model(elapsed: 1) { $0.allowPostpone = true }, later = model(elapsed: 2) { $0.allowPostpone = true }
    #expect(!early.buttonsWork && later.buttonsWork)
    #expect(early.action(for: .escape) == nil && early.action(for: .space) == nil)
    #expect(!early.allows(.skip) && !early.allows(.postpone))
    #expect(later.action(for: .escape) == .skip && later.action(for: .space) == .postpone)
    #expect(later.allows(.skip) && later.allows(.postpone))
    #expect(later.action(for: .other) == nil)
    #expect(model(elapsed: 0) { $0.shortcutDisableTime = 0 }.buttonsWork)
}

@Test func keysForHiddenButtonsDoNothing() {
    #expect(model().action(for: .space) == nil)
    #expect(!model().allows(.postpone))
    let strict = model { $0.strictBreak = true }
    #expect(strict.action(for: .escape) == nil)
    #expect(!strict.allows(.skip))
}

@Test func theFadeInIsInSecondsAndCanBeTurnedOff() {
    #expect(model().fadeIn == 1.5)
    #expect(model { $0.fadeInBreakScreen = false }.fadeIn == 0)
}

@Test func imagesFitTheScreenAndAreNeverEnlarged() {
    let screen = CGSize(width: 1000, height: 1000)
    func fit(_ width: Double, _ height: Double) -> CGSize { BreakScreenModel.imageSize(CGSize(width: width, height: height), on: screen) }
    #expect(fit(200, 100) == CGSize(width: 200, height: 100))
    #expect(fit(1600, 200) == CGSize(width: 800, height: 100))
    #expect(fit(600, 600) == CGSize(width: 300, height: 300))
    #expect(fit(0, 0) == .zero)
}
