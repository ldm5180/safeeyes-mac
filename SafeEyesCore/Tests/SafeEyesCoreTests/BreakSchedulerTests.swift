// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/tests/test_core.py.
// Copyright (C) 2025 Mel Dafert
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

/// A scheduler with four short and three long breaks in order, a fake clock and a recording feature.
@MainActor final class Rig {
    let time = FakeTimeSource()
    let feature: FakeFeature
    let scheduler: BreakScheduler

    init(_ edit: (inout Config) -> Void = { _ in }, features: (FakeTimeSource) -> [any Feature] = { _ in [] }) {
        var config = Config()
        config.shortBreaks = (1...4).map { BreakConfig("break \($0)") }
        config.longBreaks = (1...3).map { BreakConfig("long break \($0)") }
        config.randomOrder = false
        edit(&config)
        feature = FakeFeature(time: time)
        scheduler = BreakScheduler(config: config, time: time, features: features(time) + [feature])
    }

    /// Breaks that ran to the end, as "13:15:25 break 1".
    var finished: [String] {
        zip(feature.log, feature.log.dropFirst()).compactMap { started, ended -> String? in
            guard ended.hasSuffix(" completed") else { return nil }
            return "\(ended.prefix(8)) \(started.dropFirst("13:00:00 start ".count))"
        }
    }
}

@MainActor @Test func startWithoutBreaksDoesNothing() {
    let rig = Rig { $0.shortBreaks = []; $0.longBreaks = [] }
    rig.scheduler.start()
    rig.scheduler.stop()
    #expect(rig.feature.updates == [])
}

@MainActor @Test func startWaitsForTheFirstBreakThenWarns() {
    let rig = Rig()
    rig.scheduler.start()
    #expect(rig.scheduler.state == .waiting)
    #expect(rig.feature.updates == ["break 1 at 13:15:00"])
    rig.time.advance(by: 15 * 60)
    #expect(rig.scheduler.state == .warning)
    #expect(rig.feature.log == ["13:15:00 warning break 1"])
    rig.scheduler.stop()
    #expect(rig.scheduler.state == .stopped)
    #expect(rig.time.pendingCount == 0)
}
