// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics

/// What else is going on, for deciding whether a break would disturb. All frames have their origin at the top left.
public struct Surroundings: Sendable {
    public struct Window: Sendable {
        public var app: Int32
        public var layer: Int
        public var frame: CGRect

        public init(app: Int32, layer: Int, frame: CGRect) { (self.app, self.layer, self.frame) = (app, layer, frame) }
    }

    /// Process ID and bundle ID of the app in front.
    public var frontApp: Int32?
    public var frontBundleID: String?
    public var windows: [Window] = []
    public var displays: [CGRect] = []
    public var isCameraInUse = false
    /// Bundle IDs of the processes using the microphone. Empty strings for those without one.
    public var recorders: [String] = []
    public var isOnBattery = false

    public init() {}

    /// Whether something uses the camera or microphone.
    public var isInCall: Bool { isCameraInUse || recorders.contains { $0 != Self.siri } }

    /// Whether the app in front is in full screen, alone or in Split View.
    public var isFullScreen: Bool {
        guard let frontApp else { return false }
        return windows.contains { window in
            window.app == frontApp && window.layer == 0 && displays.contains { fills(window.frame, $0) }
        }
    }

    private func fills(_ window: CGRect, _ display: CGRect) -> Bool {
        // Some games and players just cover everything, without the full screen of macOS.
        if window.contains(display) { return true }
        // In full screen a window can stop below the menu bar, for example because of a notch. So does a maximized one,
        // but that has the desktop behind it.
        let isAsTall = window.minY <= display.minY + 40 && window.maxY >= display.maxY
        return isAsTall && window.intersects(display) && !hasDesktop(display)
    }

    private func hasDesktop(_ display: CGRect) -> Bool {
        windows.contains { Self.desktopLayers.contains($0.layer) && $0.frame.contains(display) }
    }

    /// Listens whenever sound plays through the speakers.
    private static let siri = "com.apple.CoreSpeech"

    /// The icons (`kCGDesktopIconWindowLevel`) and the wallpaper, as measured on macOS 27.3.
    private static let desktopLayers: Set = [-2_147_483_603, -2_147_483_625]
}
