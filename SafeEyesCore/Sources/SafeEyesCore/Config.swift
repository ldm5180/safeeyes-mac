// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public struct BreakConfig: Equatable, Sendable {
    public var name: String
    public var duration: Int?
    public var interval: Int?
    public var image: String?
    public var plugins: [String]

    public init(_ name: String, duration: Int? = nil, interval: Int? = nil, image: String? = nil, plugins: [String] = []) {
        self.name = name
        self.duration = duration
        self.interval = interval
        self.image = image
        self.plugins = plugins
    }
}

public enum PostponeUnit: String, Sendable { case minutes, seconds }

public struct FeatureConfig: Equatable, Sendable {
    public var id: String
    public var enabled: Bool
    public var settings: [String: JSONValue]

    public init(_ id: String, enabled: Bool = true, settings: [String: JSONValue] = [:]) {
        self.id = id
        self.enabled = enabled
        self.settings = settings
    }
}

/// Property names follow the keys in the original safeeyes.json.
public struct Config: Equatable, Sendable {
    public var shortBreaks: [BreakConfig] = []
    public var longBreaks: [BreakConfig] = []
    /// In the order they are asked about each break. Called `plugins` in the file.
    public var features: [FeatureConfig] = []
    /// Minutes.
    public var shortBreakInterval = 15
    public var longBreakInterval = 75
    /// Seconds.
    public var shortBreakDuration = 15
    public var longBreakDuration = 60
    public var preBreakWarningTime = 10
    public var postponeDuration = 5
    public var postponeUnit = PostponeUnit.minutes
    public var randomOrder = true
    public var allowPostpone = false
    public var strictBreak = false
    /// Seconds before Skip and Postpone work.
    public var shortcutDisableTime = 2
    public var persistState = false
    public var fadeInBreakScreen = true
    /// Milliseconds.
    public var fadeInBreakScreenDuration = 1500

    public init() {}
}

extension Config {
    var postponeTime: Duration { .seconds(postponeUnit == .minutes ? postponeDuration * 60 : postponeDuration) }
}

public extension Config {
    /// Replaces the settings found in a safeeyes.json file. Returns the keys it had to ignore.
    /// Throws, changing nothing, if the file isn't a JSON object.
    mutating func apply(json: Data) throws -> [String] {
        var reader = SettingsReader(values: try JSONDecoder().decode([String: JSONValue].self, from: json))
        reader.read("random_order", into: &randomOrder)
        reader.read("allow_postpone", into: &allowPostpone)
        reader.read("strict_break", into: &strictBreak)
        reader.read("persist_state", into: &persistState)
        reader.read("fade_in_break_screen", into: &fadeInBreakScreen)
        reader.read("short_break_interval", into: &shortBreakInterval, from: 1)
        reader.read("long_break_interval", into: &longBreakInterval, from: 1)
        reader.read("short_break_duration", into: &shortBreakDuration, from: 1)
        reader.read("long_break_duration", into: &longBreakDuration, from: 1)
        reader.read("postpone_duration", into: &postponeDuration, from: 1)
        reader.read("pre_break_warning_time", into: &preBreakWarningTime, from: 0)
        reader.read("shortcut_disable_time", into: &shortcutDisableTime, from: 0)
        reader.read("fade_in_break_screen_duration", into: &fadeInBreakScreenDuration, from: 0)
        reader.read("postpone_unit", into: &postponeUnit) { $0.string.flatMap(PostponeUnit.init) }
        reader.readBreaks("short_breaks", into: &shortBreaks)
        reader.readBreaks("long_breaks", into: &longBreaks)
        reader.readFeatures("plugins", into: &features)
        return reader.ignored
    }
}

/// Reads settings one at a time, so that a bad value costs only itself.
private struct SettingsReader {
    let values: [String: JSONValue]
    var ignored: [String] = []

    mutating func read<T>(_ key: String, into target: inout T, _ convert: (JSONValue) -> T?) {
        guard let value = values[key] else { return }
        if let converted = convert(value) { target = converted } else { ignored.append(key) }
    }

    /// Separate from `read`, where a failed conversion would pass for a valid nil.
    mutating func readOptional<T>(_ key: String, into target: inout T?, _ convert: (JSONValue) -> T?) {
        guard let value = values[key] else { return }
        if let converted = convert(value) { target = converted } else { ignored.append(key) }
    }

    mutating func read(_ key: String, into target: inout Bool) {
        read(key, into: &target) { $0.bool }
    }

    mutating func read(_ key: String, into target: inout Int, from minimum: Int) {
        read(key, into: &target) { $0.int(from: minimum) }
    }

    mutating func readBreaks(_ key: String, into target: inout [BreakConfig]) {
        guard let value = values[key] else { return }
        guard let items = value.array else { return ignored.append(key) }
        target = items.enumerated().compactMap { index, item in
            let path = "\(key)[\(index)]"
            guard let object = item.object, let name = object["name"]?.string,
                  object["duration"] == nil || object["duration"]?.int(from: 1) != nil
            else {
                ignored.append(path)
                return nil
            }
            var details = SettingsReader(values: object)
            var result = BreakConfig(name, duration: object["duration"]?.int(from: 1))
            details.readOptional("interval", into: &result.interval) { $0.int(from: 1) }
            details.readOptional("image", into: &result.image) { $0.string }
            details.read("plugins", into: &result.plugins) { $0.array?.compactMap(\.string) }
            ignored += details.ignored.map { "\(path).\($0)" }
            return result
        }
    }

    /// The file decides the order. Features it doesn't mention keep their settings and come last.
    mutating func readFeatures(_ key: String, into target: inout [FeatureConfig]) {
        guard let value = values[key] else { return }
        guard let items = value.array else { return ignored.append(key) }
        var remaining = target
        var result: [FeatureConfig] = []
        for (index, item) in items.enumerated() {
            let path = "\(key)[\(index)]"
            guard let object = item.object, let id = object["id"]?.string, !result.contains(where: { $0.id == id }) else {
                ignored.append(path)
                continue
            }
            var feature = FeatureConfig(id)
            if let known = remaining.firstIndex(where: { $0.id == id }) { feature = remaining.remove(at: known) }
            var details = SettingsReader(values: object)
            details.read("enabled", into: &feature.enabled)
            details.readSettings("settings", into: &feature.settings)
            ignored += details.ignored.map { "\(path).\($0)" }
            result.append(feature)
        }
        target = result + remaining
    }

    mutating func readSettings(_ key: String, into target: inout [String: JSONValue]) {
        guard let value = values[key] else { return }
        guard let object = value.object else { return ignored.append(key) }
        for (name, new) in object {
            if let old = target[name], !old.hasSameType(as: new) {
                ignored.append("\(key).\(name)")
            } else {
                target[name] = new
            }
        }
    }
}
