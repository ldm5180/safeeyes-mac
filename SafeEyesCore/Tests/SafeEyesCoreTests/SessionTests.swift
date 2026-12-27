// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

private func config(random: Bool = true) -> Config {
    var config = Config()
    config.shortBreaks = ["a", "b", "c", "d", "e", "f"].map { BreakConfig($0) }
    config.longBreaks = [BreakConfig("X"), BreakConfig("Y")]
    config.randomOrder = random
    return config
}

/// How many short breaks come before the next long one.
private func shortsLeft(_ queue: BreakQueue) -> Int {
    var queue = queue, count = 0
    while queue.current.isShort { queue.next(); count += 1 }
    return count
}

@Test(arguments: 0...9) func aRestartKeepsThePlaceInTheCycle(finished: Int) throws {
    // Often enough that a lucky shuffle can't pass every time.
    for _ in 1...20 {
        var before = try #require(BreakQueue(config: config()))
        for _ in 0..<finished { before.next() }
        let after = try #require(BreakQueue(config: config(), resuming: before.session))
        #expect(after.current.name == before.current.name)
        #expect(shortsLeft(after) == shortsLeft(before))
    }
}

@Test func aPlaceThatDoesNotFitTheSettingsIsIgnored() throws {
    let fresh = try #require(BreakQueue(config: config(random: false)))
    for minutes in [-5, 0, 15, 76, 1_000_000] {
        let queue = try #require(BreakQueue(config: config(random: false), resuming: Session(nextBreak: "a", minutesToLongBreak: minutes)))
        #expect(shortsLeft(queue) == shortsLeft(fresh))
    }
    let gone = try #require(BreakQueue(config: config(random: false), resuming: Session(nextBreak: "deleted", minutesToLongBreak: 30)))
    #expect(gone.current.name == "a" && shortsLeft(gone) == 4)
}

@Test func aSessionSurvivesSavingAndLoading() throws {
    let session = Session(nextBreak: "a", minutesToLongBreak: 30, skipped: 2)
    #expect(try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(session)) == session)
}
