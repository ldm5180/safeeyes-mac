// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import Testing
@testable import SafeEyesCore

private let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982)
private let monitor = CGRect(x: 1512, y: 0, width: 2560, height: 1440)

@Test func aNewDisplayIsCovered() {
    let changes = DisplayChanges(covered: [1: laptop], connected: [1: laptop, 2: monitor], main: 1)
    #expect(changes.added == [2])
    #expect(changes.moved.isEmpty && changes.removed.isEmpty)
    #expect(!changes.isEmpty)
}

@Test func anUnpluggedDisplayLosesItsWindow() {
    let changes = DisplayChanges(covered: [1: laptop, 2: monitor], connected: [1: laptop], main: 1)
    #expect(changes.removed == [2])
    #expect(changes.added.isEmpty && changes.moved.isEmpty)
}

@Test(arguments: [monitor.offsetBy(dx: 10, dy: 0), CGRect(x: 1512, y: 0, width: 1920, height: 1080)])
func aMovedResizedOrReusedDisplayGetsItsNewFrame(frame: CGRect) {
    let changes = DisplayChanges(covered: [1: laptop, 2: monitor], connected: [1: laptop, 2: frame], main: 1)
    #expect(changes.moved == [2])
    #expect(changes.added.isEmpty && changes.removed.isEmpty)
}

@Test func repeatedEventsChangeNothing() {
    let displays = [1: laptop, 2: monitor] as [DisplayID: CGRect]
    #expect(DisplayChanges(covered: displays, connected: displays, main: 1).isEmpty)
}

@Test func theKeyboardGoesToTheMainDisplayOrAnyOther() {
    #expect(DisplayChanges(covered: [:], connected: [1: laptop, 2: monitor], main: 2).keyboard == 2)
    // The main display may not be listed yet, for example just after it was unplugged.
    #expect(DisplayChanges(covered: [:], connected: [5: laptop, 3: monitor], main: 9).keyboard == 3)
}

@Test func allDisplaysCanGoAndComeBack() {
    let gone = DisplayChanges(covered: [1: laptop], connected: [:], main: 0)
    #expect(gone.removed == [1])
    #expect(gone.keyboard == nil)
    let back = DisplayChanges(covered: [:], connected: [7: laptop], main: 7)
    #expect(back.added == [7])
    #expect(back.keyboard == 7)
}
