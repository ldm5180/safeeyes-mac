// SPDX-License-Identifier: GPL-3.0-or-later
import Testing
@testable import SafeEyesCore

/// What the break screen shows after the given breaks.
@MainActor private func screen(after outcomes: [BreakOutcome], settings: [String: JSONValue] = [:]) -> BreakScreenModel {
    let limit = SkipLimit(FeatureConfig("limitconsecutiveskipping", settings: settings))
    outcomes.forEach(limit.stopBreak)
    var config = Config()
    config.allowPostpone = true
    var model = BreakScreenModel(Break(type: .short, name: "Blink", time: 15, duration: 15), config: config)
    model.update(remaining: 10, elapsed: 5)
    limit.prepare(&model)
    return model
}

@MainActor @Test func twoBreaksInARowCanBeCutShort() {
    for outcomes in [[], [.skipped], [.postponed]] as [[BreakOutcome]] {
        #expect(screen(after: outcomes).showsSkip)
        #expect(screen(after: outcomes).showsPostpone)
    }
    for outcomes in [[.skipped, .skipped], [.skipped, .postponed], [.postponed, .postponed, .skipped]] as [[BreakOutcome]] {
        let model = screen(after: outcomes)
        #expect(!model.showsSkip && !model.showsPostpone)
        #expect(model.action(for: .escape) == nil && model.action(for: .space) == nil)
    }
}

@MainActor @Test func aFinishedBreakStartsTheCountAgain() {
    #expect(screen(after: [.skipped, .skipped, .completed]).showsSkip)
    #expect(!screen(after: [.skipped, .completed, .skipped, .skipped]).showsSkip)
}

@MainActor @Test func theSkipLimitCanBeChanged() {
    let key = "number_of_allowed_skips_in_a_row"
    #expect(!screen(after: [], settings: [key: .int(0)]).showsSkip)
    #expect(screen(after: [.skipped, .skipped], settings: [key: .int(3)]).showsSkip)
    #expect(!screen(after: [.skipped, .skipped], settings: [key: .int(-1)]).showsSkip)
}

@MainActor @Test func theBreakScreenSaysHowManyBreaksWereCutShort() {
    #expect(screen(after: []).notes == [])
    #expect(screen(after: [.skipped]).notes == ["Skipped or postponed 1 of 2 breaks in a row"])
    #expect(screen(after: [.skipped, .skipped]).notes == ["Skipped or postponed 2 of 2 breaks in a row"])
}
