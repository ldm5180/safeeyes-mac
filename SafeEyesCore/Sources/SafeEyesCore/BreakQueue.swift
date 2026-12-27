// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/model.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later

/// The longest break in seconds, so that a mistake in the settings can't block the Mac for hours.
private let longestBreak = 3600

/// Decides which break comes next. Long breaks come round once enough short ones have finished.
public struct BreakQueue {
    private var shorts: [Break]
    private var longs: [Break]
    private var nextShort = 0
    private var nextLong = 0
    private var currentType = BreakType.short
    private var position = 0
    private let randomOrder: Bool
    private var random: any RandomNumberGenerator

    public init?(config: Config, resuming session: Session? = nil, random: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        shorts = config.shortBreaks.map {
            Break(.short, $0, interval: config.shortBreakInterval, duration: config.shortBreakDuration)
        }.filter { $0.duration > 0 }
        longs = config.longBreaks.map {
            Break(.long, $0, interval: config.longBreakInterval, duration: config.longBreakDuration)
        }.filter { $0.duration > 0 }
        randomOrder = config.randomOrder
        self.random = random
        if randomOrder {
            shorts.shuffle(using: &self.random)
            longs.shuffle(using: &self.random)
        }
        if shorts.isEmpty && longs.isEmpty { return nil }
        advance()
        resume(session)
    }

    /// What it takes to come back to this place later.
    public var session: Session {
        Session(nextBreak: current.name, minutesToLongBreak: currentType == .short && !longs.isEmpty ? longs[nextLong].time : nil)
    }

    /// Moves on to the saved break, or stays put if there is no such break.
    private mutating func resume(_ session: Session?) {
        guard let name = session?.nextBreak, (shorts + longs).contains(where: { $0.name == name }) else { return }
        while current.name != name { next() }
        guard currentType == .short, !longs.isEmpty, let minutes = session?.minutesToLongBreak else { return }
        // The settings may have changed since.
        if minutes > current.time && minutes <= longs[nextLong].interval { longs[nextLong].time = minutes }
    }

    public func isEmpty(_ type: BreakType) -> Bool {
        switch type {
        case .short: shorts.isEmpty
        case .long: longs.isEmpty
        }
    }

    public var current: Break { (currentType == .short ? shorts : longs)[position] }

    /// The current break if it has this type, or else the next one that does.
    public func upcoming(_ type: BreakType) -> Break? {
        if current.type == type { return current }
        switch type {
        case .short: return shorts.isEmpty ? nil : shorts[nextShort]
        case .long: return longs.isEmpty ? nil : longs[nextLong]
        }
    }

    /// Finishes the current break and moves to the next one.
    @discardableResult
    public mutating func next(_ requested: BreakType? = nil) -> Break {
        switch currentType {
        case .short:
            if !longs.isEmpty { longs[nextLong].time -= current.time }
        case .long:
            longs[position].time = longs[position].interval
        }
        if randomOrder {
            if currentType == .short, nextShort == 0 { shorts.shuffle(using: &random) }
            if currentType == .long, nextLong == 0 { longs.shuffle(using: &random) }
        }
        advance(to: requested)
        return current
    }

    /// Treats the next long break as taken.
    public mutating func skipLongBreak() {
        guard !shorts.isEmpty, !longs.isEmpty else { return }
        for i in longs.indices { longs[i].time = longs[i].interval }
        if currentType == .long { advance() }
    }

    private mutating func advance(to requested: BreakType? = nil) {
        let longIsDue = shorts.isEmpty
            || !longs.isEmpty && (requested == .long || longs[nextLong].time <= shorts[nextShort].time)
        if longIsDue {
            (currentType, position) = (.long, nextLong)
            nextLong = (nextLong + 1) % longs.count
        } else {
            (currentType, position) = (.short, nextShort)
            nextShort = (nextShort + 1) % shorts.count
        }
    }
}

private extension Break {
    init(_ type: BreakType, _ config: BreakConfig, interval: Int, duration: Int) {
        self.init(
            type: type, name: config.name, time: config.interval ?? interval,
            duration: min(config.duration ?? duration, longestBreak), image: config.image, plugins: config.plugins)
    }
}
