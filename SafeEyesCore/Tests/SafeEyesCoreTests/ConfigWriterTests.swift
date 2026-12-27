// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

private func original() throws -> Data {
    try Data(contentsOf: #require(Bundle.module.url(forResource: "Fixtures/safeeyes-3.7.1", withExtension: "json")))
}

/// Changes settings the way the app does. Returns the new file, and the settings it gives.
private func change(_ user: String?, _ edit: (inout Config) -> Void) throws -> (file: [String: JSONValue], after: Config, wanted: Config) {
    let defaults = try original(), user = user.map { Data($0.utf8) }
    var wanted = Config.load(defaults: defaults, user: user).config
    edit(&wanted)
    let data = try wanted.json(defaults: defaults, user: user)
    let after = Config.load(defaults: defaults, user: data)
    #expect(after.problems == [])
    return (try JSONDecoder().decode([String: JSONValue].self, from: data), after.config, wanted)
}

private func sorted(_ config: Config) -> Config {
    var config = config
    config.features.sort { $0.id < $1.id }
    return config
}

@Test func everySettingSurvivesSavingAndLoading() throws {
    let (_, after, wanted) = try change(nil) {
        $0.shortBreakInterval = 20; $0.longBreakInterval = 100; $0.shortBreakDuration = 21; $0.longBreakDuration = 61
        $0.preBreakWarningTime = 11; $0.postponeDuration = 6; $0.postponeUnit = .seconds; $0.randomOrder = false
        $0.allowPostpone = true; $0.strictBreak = true; $0.shortcutDisableTime = 3; $0.persistState = true
        $0.fadeInBreakScreen = false; $0.fadeInBreakScreenDuration = 100
        $0.shortBreaks = [BreakConfig("a", duration: 30, interval: 5, image: "a.png", plugins: ["healthstats"]), BreakConfig("b")]
        $0.longBreaks = []
        for i in $0.features.indices { $0.features[i].enabled.toggle(); $0.features[i].settings["volume"] = .int(40) }
    }
    #expect(after != Config.load(defaults: try original(), user: nil).config)
    #expect(sorted(after) == sorted(wanted))
}

@Test func onlyWhatChangedIsWritten() throws {
    #expect(try change(nil) { _ in }.file == [:])
    #expect(try change(nil) { $0.strictBreak = true }.file == ["strict_break": .bool(true)])
    #expect(try change(#"{"strict_break": true}"#) { $0.strictBreak = false }.file == ["strict_break": .bool(false)])
    let volume = try change(nil) { config in
        for i in config.features.indices where config.features[i].id == "audiblealert" { config.features[i].settings["volume"] = .int(40) }
    }
    #expect(volume.file == ["plugins": .array([.object(["id": .string("audiblealert"), "settings": .object(["volume": .int(40)])])])])
}

@Test func whatTheAppDoesNotKnowIsKept() throws {
    let file = """
        {"shortcut_skip": 9, "future": {"a": [1, 2.5, null]}, "short_break_interval": 20,
         "short_breaks": [{"name": "a", "note": "mine"}],
         "plugins": [{"id": "other", "version": "1"}, {"id": "smartpause", "version": "0.0.3", "settings": {"idle_time": 9, "x": 1}}]}
        """
    let changed = try change(file) { config in
        config.strictBreak = true
        for i in config.features.indices where config.features[i].id == "smartpause" { config.features[i].enabled = false }
    }
    var expected = try JSONDecoder().decode([String: JSONValue].self, from: Data(file.utf8))
    expected["strict_break"] = .bool(true)
    expected["plugins"] = .array([
        .object(["id": .string("other"), "version": .string("1")]),
        .object(["id": .string("smartpause"), "version": .string("0.0.3"), "enabled": .bool(false),
                 "settings": .object(["idle_time": .int(9), "x": .int(1)])]),
    ])
    #expect(changed.file == expected)
}

@Test func aBrokenFileIsNotOverwritten() throws {
    let defaults = try original()
    #expect(throws: (any Error).self) { try Config().json(defaults: defaults, user: Data("{ oops".utf8)) }
}

@Test func theFileIsReadable() throws {
    var config = Config.load(defaults: try original(), user: nil).config
    config.strictBreak = true
    config.shortBreakDuration = 20
    config.shortBreaks = [BreakConfig("Look away / blink")]
    let text = String(decoding: try config.json(defaults: try original(), user: nil), as: UTF8.self)
    #expect(text.hasPrefix("{\n  \"short_break_duration\" : 20,\n  \"short_breaks\""))
    #expect(text.contains("Look away / blink"))
}
