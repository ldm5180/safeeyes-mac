// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SafeEyesCore

/// Keeps every display covered during a break, and keeps the keyboard.
@MainActor final class OverlayController: NSObject, BreakScreen {
    var onKey: (BreakScreenKey) -> Void = { _ in }
    var onAction: (BreakScreenAction) -> Void = { _ in }

    private var state: BreakViewState?
    private var panels: [DisplayID: OverlayPanel] = [:]
    private var keyMonitor: Any?
    private var ticker: Timer?
    private var previousApp: NSRunningApplication?
    private var hasKeyboard = true
    /// Stops during sleep, so that sleeping doesn't look like a stuck break.
    private var lastUpdate = SuspendingClock.now
    private var lastRefocus = SuspendingClock.now

    func show(_ model: BreakScreenModel) {
        close()
        let state = BreakViewState(model)
        self.state = state
        previousApp = NSWorkspace.shared.frontmostApplication
        lastUpdate = .now
        lastRefocus = .now
        hasKeyboard = true

        // Start the way out first, so that a failure below can't leave the screen covered.
        let timer = Timer(timeInterval: 0.1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            if event.type == .keyDown { self?.onKey(BreakScreenKey(event)) }
            return nil
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(coverDisplays), name: NSApplication.didChangeScreenParametersNotification, object: nil)

        coverDisplays()
        fadeIn(model.fadeIn)
        if model.isStrict {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableHideApplication]
        }
        keyboardPanel?.makeKey()
        log.notice("Break screen shown on \(self.panels.count) displays; strict: \(model.isStrict)")
    }

    func update(_ model: BreakScreenModel) {
        state?.model = model
        lastUpdate = .now
    }

    func close() {
        guard state != nil else { return }
        state = nil
        ticker?.invalidate()
        ticker = nil
        NSApp.presentationOptions = []
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        NotificationCenter.default.removeObserver(self)
        panels.values.forEach(remove)
        panels.removeAll()
        // Only strict mode activates this app. Hand back to the app the user was in.
        if NSApp.isActive, let previousApp, previousApp != .current {
            NSApp.yieldActivation(to: previousApp)
            previousApp.activate(from: .current)
        }
        previousApp = nil
        log.notice("Break screen closed")
    }

    // MARK: - Displays

    /// Makes the panels match the connected displays. Safe to call at any time and as often as needed.
    @objc private func coverDisplays() {
        guard let state else { return }
        let connected = connectedDisplays()
        let changes = DisplayChanges(covered: panels.mapValues(\.frame), connected: connected, main: CGMainDisplayID())
        guard !changes.isEmpty else { return }
        for id in changes.removed { panels.removeValue(forKey: id).map(remove) }
        for id in changes.moved { panels[id]?.setFrame(connected[id]!, display: true) }
        for id in changes.added {
            let panel = OverlayPanel(frame: connected[id]!, content: BreakView(state: state) { [weak self] in self?.onAction($0) })
            panels[id] = panel
            panel.orderFrontRegardless()
        }
        log.notice("Displays: \(changes.added.count) added, \(changes.moved.count) moved, \(changes.removed.count) removed")
    }

    private func connectedDisplays() -> [DisplayID: CGRect] {
        var displays: [DisplayID: CGRect] = [:]
        for screen in NSScreen.screens {
            if let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID { displays[id] = screen.frame }
        }
        return displays
    }

    private var keyboardPanel: OverlayPanel? {
        DisplayChanges(covered: [:], connected: panels.mapValues(\.frame), main: CGMainDisplayID()).keyboard.flatMap { panels[$0] }
    }

    private func remove(_ panel: OverlayPanel) {
        panel.orderOut(nil)
        panel.contentView = nil
    }

    private func fadeIn(_ seconds: Double) {
        guard seconds > 0 else { return }
        panels.values.forEach { $0.alphaValue = 0 }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = seconds
            panels.values.forEach { $0.animator().alphaValue = 1 }
        }
    }

    // MARK: - While a break runs

    @objc private func tick() {
        // The countdown updates every second. If that stops, give the screen back.
        guard .now - lastUpdate < .seconds(5) else {
            log.fault("The countdown stopped, so the break screen closes")
            return close()
        }
        coverDisplays()  // Also here, in case a display change arrives without a notification.
        let hasKeyboard = panels.values.contains(where: \.isKeyWindow)
        if hasKeyboard != self.hasKeyboard { log.notice("Has the keyboard: \(hasKeyboard)") }
        self.hasKeyboard = hasKeyboard
        if !hasKeyboard, .now - lastRefocus > .milliseconds(300) { takeKeyboardBack() }
    }

    /// Another app can activate itself during a break.
    private func takeKeyboardBack() {
        lastRefocus = .now
        if state?.model.isStrict == true { NSApp.activate(ignoringOtherApps: true) }
        keyboardPanel?.orderFrontRegardless()
        keyboardPanel?.makeKey()
    }
}

private extension BreakScreenKey {
    init(_ event: NSEvent) {
        // A key held down since before the break doesn't count, nor do shortcuts such as Control-Space.
        let isPlain = !event.isARepeat && event.modifierFlags.isDisjoint(with: [.command, .control, .option])
        switch event.keyCode {
        case 53 where isPlain: self = .escape
        case 49 where isPlain: self = .space
        default: self = .other
        }
    }
}
