// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import OSLog
import SafeEyesCore

let log = Logger(subsystem: "local.safeeyesmac", category: "app")

/// Connects the engine to macOS.
@MainActor final class AppController {
    private let clock = SystemClock()
    private let screen = OverlayController()
    private let sounds = SoundPlayer()
    private let settings = SettingsFile()
    private let engine: BreakEngine
    private let menuBar = MenuBarController()
    private let power: PowerMonitor

    init() {
        let (config, problems) = settings.load()
        let session = settings.session
        if !config.persistState { session.delete() }
        engine = BreakEngine(config: config, session: session.load(), services: SystemServices(
            time: clock.alarms, screen: screen, notifier: UserNotifier(),
            play: { [sounds] in sounds.play($0, volume: $1) },
            timeSinceInput: { IdleMonitor.read().timeSinceInput },
            surroundings: { SurroundingsMonitor.read() },
            breakSkipped: { log.notice("Break skipped: \(String(describing: $0), privacy: .public)") },
            save: { session.save($0) }))
        power = PowerMonitor(controller: engine.controller, clock: clock.alarms)

        screen.onKey = { [engine] key in
            // Never log which other keys were typed.
            if key != .other { log.notice("Key: \(String(describing: key), privacy: .public)") }
            engine.breakScreen.press(key)
        }
        screen.onAction = { [engine] action in
            log.notice("Button: \(String(describing: action), privacy: .public)")
            engine.breakScreen.perform(action)
        }
        menuBar.model = { [engine] in
            engine.menu(opensAtLogin: LoginItem.isEnabled) { $0.formatted(date: .omitted, time: .shortened) }
        }
        menuBar.onAction = { [weak self] in self?.perform($0) }
        engine.onChange = { [engine, menuBar] in
            menuBar.refresh()
            // An open menu would keep the keyboard during the break.
            if engine.controller.scheduler.state == .onBreak { menuBar.closeMenu() }
        }
        engine.start()
        menuBar.refresh()
        log.notice("Started; \(problems.count) problems in the settings")
        if !problems.isEmpty { settings.showProblems(problems) }
    }

    func showMenu() { menuBar.popUp() }

    /// Always leaves the screen usable.
    func close() { screen.close() }

    private func perform(_ action: MenuAction) {
        guard !engine.perform(action), menuBar.model().allows(action) else { return }
        switch action {
        case .openAtLogin: LoginItem.toggle()
        case .settings: settings.open()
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
