// SPDX-License-Identifier: GPL-3.0-or-later
import SafeEyesCore
import SwiftUI
import UniformTypeIdentifiers

struct BreakSettings: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            BreakList(title: "Short breaks", breaks: $model.shortBreaks, defaultDuration: model.config.shortBreakDuration)
            BreakList(title: "Long breaks", breaks: $model.longBreaks, defaultDuration: model.config.longBreakDuration)
        }
        .formStyle(.grouped)
    }
}

private struct BreakList: View {
    let title: String
    @Binding var breaks: [EditableBreak]
    let defaultDuration: Int
    @FocusState private var focused: UUID?

    var body: some View {
        Section {
            ForEach($breaks) { $item in
                BreakRow(config: $item.config, defaultDuration: defaultDuration) { breaks.removeAll { $0.id == item.id } }
                    .focused($focused, equals: item.id)
            }
            .onMove { breaks.move(fromOffsets: $0, toOffset: $1) }
            Button("Add Break", systemImage: "plus") {
                let new = EditableBreak(config: BreakConfig("New break"))
                breaks.append(new)
                focused = new.id
            }
        } header: {
            Text(title)
        } footer: {
            if breaks.isEmpty { Text("There are no \(title.lowercased()).") }
        }
    }
}

private struct BreakRow: View {
    @Binding var config: BreakConfig
    let defaultDuration: Int
    let delete: () -> Void
    @State private var showsDetails = false

    var body: some View {
        HStack {
            TextField("Message", text: $config.name).labelsHidden()
            if let duration = config.duration { Text("\(duration) s").foregroundStyle(.secondary) }
            if config.image != nil { Image(systemName: "photo").foregroundStyle(.secondary).accessibilityLabel("Has a picture") }
            Button("Length and picture", systemImage: "slider.horizontal.3") { showsDetails = true }
                .popover(isPresented: $showsDetails) { details }
            Button("Delete", systemImage: "trash", action: delete)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    private var details: some View {
        let hasOwnLength = Binding { config.duration != nil } set: { config.duration = $0 ? defaultDuration : nil }
        return Form {
            Toggle("Its own length", isOn: hasOwnLength)
            if config.duration != nil {
                NumberRow(title: "For", value: Binding { config.duration ?? defaultDuration } set: { config.duration = $0 },
                          range: 1...3600, step: 5, unit: "seconds")
            }
            LabeledContent("Picture") {
                HStack {
                    if let image = config.image {
                        Text((image as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                        Button("Remove") { config.image = nil }
                    }
                    Button("Choose…", action: choosePicture)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 380, height: 180)
    }

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url { config.image = url.path }
    }
}
