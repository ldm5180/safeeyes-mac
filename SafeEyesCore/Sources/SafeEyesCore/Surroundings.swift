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

    public struct Display: Sendable {
        public var frame: CGRect
        /// Height of the strip beside the notch. Zero without a notch.
        public var notch: Double

        public init(frame: CGRect, notch: Double = 0) { (self.frame, self.notch) = (frame, notch) }
    }

    /// Process ID and bundle ID of the app in front.
    public var frontApp: Int32?
    public var frontBundleID: String?
    public var windows: [Window] = []
    public var displays: [Display] = []
    public var isInCall = false
    public var isOnBattery = false

    public init() {}

    /// Whether the app in front fills a display.
    public var isFullScreen: Bool {
        guard let frontApp else { return false }
        return windows.contains { window in
            window.app == frontApp && window.layer == 0 && displays.contains { fills(window.frame, $0) }
        }
    }

    private func fills(_ window: CGRect, _ display: Display) -> Bool {
        if window.contains(display.frame) { return true }
        // Beside a notch, a full-screen window stops just below it, and so does a maximized one.
        // Only the maximized one has a menu bar above it.
        let belowNotch = display.frame.divided(atDistance: display.notch + 4, from: .minYEdge).remainder
        return display.notch > 0 && window.contains(belowNotch) && !hasMenuBar(display)
    }

    private func hasMenuBar(_ display: Display) -> Bool {
        windows.contains { $0.layer == Self.menuBarLayer && $0.frame.intersects(display.frame) }
    }

    /// `kCGMainMenuWindowLevel`.
    private static let menuBarLayer = 24
}
