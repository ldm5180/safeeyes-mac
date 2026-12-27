// SPDX-License-Identifier: GPL-3.0-or-later

/// Covers every display. Implemented by the app.
@MainActor public protocol BreakScreen: AnyObject {
    func show(_ model: BreakScreenModel)
    func update(_ model: BreakScreenModel)
    /// Must be safe to call at any time.
    func close()
}

/// Shows the break screen for exactly as long as a break lasts, and passes on what the user does there.
@MainActor public final class BreakScreenFeature: Feature {
    public let id = "breakscreen"
    public let allowsBreakOverride = false
    public weak var scheduler: BreakScheduler?
    var pauseMedia: (() -> Void)?
    private let config: Config
    private let screen: any BreakScreen
    private var model: BreakScreenModel?

    public init(config: Config, screen: any BreakScreen) {
        self.config = config
        self.screen = screen
    }

    public func breakStarted(_ b: Break) {
        var model = BreakScreenModel(b, config: config)
        scheduler?.activeFeatures.forEach { $0.prepare(&model) }
        self.model = model
        screen.show(model)
    }

    public func countdown(remaining: Int, elapsed: Int) {
        guard var model else { return }
        model.update(remaining: remaining, elapsed: elapsed)
        self.model = model
        screen.update(model)
    }

    public func stopBreak(_ outcome: BreakOutcome) {
        model = nil
        screen.close()
    }

    public func press(_ key: BreakScreenKey) {
        if let action = model?.action(for: key) { perform(action) }
    }

    public func perform(_ action: BreakScreenAction) {
        guard let model, model.allows(action) else { return }
        switch action {
        case .skip: scheduler?.skip()
        case .postpone: scheduler?.postpone()
        case .pauseMedia:
            pauseMedia?()
            self.model?.canPauseMedia = false
            if let model = self.model { screen.update(model) }
        }
    }
}
