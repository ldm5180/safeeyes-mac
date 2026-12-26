// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import SafeEyesCore

/// Drives an `AlarmClock` with a real timer.
@MainActor final class SystemClock: NSObject {
    private static let start = ContinuousClock.now
    private var timer: Timer?
    private(set) var alarms: AlarmClock!

    override init() {
        super.init()
        // ContinuousClock keeps counting during sleep and ignores changes to the system time.
        alarms = AlarmClock(now: Date.init, uptime: { ContinuousClock.now - Self.start }, setTimer: { [weak self] in self?.setTimer($0) })
    }

    private func setTimer(_ delay: Double?) {
        timer?.invalidate()
        timer = delay.map { Timer(timeInterval: $0, target: self, selector: #selector(fire), userInfo: nil, repeats: false) }
        // Common modes, so that it also fires while a menu is open.
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    @objc private func fire() { alarms.check() }
}
