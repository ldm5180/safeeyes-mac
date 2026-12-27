// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/tests/test_model.py.
// Copyright (C) 2025 Mel Dafert
// SPDX-License-Identifier: GPL-3.0-or-later

import Testing
@testable import SafeEyesCore

/// Predictable random numbers (SplitMix64).
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

private func makeQueue(shorts: Int, longs: Int, seed: UInt64? = nil) throws -> BreakQueue {
    var config = Config()
    config.shortBreaks = (0..<shorts).map { BreakConfig("break \($0 + 1)") }
    config.longBreaks = (0..<longs).map { BreakConfig("long break \($0 + 1)") }
    config.randomOrder = seed != nil
    return try #require(BreakQueue(config: config, random: SeededRandom(state: seed ?? 0)))
}

@Test func queueWithoutBreaksIsNotCreated() {
    #expect(BreakQueue(config: Config()) == nil)
}

@Test func onlyShortQueueHasNoLongBreaks() throws {
    let queue = try makeQueue(shorts: 3, longs: 0)
    #expect(!queue.isEmpty(.short))
    #expect(queue.isEmpty(.long))
}

@Test func readingTheCurrentShortBreakDoesNotAdvance() throws {
    let queue = try makeQueue(shorts: 3, longs: 0)
    #expect(queue.current.name == "break 1")
    #expect(queue.current.name == "break 1")
    #expect(queue.current.isShort)
}

private func names(_ queue: inout BreakQueue, _ count: Int) -> [String] {
    (0..<count).map { _ in queue.next().name }
}

@Test func shortBreaksRepeatInOrder() throws {
    var queue = try makeQueue(shorts: 3, longs: 0)
    #expect(queue.current.name == "break 1")
    #expect(names(&queue, 8) == [
        "break 2", "break 3", "break 1", "break 2", "break 3", "break 1", "break 2", "break 3",
    ])
}

// The original compares each round only with the one before, which passes or fails by seed:
// a fair shuffle of three repeats itself one time in six. Over 20 rounds the order must change.
@Test func randomShortBreaksUseEachBreakOncePerRound() throws {
    var queue = try makeQueue(shorts: 3, longs: 0, seed: 5)
    var rounds = [[queue.current.name] + names(&queue, 2)]
    for _ in 1..<20 { rounds.append(names(&queue, 3)) }
    #expect(rounds.allSatisfy { $0.sorted() == ["break 1", "break 2", "break 3"] })
    #expect(Set(rounds).count > 1)
}

@Test func onlyLongQueueHasNoShortBreaks() throws {
    let queue = try makeQueue(shorts: 0, longs: 3)
    #expect(!queue.isEmpty(.long))
    #expect(queue.isEmpty(.short))
}

@Test func readingTheCurrentLongBreakDoesNotAdvance() throws {
    let queue = try makeQueue(shorts: 0, longs: 3)
    #expect(queue.current.name == "long break 1")
    #expect(queue.current.name == "long break 1")
    #expect(queue.current.isLong)
}

@Test func longBreaksRepeatInOrder() throws {
    var queue = try makeQueue(shorts: 0, longs: 3)
    #expect(queue.current.name == "long break 1")
    #expect(names(&queue, 8) == [
        "long break 2", "long break 3", "long break 1", "long break 2",
        "long break 3", "long break 1", "long break 2", "long break 3",
    ])
}

@Test func randomLongBreaksUseEachBreakOncePerRound() throws {
    var queue = try makeQueue(shorts: 0, longs: 3, seed: 5)
    var rounds = [[queue.current.name] + names(&queue, 2)]
    for _ in 1..<20 { rounds.append(names(&queue, 3)) }
    #expect(rounds.allSatisfy { $0.sorted() == ["long break 1", "long break 2", "long break 3"] })
    #expect(Set(rounds).count > 1)
}

@Test func fullQueueHasBothTypes() throws {
    let queue = try makeQueue(shorts: 4, longs: 3)
    #expect(!queue.isEmpty(.long))
    #expect(!queue.isEmpty(.short))
}

@Test func fullQueueStartsWithAShortBreak() throws {
    let queue = try makeQueue(shorts: 4, longs: 3)
    #expect(queue.current.name == "break 1")
    #expect(queue.current.name == "break 1")
    #expect(queue.current.isShort)
}

@Test func longBreakComesAfterFourShortOnes() throws {
    var queue = try makeQueue(shorts: 4, longs: 3)
    #expect([queue.current.name] + names(&queue, 34) == (0..<7).flatMap { round in
        ["break 1", "break 2", "break 3", "break 4", "long break \(round % 3 + 1)"]
    })
    #expect(queue.current.isLong)
    #expect(queue.next().isShort)
}

@Test func skippingTheLongBreakRestartsItsWait() throws {
    var queue = try makeQueue(shorts: 4, longs: 3)
    #expect(names(&queue, 6) == ["break 2", "break 3", "break 4", "long break 1", "break 1", "break 2"])
    queue.skipLongBreak()
    #expect(names(&queue, 9) == [
        "break 3", "break 4", "break 1", "long break 2", "break 2", "break 3", "break 4", "break 1", "long break 3",
    ])
}

@Test func skippingTheLongBreakWhenItIsNextMovesToAShortOne() throws {
    var queue = try makeQueue(shorts: 4, longs: 3)
    #expect(names(&queue, 9).last == "long break 2")
    queue.skipLongBreak()
    #expect(queue.current.name == "break 1")
    // Long break 2 is used up, as in the original.
    #expect(names(&queue, 4) == ["break 2", "break 3", "break 4", "long break 3"])
}

@Test func randomFullQueueUsesEveryBreakInEachRound() throws {
    var queue = try makeQueue(shorts: 4, longs: 3, seed: 5)
    var all = [queue.current.name] + names(&queue, 299)
    var shortRounds: [[String]] = [], longRounds: [[String]] = []
    while !all.isEmpty {
        var longs: [String] = []
        for _ in 0..<3 {
            shortRounds.append(Array(all.prefix(4)))
            longs.append(all[4])
            all.removeFirst(5)
        }
        longRounds.append(longs)
    }
    #expect(shortRounds.allSatisfy { $0.sorted() == ["break 1", "break 2", "break 3", "break 4"] })
    #expect(longRounds.allSatisfy { $0.sorted() == ["long break 1", "long break 2", "long break 3"] })
    #expect(Set(shortRounds).count > 1)
    #expect(Set(longRounds).count > 1)
}

// MARK: - Not in the original tests

private func makeQueue(shorts: [BreakConfig], longs: [BreakConfig] = []) throws -> BreakQueue {
    var config = Config()
    config.shortBreaks = shorts
    config.longBreaks = longs
    config.randomOrder = false
    return try #require(BreakQueue(config: config))
}

@Test func breaksCanOverrideTheDefaults() throws {
    let custom = BreakConfig("a", duration: 30, interval: 5, image: "a.png", plugins: ["healthstats"])
    #expect(try makeQueue(shorts: [custom]).current
        == Break(type: .short, name: "a", time: 5, duration: 30, image: "a.png", plugins: ["healthstats"]))
    #expect(try makeQueue(shorts: [], longs: [custom]).current
        == Break(type: .long, name: "a", time: 5, duration: 30, image: "a.png", plugins: ["healthstats"]))
}

@Test func breaksWithInvalidDurationsAreDropped() throws {
    let queue = try makeQueue(shorts: [BreakConfig("zero", duration: 0), BreakConfig("ok"), BreakConfig("negative", duration: -1)])
    #expect(queue.current.name == "ok")
    var config = Config()
    config.shortBreaks = [BreakConfig("zero", duration: 0)]
    #expect(BreakQueue(config: config) == nil)
}

// Deliberate change: the original subtracts the following short break's time instead.
@Test func finishedBreakSubtractsItsOwnTimeFromTheLongBreak() throws {
    var queue = try makeQueue(
        shorts: [BreakConfig("a", interval: 10), BreakConfig("b", interval: 20), BreakConfig("c", interval: 15)],
        longs: [BreakConfig("long")])
    #expect(names(&queue, 4) == ["b", "c", "a", "long"])
    #expect(queue.current.time == 75 - 10 - 20 - 15 - 10)
}

// Deliberate change: the original replaces a long break's own interval with the default after its first use.
@Test func longBreakKeepsItsOwnInterval() throws {
    var queue = try makeQueue(shorts: [BreakConfig("a")], longs: [BreakConfig("long", interval: 30)])
    #expect(names(&queue, 4) == ["long", "a", "long", "a"])
    queue.skipLongBreak()
    #expect(names(&queue, 1) == ["long"])
}

@Test func aTypeOfBreakCanBeRequested() throws {
    var queue = try makeQueue(shorts: 4, longs: 3)
    #expect(queue.next(.long).name == "long break 1")
    // The request used up break 1.
    #expect(names(&queue, 4) == ["break 2", "break 3", "break 4", "break 1"])
    #expect(queue.next().name == "long break 2")
    #expect(queue.next(.short).name == "break 2")
}

@Test func requestingATypeThatDoesNotExistGivesTheOther() throws {
    var onlyShort = try makeQueue(shorts: 2, longs: 0)
    #expect(onlyShort.next(.long).name == "break 2")
    var onlyLong = try makeQueue(shorts: 0, longs: 2)
    #expect(onlyLong.next(.short).name == "long break 2")
}

@Test func upcomingBreakOfEachType() throws {
    var queue = try makeQueue(shorts: 4, longs: 3)
    #expect(queue.upcoming(.short)?.name == "break 1")
    #expect(queue.upcoming(.long)?.name == "long break 1")
    #expect(names(&queue, 4).last == "long break 1")
    #expect(queue.upcoming(.long)?.name == "long break 1")
    #expect(queue.upcoming(.short)?.name == "break 1")
    #expect(try makeQueue(shorts: 1, longs: 0).upcoming(.long) == nil)
    #expect(try makeQueue(shorts: 0, longs: 1).upcoming(.short) == nil)
}

@Test func queueCanResumeAtASavedBreak() throws {
    var config = Config()
    config.shortBreaks = (1...4).map { BreakConfig("break \($0)") }
    config.longBreaks = [BreakConfig("long break 1")]
    config.randomOrder = false
    var queue = try #require(BreakQueue(config: config, resuming: Session(nextBreak: "break 3")))
    #expect(queue.current.name == "break 3")
    #expect(names(&queue, 2) == ["break 4", "long break 1"])
    #expect(BreakQueue(config: config, resuming: Session(nextBreak: "long break 1"))?.current.name == "long break 1")
    #expect(BreakQueue(config: config, resuming: Session(nextBreak: "removed"))?.current.name == "break 1")
}

@Test func noBreakIsLongerThanAnHour() throws {
    var config = Config()
    config.shortBreaks = [BreakConfig("own duration", duration: 100_000), BreakConfig("default")]
    config.longBreaks = [BreakConfig("long")]
    config.shortBreakDuration = 3601
    config.longBreakDuration = 7200
    config.randomOrder = false
    var queue = try #require(BreakQueue(config: config))
    #expect(queue.current.duration == 3600)
    #expect(queue.next().duration == 3600)
    #expect(queue.upcoming(.long)?.duration == 3600)
}
