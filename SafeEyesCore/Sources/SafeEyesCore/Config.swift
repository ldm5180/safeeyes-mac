// SPDX-License-Identifier: GPL-3.0-or-later

public struct BreakConfig: Equatable, Sendable {
    public var name: String
    public var duration: Int?
    public var interval: Int?
    public var image: String?
    public var plugins: [String]

    public init(_ name: String, duration: Int? = nil, interval: Int? = nil, image: String? = nil, plugins: [String] = []) {
        self.name = name
        self.duration = duration
        self.interval = interval
        self.image = image
        self.plugins = plugins
    }
}

public enum PostponeUnit: String, Sendable { case minutes, seconds }

/// Property names follow the keys in the original safeeyes.json.
public struct Config: Equatable, Sendable {
    public var shortBreaks: [BreakConfig] = []
    public var longBreaks: [BreakConfig] = []
    /// Minutes.
    public var shortBreakInterval = 15
    public var longBreakInterval = 75
    /// Seconds.
    public var shortBreakDuration = 15
    public var longBreakDuration = 60
    public var preBreakWarningTime = 10
    public var postponeDuration = 5
    public var postponeUnit = PostponeUnit.minutes
    public var randomOrder = true

    public init() {}
}

extension Config {
    var postponeTime: Duration { .seconds(postponeUnit == .minutes ? postponeDuration * 60 : postponeDuration) }
}
