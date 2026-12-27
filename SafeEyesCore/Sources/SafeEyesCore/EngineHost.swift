// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Runs the engine, and replaces it when the settings change.
@MainActor public final class EngineHost {
    public private(set) var engine: BreakEngine
    public private(set) var config: Config
    /// Called when the menu may have to change.
    public var onChange: () -> Void = {}
    private let services: SystemServices
    private var pending: Config?
    private var timer: (any Cancellable)?

    public init(config: Config, session: Session? = nil, statistics: Statistics? = nil, services: SystemServices) {
        (self.config, self.services) = (config, services)
        engine = BreakEngine(config: config, session: session, statistics: statistics, services: services)
        engine.onChange = { [weak self] in self?.engineChanged() }
    }

    public func start() { engine.start() }

    /// Call before quitting.
    public func stop() { engine.stop() }

    /// Uses new settings from now on, or once the current warning, break or pause is over.
    public func apply(_ config: Config) {
        pending = config
        update()
    }

    private func engineChanged() {
        // Not at once: the engine is still busy with whatever it is reporting.
        if pending != nil { timer = services.time.schedule(at: .elapsed(services.time.uptime)) { [weak self] in self?.update() } }
        onChange()
    }

    private func update() {
        guard let new = pending, engine.canBeReplaced else { return }
        pending = nil
        guard new != config else { return }
        config = new
        engine = BreakEngine(config: new, continuing: engine.stop(), services: services)
        engine.onChange = { [weak self] in self?.engineChanged() }
        onChange()
    }
}
