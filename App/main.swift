// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// No Dock icon. --dock shows one, so that screen-control tools can find the app during tests.
app.setActivationPolicy(CommandLine.arguments.contains("--dock") ? .regular : .accessory)
app.run()
