// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/plugins/notification/plugin.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Shows and removes the one notification. Implemented by the app.
@MainActor public protocol Notifier: AnyObject {
    func show(_ text: String)
    func remove()
}

/// Announces a break at the warning, until it starts or is called off.
@MainActor public final class BreakNotification: Feature {
    public let id = "notification"
    public let isEnabled: Bool
    public let allowsBreakOverride = false
    private let warningTime: Int
    private let notifier: any Notifier

    public init(_ config: FeatureConfig, warningTime: Int, notifier: any Notifier) {
        isEnabled = config.enabled
        self.warningTime = warningTime
        self.notifier = notifier
    }

    public func warningStarted(_ b: Break) {
        let kind = b.isShort ? "short" : "long"
        notifier.show("Ready for a \(kind) break in \(warningTime) second\(warningTime == 1 ? "" : "s")")
    }

    public func breakStarted(_ b: Break) { notifier.remove() }

    /// Also covers a break that was announced and then called off or put off.
    public func nextBreakUpdated(_ b: Break, at date: Date) { notifier.remove() }
}
