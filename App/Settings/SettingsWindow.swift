// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SafeEyesCore
import SwiftUI

@MainActor final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var model: SettingsModel?

    /// Brings the window to the front, or opens it with these settings.
    func show(_ config: Config, onChange: @escaping (Config) -> Void, openFile: @escaping () -> Void) {
        if window == nil {
            let model = SettingsModel(config, onChange: onChange)
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model, openFile: openFile)))
            window.title = "Safe Eyes Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 560, height: 620))
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            (self.window, self.model) = (window, model)
        }
        // Windows of apps without a Dock icon open behind the others otherwise.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Closes the window and reports any last change.
    func close() { window?.close() }

    func windowWillClose(_ notification: Notification) {
        // Ends editing, so that a number still being typed counts.
        window?.makeFirstResponder(nil)
        model?.report()
        (window, model) = (nil, nil)
    }
}
