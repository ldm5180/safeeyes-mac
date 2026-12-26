// SPDX-License-Identifier: GPL-3.0-or-later

/// Seconds since the last input, from different counters in macOS. Any of them can be missing or stuck.
public struct IdleReadings: Sendable {
    public var kernel, combined, hid: Double?

    public init(kernel: Double?, combined: Double?, hid: Double?) {
        (self.kernel, self.combined, self.hid) = (kernel, combined, hid)
    }

    /// The smallest, because a stuck counter reads too high. Zero (active) if none can be read.
    public var timeSinceInput: Duration {
        .seconds([kernel, combined, hid].compactMap(\.self).filter { $0.isFinite && $0 >= 0 }.min() ?? 0)
    }
}
