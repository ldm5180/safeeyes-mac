// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/core.py.
// Copyright (C) 2016 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Runs the cycle of waiting, warning and break, and tells the features about it.
@MainActor public final class BreakScheduler {
    public enum State: Sendable {
        case waiting, warning, onBreak
        /// Turned off by the user.
        case stopped
        /// Paused because the user is idle or the Mac is asleep.
        case resting
    }

    public private(set) var state = State.stopped
    private var queue: BreakQueue?
    private var pending: (any Cancellable)?
    private let config: Config
    private let time: any TimeSource
    private let features: [any Feature]

    public init(
        config: Config, time: any TimeSource, features: [any Feature] = [],
        random: any RandomNumberGenerator = SystemRandomNumberGenerator()
    ) {
        self.config = config
        self.time = time
        self.features = features
        queue = BreakQueue(config: config, random: random)
    }

    public func start() {
        guard queue != nil else { return }
        features.forEach { $0.nextBreakUpdated(Break(type: .short, name: "?", time: 0, duration: 0), at: time.now) }
    }

    public func stop(resting: Bool = false) {}
}
