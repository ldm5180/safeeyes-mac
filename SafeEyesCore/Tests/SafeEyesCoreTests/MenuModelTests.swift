// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

private let start = Date(timeIntervalSince1970: 0)

/// Times are shown as minutes, for example "15m".
private func menu(_ settings: [String: JSONValue] = [:], _ edit: (inout MenuStatus) -> Void = { _ in }) -> MenuModel {
    var status = MenuStatus()
    status.nextShort = start + 15 * 60
    status.nextLong = start + 75 * 60
    edit(&status)
    return MenuModel(status, settings: settings) { "\(Int($0.timeIntervalSince(start)) / 60)m" }
}

private func enabled(_ menu: MenuModel) -> [String] { menu.items.filter { $0.isEnabled && !$0.isSeparator }.map(\.title) }

@Test func theMenuWhileWaiting() {
    let items = menu().items
    #expect(items.map(\.title) == [
        "Next breaks at 15m/75m", "-", "Enable", "Disable", "Take a Break Now", "-", "Open at Login", "Settings…", "About", "Quit",
    ])
    #expect(enabled(menu()) == ["Disable", "Take a Break Now", "Open at Login", "Settings…", "About", "Quit"])
    #expect(items.map(\.action) == [nil, nil, .enable, nil, nil, nil, .openAtLogin, .settings, .about, .quit])
}

@Test(arguments: [BreakScheduler.State.warning, .onBreak]) func theMenuIsLockedFromTheWarningToTheEndOfTheBreak(state: BreakScheduler.State) {
    let locked = menu { $0.state = state }
    #expect(enabled(locked) == ["Open at Login", "About"])
    for action in [MenuAction.disable(seconds: nil), .disable(seconds: 1800), .takeBreak(nil), .takeBreak(.long), .settings, .quit, .enable] {
        #expect(!locked.allows(action))
    }
}

@Test func theMenuWhileTurnedOff() {
    let off = menu { ($0.state, $0.isEnabled, $0.nextShort, $0.nextLong) = (.stopped, false, nil, nil) }
    #expect(off.items[0].title == "Disabled until restart")
    #expect(enabled(off) == ["Enable", "Open at Login", "Settings…", "About", "Quit"])
    #expect(off.allows(.enable) && !off.allows(.takeBreak(nil)))
    #expect(menu { $0.isEnabled = false; $0.disabledUntil = start + 3600 }.items[0].title == "Disabled until 60m")
}

@Test func theMenuWhilePausedForIdleTime() {
    let paused = menu { ($0.state, $0.nextShort, $0.nextLong) = (.resting, nil, nil) }
    #expect(paused.items[0].title == "Paused while you're away")
    #expect(paused.allows(.disable(seconds: nil)) && !paused.allows(.takeBreak(nil)))
}

@Test func theFirstLineNamesTheNextBreaks() {
    #expect(menu { $0.nextLong = $0.nextShort }.items[0].title == "Next long break at 15m")
    // The long break is sooner than the next short one.
    #expect(menu { $0.nextLong = start + 300 }.items[0].title == "Next long break at 5m")
    #expect(menu { $0.nextLong = nil }.items[0].title == "Next break at 15m")
    #expect(menu { $0.nextShort = nil }.items[0].title == "Next long break at 75m")
    #expect(menu { $0.state = .onBreak; $0.nextShort = nil; $0.nextLong = nil }.items[0].title == "On a break")
}

@Test func theMenuWithoutBreaks() {
    let none = menu { ($0.hasShortBreaks, $0.hasLongBreaks, $0.state, $0.nextShort, $0.nextLong) = (false, false, .stopped, nil, nil) }
    #expect(none.items[0].title == "No breaks available")
    #expect(enabled(none) == ["Open at Login", "Settings…", "About", "Quit"])
}

@Test func breaksCanBeChosenByTheTypesThatExist() {
    let choices = menu { $0.hasLongBreaks = false }.items[4].children
    #expect(choices.map(\.title) == ["Any Break", "Short Break", "Long Break"])
    #expect(choices.map(\.action) == [.takeBreak(nil), .takeBreak(.short), .takeBreak(.long)])
    #expect(choices.map(\.isEnabled) == [true, true, false])
}

@Test func theTimesToDisableForComeFromTheSettings() {
    #expect(menu().items[3].children.map(\.title) == ["For 30 Minutes", "For 1 Hour", "For 2 Hours", "For 3 Hours", "Until Restart"])
    #expect(menu().items[3].children.map(\.action) == [1800, 3600, 7200, 10800, nil].map(MenuAction.disable))
    func option(_ time: Int, _ unit: String) -> JSONValue { .object(["time": .int(time), "unit": .string(unit)]) }
    let custom = menu(["disable_options": .array([option(1, "Minutes"), option(45, "second"), option(0, "hour"), option(5, "weeks"), .int(3)])])
    // Bad options are left out.
    #expect(custom.items[3].children.map(\.title) == ["For 1 Minute", "For 45 Seconds", "Until Restart"])
    #expect(custom.items[3].children[1].action == .disable(seconds: 45))
}

@Test func disablingCanBeForbidden() {
    let strict = menu(["allow_disabling": .bool(false)])
    #expect(strict.items.map(\.title) == ["Next breaks at 15m/75m", "-", "Take a Break Now", "-", "Open at Login", "Settings…", "About"])
    #expect(!strict.allows(.quit) && !strict.allows(.disable(seconds: nil)))
}

@Test func openAtLoginIsChecked() {
    #expect(menu { $0.opensAtLogin = true }.items.filter(\.isChecked).map(\.title) == ["Open at Login"])
    #expect(menu().items.filter(\.isChecked).isEmpty)
}

@Test func aTimeCanShowBesideTheIcon() {
    #expect(menu().title == "")
    #expect(menu(["show_time_in_tray": .bool(true)]).title == "15m")
    let long: [String: JSONValue] = ["show_time_in_tray": .bool(true), "show_long_time_in_tray": .bool(true)]
    #expect(menu(long).title == "75m")
    #expect(menu(long) { $0.nextLong = nil }.title == "15m")
    #expect(menu(long) { ($0.nextShort, $0.nextLong) = (nil, nil) }.title == "")
}
