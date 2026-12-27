// SPDX-License-Identifier: GPL-3.0-or-later
import Observation
import SafeEyesCore
import SwiftUI

/// A break in the settings window. The ID keeps the row in place while its text changes.
struct EditableBreak: Identifiable, Equatable {
    let id = UUID()
    var config: BreakConfig
}

/// The settings as the window shows them. Reports changes shortly after the last one.
@MainActor @Observable final class SettingsModel {
    var config: Config { didSet { changed() } }
    var shortBreaks: [EditableBreak] { didSet { changed() } }
    var longBreaks: [EditableBreak] { didSet { changed() } }
    @ObservationIgnored private let onChange: (Config) -> Void
    @ObservationIgnored private var reported: Config
    @ObservationIgnored private var timer: Timer?

    init(_ config: Config, onChange: @escaping (Config) -> Void) {
        self.config = config
        self.onChange = onChange
        reported = config
        shortBreaks = config.shortBreaks.map { EditableBreak(config: $0) }
        longBreaks = config.longBreaks.map { EditableBreak(config: $0) }
    }

    private func changed() {
        timer?.invalidate()
        timer = .scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.report() }
        }
    }

    /// Also call when the window closes.
    func report() {
        timer?.invalidate()
        var new = config
        new.shortBreaks = shortBreaks.map(\.config)
        new.longBreaks = longBreaks.map(\.config)
        guard new != reported else { return }
        reported = new
        onChange(new)
    }

    // MARK: - Settings of features. The defaults are those of the features themselves.

    func isOn(_ feature: String) -> Binding<Bool> {
        Binding { self.config[feature: feature].enabled } set: { self.config[feature: feature].enabled = $0 }
    }

    func bool(_ feature: String, _ key: String, default value: Bool) -> Binding<Bool> {
        Binding { self.config[feature: feature].settings[key]?.bool ?? value } set: { self.config[feature: feature].settings[key] = .bool($0) }
    }

    func int(_ feature: String, _ key: String, default value: Int) -> Binding<Int> {
        Binding { self.config[feature: feature].settings[key]?.int(from: 0) ?? value } set: { self.config[feature: feature].settings[key] = .int($0) }
    }

    func string(_ feature: String, _ key: String) -> Binding<String> {
        Binding { self.config[feature: feature].settings[key]?.string ?? "" } set: { self.config[feature: feature].settings[key] = .string($0) }
    }
}
