# MouseFlow

Smooth, trackpad-like scrolling and programmable buttons for any mouse on macOS.

**100% Free & Open Source Forever.** MIT licensed. No accounts, no trials, no telemetry, no third-party dependencies.

[中文说明](README_CN.md)

![Scroll settings with the live smoothing curve](docs/screenshots/settings-scroll.png)

## Features

- **Smooth scrolling.** Three levels each for smoothness and speed, plus reverse direction, trackpad simulation and a precise mode. Hold ⌃ for fast, ⌥ for precise, ⇧ for horizontal, ⌘ to zoom.
- **Matches your display.** The animation runs at the refresh rate of the screen under the pointer, so 60, 100 and 120 Hz displays each get their own frame rate.
- **Per-app rules.** Give an app its own smoothness, speed and direction, or bypass it completely. Bypass suits games, remote desktops and CAD.
- **Button mapping.** Click, double click, hold, hold and drag, hold and scroll. Actions include Mission Control, Spaces, zoom and any custom keyboard shortcut. A button without a double-click action responds without delay.
- **A guide for the permission step.** A floating card docks to System Settings, follows it when you move it, and closes once access is granted.
- **Quiet when idle.** The scroll timer exists only while something is moving. With system pointer acceleration on, pointer movement is not intercepted at all, except while you hold a button that has a drag action.
- **Native.** SwiftUI and AppKit on top of `CGEventTap`. Light and dark mode, launch at login.

![Per-app rules and button mapping](docs/screenshots/settings-apps-or-buttons.png)

## Install

**[Download MouseFlow.dmg](https://github.com/wousp112/mouseflow/releases/latest/download/MouseFlow.dmg)** (macOS 14.4 or later, Apple silicon and Intel; the Intel build has not been tested on real hardware).

Drag MouseFlow to Applications and open it. The app is not notarized, so macOS blocks the first launch: click **Done**, then go to System Settings → Privacy & Security and click **Open Anyway** ([Apple's instructions](https://support.apple.com/en-us/102445)). After an update you need to do this again and grant Accessibility access again.

### Build from source

You need macOS 14.4 or later and Xcode:

```bash
git clone https://github.com/wousp112/mouseflow.git
cd mouseflow
./scripts/build-install.sh
```

The script builds MouseFlow, signs it, installs it to `/Applications/MouseFlow.app` and starts it. It registers itself to launch at login; you can turn that off in settings.

Then grant Accessibility access, which macOS requires for any app that changes mouse events:

1. Click **打开系统设置** (Open System Settings) in the MouseFlow window.
2. Drag the MouseFlow icon from the floating card into the list, or turn on its switch.

![The permission guide docked to System Settings](docs/screenshots/permission-guide.png)

### Signing

macOS ties the Accessibility permission to the app's signature. The script uses the first of these it finds:

1. the identity in `SIGN_IDENTITY`
2. an Apple Development certificate in your keychain (a free Apple ID in Xcode is enough)
3. an ad-hoc signature, in which case you need to grant access again after every rebuild

```bash
SIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./scripts/build-install.sh
```

## Menu bar

Turn scrolling or button mapping on and off, see which rule applies to the current app, and bypass it with one click.

<img src="docs/screenshots/menubar.png" width="480" alt="MouseFlow menu">

## FAQ

**Is the interface available in English?** Not yet. It is in Simplified Chinese; translations are welcome.

**Does it affect my trackpad or Magic Mouse?** No. They already send continuous scroll events, which MouseFlow passes through.

**Can I run it next to Mac Mouse Fix or a similar app?** Run only one at a time, because both would intercept the wheel. MouseFlow can import scroll and button settings from Mac Mouse Fix.

**Scrolling stopped being smooth after a rebuild.** The signature probably changed. Remove MouseFlow from the Accessibility list, then add it again.

**I can't find Accessibility in System Settings.** Newer macOS versions may use a different name for this pane under Privacy & Security. The button in MouseFlow opens it directly.

**A Spaces or Mission Control action does nothing.** These actions trigger the matching system shortcut. Check that it is enabled in System Settings → Keyboard → Keyboard Shortcuts.

**How do I uninstall it?** Turn off launch at login, quit MouseFlow, then delete `/Applications/MouseFlow.app` and `~/Library/Application Support/MouseFlow`.

## Development

```bash
swift test              # unit tests
./scripts/verify.sh     # checks the installed app: signature, CPU, login item, real scroll interception
```

`verify.sh` scrolls one line up and one line down in the window under the pointer. It expects launch at login and system pointer acceleration to be on, as they are by default.

To run a development build without touching your settings, set `MOUSEFLOW_CONFIG_DIR` to another folder.

| Path | Contents |
|---|---|
| `Sources/MouseFlow/Config` | Settings model, storage, import |
| `Sources/MouseFlow/Engine` | Scroll engine, button recogniser, event taps, actions |
| `Sources/MouseFlow/PermissionGuide` | Floating permission guide |
| `Sources/MouseFlow/System` | Login item, displays, frontmost app |
| `Sources/MouseFlow/UI` | Menu bar item and settings window |

Zoom gestures rely on undocumented event fields, so run the tests after a major macOS update.

## Credits

Inspired by [Mac Mouse Fix](https://github.com/noah-nuebling/mac-mouse-fix). MouseFlow is an independent implementation and is not affiliated with it.

## License

[MIT](LICENSE)
