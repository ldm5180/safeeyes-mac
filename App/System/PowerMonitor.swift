// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SafeEyesCore

/// Pauses breaks during sleep and while the screen is locked.
@MainActor final class PowerMonitor: NSObject {
    /// The current one: it changes with the settings.
    private let controller: () -> BreakController
    private let clock: AlarmClock

    init(controller: @escaping () -> BreakController, clock: AlarmClock) {
        (self.controller, self.clock) = (controller, clock)
        super.init()
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        // Undocumented, but widely used.
        let system = DistributedNotificationCenter.default()
        system.addObserver(self, selector: #selector(locked), name: .init("com.apple.screenIsLocked"), object: nil, suspensionBehavior: .deliverImmediately)
        system.addObserver(self, selector: #selector(unlocked), name: .init("com.apple.screenIsUnlocked"), object: nil, suspensionBehavior: .deliverImmediately)
        NotificationCenter.default.addObserver(self, selector: #selector(clockChanged), name: .NSSystemClockDidChange, object: nil)
    }

    @objc private func willSleep() {
        log.notice("Sleep")
        controller().began(.asleep)
    }

    @objc private func didWake() {
        log.notice("Wake")
        controller().ended(.asleep)
        clock.check()
    }

    @objc private func locked() {
        log.notice("Lock")
        controller().began(.locked)
    }

    @objc private func unlocked() {
        log.notice("Unlock")
        controller().ended(.locked)
    }

    @objc private func clockChanged() { clock.check() }
}
