// SPDX-License-Identifier: GPL-3.0-or-later
import SafeEyesCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: SettingsModel
    let openFile: () -> Void

    var body: some View {
        TabView {
            GeneralSettings(model: model, openFile: openFile).tabItem { Label("General", systemImage: "gearshape") }
            BreakSettings(model: model).tabItem { Label("Breaks", systemImage: "eye") }
            FeatureSettings(model: model).tabItem { Label("Features", systemImage: "switch.2") }
        }
        .padding(.top, 8)
        .frame(minWidth: 520, minHeight: 420)
    }
}

/// A whole number that can be typed or stepped. Numbers outside the range become the nearest one inside it.
struct NumberRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step = 1
    let unit: String

    var body: some View {
        let limited = Binding { value } set: { value = min(range.upperBound, max(range.lowerBound, $0)) }
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField(title, value: limited, format: .number.grouping(.never))
                    .labelsHidden().multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder).frame(width: 64)
                Stepper(title, value: limited, in: range, step: step).labelsHidden()
                Text(unit).foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
            }
        }
    }
}

private struct GeneralSettings: View {
    @Bindable var model: SettingsModel
    let openFile: () -> Void

    var body: some View {
        let short = Binding { model.config.shortBreakInterval } set: { model.config.changeShortBreakInterval(to: $0) }
        let long = Binding { model.config.longBreakInterval } set: { model.config.changeLongBreakInterval(to: $0) }
        Form {
            Section("Short breaks") {
                NumberRow(title: "Every", value: short, range: 1...240, unit: "minutes")
                NumberRow(title: "For", value: $model.config.shortBreakDuration, range: 1...3600, step: 5, unit: "seconds")
            }
            Section {
                NumberRow(title: "Every", value: long, range: short.wrappedValue * 2...2880, step: short.wrappedValue, unit: "minutes")
                NumberRow(title: "For", value: $model.config.longBreakDuration, range: 1...3600, step: 5, unit: "seconds")
            } header: {
                Text("Long breaks")
            } footer: {
                Text("A long break takes the place of a short one, so its time is a multiple of the short one.")
            }
            Section("Before and during a break") {
                NumberRow(title: "Announce it", value: $model.config.preBreakWarningTime, range: 0...600, step: 5, unit: "seconds")
                Toggle("Strict: breaks can't be skipped", isOn: $model.config.strictBreak)
                Toggle("Breaks can be postponed", isOn: $model.config.allowPostpone)
                if model.config.allowPostpone {
                    NumberRow(title: "Postpone for", value: $model.config.postponeDuration, range: 1...3600, unit: "")
                    Picker("Unit", selection: $model.config.postponeUnit) {
                        Text("Minutes").tag(PostponeUnit.minutes)
                        Text("Seconds").tag(PostponeUnit.seconds)
                    }
                }
                NumberRow(title: "Buttons work after", value: $model.config.shortcutDisableTime, range: 0...600, unit: "seconds")
                Toggle("Fade in", isOn: $model.config.fadeInBreakScreen)
            }
            Section {
                Toggle("Show breaks in random order", isOn: $model.config.randomOrder)
                Toggle("Continue where I left off after a restart", isOn: $model.config.persistState)
            }
            Section {
                LabeledContent("All settings are kept in a file.") { Button("Open File", action: openFile) }
            }
        }
        .formStyle(.grouped)
    }
}
