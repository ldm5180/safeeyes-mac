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
    /// When the next warning is due, as a value of `TimeSource.uptime`.
    public private(set) var nextBreakAt: Duration?
    private var queue: BreakQueue?
    private var restingSince: Duration?
    private var pending: (any Cancellable)?
    private let config: Config
    private let time: any TimeSource
    private let features: [any Feature]

    public init(
        config: Config, time: any TimeSource, features: [any Feature] = [],
        resuming session: Session? = nil, random: any RandomNumberGenerator = SystemRandomNumberGenerator()
    ) {
        self.config = config
        self.time = time
        self.features = features
        queue = BreakQueue(config: config, resuming: session, random: random)
    }

    /// The place in the cycle of breaks.
    var session: Session { queue?.session ?? Session() }

    public func hasBreaks(_ type: BreakType) -> Bool { queue.map { !$0.isEmpty(type) } ?? false }

    /// `nextBreakAt` is a value of `TimeSource.uptime`. Without it, or if it has passed, a full interval starts.
    public func start(nextBreakAt: Duration? = nil) {
        guard state == .stopped || state == .resting else { return }
        if let restingSince, let long = queue?.upcoming(.long), time.uptime - restingSince > .seconds(long.duration) {
            queue?.skipLongBreak()
        }
        restingSince = nil
        enabledFeatures.forEach { $0.started() }
        if let nextBreakAt, nextBreakAt > time.uptime {
            wait(until: nextBreakAt)
        } else {
            waitForInterval()
        }
    }

    /// Resumes after the user was idle: pushes the next break back, or starts afresh after a whole interval.
    func start(afterIdle period: Duration) {
        let isShort = period < .seconds(config.shortBreakInterval * 60)
        start(nextBreakAt: isShort ? nextBreakAt.map { $0 + period } : nil)
    }

    public func stop(resting: Bool = false) {
        guard state != .stopped, state != .resting else {
            if state == .resting && !resting { (state, restingSince) = (.stopped, nil) }
            return
        }
        pending?.cancel()
        let wasOnBreak = state == .onBreak
        state = resting ? .resting : .stopped
        restingSince = resting ? time.uptime : nil
        if wasOnBreak {
            activeFeatures.forEach { $0.stopBreak(.completed) }
            queue?.next()
        }
        enabledFeatures.forEach { $0.stopped() }
    }

    /// Ends the break early at the user's request.
    public func skip() {
        guard state == .onBreak else { return }
        finishBreak(.skipped)
    }

    /// Ends the break and shows it again later, for `duration` or the configured time.
    public func postpone(for duration: Duration? = nil) {
        guard state == .onBreak else { return }
        guard endBreak(.postponed) else { return }
        wait(until: time.uptime + (duration ?? config.postponeTime))
    }

    /// Starts a break without waiting or warning. Works while waiting or during the warning.
    public func takeBreak(_ type: BreakType? = nil) {
        guard state == .waiting || state == .warning else { return }
        if let type, queue?.upcoming(type) == nil { return }
        pending?.cancel()
        if let type, queue?.current.type != type { queue?.next(type) }
        beginBreak(requested: true)
    }

    /// When the next break of a type is due, by the wall clock. Nil when nothing is scheduled.
    public func nextBreakDate(_ type: BreakType) -> Date? {
        guard state == .waiting || state == .warning,
              let nextBreakAt, let current = queue?.current, let next = queue?.upcoming(type)
        else { return nil }
        return date(at: nextBreakAt + .seconds((next.time - current.time) * 60))
    }

    private func date(at deadline: Duration) -> Date {
        time.now + (deadline - time.uptime) / .seconds(1)
    }

    private func waitForInterval() {
        guard let queue else { return }
        wait(until: time.uptime + .seconds(queue.current.time * 60))
    }

    private func wait(until deadline: Duration) {
        state = .waiting
        at(deadline) { $0.warn() }
        setNextBreak(at: deadline)
    }

    private func setNextBreak(at deadline: Duration) {
        guard let queue else { return }
        nextBreakAt = deadline
        let date = date(at: deadline)
        tell { $0.nextBreakUpdated(queue.current, at: date) }
    }

    private func warn() {
        guard let queue else { return }
        guard decide(queue.current, at: .warning) == .proceed else { return moveOn() }
        state = .warning
        after(.seconds(config.preBreakWarningTime)) { $0.beginBreak(requested: false) }
        tell { $0.warningStarted(queue.current) }
    }

    private func beginBreak(requested: Bool) {
        guard let queue else { return }
        switch decide(queue.current, at: .start, requested: requested) {
        case .proceed: break
        case .skip: return moveOn()
        case .postpone(let delay): return postponeStart(by: delay, requested: requested)
        }
        state = .onBreak
        tell { $0.breakStarted(queue.current) }
        guard state == .onBreak else { return }
        countDown(until: time.uptime + .seconds(queue.current.duration), of: queue.current.duration)
    }

    private func postponeStart(by delay: Duration, requested: Bool) {
        state = .warning
        after(delay) { $0.beginBreak(requested: requested) }
        setNextBreak(at: (nextBreakAt ?? time.uptime) + delay)
    }

    /// Works from a fixed end time, so late timers can't make the break longer.
    private func countDown(until end: Duration, of duration: Int) {
        let remaining = Int(((end - time.uptime) / .seconds(1)).rounded(.up))
        guard remaining > 0 else { return finishBreak(.completed) }
        at(end - .seconds(remaining - 1)) { $0.countDown(until: end, of: duration) }
        tell { $0.countdown(remaining: remaining, elapsed: duration - remaining) }
    }

    private func finishBreak(_ outcome: BreakOutcome) {
        let isRunning = endBreak(outcome)
        queue?.next()
        if isRunning { waitForInterval() }
    }

    /// Returns false if a feature stopped the scheduler in response.
    private func endBreak(_ outcome: BreakOutcome) -> Bool {
        pending?.cancel()
        state = .waiting
        activeFeatures.forEach { $0.stopBreak(outcome) }
        return state == .waiting
    }

    private var enabledFeatures: [any Feature] { features.filter(\.isEnabled) }

    /// The features that take part in the current break. A break's own `plugins` list overrides the settings.
    var activeFeatures: [any Feature] {
        let chosen = queue?.current.plugins ?? []
        return features.filter {
            $0.allowsBreakOverride && !chosen.isEmpty ? chosen.contains($0.id) : $0.isEnabled
        }
    }

    /// Tells the features something, but stops if one of them changes the state, for example by stopping the scheduler.
    private func tell(_ message: (any Feature) -> Void) {
        let current = state
        for feature in activeFeatures where state == current { message(feature) }
    }

    /// Uses up the current break and waits for the next one.
    private func moveOn() {
        queue?.next()
        waitForInterval()
    }

    /// Asks each feature in order. The first one that objects decides.
    private func decide(_ b: Break, at stage: BreakStage, requested: Bool = false) -> BreakDecision {
        for feature in activeFeatures {
            let decision = feature.decide(b, at: stage, requestedByUser: requested)
            if decision != .proceed { return decision }
        }
        return .proceed
    }

    private func after(_ wait: Duration, _ action: @escaping @MainActor (BreakScheduler) -> Void) {
        at(time.uptime + wait, action)
    }

    private func at(_ deadline: Duration, _ action: @escaping @MainActor (BreakScheduler) -> Void) {
        pending?.cancel()
        pending = time.schedule(at: .elapsed(deadline)) { [weak self] in
            if let self { action(self) }
        }
    }
}
