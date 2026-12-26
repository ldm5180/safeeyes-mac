// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/model.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later

/// Decides which break comes next. Long breaks come round once enough short ones have finished.
public struct BreakQueue {
    private var shorts: [Break]
    private var longs: [Break]
    private var nextShort = 1
    private var position = 0

    public init?(config: Config, random: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        shorts = config.shortBreaks.map {
            Break(type: .short, name: $0.name, time: config.shortBreakInterval, duration: config.shortBreakDuration)
        }
        longs = []
        if shorts.isEmpty && config.longBreaks.isEmpty { return nil }
    }

    public func isEmpty(_ type: BreakType) -> Bool {
        switch type {
        case .short: shorts.isEmpty
        case .long: longs.isEmpty
        }
    }

    public var current: Break { shorts[position] }

    /// Finishes the current break and moves to the next one.
    @discardableResult
    public mutating func next() -> Break {
        position = nextShort % shorts.count
        nextShort = position + 1
        return current
    }
}
