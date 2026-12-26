// Throwaway overlay experiment (phase 1 of MACOS_PLAN.md).
// The panel setup follows Repose's OverlayManager.swift, Copyright (c) 2026 Fikri Karim, MIT License.
import AppKit
import SwiftUI

enum Mode: String { case normal, strict }

/// Writes to ~/Library/Logs/OverlayExperiment.log. Never records which characters were typed.
@MainActor enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Logs/OverlayExperiment.log")
    static func write(_ text: String) {
        let time = Date.ISO8601FormatStyle(timeZone: .current).time(includingFractionalSeconds: true).format(Date())
        let line = Data("\(time) \(text)\n".utf8)
        FileHandle.standardError.write(line)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        guard let file = try? FileHandle(forWritingTo: url) else { return }
        defer { try? file.close() }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: line)
    }
}

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor @Observable final class OverlayState {
    var mode = Mode.normal
    var remaining = 0
    var spaces = 0
    var otherKeys = 0
    var hasKeyboard = false
}

struct OverlayView: View {
    let state: OverlayState
    let screenName: String
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Text("\(state.mode.rawValue.capitalized) overlay on \(screenName)").font(.title)
            Text(String(format: "%02d:%02d", state.remaining / 60, state.remaining % 60))
                .font(.system(size: 96, weight: .light).monospacedDigit())
            Text(state.hasKeyboard ? "Keyboard: this overlay has it" : "Keyboard: NOT CAPTURED")
                .foregroundStyle(state.hasKeyboard ? .green : .red)
            Text("Space pressed: \(state.spaces)   Other keys: \(state.otherKeys)")
            Text("Esc closes").foregroundStyle(.secondary)
            Button("Close", action: onClose)
        }
        .font(.title2)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .ignoresSafeArea()
    }
}

@MainActor final class OverlayController: NSObject {
    private let state = OverlayState()
    private var panels: [CGDirectDisplayID: OverlayPanel] = [:]
    private var keyMonitor: Any?
    private var ticker: Timer?
    private var deadline = ContinuousClock.now
    private var previousApp: NSRunningApplication?
    private var lastRefocus = ContinuousClock.now

    var isShowing: Bool { ticker != nil }

    func show(_ mode: Mode, seconds: Int) {
        guard !isShowing else { return }
        previousApp = NSWorkspace.shared.frontmostApplication
        Log.write("SHOW \(mode.rawValue) for \(seconds)s; front app: \(frontName)")
        state.mode = mode
        state.remaining = seconds
        state.spaces = 0
        state.otherKeys = 0
        state.hasKeyboard = false
        deadline = .now + .seconds(seconds)

        // Start the way out first, so a failure below can't leave the overlay stuck.
        let timer = Timer(timeInterval: 0.1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event.keyCode)
            return nil
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(syncPanels),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        syncPanels()
        mainPanel?.makeKey()
        if mode == .strict {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.presentationOptions = [
                .hideDock, .hideMenuBar, .disableProcessSwitching, .disableHideApplication,
            ]
        }
    }

    func close(_ reason: String) {
        guard isShowing else { return }
        ticker?.invalidate()
        ticker = nil
        NSApp.presentationOptions = []
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        NotificationCenter.default.removeObserver(self)
        panels.values.forEach(remove)
        panels.removeAll()
        Log.write("CLOSE \(reason); spaces: \(state.spaces), other keys: \(state.otherKeys)")

        if NSApp.isActive, let previousApp {
            NSApp.yieldActivation(to: previousApp)
            previousApp.activate(from: .current)
        }
        let expected = previousApp?.localizedName ?? "none"
        previousApp = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            Log.write("AFTER 1s; front app: \(self.frontName), expected: \(expected)")
        }
    }

    private var frontName: String {
        NSWorkspace.shared.frontmostApplication?.localizedName ?? "none"
    }

    /// Makes the panels match the connected displays. Safe to call at any time and as often as needed.
    /// Displays are matched by ID, because AppKit replaces NSScreen objects, and DisplayLink displays
    /// can come and go in several steps.
    @objc private func syncPanels() {
        guard isShowing else { return }
        var screens: [CGDirectDisplayID: NSScreen] = [:]
        for screen in NSScreen.screens {
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            if let id = screen.deviceDescription[key] as? CGDirectDisplayID { screens[id] = screen }
        }
        for (id, panel) in panels where screens[id] == nil {
            remove(panel)
            panels[id] = nil
            Log.write("DISPLAY \(id) removed")
        }
        for (id, screen) in screens {
            if let panel = panels[id] {
                guard panel.frame != screen.frame else { continue }
                panel.setFrame(screen.frame, display: true)
                Log.write("DISPLAY \(id) moved: screen \(screen.frame), covers: \(panel.frame == screen.frame)")
            } else {
                let panel = makePanel(for: screen)
                panels[id] = panel
                Log.write("DISPLAY \(id) added (\(screen.localizedName)): screen \(screen.frame), "
                    + "covers: \(panel.frame == screen.frame), notch: \(screen.safeAreaInsets.top)")
            }
        }
    }

    /// The panel on the display with the menu bar, or any other if that one isn't covered yet.
    private var mainPanel: OverlayPanel? { panels[CGMainDisplayID()] ?? panels.values.first }

    private func makePanel(for screen: NSScreen) -> OverlayPanel {
        let panel = OverlayPanel(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .black
        panel.hasShadow = false
        // Never set sharingType = .none: DisplayLink shows what it captures from the display,
        // so hiding the overlay from capture could hide it on those monitors.
        panel.contentView = NSHostingView(rootView: OverlayView(
            state: state, screenName: screen.localizedName,
            onClose: { [weak self] in self?.close("button") }))
        panel.setFrame(screen.frame, display: true)
        panel.orderFrontRegardless()
        return panel
    }

    private func remove(_ panel: OverlayPanel) {
        panel.orderOut(nil)
        panel.contentView = nil
    }

    @objc private func tick() {
        let left = deadline - .now
        guard left > .zero else { return close("time up") }
        state.remaining = Int((left / .seconds(1)).rounded(.up))
        syncPanels()  // Also here, in case a display change arrives without a notification.
        let hasKeyboard = panels.values.contains(where: \.isKeyWindow)
        if hasKeyboard != state.hasKeyboard {
            state.hasKeyboard = hasKeyboard
            Log.write("KEYBOARD captured: \(hasKeyboard); app active: \(NSApp.isActive); front app: \(frontName)")
        }
        if !hasKeyboard, .now - lastRefocus > .milliseconds(300) { takeKeyboardBack() }
    }

    /// Another app can activate itself during a break, so both modes take the keyboard back.
    private func takeKeyboardBack() {
        lastRefocus = .now
        Log.write("REFOCUS")
        if state.mode == .strict { NSApp.activate(ignoringOtherApps: true) }
        mainPanel?.orderFrontRegardless()
        mainPanel?.makeKey()
    }

    private func handleKey(_ code: UInt16) {
        switch code {
        case 53:
            Log.write("KEY Esc")
            close("Esc")
        case 49:
            state.spaces += 1
            Log.write("KEY Space")
        default:
            state.otherKeys += 1
            Log.write("KEY other")
        }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private let overlay = OverlayController()
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "Overlay test"
        let menu = NSMenu()
        for (title, action) in [
            ("Normal overlay in 5 s", #selector(showNormal)),
            ("Strict overlay in 5 s", #selector(showStrict)),
            ("Show log", #selector(showLog)),
        ] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        item.menu = menu
        statusItem = item

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self, selector: #selector(spaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        workspace.addObserver(
            self, selector: #selector(appActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        Log.write("LAUNCH on macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")

        // --auto normal|strict [--delay s] [--seconds s] shows one overlay, then quits.
        guard let name = option("--auto"), let mode = Mode(rawValue: name) else { return }
        let delay = option("--delay").flatMap(Double.init) ?? 1
        let seconds = min(option("--seconds").flatMap(Int.init) ?? 2, 60)
        start(mode, delay: delay, seconds: seconds)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + Double(seconds) + 2) { NSApp.terminate(nil) }
    }

    private func option(_ name: String) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    func applicationWillTerminate(_ notification: Notification) { overlay.close("quit") }

    private func start(_ mode: Mode, delay: Double = 5, seconds: Int = 15) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self.overlay.show(mode, seconds: seconds) }
    }

    @objc private func showNormal() { start(.normal) }
    @objc private func showStrict() { start(.strict) }
    @objc private func showLog() { NSWorkspace.shared.open(Log.url) }
    @objc private func spaceChanged() {
        if overlay.isShowing { Log.write("SPACE changed during overlay") }
    }
    @objc private func appActivated(_ note: Notification) {
        guard overlay.isShowing else { return }
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        Log.write("APP activated during overlay: \(app?.localizedName ?? "unknown")")
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// --discoverable shows a Dock icon, so screen-control tools can list the app. Not for real tests.
app.setActivationPolicy(CommandLine.arguments.contains("--discoverable") ? .regular : .accessory)
app.run()
