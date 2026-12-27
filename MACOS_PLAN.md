# Safe Eyes for macOS: build plan

A native Swift rewrite of [Safe Eyes](https://github.com/slgobinath/safeeyes) for personal use, with public source code.

**In scope:** the scheduler, break screen, menu bar, Smart Pause, Do Not Disturb, sounds, notifications, screen lock, media pause, statistics and settings.
**Required:** breaks cover every connected display, including external and DisplayLink displays, and displays plugged in or unplugged during a break.
**Out of scope:** translations, paid signing/notarization, App Store, auto-update, third-party Python plugins.

The spec is Safe Eyes at commit `100749d4` (v3.7.1). Where this plan and that code disagree, and the plan doesn't call out a deliberate change, the code wins.

---

## 1. Licensing (read before writing code)

| Source | License | What you may do |
|---|---|---|
| Safe Eyes | GPL-3.0-or-later | Port freely. The result must be GPL-3.0-or-later and keep the copyright notices. Its sounds and icons are covered too. |
| [StandLock](https://github.com/yagizdo/standlock) | MIT | Adapt code, keeping its copyright and MIT notice |
| [Repose](https://github.com/fikrikarim/repose) | MIT | Same |
| [BlinkBlink](https://github.com/frozen0601/BlinkBlink-SourceCode) | Source-available, **redistribution forbidden** | Ideas only. Do not copy or translate its code into a public repo. |
| [Twenty](https://github.com/AMSTAGU/Twenty) | No license file found | Ideas only |

List adapted MIT files in a `THIRD_PARTY.md`. If an AI agent writes the code, point it at StandLock and Repose, and not at BlinkBlink or Twenty.

## 2. What the other apps taught us

Reviewed at: StandLock `a87b36e`, Repose `32dadd5`, BlinkBlink `761470b`, Twenty `1ce7222`. I read this code but have not run any of it.

| Problem | How they solve it | Decision here |
|---|---|---|
| Cover everything, including full-screen apps | The three Swift apps use a borderless window per `NSScreen` at level `.screenSaver` with `.canJoinAllSpaces` + `.fullScreenAuxiliary`. BlinkBlink does the Electron equivalent. | Same, plus StandLock's `.stationary` and `.ignoresCycle` |
| Real macOS full screen | BlinkBlink deliberately avoids it: it creates a new Space, with an animation | Never call `toggleFullScreen` |
| Keyboard during a break | Repose: `.nonactivatingPanel` that can become key. StandLock: activates the app and re-asserts focus every 0.3 s. BlinkBlink: leaves the keyboard with the app behind. | Repose's way normally, StandLock's activation in strict mode. Both modes take the keyboard back within 0.3 s if another app grabs it. Safe Eyes grabs the keyboard, so BlinkBlink's choice is wrong for us. |
| Truly blocking input | StandLock uses a `CGEventTap`, which needs Accessibility permission | Skip it. Try `presentationOptions` first (phase 1). |
| Idle time | Repose reads `CGEventSource`. StandLock takes the **smallest of three counters**, because on some macOS 27.2 Macs one reports hours of idle while you type. | Smallest of three |
| Detecting calls | Repose and StandLock check whether a camera or microphone is in use | Adopt as an option. Repose's CoreMediaIO/CoreAudio version is self-contained. |
| Video playback | Repose checks for display-sleep assertions | Optional, off by default: tools like `caffeinate` hold one permanently and would suppress every break |
| Full-screen detection | Twenty compares `visibleFrame` with `frame` on the primary display | Not reliable enough: an auto-hidden Dock and menu bar could look the same. Compare window bounds instead. |
| Lock the screen | StandLock calls the private `SACLockScreenImmediate` via `dlopen` | Same, falling back to `pmset displaysleepnow` |
| Pause media | StandLock sends `MRMediaRemoteSendCommand(1)` | Same. 1 means pause, not toggle, so it can't start music by accident. |
| Countdown drift | StandLock shipped a bug where subtracting 1 per tick made breaks run long on a busy Mac | Always compute remaining time from a fixed end time |
| Monitor plugged in mid-break | StandLock rebuilds the windows and keeps the remaining time | Keep the remaining time, but add, move or remove only the windows whose display changed. See "Displays" in section 3. |
| Sleep, wake, lock | StandLock observes sleep/wake and screen lock/unlock | Same. Wake and unlock often both arrive, so handling must be idempotent. |
| App Nap delaying timers | Repose holds a `ProcessInfo` activity | Same, but with `.userInitiatedAllowingIdleSystemSleep` so the Mac can still sleep |
| Bad settings file | StandLock once lost all settings because one value failed to decode | Decode each key separately, falling back to its default |
| Hidden menu bar icon | On macOS 26+ the icon can be hidden, leaving no way into the app | Opening the app again shows Settings |
| Testability | StandLock and BlinkBlink both keep logic in a UI-free core | Same |

## 3. Project setup

- **Swift 6, macOS 14+**, 100% Swift, no third-party dependencies. SwiftUI for content, AppKit for windows and the menu bar.
- **Swift Testing** (`import Testing`) for unit tests, written first. See "How we work" below.
- **XcodeGen** (`brew install xcodegen`): keep `project.yml` in git and generate the Xcode project. StandLock and Repose both do this, and it is much easier to review and edit than an `.xcodeproj`.
- `LSUIElement = true`, so there is no Dock icon. App Sandbox off.
- **Signing:** none to pay for, but Apple Silicon won't run completely unsigned code. Xcode's "Sign to Run Locally" (`CODE_SIGN_IDENTITY = "-"`) is enough, and source builders get the same.
- **Name:** pick a distinct one or ask upstream about using "Safe Eyes". The plan uses `SafeEyesMac` as a placeholder.

```
SafeEyesMac/
  LICENSE  THIRD_PARTY.md  README.md  project.yml
  SafeEyesCore/                 Swift package; Foundation only, no AppKit
    Sources/SafeEyesCore/
      Break.swift  BreakQueue.swift  BreakScheduler.swift
      Config.swift  Session.swift  Feature.swift  TimeSource.swift
      SmartPause.swift  SkipLimit.swift  HealthStats.swift
      DoNotDisturb.swift  MenuModel.swift  BreakScreenModel.swift
      DisplayLayout.swift
    Tests/SafeEyesCoreTests/
      one test file per source file, plus FakeTimeSource and FakeFeature
  App/
    AppDelegate.swift  AppController.swift  MenuBarController.swift
    Overlay/   OverlayController  OverlayPanel  BreakView
    System/    IdleMonitor  PowerMonitor  FullscreenDetector  MeetingDetector
               ScreenLock  MediaControl  SoundPlayer  Notifier  LoginItem
    Settings/  SettingsWindow and one view per tab
    Resources/ on_pre_break.wav  on_stop_break.wav  icons  default safeeyes.json
```

Run everything on `@MainActor`. Nothing here needs background threads, and it removes a whole class of bugs.

**Time source.** Hide time behind a protocol so tests can run a full day instantly:

```swift
public enum Deadline {
    case elapsed(Duration)   // a value of `uptime`
    case wall(Date)
}

@MainActor public protocol TimeSource {
    var now: Date { get }          // wall clock: can jump when the system time changes
    var uptime: Duration { get }   // never jumps; keeps counting during sleep
    func schedule(at deadline: Deadline, _ action: @escaping @MainActor () -> Void) -> any Cancellable
}
```

Use `uptime` for intervals, warnings, countdowns and idle periods, so changing the system time can't stretch or cut a break. Use the wall clock for "disable for 1 hour", the daily statistics reset and any time shown to the user. Base `uptime` on `ContinuousClock`. Timers may not advance during sleep, so re-check wall-clock deadlines on wake and when the system time changes.

(`Cancellable` is a small protocol you define, not Combine's.) The live version uses a `Timer` in `.common` run loop mode, so it still fires while a menu is open.

**Features** replace plugins. Mirror the existing hooks:

```swift
public enum BreakDecision { case proceed, skip, postpone(Duration) }
public enum BreakStage { case warning, start }

@MainActor public protocol Feature: AnyObject {
    var id: String { get }              // same ids as Safe Eyes plugins
    func start(); func stop()
    func nextBreakUpdated(_ b: Break, at: Date)
    // Decides only; must have no side effects. Postpone is valid only at .start.
    func decide(_ b: Break, at stage: BreakStage, requestedByUser: Bool) -> BreakDecision
    func warningStarted(_ b: Break)             // everyone agreed: play sound, notify
    func breakStarted(_ b: Break)               // everyone agreed: count it, etc.
    func countdown(remaining: Int, elapsed: Int)
    func stopBreak(_ outcome: BreakOutcome)     // completed, skipped, postponed
    func widget(for b: Break) -> Widget?
    func actions(for b: Break) -> [BreakAction]
}
```

Ask features in config order; the first answer other than `proceed` wins. Call `warningStarted` or `breakStarted` only once every feature has said `proceed`. The original mixes the two, so with `postpone_if_active` on, statistics can count the same break again on every 2-second retry.

Give the protocol default no-op implementations. Passing `BreakOutcome` replaces the shared mutable `context["skipped"]` flags.

### Displays

DisplayLink Manager 1.8.0 uses macOS virtual displays (`CGVirtualDisplay`) and reads their picture back with `CGDisplayStream`. To AppKit they are ordinary `NSScreen`s, with three consequences:

- **Never set `sharingType = .none` on the overlay.** DisplayLink monitors show what is captured from the display, so a window hidden from capture could be missing there.
- **Displays come and go in steps**, for example after wake or when DisplayLink Manager restarts. Match windows to displays by `CGDirectDisplayID`, not by `NSScreen` object or position in the list. Compare on every screen-change notification and on every countdown tick, so a missed notification can't leave a display uncovered.
- **There may briefly be no displays at all.** The countdown keeps running and coverage resumes when one returns.

Don't special-case DisplayLink or look for its app. The decision (which displays to add, move or remove, and which gets the keyboard) is a pure function in `SafeEyesCore`, `DisplayLayout.swift`, taking IDs and frames.

### How we work: test-driven development

Everything except the phase 1 experiment is built in small red/green/refactor cycles:

1. **Red:** write one test for one behaviour. Run it and see it fail for the expected reason. A compile error alone doesn't count: add a stub so the assertion itself fails.
2. **Green:** write the least code that passes. Run the whole suite.
3. **Refactor:** clean up code and tests with the suite green. No new behaviour in this step.
4. Commit, then pick the next behaviour.

Rules:
- No production logic without a failing test first. Every bug fix starts with a test that reproduces it.
- If a ported test passes straight away, break the code briefly to confirm that the test can fail.
- Tests never sleep, use the real clock, or depend on random order: inject `FakeTimeSource` and a random number generator.
- **Logic goes in `SafeEyesCore`; the app layer stays thin.** Classes that touch macOS only read a value or carry out an action, behind a small protocol. If one needs an `if` worth testing, move that decision into the core.
- Things only macOS can confirm (overlay coverage, focus, sounds, locking) get a manual checklist, not a pretend unit test.

## 4. Scheduler behaviour to preserve

From `safeeyes/core.py`, `model.py` and the Smart Pause plugin.

**States:** waiting, preBreak, onBreak, stopped (disabled by user), resting (idle or asleep), quit.

**One cycle**
1. Wait for the break's interval.
2. Ask features to decide at `.warning`. If any feature says skip, the break is *consumed*: advance the queue and start a new interval.
3. Wait `pre_break_warning_time`. This comes **after** the interval, so with defaults the first break starts at 15 min 10 s.
4. Ask features to decide at `.start`. Skip works as above. Postpone waits, then returns to step 4 without another warning.
5. Show the break, count down, close, advance the queue, repeat.

**Queue**
- Every break carries its own `time` in minutes. After each short break, that break's `time` is subtracted from the next long break (see deliberate changes). The long break comes next once its `time` is <= the next short break's.
- With 15/75 defaults: four short breaks, then a long one. The long break *replaces* the fifth short break.
- When a long break finishes, its `time` resets to the long interval.
- In random order, shuffle at creation and again each time a queue wraps around.
- A break may override `duration`, `interval`, `image` and `plugins`. If its `plugins` list is non-empty, only those features apply to that break. This doesn't cover every feature: check `break_override_allowed` in each plugin's `config.json`.
- Drop breaks with invalid durations. With no breaks at all, the scheduler does not run.

**Skip and postpone**
- Skip advances the queue. A user postpone keeps the same break, waits `postpone_duration`, then runs the full cycle **including** the warning.
- Skip and Postpone stay disabled for the first `shortcut_disable_time` seconds.
- Strict mode hides Skip. Postpone has its own setting.

**Take a break now**
- Works while waiting or during the warning; ignored otherwise. A type can be requested. It bypasses the `.warning` decision but not the `.start` one, so Do Not Disturb can still skip it.
- Smart Pause never postpones a break the user asked for: they have just clicked, so they always look active.

**Idle (Smart Pause)**
- After `idle_time` seconds without input, and only while waiting, go to resting. Idle time counts from the last input, not from detection.
- On return, if idle for less than the short interval: push the next break back by the idle period. Otherwise: start a fresh interval.
- Separately, if the pause (counted from when the scheduler stopped, not from the last input) lasted longer than the next long break's duration, treat it as that long break: reset the short and long timers, and if a long break was up next, move to a short one.
- `postpone_if_active`: at break time, if there was input in the last 2 s, postpone by 2 s and check again.

**Sleep, wake, lock**
- If active, stop as "resting"; on wake start a fresh interval and apply the same long-break rule. If already idle-paused, let Smart Pause handle the return.
- A user's "disable for 1 hour" must survive sleep and end at its original wall-clock time.

**Deliberate changes from the original**
- Deadline-based countdowns instead of decrementing each second.
- Skip and postpone take effect at once instead of on the next one-second tick.
- Screen lock is treated like sleep.
- The finished short break's own `time` is subtracted from the next long break. The original subtracts the *following* short break's `time` (`BreakQueue.next` uses an index that has already advanced). The two differ only when breaks override `interval`.
- A long break keeps its own `interval` override. The original replaces it with the default after the first use.
- A long pause that counts as a long break doesn't reset the short breaks' own intervals.
- The countdown and the end of a break go to the features that took part in that break. The original sends them to every enabled plugin.
- No break lasts longer than an hour.
- The warning notification is also removed when the break is called off or put off.
- "Disable for N seconds" works to the second. The original rounds down to whole minutes, so 30 seconds means until restart.
- Asking for a type of break that isn't configured does nothing. The original starts one of the other type.
- `postpone_if_active` never applies to a requested break. The original still postpones one requested during the warning.
- Deciding whether a break happens is separate from announcing that it started.
- Do Not Disturb also covers calls: a camera or microphone in use (`while_in_call`, on by default). The original only looks at full screen, listed apps and battery.
- The skip count is shown on the break screen only once a break has been cut short.
- `persist_state` also saves how far off the next long break is. The original saves only the break's name, which isn't enough in random order.
- Statistics persist correctly. The original overwrites saved statistics with zeros at startup (`session.update(defaults)` in `healthstats/plugin.py`).
- Statistics reset daily at a chosen time instead of using a cron expression.

## 5. Phases

Each phase ends in something you can run. Don't start the next until its tests and checks pass. From phase 2 on, every item is built test-first.

### Phase 1: overlay experiment (throwaway)
The riskiest part, so prove it first. This is the only code exempt from TDD: throw it away afterwards, and don't copy it into the app untested. A tiny app with a menu item that shows a 15-second overlay after a 5-second delay.

Start from Repose's `OverlayManager.swift`:
```swift
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
// styleMask: [.borderless, .nonactivatingPanel]
// level = .screenSaver
// collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
// hidesOnDeactivate = false; backgroundColor = .black (avoids a white flash)
```

Check and write down the results:
- [ ] Covers a full-screen Safari video, a normal desktop, and every Space
- [ ] Covers all monitors, including the menu bar and notch area
- [ ] Esc and Space reach the panel without clicking it first, and don't leak to the app behind
- [ ] Focus returns to the previous app afterwards
- [ ] Plugging in a monitor mid-break covers it
- [ ] What Cmd-Tab, Mission Control, Spotlight and trackpad swipes do

Then try strict mode: activate the app and set
`NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableHideApplication]`.
This applies only while the app is active, and invalid combinations raise an exception (hiding the menu bar and disabling process switching each require hiding the Dock). Always reset it to `[]` on teardown. Leave Force Quit available as an emergency exit.

**Self-test results** (2026-12-26, macOS 27.3, built-in display only; code in `Experiments/OverlayExperiment`):
- The panel matches the full screen frame, including the notch area, and gets the keyboard without a click in both modes.
- The strict `presentationOptions` combination raises no exception.
- Another app activating itself mid-break takes the keyboard. Strict mode has to retake focus; checking every 0.3 s got it back in about 0.2 s. Decided: normal mode retakes it too, without activating the app.
- Hiding the menu bar and Dock sends `didChangeScreenParametersNotification` with the same screens. Rebuild the windows only when the screen frames have changed.

**Hands-on results** (2026-12-26, built-in display, with real clicks and key presses):

| Check | Normal | Strict |
|---|---|---|
| Covers the desktop, menu bar and notch area | Yes | Yes |
| Covers a full-screen app (TextEdit) | Yes | Yes |
| Has the keyboard without a click | Yes | Yes |
| Space and letters reach the overlay, none leak | Not tested | Yes |
| Esc closes it | Yes (checked later, in the phase 3 app) | Not tested |
| Typing returns to the previous app afterwards | Yes | Yes |
| Cmd-Tab | Not tested | Switches app underneath; the overlay stays up and retakes the keyboard in 0.1 s |
| Mission Control, Control-arrow between Spaces | Not tested | No visible effect |
| Spotlight | Not tested | Blocked |

- "Not tested" is a limit of the control tool: it won't type while the overlay has the keyboard but another app is in front (normal mode), and it never delivers Esc, even to TextEdit.
- `.disableProcessSwitching` did not stop the Cmd-Tab the tool sent, so strict mode depends on retaking focus.
- macOS draws its screen-recording dot above the overlay. Nothing to fix.
- The menu bar icon was hidden on this Mac because the menu bar was full. Opening the app again must show Settings, as planned.

**Display results** (2026-12-26, using virtual displays, the kind DisplayLink creates; `Tools/coverage.swift` checked coverage from outside the app):
- Both modes covered three displays of different sizes at once.
- A display added mid-break was covered within about 0.5 s. Removing one left the others covered.
- When Preview grabbed the keyboard, both modes had it back in about 0.1 s.
- Not tested: real external monitors, real DisplayLink hardware, mirroring, and running with the lid closed.

**Still to check by hand:** the "Not tested" rows, trackpad swipes, a full-screen Safari video, and, once hardware is available, a normal external monitor and a DisplayLink monitor: connected before a break, plugged in and unplugged during one, and after sleep and wake.

If that is too weak, StandLock's `EventTapController.swift` is the fallback. It needs Accessibility permission, which macOS may ask for again after each rebuild of a locally signed app.

### Phase 2: core package
Port behaviour through tests, not file by file. Take the original's 24 tests one at a time (17 in `test_model.py`, then 7 in `test_core.py`): port a test, see it fail, write just enough Swift to pass, refactor, commit. Order: `Break`, `BreakQueue`, `FakeTimeSource`, `BreakScheduler`, `Config`, `SmartPause`.

The original timestamps make good assertions: starting at 13:00:00 with defaults, the first break ends at 13:15:25.

Then continue the same way with new tests for:
- [x] A day of defaults, asserting the exact break sequence
- [x] Idle shorter than an interval, longer than an interval, and longer than a long break
- [x] Postpone by the user and by a feature; skip by a feature
- [x] Take-a-break-now in every state, including with `postpone_if_active` on
- [x] Sleep while waiting, during the warning, during a break and while disabled; wake and unlock both arriving
- [x] A late timer doesn't lengthen a break
- [x] Changing the system time during a break or an interval has no effect; "disable for 1 hour" follows the wall clock
- [x] Per-break `interval` overrides subtract the finished break's own `time`
- [x] `breakStarted` fires once per break, however many times it was postponed by a feature first
- [x] The first feature to object wins, and later features aren't asked
- [x] Config with a missing, wrong-typed or unknown key

`swift test` must pass with no app running.

### Phase 3: usable app
Unit tests to write first, in the core:

| Logic | Test cases |
|---|---|
| `MenuModel` | Items, titles and enabled state in every scheduler state; locked items from warning to break end |
| `BreakScreenModel` | mm:ss text; which buttons show; Esc and Space ignored while hidden or during `shortcut_disable_time`; image size limits |
| `DisplayLayout` | Display added, removed, moved or resized; ID reused with a new frame; main display unplugged; no displays, then one returns; repeated identical events do nothing |
| Idle reading | Smallest of three counters, including one reporting hours |
| Sound choice | No end sound after skip or postpone; volume clamped to 0–100 |
| Sleep/lock events | Sleep, lock, wake and unlock in any order or repeated resume only once |
| Safety | A break configured above 60 minutes is capped; the overlay is told to close on every way out of a break |

Then the app itself, checked by hand:
- [ ] **Menu bar** (`NSStatusItem`): next break time, enable, disable for 30 min / 1 h / 2 h / 3 h / until restart, take a short/long/any break, settings, quit. Optional next-break time beside the icon. Lock the disable, settings and quit items from the warning until the break ends.
- [ ] **Break screen:** black background, message, mm:ss countdown, Postpone and Skip, widgets below, action buttons top right. 1.5 s fade-in. Images capped at 80% of screen width and 30% of height, never enlarged.
- [x] **Shortcuts:** Esc skips, Space postpones, only when the matching button is shown and enabled.
- [ ] **Notification** before a break, removed when it starts. Ask permission on first run. Keep it plain: BlinkBlink found that action buttons don't appear in unsigned builds.
- [ ] **Sounds** with volume, using the original WAV files. No end sound after skip or postpone.
- [ ] **Smart Pause:** poll about once a second; no permission needed. See StandLock's `IdleDetector.swift`.
- [ ] **Sleep/wake** via `NSWorkspace.shared.notificationCenter`, and lock/unlock via the distributed notifications `com.apple.screenIsLocked` and `com.apple.screenIsUnlocked` (undocumented but widely used).
- [ ] **Launch at login** via `SMAppService.mainApp`. Read its status rather than storing your own copy.
- [ ] **Safety:** cap any break at 60 minutes, and always tear the overlay down on errors.

**Status** (2026-12-26): the logic in the table is built and tested, and the app builds with warnings as errors. A box above is ticked only once it has been checked on screen.
- Notifications are refused ("not allowed for this application") when the app runs from `/private/tmp`. From the repo's `build` folder macOS asks for permission as usual.
- The display turning off locked the screen during the first test run: the app paused and showed no break.
- **On-screen results** (built-in display plus virtual ones; nothing real or DisplayLink yet):
  - Normal mode covered two displays at once, and one added mid-break within about 0.05 s. Removing it left the others covered.
  - Strict mode covered the built-in display, hid Skip, and had the keyboard back 0.1 s after Calculator took it.
  - The countdown, the greyed-out buttons for the first 2 s and the closing at the end all worked.
  - An open menu closes when a break starts. Before that fix, whether it held on to the keyboard was not established.
  - Hands-on test by Lenny, normal mode: real Esc skipped, Space postponed (back after 10 s plus the 5 s warning), the Skip button worked, and a 20 s break ran its full length.
  - Notifications are now allowed on this Mac.
  - Still to check by hand: whether the notification and sounds came through, Esc in strict mode doing nothing, choosing menu items, open at login, sleep and wake, unlock, images, Smart Pause.
- Changes to the settings file take effect the next time the app starts. The settings window in phase 4 should apply them at once.
- Opening the app again shows its menu, because the menu bar icon can be hidden when the menu bar is full.

**Then use it for a week before continuing.** Edit the JSON file by hand meanwhile.

### Phase 4: remaining features
Unit tests to write first, in the core:

| Logic | Test cases |
|---|---|
| Do Not Disturb | Window bounds against display bounds, including notched and second displays; skip and never-skip lists; battery and camera/mic options |
| Skip limit | Skips and postpones both count; a completed break resets; limit reached hides both buttons |
| Screen lock | Long and short breaks; ended before and after `min_seconds`; "lock after break" |
| Health statistics | Daily reset at the chosen time, missed resets while asleep, averages, and saved values surviving a restart |
| Settings | Long interval stays a multiple of the short one; saving and reloading gives the same config |
| URL scheme | Valid, unknown and malformed URLs |

Then the features:
- [ ] **Settings window** with tabs for general, breaks and features. Use your own `NSWindow` and activate the app when opening it, because windows of menu bar apps otherwise tend to open behind others. Follow the original in keeping the long interval a multiple of the short one.
- [ ] **Do Not Disturb**, checked at the warning and again at break start:
  - Full screen: the frontmost app owns an on-screen, layer-0 window filling a display, from `CGWindowListCopyWindowInfo`. Bounds and owner don't need Screen Recording permission; window titles do. Use `CGDisplayBounds` for comparison, since both use a top-left origin.
  - Test on a notched display: a full-screen window may stop below the notch and look like a maximized one.
  - Always-skip and never-skip lists, by bundle ID.
  - Camera or microphone in use (new, optional).
  - On battery (off by default, as in the original).
- [ ] **Skip limit:** hide Skip and Postpone after N in a row (default 2).
- **Dropped: screen lock** after long breaks unless ended within `min_seconds`, plus "lock now" and "lock after break" buttons. See StandLock's `SystemScreenLock.swift`. Private API, so check that the symbol exists.
- [ ] **Pause media** button. Detecting whether something is playing has been restricted since macOS 15.4, so always show the button instead of only during playback. Private API: confirm it works on your macOS version.
- [ ] **Health statistics:** breaks, skipped, screen time, averages.
- [ ] **URL scheme** (optional) in place of the command line: `open "safeeyesmac://take-break"`.

**Decisions** (2026-12-26): calls count as Do Not Disturb. The app never locks the Mac; macOS decides when to lock, so screen lock is dropped. The skip limit stays on. Order: Do Not Disturb, skip limit, `persist_state`, then the settings window and the rest.

**Status** (2026-12-26): Do Not Disturb, the skip limit and `persist_state` are built and tested in the core, and read real values from macOS. Boxes are ticked once checked on screen.
- Full screen is recognized by the missing desktop: the wallpaper and icon windows (layers -2147483625 and -2147483603) are gone in a full-screen Space. The first version looked for the menu bar window instead and failed on screen, because that window stays in full screen. A window covering a whole display also counts, for games and players that don't use macOS full screen.
- The layers were measured on macOS 27.3 and may differ on other versions.
- The microphone check asks which processes are recording, not whether a device is running: playing music through a headset also makes its device "running".
- Reading everything takes about 20 ms. The first read can take up to a second, and happens at the first warning.
- `persist_state` checked in the app: saves, resumes, survives a damaged file, and deletes the file when off.
- On-screen results: normal, maximized and full-screen windows are told apart on the built-in display and on a virtual external one. In the app, a break during full screen was skipped, and after two skips a break showed the count and no buttons.
- Hands-on test by Lenny: Photo Booth and Voice Memos counted as calls, and a full-screen video as full screen.
- Playing music briefly counted as a call: macOS itself (`com.apple.CoreSpeech`, most likely "Hey Siri") uses the microphone while sound plays through the speakers. It is now ignored, checked with a real sound.
- Still to check by hand: Split View, music through a headset, and the microphone alone again since that last change.

**The rest of phase 4** (2026-12-26): settings window, statistics, Pause Media and links are built, tested in the core and checked in the app.
- Saving changes only the settings that differ, and refuses to write over a damaged file. Unknown settings survive.
- New settings apply at once by replacing the engine. The wait goes on where it was, unless the intervals changed. During a warning, break or absence they wait until it is over, so nobody can call off a break by changing a setting.
- Postponed breaks aren't counted until they are taken. The original counts each attempt.
- Unused days don't count in the averages, and screen time across the end of a day is split.
- Pause Media was checked on macOS 27.3 with a test player: it received a pause.
- A link that starts the app arrived before the app was ready and was lost. Fixed.
- Links do nothing while Smart Pause has paused the app. The log says so.
- In use (2026-12-27), breaks came about 7 minutes late or not before the lid was closed. The likely cause is `idle_time`: at the original 5 seconds, reading counts as being away. The log now says when Smart Pause stops the countdown. The App Nap protection from section 2 was missing and is now in.
- Still to check by hand: adding a picture and an app to a list, reordering breaks, and pausing a real player.

### Phase 5: publish the source
- [x] README: what it is, credit and link to Safe Eyes, build steps, permissions used
- [x] GPL-3.0 `LICENSE`, `THIRD_PARTY.md`, original copyright lines in ported files
- [x] A note that it uses a private API for media
- [x] GitHub Actions jobs running `swift test` and a locally signed build (`.github/workflows/ci.yml`)

Source only, no downloads. A downloaded unsigned app gets blocked by Gatekeeper; one built locally does not.

## 6. Configuration

Use the original JSON schema, stored at `~/Library/Application Support/SafeEyesMac/safeeyes.json`, so a Linux file can be copied across. Exceptions:

- `shortcut_skip` and `shortcut_postpone` are X11 key codes. Ignore them and use Esc and Space.
- `skip_break_windows` and `take_break_windows` hold X11 window classes. Start these empty and use bundle IDs.
- `unfullscreen` and the screensaver `command` are ignored: the overlay already covers full-screen apps, and Linux lock commands don't exist here.
- `statistics_reset_cron` becomes a time of day, default midnight.
- Break `image` paths need updating by hand.
- Settings are read one at a time: a missing key keeps its default, and a value of the wrong type or out of range is ignored and reported without affecting the rest. A file that isn't a JSON object changes nothing.

## 7. Risks

| Risk | Plan |
|---|---|
| Overlay or key blocking behaves differently on your macOS version | Phase 1 finds out before anything depends on it |
| Private lock or media APIs disappear | Look symbols up at runtime; fall back to `pmset`, or hide the button |
| Full-screen detection fails on notched displays | The skip list and camera/mic check still work |
| Overlay is missing or late on a DisplayLink monitor | Never hide the overlay from capture, re-check displays every tick, and test with virtual displays until hardware is available |
| Overlay gets stuck on screen | 60-minute cap, teardown on error, Force Quit left enabled |

## 8. Starting on the Mac

```bash
# Install full Xcode from the App Store first, then:
sudo xcode-select -s /Applications/Xcode.app
xcodebuild -version && swift --version
brew install xcodegen
cd ~/git/safeeyes-mac && git init     # this file is already here
mkdir ../reference && cd ../reference
git clone https://github.com/slgobinath/safeeyes && git -C safeeyes checkout 100749d4
git clone https://github.com/yagizdo/standlock && git -C standlock checkout a87b36e
git clone https://github.com/fikrikarim/repose && git -C repose checkout 32dadd5
```

On 2026-12-26 this Mac (macOS 27.3) had only the command line tools: `xcodebuild` was missing and plain `swift test` failed on an empty package. Before phase 2, confirm that `swift test` passes on a new package with Xcode installed, because TDD depends on it.

Suggested first prompt, run from `safeeyes-mac`:

> Read MACOS_PLAN.md. Build phase 1 only: the throwaway overlay experiment. The reference code is in ../reference. Tell me what to test by hand, then record my results in MACOS_PLAN.md before we move on.
