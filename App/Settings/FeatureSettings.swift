// SPDX-License-Identifier: GPL-3.0-or-later
import SafeEyesCore
import SwiftUI
import UniformTypeIdentifiers

struct FeatureSettings: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            Section("Do Not Disturb") {
                Toggle("Skip breaks in full screen and at other bad times", isOn: model.isOn("donotdisturb"))
                if isOn("donotdisturb") {
                    Toggle("While the camera or microphone is in use",
                           isOn: model.bool("donotdisturb", "while_in_call", default: true))
                    Toggle("On battery power", isOn: model.bool("donotdisturb", "while_on_battery", default: false))
                    AppList(title: "Never interrupt", apps: model.string("donotdisturb", "skip_break_windows"))
                    AppList(title: "Interrupt even in full screen", apps: model.string("donotdisturb", "take_break_windows"))
                }
            }
            Section("Smart Pause") {
                Toggle("Pause while I'm away from the keyboard", isOn: model.isOn("smartpause"))
                if isOn("smartpause") {
                    NumberRow(title: "Away after", value: model.int("smartpause", "idle_time", default: 5), range: 5...3600, step: 5, unit: "seconds")
                    Toggle("Wait until I stop typing before a break", isOn: model.bool("smartpause", "postpone_if_active", default: false))
                }
            }
            Section("Skip limit") {
                Toggle("Limit skipping and postponing", isOn: model.isOn("limitconsecutiveskipping"))
                if isOn("limitconsecutiveskipping") {
                    NumberRow(title: "At most", value: model.int("limitconsecutiveskipping", "number_of_allowed_skips_in_a_row", default: 2),
                              range: 0...100, unit: "in a row")
                }
            }
            Section("Announcements") {
                Toggle("Show a notification before a break", isOn: model.isOn("notification"))
                Toggle("Play sounds", isOn: model.isOn("audiblealert"))
                if isOn("audiblealert") {
                    Toggle("Before a break", isOn: model.bool("audiblealert", "pre_break_alert", default: true))
                    Toggle("When a break ends", isOn: model.bool("audiblealert", "post_break_alert", default: true))
                    NumberRow(title: "Volume", value: model.int("audiblealert", "volume", default: 100), range: 0...100, step: 10, unit: "%")
                }
            }
            Section("Break screen") {
                Toggle("Button to pause music and videos", isOn: model.isOn("mediacontrol"))
                Toggle("Show statistics", isOn: model.isOn("healthstats"))
                if isOn("healthstats") { DatePicker("A new day starts at", selection: dayStart, displayedComponents: .hourAndMinute) }
            }
            Section("Menu bar") {
                Toggle("Show the time of the next break", isOn: model.bool("trayicon", "show_time_in_tray", default: false))
                if model.bool("trayicon", "show_time_in_tray", default: false).wrappedValue {
                    Toggle("Only for long breaks", isOn: model.bool("trayicon", "show_long_time_in_tray", default: false))
                }
                Toggle("Breaks can be turned off", isOn: model.bool("trayicon", "allow_disabling", default: true))
            }
        }
        .formStyle(.grouped)
    }

    private func isOn(_ feature: String) -> Bool { model.isOn(feature).wrappedValue }

    private var dayStart: Binding<Date> {
        let cron = model.string("healthstats", "statistics_reset_cron")
        return Binding {
            Calendar.current.nextDate(after: .now, matching: HealthStats.dayStart(cron.wrappedValue), matchingPolicy: .nextTime) ?? .now
        } set: {
            let time = Calendar.current.dateComponents([.hour, .minute], from: $0)
            cron.wrappedValue = HealthStats.cron(hour: time.hour ?? 0, minute: time.minute ?? 0)
        }
    }
}

/// Apps by bundle ID, separated by spaces as in the original.
private struct AppList: View {
    let title: String
    @Binding var apps: String

    private var ids: [String] { apps.split(whereSeparator: \.isWhitespace).map(String.init) }

    var body: some View {
        LabeledContent(title) {
            VStack(alignment: .trailing) {
                ForEach(ids, id: \.self) { id in
                    HStack {
                        Text(name(of: id)).help(id)
                        Button("Remove", systemImage: "minus.circle") { apps = ids.filter { $0 != id }.joined(separator: " ") }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                Button("Add App…", action: add)
            }
        }
    }

    private func name(of id: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { FileManager.default.displayName(atPath: $0.path) } ?? id
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        guard panel.runModal() == .OK, let id = panel.url.flatMap(Bundle.init(url:))?.bundleIdentifier, !ids.contains(id) else { return }
        apps = (ids + [id]).joined(separator: " ")
    }
}
