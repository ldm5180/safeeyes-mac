// Rules ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/ui/break_screen.py.
// Copyright (C) 2016 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics

public enum BreakScreenAction: Sendable { case skip, postpone, pauseMedia }
public enum BreakScreenKey: Sendable { case escape, space, other }

/// What the break screen shows, and what the user can do on it.
public struct BreakScreenModel: Equatable, Sendable {
    public let message: String
    public let image: String?
    public let isStrict: Bool
    private let allowsPostpone: Bool
    /// False once too many breaks were cut short.
    public var canEndEarly = true
    /// Shows the button that pauses music and videos.
    public var canPauseMedia = false
    /// Shown below the countdown.
    public var notes: [String] = []
    /// Seconds.
    public let fadeIn: Double
    private let disableTime: Int
    public private(set) var remaining: Int
    public private(set) var elapsed = 0

    public init(_ b: Break, config: Config) {
        message = b.name
        image = b.image
        isStrict = config.strictBreak
        allowsPostpone = config.allowPostpone
        fadeIn = config.fadeInBreakScreen ? Double(config.fadeInBreakScreenDuration) / 1000 : 0
        disableTime = config.shortcutDisableTime
        remaining = b.duration
    }

    public mutating func update(remaining: Int, elapsed: Int) {
        (self.remaining, self.elapsed) = (remaining, elapsed)
    }

    public var showsSkip: Bool { canEndEarly && !isStrict }
    public var showsPostpone: Bool { canEndEarly && allowsPostpone }
    public var buttonsWork: Bool { elapsed >= disableTime }
    public var countdown: String {
        [remaining / 60, remaining % 60].map { ($0 < 10 ? "0" : "") + String($0) }.joined(separator: ":")
    }

    public func allows(_ action: BreakScreenAction) -> Bool {
        switch action {
        case .skip: buttonsWork && showsSkip
        case .postpone: buttonsWork && showsPostpone
        case .pauseMedia: canPauseMedia
        }
    }

    public func action(for key: BreakScreenKey) -> BreakScreenAction? {
        let action: BreakScreenAction
        switch key {
        case .escape: action = .skip
        case .space: action = .postpone
        case .other: return nil
        }
        return allows(action) ? action : nil
    }

    /// At most 80% of the screen's width and 30% of its height, and never enlarged.
    public static func imageSize(_ image: CGSize, on screen: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0 else { return .zero }
        let scale = min(1, screen.width * 0.8 / image.width, screen.height * 0.3 / image.height)
        return CGSize(width: image.width * scale, height: image.height * scale)
    }
}
