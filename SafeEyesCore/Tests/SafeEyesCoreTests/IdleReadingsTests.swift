// SPDX-License-Identifier: GPL-3.0-or-later
import Testing
@testable import SafeEyesCore

@Test func theSmallestIdleReadingWins() {
    #expect(IdleReadings(kernel: 14_400, combined: 3, hid: 7).timeSinceInput == .seconds(3))
    #expect(IdleReadings(kernel: 2, combined: nil, hid: 30_000).timeSinceInput == .seconds(2))
}

@Test func unusableIdleReadingsAreIgnored() {
    #expect(IdleReadings(kernel: -1, combined: .nan, hid: 5).timeSinceInput == .seconds(5))
    #expect(IdleReadings(kernel: .infinity, combined: 5, hid: nil).timeSinceInput == .seconds(5))
    #expect(IdleReadings(kernel: nil, combined: nil, hid: nil).timeSinceInput == .zero)
}
