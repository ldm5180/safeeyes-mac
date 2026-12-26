// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/model.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later

/// Decides which break comes next. Long breaks come round once enough short ones have finished.
public struct BreakQueue {
    private var shorts: [Break]
    private var longs: [Break]
    private var nextShort = 1
    private var currentType = BreakType.short
    private var position = 0
    private let randomOrder: Bool
    private var random: any RandomNumberGenerator

    public init?(config: Config, random: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        shorts = config.shortBreaks.map {
            Break(type: .short, name: $0.name, time: config.shortBreakInterval, duration: config.shortBreakDuration)
        }
        longs = config.longBreaks.map {
            Break(type: .long, name: $0.name, time: config.longBreakInterval, duration: config.longBreakDuration)
        }
        randomOrder = config.randomOrder
        self.random = random
        if randomOrder { shorts.shuffle(using: &self.random) }
        if shorts.isEmpty && longs.isEmpty { return nil }
        if shorts.isEmpty { currentType = .long }
    }

    public func isEmpty(_ type: BreakType) -> Bool {
        switch type {
        case .short: shorts.isEmpty
        case .long: longs.isEmpty
        }
    }

    public var current: Break { (currentType == .short ? shorts : longs)[position] }

    /// Finishes the current break and moves to the next one.
    @discardableResult
    public mutating func next() -> Break {
        if nextShort == shorts.count {
            nextShort = 0
            if randomOrder { shorts.shuffle(using: &random) }
        }
        position = nextShort
        nextShort += 1
        return current
    }
}
