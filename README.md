<p align="center"><img src="docs/icon.png" width="128" alt="Noonday icon: a grid of dots with one bright dot for today"></p>
<h1 align="center">Noonday</h1>
<p align="center">A clock and calendar for the Mac menu bar. It takes the place of Apple's clock and opens your day in one click.</p>

<p align="center">
  <a href="https://github.com/mateuszhoffman/noonday/releases/latest"><img src="https://img.shields.io/github/v/release/mateuszhoffman/noonday?label=download&color=2ea44f" alt="Latest release"></a>
  <a href="https://github.com/mateuszhoffman/noonday/actions/workflows/check.yml"><img src="https://github.com/mateuszhoffman/noonday/actions/workflows/check.yml/badge.svg" alt="Checks"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-111111?logo=apple" alt="macOS 26 or later">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/mateuszhoffman/noonday" alt="MIT licence"></a>
</p>

![Three Noonday panels: the day's agenda, world clocks, and adding an event by typing](docs/panels.png)

## What it does

- Shows the month, your events and your reminders in one popover.
- Adds what you type: "Lunch with Ana tomorrow 13:00" becomes an event, and "Standup every monday 9:30 for 15m" a repeating one.
- Joins Zoom, Teams and other calls with one click, and can count down to the next one in the menu bar.
- Shows world clocks, with a slider to find an hour that suits everyone. One of them can sit in the menu bar.
- Works entirely from the keyboard.

## Nine clock styles

![Refined, Rounded, Serif, Swiss, Stacked, Tile, Dial, Mono and Time only on light, dark and tinted menu bars](docs/styles.png)

Pick one in Settings, or right-click the clock. Noonday starts at the right end of the menu bar, next to Control Center. To move it, hold ⌘ and drag.

## Keyboard

| Key | Does |
|---|---|
| ⌃⌥C | Opens Noonday from any app. You can change it in Settings |
| ← → ↑ ↓ | Move by day and week |
| ⌘← ⌘→ | Previous and next month |
| T, M | Today, choose a month |
| N | New event or reminder |
| J | Join the next call |
| ⇥ then ↩ | Step through events, then join or open |
| W | World clocks |
| Esc | Back, then close |

## Hiding Apple's clock

On macOS 27, Noonday can hide Apple's clock so that you only have one. Switch it in Settings > Menu Bar, or right-click the clock. When Noonday quits, Apple's clock comes back.

- **macOS also hides menu bar icons of apps stored outside the Applications folder.** Noonday names those apps in Settings. If any are running the first time you open it, it leaves Apple's clock alone until you decide.
- Noonday itself has to be in Applications.
- It uses a private Apple framework, so a macOS update could break it.
- On macOS 26 the clock can't be hidden this way.

![Noonday's settings: nine clock styles, a second time zone and hiding Apple's clock](docs/settings.png)

## Install

You need a Mac with Apple silicon and macOS 26 or later.

1. Download the `.dmg` from the [latest release](https://github.com/mateuszhoffman/noonday/releases/latest) and drag Noonday to Applications.
2. Open it. macOS will block it the first time, because the app is not notarized by Apple.
3. Go to System Settings > Privacy & Security, scroll down and click **Open Anyway**.
4. Click the clock, then **Connect Calendar**.

If you'd rather not trust a download that Apple hasn't checked, build it yourself.

### Build from source

You need Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/mateuszhoffman/noonday.git
cd noonday
./check.sh
./build.sh --run
```

No Apple developer account is needed.

### Updates

Noonday offers to check for updates once a day, or use **Check for Updates** in Settings. A new version waits as one line in the popover until you want it. Updates are signed, and Noonday refuses one that has been changed. Because the app has no paid Apple certificate, macOS may ask for calendar access again after an update.

### Uninstall

Turn off Open at Login, quit Noonday and move it to the Trash.

## Known limits

- This is an early version. Try it on a calendar you can afford to tidy up, and please report what goes wrong.
- Once a repeating reminder is ticked off, it can only be restored in Reminders.
- Noonday has only been run on one Mac so far: a MacBook Pro with M5 Max on macOS 27.3. Reports from other models are welcome.
- It can't go on the App Store, because of the private framework.

## Privacy

Noonday reads and writes your calendars through macOS, only after you allow it. Your events stay on your Mac, and there are no analytics or accounts. The only thing Noonday uses the network for is updates: it asks before the first automatic check, then downloads a small file from GitHub once a day. You can turn that off in Settings.

## Security

Event invitations can come from strangers, so Noonday only opens https links to known call services, and an invitation you haven't answered never appears in the menu bar countdown. The release build uses Apple's hardened runtime, which keeps other programs from loading code into it. To report a security problem privately, use **Report a vulnerability** under the repository's Security tab.

## Contributing and credits

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to run every screen on invented events, and [AGENTS.md](AGENTS.md) how the app is put together. Updates run on [Sparkle](https://sparkle-project.org). The code was written with Claude Code. The screenshots use invented data.

[MIT licence](LICENSE)
