// Follows StandLock's IdleDetector.swift (https://github.com/yagizdo/standlock), MIT License.
// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import Foundation
import IOKit
import SafeEyesCore

/// How long ago the user last touched the keyboard, mouse or trackpad. Needs no permission.
enum IdleMonitor {
    static func read() -> IdleReadings {
        IdleReadings(kernel: kernel(), combined: events(.combinedSessionState), hid: events(.hidSystemState))
    }

    private static func events(_ state: CGEventSourceStateID) -> Double? {
        // All bits set means any kind of input (kCGAnyInputEventType).
        CGEventType(rawValue: ~0).map { CGEventSource.secondsSinceLastEventType(state, eventType: $0) }
    }

    private static func kernel() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, "HIDIdleTime" as CFString, kCFAllocatorDefault, 0)
        guard let nanoseconds = value?.takeRetainedValue() as? NSNumber else { return nil }
        return nanoseconds.doubleValue / 1e9
    }
}
