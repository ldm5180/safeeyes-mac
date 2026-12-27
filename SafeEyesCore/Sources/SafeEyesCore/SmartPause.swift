// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/plugins/smartpause/plugin.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Pauses breaks while the user is away from the keyboard.
@MainActor public final class SmartPause: Feature {
    public enum Change: Equatable, Sendable { case paused, resumed(after: Duration) }

    public let id = "smartpause"
    public let allowsBreakOverride = false
    /// Pause after this long without input.
    private let idleTime: Duration
    /// Wait for the user to stop typing before starting a break.
    private let postponeIfActive: Bool
    private let time: any TimeSource
    /// How long ago the last input was.
    private let timeSinceInput: () -> Duration
    private let onChange: (Change) -> Void
    private var idleStart: Duration?
    private var timer: (any Cancellable)?
    public weak var controller: BreakController?

    public init(idleTime: Duration, postponeIfActive: Bool, time: any TimeSource,
                timeSinceInput: @escaping () -> Duration, onChange: @escaping (Change) -> Void = { _ in }) {
        self.idleTime = idleTime
        self.postponeIfActive = postponeIfActive
        self.time = time
        self.timeSinceInput = timeSinceInput
        self.onChange = onChange
    }

    /// Someone who gave input within this time is still active.
    private static let activeTime = Duration.seconds(2)

    public func decide(_ b: Break, at stage: BreakStage, requestedByUser: Bool) -> BreakDecision {
        guard postponeIfActive, stage == .start, !requestedByUser, timeSinceInput() < Self.activeTime else { return .proceed }
        return .postpone(Self.activeTime)
    }

    /// Checks for input once a second.
    public func startMonitoring() {
        check()
    }

    func stopMonitoring() { timer?.cancel() }

    private func check() {
        let sinceInput = timeSinceInput()
        let lastInput = time.uptime - sinceInput
        if let start = idleStart {
            if sinceInput < idleTime {
                idleStart = nil
                controller?.idleEnded(after: lastInput - start)
                onChange(.resumed(after: lastInput - start))
            }
        } else if sinceInput >= idleTime, controller?.idleBegan() == true {
            idleStart = lastInput
            onChange(.paused)
        }
        timer = time.schedule(at: .elapsed(time.uptime + .seconds(1))) { [weak self] in self?.check() }
    }
}
