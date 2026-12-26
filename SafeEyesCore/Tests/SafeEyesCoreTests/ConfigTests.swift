// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

private func config(_ json: String) throws -> (Config, ignored: [String]) {
    var config = Config()
    let ignored = try config.apply(json: Data(json.utf8))
    return (config, ignored.sorted())
}

@Test func everySettingIsRead() throws {
    let (config, ignored) = try config("""
        {"random_order": false, "allow_postpone": true, "short_break_interval": 20, "long_break_interval": 60,
         "long_break_duration": 90, "pre_break_warning_time": 0, "short_break_duration": 25, "persist_state": true,
         "postpone_duration": 7, "postpone_unit": "seconds", "shortcut_disable_time": 0, "strict_break": true,
         "fade_in_break_screen": false, "fade_in_break_screen_duration": 500}
        """)
    var expected = Config()
    expected.randomOrder = false
    expected.allowPostpone = true
    expected.shortBreakInterval = 20
    expected.longBreakInterval = 60
    expected.longBreakDuration = 90
    expected.preBreakWarningTime = 0
    expected.shortBreakDuration = 25
    expected.persistState = true
    expected.postponeDuration = 7
    expected.postponeUnit = .seconds
    expected.shortcutDisableTime = 0
    expected.strictBreak = true
    expected.fadeInBreakScreen = false
    expected.fadeInBreakScreenDuration = 500
    #expect(config == expected)
    #expect(ignored == [])
}

@Test func missingKeysKeepTheirValuesAndUnknownOnesAreHarmless() throws {
    let (config, ignored) = try config(#"{"short_break_interval": 20, "shortcut_skip": 9, "from_the_future": {"a": [1]}}"#)
    var expected = Config()
    expected.shortBreakInterval = 20
    #expect(config == expected)
    #expect(ignored == [])
}

@Test func badValuesAreIgnoredOneByOne() throws {
    let (config, ignored) = try config("""
        {"random_order": 0, "short_break_interval": "20", "long_break_interval": 0, "short_break_duration": -5,
         "long_break_duration": 1.5, "pre_break_warning_time": 9000000000000000000, "postpone_unit": "hours",
         "allow_postpone": null, "strict_break": true}
        """)
    var expected = Config()
    expected.strictBreak = true
    #expect(config == expected)
    #expect(ignored == [
        "allow_postpone", "long_break_duration", "long_break_interval", "postpone_unit",
        "pre_break_warning_time", "random_order", "short_break_duration", "short_break_interval",
    ])
}

@Test(arguments: ["", "not json", "[1, 2]", "{\"random_order\": false"]) func aBrokenFileChangesNothing(json: String) {
    var config = Config()
    #expect(throws: (any Error).self) { try config.apply(json: Data(json.utf8)) }
    #expect(config == Config())
}

@Test func breaksAreRead() throws {
    let (config, ignored) = try config("""
        {"short_breaks": [{"name": "a"}, {"name": "b", "duration": 30, "interval": 5, "image": "b.png", "plugins": ["healthstats"]}],
         "long_breaks": []}
        """)
    #expect(config.shortBreaks == [
        BreakConfig("a"), BreakConfig("b", duration: 30, interval: 5, image: "b.png", plugins: ["healthstats"]),
    ])
    #expect(config.longBreaks == [])
    #expect(ignored == [])
}

@Test func aBadBreakCostsOnlyItself() throws {
    let (config, ignored) = try config("""
        {"short_breaks": [{"name": "a"}, {"duration": 5}, 7, {"name": "bad duration", "duration": "5"},
                          {"name": "bad details", "interval": -5, "image": 3, "plugins": "x"}],
         "long_breaks": "none"}
        """)
    // As in the original, a bad duration drops the break. Other bad details use the defaults.
    #expect(config.shortBreaks == [BreakConfig("a"), BreakConfig("bad details")])
    #expect(config.longBreaks == Config().longBreaks)
    #expect(ignored == [
        "long_breaks", "short_breaks[1]", "short_breaks[2]", "short_breaks[3]",
        "short_breaks[4].image", "short_breaks[4].interval", "short_breaks[4].plugins",
    ])
}

@Test func theOriginalDefaultFileIsReadInFull() throws {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/safeeyes-3.7.1", withExtension: "json"))
    var config = Config()
    #expect(try config.apply(json: Data(contentsOf: url)) == [])
    #expect(config.shortBreaks.count == 13)
    #expect(config.longBreaks.count == 6)
    #expect(config.features.map(\.id) == [
        "donotdisturb", "notification", "audiblealert", "trayicon", "smartpause",
        "screensaver", "healthstats", "mediacontrol", "limitconsecutiveskipping",
    ])
    #expect(config.features.filter { !$0.enabled }.map(\.id) == ["healthstats"])
    #expect(config.features.first { $0.id == "smartpause" }?.settings == ["idle_time": .int(5), "postpone_if_active": .bool(false)])
}

@Test func featureSettingsAreMergedWithTheDefaults() throws {
    var config = Config()
    config.features = [
        FeatureConfig("smartpause", settings: ["idle_time": .int(5), "postpone_if_active": .bool(false)]),
        FeatureConfig("healthstats", enabled: false),
    ]
    let ignored = try config.apply(json: Data("""
        {"plugins": [{"id": "healthstats", "enabled": true}, {"enabled": true},
                     {"id": "smartpause", "enabled": "yes", "settings": {"idle_time": 60, "postpone_if_active": 1, "new": 1}}]}
        """.utf8))
    // The file decides the order. Settings of the wrong type keep their old value.
    #expect(config.features == [
        FeatureConfig("healthstats", enabled: true),
        FeatureConfig("smartpause", settings: ["idle_time": .int(60), "postpone_if_active": .bool(false), "new": .int(1)]),
    ])
    #expect(ignored.sorted() == ["plugins[1]", "plugins[2].enabled", "plugins[2].settings.postpone_if_active"])
}

@Test func featuresMissingFromTheFileAreKept() throws {
    var config = Config()
    config.features = [FeatureConfig("a"), FeatureConfig("b"), FeatureConfig("c")]
    let ignored = try config.apply(json: Data(#"{"plugins": [{"id": "b", "enabled": false}, {"id": "b"}]}"#.utf8))
    #expect(config.features == [FeatureConfig("b", enabled: false), FeatureConfig("a"), FeatureConfig("c")])
    #expect(ignored == ["plugins[1]"])
}
