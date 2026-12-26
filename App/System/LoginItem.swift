// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import ServiceManagement

/// macOS keeps the setting, so always ask it.
@MainActor enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func toggle() {
        do {
            if isEnabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            log.error("Can't change the login item: \(error.localizedDescription, privacy: .public)")
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
