// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: AppController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller = AppController()
    }

    /// The menu bar icon can be hidden when the menu bar is full, so opening the app again shows the menu.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller?.showMenu()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.close()
    }
}
