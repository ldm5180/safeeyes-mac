// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// What the engine needs from macOS.
@MainActor public struct SystemServices {
    public var time: any TimeSource
    public var screen: any BreakScreen
    public var notifier: any Notifier
    /// Gets the volume from 0 to 1.
    public var play: (AlertSound, Double) -> Void
    public var timeSinceInput: () -> Duration
    public var surroundings: () -> Surroundings
    /// Called when Do Not Disturb skips a break.
    public var breakSkipped: (DoNotDisturb.Reason) -> Void
    /// Called when Smart Pause stops the countdown, and with the time away when the user is back.
    public var idleChanged: (SmartPause.Change) -> Void = { _ in }
    /// Called with what to remember, if `persist_state` is on.
    public var save: (Session) -> Void
    /// Called with the statistics, if they are on.
    public var saveStatistics: (Statistics) -> Void = { _ in }
    /// Nil if macOS has no way to do this.
    public var pauseMedia: (() -> Void)?

    public init(
        time: any TimeSource, screen: any BreakScreen, notifier: any Notifier,
        play: @escaping (AlertSound, Double) -> Void, timeSinceInput: @escaping () -> Duration,
        surroundings: @escaping () -> Surroundings, breakSkipped: @escaping (DoNotDisturb.Reason) -> Void,
        save: @escaping (Session) -> Void
    ) {
        (self.time, self.screen, self.notifier, self.play) = (time, screen, notifier, play)
        (self.timeSinceInput, self.surroundings, self.breakSkipped, self.save) = (timeSinceInput, surroundings, breakSkipped, save)
    }
}

/// Everything the app does, apart from talking to macOS. Built from the settings.
@MainActor public final class BreakEngine {
    public let controller: BreakController
    public let breakScreen: BreakScreenFeature
    /// Called when the menu may have to change.
    public var onChange: () -> Void = {}
    private let menuSettings: [String: JSONValue]
    private let smartPause: SmartPause?
    private let skipLimit: SkipLimit
    private let healthStats: HealthStats
    private let save: ((Session) -> Void)?
    private var lastSaved: Session?
    private let config: Config
    private let time: any TimeSource

    /// `session` and `statistics` are what was saved last time.
    public convenience init(config: Config, session: Session? = nil, statistics: Statistics? = nil, services: SystemServices) {
        self.init(config: config, resuming: config.persistState ? session : nil, statistics: statistics, services: services)
    }

    /// Takes over from an engine with other settings, and starts.
    convenience init(config: Config, continuing old: Remains, services: SystemServices) {
        let hasSameIntervals = config.hasSameIntervals(as: old.config)
        var session = old.session
        // With new intervals the cycle starts again.
        if !hasSameIntervals { session.minutesToLongBreak = .max }
        self.init(config: config, resuming: session, statistics: old.statistics, services: services)
        if old.isEnabled {
            controller.enable(nextBreakAt: hasSameIntervals ? old.nextBreakAt : nil)
        } else {
            controller.disable(until: old.disabledUntil)
        }
        smartPause?.startMonitoring()
    }

    private init(config: Config, resuming session: Session?, statistics: Statistics?, services: SystemServices) {
        self.config = config
        time = services.time
        save = config.persistState ? services.save : nil
        menuSettings = config[feature: "trayicon"].settings
        breakScreen = BreakScreenFeature(config: config, screen: services.screen)
        let idle = config[feature: "smartpause"]
        let smartPause = idle.enabled ? SmartPause(
            idleTime: .seconds(idle.settings["idle_time"]?.int(from: 1) ?? 5),
            postponeIfActive: idle.settings["postpone_if_active"]?.bool ?? false,
            time: services.time, timeSinceInput: services.timeSinceInput, onChange: services.idleChanged) : nil
        self.smartPause = smartPause
        let skipLimit = SkipLimit(config[feature: "limitconsecutiveskipping"], skipped: session?.skipped ?? 0)
        self.skipLimit = skipLimit
        let healthStats = HealthStats(
            config[feature: "healthstats"], saved: statistics, time: services.time, save: services.saveStatistics)
        self.healthStats = healthStats
        let observer = ChangeObserver()

        // The settings decide who is asked first. The screen and the menu never object, so they come last.
        var features: [any Feature] = config.features.compactMap { feature in
            switch feature.id {
            case "notification": BreakNotification(feature, warningTime: config.preBreakWarningTime, notifier: services.notifier)
            case "audiblealert": AudibleAlert(feature, play: services.play)
            case "smartpause": smartPause
            case "limitconsecutiveskipping": skipLimit
            case "healthstats": healthStats
            case "mediacontrol": services.pauseMedia == nil ? nil : MediaControl(feature)
            case "donotdisturb": DoNotDisturb(feature, surroundings: services.surroundings, onSkip: services.breakSkipped)
            default: nil
            }
        }
        features += [breakScreen, observer]
        controller = BreakController(
            scheduler: BreakScheduler(config: config, time: services.time, features: features, resuming: session), time: services.time)

        breakScreen.scheduler = controller.scheduler
        breakScreen.pauseMedia = services.pauseMedia
        smartPause?.controller = controller
        observer.onChange = { [weak self] in
            self?.saveSession()
            self?.onChange()
        }
    }

    private var session: Session {
        var session = controller.scheduler.session
        session.skipped = skipLimit.skipped
        return session
    }

    private func saveSession() {
        let session = session
        guard let save, session != lastSaved else { return }
        lastSaved = session
        save(session)
    }

    public func start() {
        controller.enable()
        smartPause?.startMonitoring()
    }

    /// Not during a warning or break, which must not be called off, nor while the user is away.
    var canBeReplaced: Bool { [.waiting, .stopped].contains(controller.scheduler.state) }

    /// What the next engine needs to go on from here.
    struct Remains {
        let config: Config
        let session: Session
        let nextBreakAt: Duration?
        let isEnabled: Bool
        let disabledUntil: Date?
        let statistics: Statistics
    }

    /// Stops for good.
    @discardableResult func stop() -> Remains {
        let (session, nextBreakAt) = (session, controller.scheduler.nextBreakAt)
        let (isEnabled, disabledUntil) = (controller.isEnabled, controller.disabledUntil)
        controller.disable()
        smartPause?.stopMonitoring()
        return Remains(
            config: config, session: session, nextBreakAt: nextBreakAt, isEnabled: isEnabled, disabledUntil: disabledUntil,
            statistics: healthStats.statistics)
    }

    public func menu(opensAtLogin: Bool, formatTime: (Date) -> String) -> MenuModel {
        var status = MenuStatus()
        status.state = controller.scheduler.state
        status.isEnabled = controller.isEnabled
        status.disabledUntil = controller.disabledUntil
        status.hasShortBreaks = controller.scheduler.hasBreaks(.short)
        status.hasLongBreaks = controller.scheduler.hasBreaks(.long)
        status.nextShort = controller.scheduler.nextBreakDate(.short)
        status.nextLong = controller.scheduler.nextBreakDate(.long)
        status.opensAtLogin = opensAtLogin
        return MenuModel(status, settings: menuSettings, formatTime: formatTime)
    }

    /// Carries out the actions that concern breaks. Returns false for those the app has to do.
    @discardableResult public func perform(_ action: MenuAction) -> Bool {
        // The menu may have been open for a while, so check again.
        guard menu(opensAtLogin: false, formatTime: { _ in "" }).allows(action) else { return false }
        switch action {
        case .enable: controller.enable()
        case .disable(let seconds): controller.disable(until: seconds.map { time.now + Double($0) })
        case .takeBreak(let type): controller.scheduler.takeBreak(type)
        case .openAtLogin, .settings, .about, .quit: return false
        }
        onChange()
        return true
    }
}

/// Reports everything that can change the menu.
@MainActor private final class ChangeObserver: Feature {
    let id = "menu"
    let allowsBreakOverride = false
    var onChange: () -> Void = {}
    func nextBreakUpdated(_ b: Break, at date: Date) { onChange() }
    func warningStarted(_ b: Break) { onChange() }
    func breakStarted(_ b: Break) { onChange() }
    func stopBreak(_ outcome: BreakOutcome) { onChange() }
}

private extension Config {
    /// Whether the waits between breaks are the same.
    func hasSameIntervals(as other: Config) -> Bool {
        shortBreakInterval == other.shortBreakInterval && longBreakInterval == other.longBreakInterval
            && shortBreaks.map(\.interval) == other.shortBreaks.map(\.interval)
            && longBreaks.map(\.interval) == other.longBreaks.map(\.interval)
    }
}
