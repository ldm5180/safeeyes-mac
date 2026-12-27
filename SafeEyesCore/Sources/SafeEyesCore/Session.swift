// SPDX-License-Identifier: GPL-3.0-or-later

/// What to remember when the app quits, if `persist_state` is on.
public struct Session: Codable, Equatable, Sendable {
    /// The name of the next break, or of the current one.
    public var nextBreak: String?
    /// Minutes of short breaks left before the next long one. Nil if that is up next.
    public var minutesToLongBreak: Int?
    /// Breaks in a row that were skipped or postponed.
    public var skipped = 0

    public init(nextBreak: String? = nil, minutesToLongBreak: Int? = nil, skipped: Int = 0) {
        (self.nextBreak, self.minutesToLongBreak, self.skipped) = (nextBreak, minutesToLongBreak, skipped)
    }

    enum CodingKeys: String, CodingKey {
        case nextBreak = "break", minutesToLongBreak = "minutes_to_long_break", skipped = "skipped_in_a_row"
    }
}
