// SPDX-License-Identifier: GPL-3.0-or-later
import Testing
@testable import SafeEyesCore

@Test(arguments: [(15, 75, 20, 100), (20, 100, 15, 75), (15, 70, 20, 100), (15, 15, 20, 40), (30, 10, 10, 20)])
func theLongIntervalStaysAMultipleOfTheShortOne(short: Int, long: Int, newShort: Int, newLong: Int) {
    var config = Config()
    (config.shortBreakInterval, config.longBreakInterval) = (short, long)
    config.changeShortBreakInterval(to: newShort)
    #expect(config.shortBreakInterval == newShort)
    #expect(config.longBreakInterval == newLong)
}

@Test func featuresCanBeChangedOneByOne() {
    var config = Config()
    config.features = [FeatureConfig("a"), FeatureConfig("b", settings: ["x": .int(1)])]
    config[feature: "b"].settings["x"] = .int(2)
    config[feature: "b"].enabled = false
    #expect(config.features == [FeatureConfig("a"), FeatureConfig("b", enabled: false, settings: ["x": .int(2)])])
    #expect(!config[feature: "missing"].enabled)
    config[feature: "missing"].enabled = true
    #expect(config.features.last == FeatureConfig("missing"))
}

@Test(arguments: [(100, 100), (109, 100), (110, 120), (119, 120), (20, 40), (0, 40)])
func theLongIntervalIsRoundedToAMultiple(asked: Int, set: Int) {
    var config = Config()
    config.shortBreakInterval = 20
    config.changeLongBreakInterval(to: asked)
    #expect(config.longBreakInterval == set)
}
