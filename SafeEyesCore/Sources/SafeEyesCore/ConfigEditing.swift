// The rule for the long interval is ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/ui/settings_dialog.py.
// Copyright (C) 2016 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later

/// What the settings window needs to change settings.
public extension Config {
    /// Keeps the number of short breaks between two long ones.
    mutating func changeShortBreakInterval(to minutes: Int) {
        // At least one short break in between.
        let count = max(2, (longBreakInterval + shortBreakInterval - 1) / shortBreakInterval)
        shortBreakInterval = minutes
        longBreakInterval = minutes * count
    }

    /// A whole number of short intervals, at least two.
    mutating func changeLongBreakInterval(to minutes: Int) {
        longBreakInterval = shortBreakInterval * max(2, (minutes + shortBreakInterval / 2) / shortBreakInterval)
    }

    /// The feature's settings. Off if the file doesn't mention it.
    subscript(feature id: String) -> FeatureConfig {
        get { features.first { $0.id == id } ?? FeatureConfig(id, enabled: false) }
        set {
            if let index = features.firstIndex(where: { $0.id == id }) { features[index] = newValue } else { features.append(newValue) }
        }
    }
}
