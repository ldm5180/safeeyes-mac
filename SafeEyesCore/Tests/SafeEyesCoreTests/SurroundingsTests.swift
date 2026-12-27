// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import Testing
@testable import SafeEyesCore

/// Measured on a MacBook with a notch: the menu bar is a window of its own, at layer 24.
private let notched = Surroundings.Display(frame: CGRect(x: 0, y: 0, width: 1470, height: 956), notch: 32)
private let external = Surroundings.Display(frame: CGRect(x: 1470, y: -200, width: 1920, height: 1080))
private let menuBar = Surroundings.Window(app: 1, layer: 24, frame: CGRect(x: 0, y: 0, width: 1470, height: 33))
private let externalMenuBar = Surroundings.Window(app: 1, layer: 24, frame: CGRect(x: 1470, y: -200, width: 1920, height: 24))

private func isFullScreen(_ frame: CGRect, app: Int32 = 7, layer: Int = 0, others: [Surroundings.Window] = []) -> Bool {
    var now = Surroundings()
    now.frontApp = 7
    now.displays = [notched, external]
    now.windows = others + [.init(app: app, layer: layer, frame: frame)]
    return now.isFullScreen
}

@Test func aWindowCoveringADisplayIsFullScreen() {
    #expect(isFullScreen(notched.frame))
    #expect(isFullScreen(external.frame))
    #expect(isFullScreen(external.frame, others: [menuBar]))
}

@Test func aFullScreenWindowMayStopBelowTheNotch() {
    #expect(isFullScreen(CGRect(x: 0, y: 32, width: 1470, height: 924)))
    #expect(isFullScreen(CGRect(x: 0, y: 34, width: 1470, height: 922), others: [externalMenuBar]))
}

@Test func aMaximizedWindowUnderTheMenuBarIsNotFullScreen() {
    #expect(!isFullScreen(CGRect(x: 0, y: 34, width: 1470, height: 922), others: [menuBar]))
    #expect(!isFullScreen(CGRect(x: 1470, y: -176, width: 1920, height: 1056)))
    // Without a notch, nothing but the whole display will do.
    #expect(!isFullScreen(CGRect(x: 1470, y: -197, width: 1920, height: 1077)))
}

@Test func smallerWindowsAreNotFullScreen() {
    #expect(!isFullScreen(CGRect(x: 0, y: 34, width: 735, height: 922)))
    #expect(!isFullScreen(CGRect(x: 0, y: 34, width: 1470, height: 850)))
    #expect(!isFullScreen(CGRect(x: 0, y: 300, width: 1470, height: 656)))
}

@Test func onlyOrdinaryWindowsOfTheFrontAppCount() {
    #expect(!isFullScreen(notched.frame, app: 8))
    #expect(!isFullScreen(notched.frame, layer: -2147483626))
    #expect(!isFullScreen(notched.frame, layer: 1000))
    var none = Surroundings()
    none.displays = [notched]
    none.windows = [.init(app: 7, layer: 0, frame: notched.frame)]
    #expect(!none.isFullScreen)
}
