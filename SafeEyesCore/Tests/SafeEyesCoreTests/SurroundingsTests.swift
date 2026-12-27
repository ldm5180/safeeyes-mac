// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import Testing
@testable import SafeEyesCore

// Measured on a MacBook with a notch, macOS 27.3. The menu bar window is there even when an app in full screen hides it.
private let builtIn = CGRect(x: 0, y: 0, width: 1470, height: 956)
private let external = CGRect(x: 1470, y: -100, width: 1920, height: 1080)
private let maximized = CGRect(x: 0, y: 34, width: 1470, height: 922)
private let fullScreen = CGRect(x: 0, y: 33, width: 1470, height: 923)
private let icons = -2147483603, wallpaper = -2147483625

private func system(_ layer: Int, _ frame: CGRect) -> Surroundings.Window { .init(app: 1, layer: layer, frame: frame) }
/// These stay in full screen.
private let always = [
    system(24, CGRect(x: 0, y: 0, width: 1470, height: 33)), system(-2147483624, builtIn), system(-2147483626, builtIn),
]
private let desktop = [system(icons, builtIn), system(wallpaper, builtIn)]

private func isFullScreen(_ frame: CGRect, app: Int32 = 7, layer: Int = 0, others: [Surroundings.Window]) -> Bool {
    var now = Surroundings()
    now.frontApp = 7
    now.displays = [builtIn, external]
    now.windows = always + others + [.init(app: app, layer: layer, frame: frame)]
    return now.isFullScreen
}

@Test func aFullScreenAppHasNoDesktopBehindIt() {
    #expect(isFullScreen(fullScreen, others: []))
    #expect(!isFullScreen(maximized, others: desktop))
    #expect(!isFullScreen(fullScreen, others: desktop))
}

@Test func splitViewIsFullScreen() {
    #expect(isFullScreen(CGRect(x: 0, y: 33, width: 730, height: 923), others: []))
}

@Test func iconsOrWallpaperAloneMakeADesktop() {
    // The icons can be turned off, and the wallpaper's layer may differ between versions of macOS.
    #expect(!isFullScreen(maximized, others: [system(icons, builtIn)]))
    #expect(!isFullScreen(maximized, others: [system(wallpaper, builtIn)]))
}

@Test func aWindowOverAWholeDisplayIsFullScreenEvenOverTheDesktop() {
    #expect(isFullScreen(builtIn, others: desktop))
    #expect(isFullScreen(external, others: [system(icons, external)]))
}

@Test func eachDisplayHasItsOwnDesktop() {
    let externalDesktop = system(icons, external)
    #expect(isFullScreen(fullScreen, others: [externalDesktop]))
    #expect(!isFullScreen(maximized, others: desktop))
    #expect(!isFullScreen(CGRect(x: 1470, y: -76, width: 1920, height: 1056), others: [externalDesktop]))
    // A wallpaper window parked outside every display, as seen on a real Mac.
    #expect(isFullScreen(fullScreen, others: [system(wallpaper, CGRect(x: 895, y: 1692, width: 1470, height: 956))]))
}

@Test func onlyWindowsAsTallAsTheDisplayAreFullScreen() {
    #expect(!isFullScreen(CGRect(x: 0, y: 33, width: 1470, height: 850), others: []))
    #expect(!isFullScreen(CGRect(x: 0, y: 300, width: 1470, height: 656), others: []))
}

@Test func onlyOrdinaryWindowsOfTheFrontAppCount() {
    #expect(!isFullScreen(builtIn, app: 8, others: []))
    #expect(!isFullScreen(builtIn, layer: -2147483603, others: []))
    #expect(!isFullScreen(builtIn, layer: 1000, others: []))
    var none = Surroundings()
    none.displays = [builtIn]
    none.windows = [.init(app: 7, layer: 0, frame: builtIn)]
    #expect(!none.isFullScreen)
}

@Test func usingTheCameraOrMicrophoneIsACall() {
    var now = Surroundings()
    #expect(!now.isInCall)
    now.isCameraInUse = true
    #expect(now.isInCall)
    now.isCameraInUse = false
    now.recorders = ["com.example.Meeting"]
    #expect(now.isInCall)
    now.recorders = [""]
    #expect(now.isInCall)
}

@Test func siriListeningIsNotACall() {
    // macOS turns the microphone on for "Hey Siri" whenever sound plays through the speakers.
    var now = Surroundings()
    now.recorders = ["com.apple.CoreSpeech"]
    #expect(!now.isInCall)
    now.recorders.append("com.example.Meeting")
    #expect(now.isInCall)
}
