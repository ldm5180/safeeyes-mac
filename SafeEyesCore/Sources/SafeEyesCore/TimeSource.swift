// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum Deadline: Sendable {
    /// A value of `TimeSource.uptime`.
    case elapsed(Duration)
    case wall(Date)
}

@MainActor public protocol Cancellable: AnyObject {
    func cancel()
}

@MainActor public protocol TimeSource: AnyObject {
    /// Wall clock. Can jump when the system time changes.
    var now: Date { get }
    /// Never jumps, and keeps counting during sleep.
    var uptime: Duration { get }
    func schedule(at deadline: Deadline, _ action: @escaping @MainActor () -> Void) -> any Cancellable
}
