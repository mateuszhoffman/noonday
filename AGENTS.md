# Noonday

A menu bar clock and calendar for macOS 26 and later. Swift, SwiftUI, AppKit and EventKit. Sparkle, for updates, is the only dependency and the only use of the network. It cannot go on the App Store because it hides Apple's clock through a private framework.

- `project.yml` is the project; `Noonday.xcodeproj` is generated. Never edit or commit it.
- Done means `./check.sh` passes: warnings are errors, then the tests, then key presses and a click in the real app on invented events.
- `./build.sh [--run]` makes `build/Noonday.app`.
- Look at it: `Noonday --demo busy|empty|denied|ask|stress [--light|--dark] [--settings 0|1|2]`. Every option is at the top of `Sources/Noonday/App/Demo.swift`. `--bench` prints opening times.

| Folder | Holds |
|---|---|
| `Model` | agenda items, call links, month maths, quick-add parser, EventKit and demo sources |
| `App` | app state and keyboard, panel window, preferences, minute ticker, hotkey |
| `MenuBar` | the nine styles, the status item, hiding Apple's clock |
| `Views` | popover and settings |

## Hiding Apple's clock
- `AppleClock.swift` asks the macOS 27 menu bar to show listed items only (made for exam mode) and lists everything but the clock. Nothing is saved: when Noonday stops, macOS brings the clock back.
- macOS then drops icons of apps stored outside `/Applications`, even when they are listed. Tested with one app in five folders, `~/Applications` included. Settings must name those apps, and the first start leaves the clock alone if there are any.
- After a macOS update, check this first. Item numbers can change.

## Position and updates
- A first start asks for the right end through the setting `NSStatusItem Preferred Position Clock`. macOS 27 ignores 0, so it is 1. Once macOS has saved a place for a name, it ignores the hint; demo runs therefore use another name.
- Sparkle is in `Updater.swift`, its keys in `project.yml`, the feed (`appcast.xml`) attached to every GitHub release. Never change `SUPublicEDKey`: installed copies would refuse every later update. Scheduled checks never open a window; the popover shows one line.

## Security
- Titles, notes, locations and links in events come from strangers. `MeetingLink` accepts https links to listed hosts and paths only; every rejected shape has a test.
- Unanswered invitations stay out of the countdown, and J picks them only when there is nothing else.
- Release builds use the hardened runtime without `get-task-allow`. `tools/release.sh` stops if that changes, if anything is uncommitted, or if `check.sh` fails.

## Rules
- This repository is public. No personal data, team IDs or real events: signing goes in `Local.xcconfig`, screenshots come from `--demo`, downloads from `tools/release.sh`.
- Never take something else out of the user's menu bar without naming it.
- Menu bar text is full strength and as tall as Apple's clock. Dimmed or smaller text was tried and rejected.
- Text sits on the system material; Liquid Glass is for buttons only.
- No timers except the one for the next minute (or second, if shown) and Sparkle's daily check.
- Springs can be interrupted, and Reduce Motion is respected.
