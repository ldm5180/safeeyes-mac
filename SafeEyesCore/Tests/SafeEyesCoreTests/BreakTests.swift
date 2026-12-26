// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/tests/test_model.py.
// Copyright (C) 2025 Mel Dafert
// SPDX-License-Identifier: GPL-3.0-or-later

import Testing
@testable import SafeEyesCore

@Test func shortBreakIsShort() {
    let b = Break(type: .short, name: "test break", time: 15, duration: 15)
    #expect(b.isShort)
    #expect(!b.isLong)
}

@Test func longBreakIsLong() {
    let b = Break(type: .long, name: "long break", time: 75, duration: 60)
    #expect(!b.isShort)
    #expect(b.isLong)
}
