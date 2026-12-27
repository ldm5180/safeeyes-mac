// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SafeEyesCore

/// The user's settings, in the same format as Safe Eyes on Linux.
@MainActor final class SettingsFile {
    private let url: URL

    init() {
        // --settings <file> uses another file, for tests.
        let arguments = CommandLine.arguments
        if let i = arguments.firstIndex(of: "--settings"), i + 1 < arguments.count {
            url = URL(filePath: arguments[i + 1])
        } else {
            url = URL.applicationSupportDirectory.appending(path: "SafeEyesMac/safeeyes.json")
        }
    }

    var session: SavedFile<Session> { SavedFile(url: url.deletingLastPathComponent().appending(path: "session.json")) }
    var statistics: SavedFile<Statistics> { SavedFile(url: url.deletingLastPathComponent().appending(path: "statistics.json")) }

    private var defaults: Data {
        Bundle.main.url(forResource: "safeeyes", withExtension: "json").flatMap { try? Data(contentsOf: $0) } ?? Data()
    }

    func load() -> (config: Config, problems: [String]) {
        guard FileManager.default.fileExists(atPath: url.path) else { return Config.load(defaults: defaults, user: nil) }
        do {
            return Config.load(defaults: defaults, user: try Data(contentsOf: url))
        } catch {
            return (Config.load(defaults: defaults, user: nil).config, [error.localizedDescription])
        }
    }

    /// Whether there is a file that isn't valid JSON. Then nothing can be saved without losing what is in it.
    var isDamaged: Bool {
        guard let data = try? Data(contentsOf: url) else { return false }
        return (try? JSONDecoder().decode([String: JSONValue].self, from: data)) == nil
    }

    /// Changes only what is different, and nothing if the file is damaged.
    func save(_ config: Config) throws {
        let user = FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil
        let data = try config.json(defaults: defaults, user: user)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // The file itself, in case the user keeps it elsewhere and links to it.
        try data.write(to: url.resolvingSymlinksInPath(), options: .atomic)
    }

    /// Opens the file in the user's editor, creating it from the defaults if there is none. Never overwrites it.
    func open() {
        do {
            if !FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try defaults.write(to: url, options: .withoutOverwriting)
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
            return
        }
        let editor = NSWorkspace.shared.urlForApplication(toOpen: url) ?? URL(filePath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([url], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration())
    }

    func showProblems(_ problems: [String]) {
        let alert = NSAlert()
        alert.messageText = "Some settings were ignored"
        alert.informativeText = problems.joined(separator: "\n") + "\n\n" + url.path
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Open Settings")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn { open() }
    }
}
