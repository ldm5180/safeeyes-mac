// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

private let defaults = Data(#"{"short_break_interval": 20, "long_break_interval": 60, "short_breaks": [{"name": "a"}]}"#.utf8)

@Test func theUsersSettingsGoOnTopOfTheDefaults() {
    let (config, problems) = Config.load(defaults: defaults, user: Data(#"{"long_break_interval": 90}"#.utf8))
    #expect(config.shortBreakInterval == 20)
    #expect(config.longBreakInterval == 90)
    #expect(config.shortBreaks == [BreakConfig("a")])
    #expect(problems == [])
}

@Test func withoutAUserFileTheDefaultsApply() {
    let (config, problems) = Config.load(defaults: defaults, user: nil)
    #expect(config.shortBreakInterval == 20)
    #expect(problems == [])
}

@Test func aBrokenUserFileIsReportedAndTheDefaultsApply() {
    let (config, problems) = Config.load(defaults: defaults, user: Data("{ oops".utf8))
    #expect(config.shortBreakInterval == 20)
    #expect(problems == ["The file is not valid JSON, so the default settings are in use."])
}

@Test func ignoredSettingsAreReportedInOrder() {
    let (config, problems) = Config.load(defaults: defaults, user: Data(#"{"strict_break": 1, "random_order": "x", "long_break_interval": 90}"#.utf8))
    #expect(config.longBreakInterval == 90)
    #expect(problems == ["Ignored random_order.", "Ignored strict_break."])
}
