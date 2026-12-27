// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: AppController?
    private var links: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = .editing()
        controller = AppController()
        openLinks()
    }

    /// The menu bar icon can be hidden when the menu bar is full, so opening the app again shows the menu.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller?.showMenu()
        return false
    }

    /// Links such as `safeeyesmac://take-break`.
    func application(_ application: NSApplication, open urls: [URL]) {
        // A link that starts the app arrives before the app is ready.
        links += urls
        openLinks()
    }

    private func openLinks() {
        guard let controller else { return }
        links.forEach(controller.open)
        links = []
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.close()
    }
}

private extension NSMenu {
    /// Never visible, because the app has no Dock icon. Without it, Cmd-C, Cmd-V and Cmd-W don't work in the settings window.
    static func editing() -> NSMenu {
        let items: [(String, Selector, String)] = [
            ("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"), ("Cut", #selector(NSText.cut), "x"),
            ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste), "v"),
            ("Select All", #selector(NSText.selectAll), "a"), ("Close", #selector(NSWindow.performClose), "w"),
        ]
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in items { edit.addItem(withTitle: title, action: action, keyEquivalent: key) }
        let main = NSMenu()
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        return main
    }
}
