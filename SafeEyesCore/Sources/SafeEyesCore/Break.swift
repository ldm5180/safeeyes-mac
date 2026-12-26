// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/model.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later

public enum BreakType: Sendable { case short, long }

public struct Break: Equatable, Sendable {
    public let type: BreakType
    public let name: String
    /// Minutes between breaks of this kind.
    public let interval: Int
    /// Minutes until this break. The queue lowers it for long breaks as short ones finish.
    public var time: Int
    /// Seconds.
    public let duration: Int
    public let image: String?
    /// If not empty, only these features apply to this break.
    public let plugins: [String]

    public init(type: BreakType, name: String, time: Int, duration: Int, image: String? = nil, plugins: [String] = []) {
        self.type = type
        self.name = name
        self.interval = time
        self.time = time
        self.duration = duration
        self.image = image
        self.plugins = plugins
    }

    public var isShort: Bool { type == .short }
    public var isLong: Bool { type == .long }
}
