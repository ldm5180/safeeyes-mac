// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics

public typealias DisplayID = UInt32

/// What to do so that every connected display has a window covering it.
/// Displays are matched by ID: they can come and go in several steps, and there may briefly be none.
public struct DisplayChanges: Equatable {
    public var added: Set<DisplayID> = []
    public var moved: Set<DisplayID> = []
    public var removed: Set<DisplayID> = []
    /// The display whose window should have the keyboard.
    public var keyboard: DisplayID?

    /// `covered` holds the frames of the current windows, `connected` those of the displays.
    public init(covered: [DisplayID: CGRect], connected: [DisplayID: CGRect], main: DisplayID) {
        added = Set(connected.keys).subtracting(covered.keys)
        removed = Set(covered.keys).subtracting(connected.keys)
        moved = Set(connected.keys.filter { covered[$0] != nil && covered[$0] != connected[$0] })
        keyboard = connected[main] != nil ? main : connected.keys.min()
    }

    /// Whether any window has to change.
    public var isEmpty: Bool { added.isEmpty && moved.isEmpty && removed.isEmpty }
}
