// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import OSLog
import SafeEyesCore

let log = Logger(subsystem: "local.safeeyesmac", category: "app")

/// Connects the engine to macOS.
@MainActor final class AppController {
    /// Keeps App Nap from delaying the timers. The Mac can still sleep.
    private let activity = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep, reason: "Timing breaks")
    private let clock = SystemClock()
    private let screen = OverlayController()
    private let sounds = SoundPlayer()
    private let settings = SettingsFile()
    private let settingsWindow = SettingsWindow()
    private let host: EngineHost
    private let menuBar = MenuBarController()
    private let power: PowerMonitor

    init() {
        let (config, problems) = settings.load()
        let (session, statistics) = (settings.session, settings.statistics)
        if !config.persistState { session.delete() }
        var services = SystemServices(
            time: clock.alarms, screen: screen, notifier: UserNotifier(),
            play: { [sounds] in sounds.play($0, volume: $1) },
            timeSinceInput: { IdleMonitor.read().timeSinceInput },
            surroundings: { SurroundingsMonitor.read() },
            breakSkipped: { log.notice("Break skipped: \(String(describing: $0), privacy: .public)") },
            save: { session.save($0) })
        services.idleChanged = { change in
            switch change {
            case .paused: log.notice("Smart Pause: countdown stopped")
            case .resumed(let away): log.notice("Smart Pause: countdown continues after \(Int(away / .seconds(1))) s without input")
            }
        }
        services.saveStatistics = { statistics.save($0) }
        services.pauseMedia = MediaController.pause
        host = EngineHost(config: config, session: session.load(), statistics: statistics.load(), services: services)
        power = PowerMonitor(controller: { [host] in host.engine.controller }, clock: clock.alarms)

        screen.onKey = { [host] key in
            // Never log which other keys were typed.
            if key != .other { log.notice("Key: \(String(describing: key), privacy: .public)") }
            host.engine.breakScreen.press(key)
        }
        screen.onAction = { [host] action in
            log.notice("Button: \(String(describing: action), privacy: .public)")
            host.engine.breakScreen.perform(action)
        }
        menuBar.model = { [host] in
            host.engine.menu(opensAtLogin: LoginItem.isEnabled) { $0.formatted(date: .omitted, time: .shortened) }
        }
        menuBar.onAction = { [weak self] in self?.perform($0) }
        host.onChange = { [weak host, menuBar] in
            menuBar.refresh()
            // An open menu would keep the keyboard during the break.
            if host?.engine.controller.scheduler.state == .onBreak { menuBar.closeMenu() }
        }
        host.start()
        menuBar.refresh()
        log.notice("Started; \(problems.count) problems in the settings")
        if !problems.isEmpty { settings.showProblems(problems) }
    }

    func showMenu() { menuBar.popUp() }

    /// Always leaves the screen usable.
    func close() {
        settingsWindow.close()
        host.stop()
        screen.close()
    }

    func open(_ url: URL) {
        guard let action = MenuAction(url: url) else { return log.error("Not a valid link") }
        perform(action)
    }

    private func showSettings() {
        // Read the file again, in case it was edited meanwhile.
        let (config, problems) = settings.load()
        guard !settings.isDamaged else { return settings.showProblems(problems) }
        apply(config)
        settingsWindow.show(config, onChange: { [weak self] in self?.save($0) }, openFile: { [weak self] in
            // The window would overwrite what is changed in the file.
            self?.settingsWindow.close()
            self?.settings.open()
        })
    }

    private func save(_ config: Config) {
        do {
            try settings.save(config)
            apply(config)
        } catch {
            log.error("Can't save the settings: \(error.localizedDescription, privacy: .public)")
            NSAlert(error: error).runModal()
        }
    }

    private func apply(_ config: Config) {
        host.apply(config)
        if !config.persistState { settings.session.delete() }
    }

    private func perform(_ action: MenuAction) {
        guard !host.engine.perform(action) else { return }
        guard menuBar.model().allows(action) else { return log.notice("Not possible now: \(String(describing: action), privacy: .public)") }
        switch action {
        case .openAtLogin: LoginItem.toggle()
        case .settings: showSettings()
        case .about:
            NSApp.activate(ignoringOtherApps: true)
            NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(
                string: "Based on Safe Eyes by Gobinath and contributors.\ngithub.com/slgobinath/safeeyes\n\nGPL-3.0-or-later",
                attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor])])
        case .quit: NSApp.terminate(nil)
        case .enable, .disable, .takeBreak: break
        }
    }
}
