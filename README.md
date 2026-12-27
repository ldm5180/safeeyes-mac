# Safe Eyes for macOS

[![CI](https://github.com/ldm5180/safeeyes-mac/actions/workflows/ci.yml/badge.svg)](https://github.com/ldm5180/safeeyes-mac/actions/workflows/ci.yml)

A menu bar app that reminds you to rest your eyes. Every so often it covers your screens with a short break and a suggestion, such as "Focus on a point in the far distance".

This is a native Swift rewrite of [Safe Eyes](https://github.com/slgobinath/safeeyes), the Linux break reminder by Gobinath and contributors. It is a separate project, not an official version, so please don't report its bugs to Safe Eyes.

**Status:** version 0.1, new and only lightly used so far. See [the differences](#differences-from-safe-eyes) and [what hasn't been tested](#not-tested-yet).

## Features

- **Short and long breaks.** By default, 15 seconds about every 15 minutes, with a 60-second break in place of every fifth one. You can change the times, the messages and the order, and add images.
- **Covers every display**, including full-screen apps and displays connected during a break.
- **Skip or postpone** with a button, or with Esc and Space. Postpone is off by default.
- **Strict mode** removes Skip.
- **Skip limit:** after two breaks in a row were skipped or postponed, the next one has neither button.
- **Do Not Disturb** skips breaks while the app in front is full screen, or while the camera or microphone is in use.
- **Smart Pause** stops the clock while you're away from the keyboard. A long enough absence counts as your long break. By default it only takes 5 seconds without input, so if you read a lot and breaks come late, raise **Away after** in the settings.
- **Pauses during sleep and while the screen is locked.**
- **A notification and a sound** shortly before each break, and a sound when it ends.
- **Menu bar controls:** see when the next break is, take one now, turn breaks off for a while or until restart, and open at login.
- **Settings window** for the times, the breaks and every feature. Changes apply at once.
- **Pause Media** button on the break screen, for music and videos.
- **Statistics** (off by default): breaks, skips and screen time, today and on average, shown during breaks.
- **Links** such as `safeeyesmac://take-break`, for use in Shortcuts and scripts.
- **Safety limits:** no break lasts longer than an hour, and the break screen closes itself if its countdown stalls.
- **Private.** The app makes no network connections. Statistics stay in a file on your Mac.

## Requirements

- macOS 14 or later
- [Xcode](https://apps.apple.com/app/xcode/id497799835) with Swift 6, not just the command line tools
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), which creates the Xcode project

There is no download. You build the app yourself, and it needs no Apple Developer account. It has been built and run with Xcode 27.3 on macOS 27.3, on Apple silicon.

## Build and install

```bash
brew install xcodegen
git clone https://github.com/ldm5180/safeeyes-mac.git
cd safeeyes-mac

xcodegen generate
xcodebuild -project SafeEyesMac.xcodeproj -scheme SafeEyesMac \
  -configuration Release -derivedDataPath build build

ditto build/Build/Products/Release/SafeEyesMac.app ~/Applications/SafeEyesMac.app
open ~/Applications/SafeEyesMac.app
```

If `xcodebuild` says it needs Xcode, run `sudo xcode-select -s /Applications/Xcode.app` first.

To update, quit the app, run `git pull`, and repeat the steps from `xcodegen generate`.

The app lives in the menu bar as an eye icon and has no Dock icon. macOS can hide the icon when the menu bar is full. If you can't see it, open the app again and its menu appears at the mouse pointer.

The only permission it asks for is to show notifications. Breaks work without it.

## Settings

Choose **Settings…** in the menu. Everything in the window is kept in `~/Library/Application Support/SafeEyesMac/safeeyes.json`, which you can also edit yourself. The app reads the file when it starts and whenever you open the settings window. The window only changes the settings you change, and leaves the rest of the file alone.

In the file, you only need to include what you want to change. This gives you 20 seconds every 20 minutes and a minute every 100 minutes, with Postpone turned on:

```json
{
    "short_break_interval": 20,
    "short_break_duration": 20,
    "long_break_interval": 100,
    "long_break_duration": 60,
    "allow_postpone": true
}
```

| Setting | Default | Meaning |
|---|---|---|
| `short_break_interval`, `long_break_interval` | 15, 75 | Minutes between breaks. Make the long one a multiple of the short one. |
| `short_break_duration`, `long_break_duration` | 15, 60 | Length in seconds |
| `pre_break_warning_time` | 10 | Seconds between the notification and the break, added to the interval |
| `strict_break` | `false` | Remove Skip |
| `allow_postpone` | `false` | Show Postpone |
| `postpone_duration`, `postpone_unit` | 5, `"minutes"` | How long Postpone waits. The unit can also be `"seconds"`. |
| `shortcut_disable_time` | 2 | Seconds before Skip and Postpone start working |
| `random_order` | `true` | Shuffle the breaks |
| `fade_in_break_screen`, `fade_in_break_screen_duration` | `true`, 1500 | Fade in, and for how many milliseconds |
| `persist_state` | `false` | Remember your place in the cycle, and how many breaks you skipped, after a restart |
| `short_breaks`, `long_breaks` | [built-in lists](App/Resources/safeeyes.json) | The breaks to show. Your list replaces the built-in one. |

Each break needs a `name`, which is its message. It can also have its own `duration`, `interval` and `image` (the path to a picture):

```json
{
    "long_breaks": [
        { "name": "Walk around and refill your water", "duration": 120 },
        { "name": "Stretch like this", "image": "~/Pictures/stretch.png" }
    ]
}
```

The other features are set up under `plugins`, as in the original. For example, this halves the volume, pauses after 30 seconds without input instead of 5, and allows three skips in a row:

```json
{
    "plugins": [
        { "id": "audiblealert", "settings": { "volume": 50 } },
        { "id": "smartpause", "settings": { "idle_time": 30 } },
        { "id": "limitconsecutiveskipping", "settings": { "number_of_allowed_skips_in_a_row": 3 } }
    ]
}
```

Add `"enabled": false` to turn off `audiblealert`, `notification`, `smartpause`, `limitconsecutiveskipping`, `mediacontrol` or `donotdisturb`, or `"enabled": true` to turn on `healthstats`, the statistics. A new day starts at midnight, or at the time in `statistics_reset_cron`, which only takes daily times such as `"30 4 * * *"` for 4:30.

Do Not Disturb (`donotdisturb`) has these settings:

| Setting | Default | Meaning |
|---|---|---|
| `while_in_call` | `true` | Skip breaks while any app uses the camera or microphone. Turn it off if you have an app that always listens. |
| `while_on_battery` | `false` | Skip breaks on battery power |
| `skip_break_windows` | none | Apps that are never interrupted while in front |
| `take_break_windows` | none | Apps that are interrupted even in full screen |

List apps by bundle ID, separated by spaces, such as `"com.apple.iWork.Keynote com.apple.QuickTimePlayerX"`.

The format is the same as on Linux, so you can copy your `safeeyes.json` across. You'll need to correct any image paths, and settings for missing features do nothing. The shortcuts are always Esc and Space. If a value isn't valid, the app tells you and uses the default.

## Links

Open these from Shortcuts, a script or `open` in Terminal. They can do what the menu allows at that moment, and nothing else.

| Link | Effect |
|---|---|
| `safeeyesmac://take-break` | Take a break now. Add `?type=short` or `?type=long` to choose. |
| `safeeyesmac://disable?minutes=30` | Turn breaks off for up to 1440 minutes, or until restart without `minutes` |
| `safeeyesmac://enable` | Turn breaks on |
| `safeeyesmac://settings` | Open the settings |

## Differences from Safe Eyes

- It never locks the screen after a break. macOS decides when to lock.
- Pause Media is always shown, because macOS doesn't tell apps whether something is playing. It uses a private part of macOS, so an update could break it.
- Translations and third-party plugins aren't planned.

[MACOS_PLAN.md](MACOS_PLAN.md) lists the smaller differences.

## Not tested yet

- Real external monitors, including DisplayLink ones. Multiple displays have only been tested with virtual displays.
- Mirrored displays, and a MacBook with its lid closed
- Intel Macs, and macOS versions other than 27.3

## Development

The logic is in `SafeEyesCore`, a Swift package that doesn't use AppKit and is developed test-first. `App` is a thin layer that connects it to macOS. There are no third-party dependencies.

```bash
swift test --package-path SafeEyesCore
```

The tests control the clock themselves, so a whole day of breaks runs in well under a second. GitHub Actions runs them and builds the app on every push.

| Path | Contents |
|---|---|
| `SafeEyesCore/` | Scheduling, settings, Smart Pause, menu and break screen logic, with tests |
| `App/` | Break windows, menu bar, sounds, notifications, idle and sleep detection |
| `Experiments/` | The early prototype of the break screen, kept for reference |
| `project.yml` | The XcodeGen project. The `.xcodeproj` is generated, so don't edit it. |
| `MACOS_PLAN.md` | The design, test results, and deliberate differences from the original |

## Credits and license

- **[Safe Eyes](https://github.com/slgobinath/safeeyes)** by Gobinath and contributors: the design, the scheduling rules, many of the tests, the sounds and the default breaks. Ported from version 3.7.1.
- **[Repose](https://github.com/fikrikarim/repose)** by Fikri Karim: the approach to covering the screen, and detecting the camera.
- **[StandLock](https://github.com/yagizdo/standlock)** by Yilmaz Yagiz Dokumaci: idle detection and pausing media.

Safe Eyes for macOS is free software under the [GNU General Public License](LICENSE), version 3 or later, like the original. The code from Repose and StandLock is under the MIT License. See [THIRD_PARTY.md](THIRD_PARTY.md) for the full notices.
