// Ported from Safe Eyes (https://github.com/slgobinath/safeeyes), safeeyes/plugins/healthstats/plugin.py.
// Copyright (C) 2017 Gobinath
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Saved between runs.
public struct Statistics: Codable, Equatable, Sendable {
    /// Today. Times are in seconds.
    public var breaks = 0, skipped = 0, screenTime = 0
    /// All earlier days on which the app was used.
    public var days = 0, earlierBreaks = 0, earlierSkipped = 0, earlierScreenTime = 0
    /// When today ends.
    public var nextReset: Date?

    public init() {}
}

/// Counts breaks and screen time, and shows them on the break screen.
@MainActor public final class HealthStats: Feature {
    public let id = "healthstats"
    public let isEnabled: Bool
    /// Otherwise a break with a list of its own would go uncounted.
    public let allowsBreakOverride = false
    public private(set) var statistics: Statistics
    /// When the user last started looking at the screen, as a value of `TimeSource.uptime`.
    private var activeSince: Duration?
    private let resetTime: DateComponents
    private let time: any TimeSource
    private let calendar: Calendar
    private let save: (Statistics) -> Void

    public init(
        _ config: FeatureConfig, saved: Statistics?, time: any TimeSource, calendar: Calendar = .current,
        save: @escaping (Statistics) -> Void
    ) {
        isEnabled = config.enabled
        statistics = saved ?? Statistics()
        resetTime = Self.dayStart(config.settings["statistics_reset_cron"]?.string)
        (self.time, self.calendar, self.save) = (time, calendar, save)
        startNewDayIfDue()
        // The time may have been changed in the settings.
        statistics.nextReset = nextReset
    }

    public func started() { activeSince = time.uptime }

    public func stopped() {
        addScreenTime()
        save(statistics)
    }

    public func breakStarted(_ b: Break) { addScreenTime() }

    public func stopBreak(_ outcome: BreakOutcome) {
        startNewDayIfDue()
        // A postponed break comes back, and counts then.
        if outcome != .postponed { statistics.breaks += 1 }
        if outcome == .skipped { statistics.skipped += 1 }
        activeSince = time.uptime
        save(statistics)
    }

    public func prepare(_ screen: inout BreakScreenModel) {
        startNewDayIfDue()
        let s = statistics
        screen.notes.append("Today: " + Self.text(Double(s.breaks), Double(s.skipped), Double(s.screenTime)))
        guard s.days > 0 else { return }
        let days = Double(s.days)
        screen.notes.append("Daily average: " + Self.text(
            Double(s.earlierBreaks) / days, Double(s.earlierSkipped) / days, Double(s.earlierScreenTime) / days))
    }

    // MARK: - Counting

    private func addScreenTime() {
        guard let since = activeSince else { return }
        activeSince = nil
        let elapsed = Int((time.uptime - since) / .seconds(1))
        // What came after the end of the day belongs to the new one.
        let sinceReset = statistics.nextReset.map { Int(time.now.timeIntervalSince($0)) } ?? 0
        let newDay = min(elapsed, max(0, sinceReset))
        statistics.screenTime += elapsed - newDay
        startNewDayIfDue()
        statistics.screenTime += newDay
    }

    private func startNewDayIfDue() {
        guard let reset = statistics.nextReset, time.now >= reset else { return }
        var new = statistics
        (new.breaks, new.skipped, new.screenTime) = (0, 0, 0)
        if statistics.breaks > 0 || statistics.screenTime > 0 {
            new.days += 1
            new.earlierBreaks += statistics.breaks
            new.earlierSkipped += statistics.skipped
            new.earlierScreenTime += statistics.screenTime
        }
        new.nextReset = nextReset
        statistics = new
    }

    private var nextReset: Date? { calendar.nextDate(after: time.now, matching: resetTime, matchingPolicy: .nextTime) }

    /// The original takes any cron expression. This takes daily ones, such as "30 4 * * *", and midnight for the rest.
    public nonisolated static func dayStart(_ cron: String?) -> DateComponents {
        let fields = (cron ?? "").split(separator: " ")
        guard fields.count == 5, fields[2...].allSatisfy({ $0 == "*" }), let minute = Int(fields[0]), let hour = Int(fields[1]),
              (0..<60).contains(minute), (0..<24).contains(hour)
        else { return DateComponents(hour: 0, minute: 0) }
        return DateComponents(hour: hour, minute: minute)
    }

    public nonisolated static func cron(hour: Int, minute: Int) -> String { "\(minute) \(hour) * * *" }

    // MARK: - Text

    private static func text(_ breaks: Double, _ skipped: Double, _ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        let time = "\(minutes / 60):" + (minutes % 60 < 10 ? "0" : "") + "\(minutes % 60)"
        return "\(number(breaks)) \(number(breaks) == "1" ? "break" : "breaks"), \(number(skipped)) skipped, \(time) screen time"
    }

    /// At most one decimal.
    private static func number(_ value: Double) -> String {
        let tenths = Int((value * 10).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10).\(tenths % 10)"
    }
}
