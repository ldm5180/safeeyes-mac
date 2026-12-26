// The setup follows Repose's OverlayManager.swift (https://github.com/fikrikarim/repose), MIT License.
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI

/// Covers one display, above everything, without activating the app.
final class OverlayPanel: NSPanel {
    init(frame: CGRect, content: some View) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .black
        hasShadow = false
        animationBehavior = .none
        // Never set sharingType = .none: DisplayLink shows what it captures from the display,
        // so hiding the overlay from capture could hide it on those monitors.
        contentView = FirstClickHostingView(rootView: AnyView(content))
        setFrame(frame, display: true)
    }

    override var canBecomeKey: Bool { true }
}

/// Buttons work with the first click on every display, not only the one that has the keyboard.
private final class FirstClickHostingView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
