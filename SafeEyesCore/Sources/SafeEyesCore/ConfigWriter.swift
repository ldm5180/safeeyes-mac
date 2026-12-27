// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public extension Config {
    /// The user's settings file with these settings in it. Only what differs from the file is changed,
    /// so anything this app doesn't know, or that the user left to the defaults, stays that way.
    /// Throws if the file isn't a JSON object, because writing would then lose what the user has there.
    func json(defaults: Data, user: Data?) throws -> Data {
        var file = try user.map { try JSONDecoder().decode([String: JSONValue].self, from: $0) } ?? [:]
        let saved = Config.load(defaults: defaults, user: user).config

        let old = saved.values
        for (key, value) in values where old[key] != value { file[key] = value }

        var plugins = file["plugins"]?.array ?? []
        for feature in features {
            let before = saved.features.first { $0.id == feature.id }
            guard feature != before else { continue }
            let index = plugins.firstIndex { $0.object?["id"]?.string == feature.id }
            let entry = JSONValue.object(feature.entry(updating: index.flatMap { plugins[$0].object }, before: before))
            if let index { plugins[index] = entry } else { plugins.append(entry) }
        }
        if !plugins.isEmpty { file["plugins"] = .array(plugins) }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }

    /// Everything but the features, by its key in the file.
    private var values: [String: JSONValue] {
        [
            "short_break_interval": .int(shortBreakInterval), "long_break_interval": .int(longBreakInterval),
            "short_break_duration": .int(shortBreakDuration), "long_break_duration": .int(longBreakDuration),
            "pre_break_warning_time": .int(preBreakWarningTime),
            "postpone_duration": .int(postponeDuration), "postpone_unit": .string(postponeUnit.rawValue),
            "random_order": .bool(randomOrder), "allow_postpone": .bool(allowPostpone), "strict_break": .bool(strictBreak),
            "shortcut_disable_time": .int(shortcutDisableTime), "persist_state": .bool(persistState),
            "fade_in_break_screen": .bool(fadeInBreakScreen), "fade_in_break_screen_duration": .int(fadeInBreakScreenDuration),
            "short_breaks": .array(shortBreaks.map(\.json)), "long_breaks": .array(longBreaks.map(\.json)),
        ]
    }
}

private extension BreakConfig {
    var json: JSONValue {
        var object: [String: JSONValue] = ["name": .string(name)]
        object["duration"] = duration.map(JSONValue.int)
        object["interval"] = interval.map(JSONValue.int)
        object["image"] = image.map(JSONValue.string)
        if !plugins.isEmpty { object["plugins"] = .array(plugins.map(JSONValue.string)) }
        return .object(object)
    }
}

private extension FeatureConfig {
    func entry(updating old: [String: JSONValue]?, before: FeatureConfig?) -> [String: JSONValue] {
        var entry = old ?? ["id": .string(id)]
        if enabled != before?.enabled { entry["enabled"] = .bool(enabled) }
        let changed = settings.filter { before?.settings[$0.key] != $0.value }
        if !changed.isEmpty { entry["settings"] = .object((entry["settings"]?.object ?? [:]).merging(changed) { $1 }) }
        return entry
    }
}
