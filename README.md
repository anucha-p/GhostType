# 👻 GhostType

**GhostType** is a modern, lightweight macOS application that displays your keystrokes and mouse clicks on-screen in real-time. It is the perfect tool for screencasts, presentations, tutorials, and pair programming, allowing your audience to clearly see your inputs.

Inspired by tools like KeyCastr and Mouseposé, GhostType is built natively with Swift for maximum performance and minimal battery impact.

<p align="center">
  <img src="icon.png" alt="GhostType Icon" width="200"/>
</p>

## ✨ Features

- **Real-time Keystroke Display:** Shows the keys you type in a sleek, customizable on-screen overlay, on the display you're working on. Repeats collapse into `⌘Z ×3`; choose how long keys stay and how many lines show, or switch to *Shortcuts Only* to hide plain typing.
- **Mouse Click Visualization:** A cursor highlight plus a ripple on every click (contrasting color for right clicks, double ring for double clicks).
- **Spotlight:** Dim the whole screen except a circle around the cursor (adjustable dimming and size).
- **Screen Drawing:** Draw rectangles and arrows over anything on screen, undo the last one, or clear them all. Draw a single shape any time with ⌃⌘R / ⌃⌘A, without entering drawing mode.
- **Custom Shortcuts:** Change every global shortcut in Settings → Shortcuts.
- **Update Notifications:** GhostType checks GitHub Releases once a day and lets you know when a new version is out (Settings → About, or **Check for Updates…** in the menu). Nothing is downloaded or installed automatically.
- **Native macOS Performance:** Written purely in Swift, utilizing native macOS APIs for a fast, resource-efficient experience.
- **Customizable Appearance:** Tweak the display settings to match your personal style or presentation needs.

## 📸 Screenshots

<table>
  <tr>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-general-dark.png">
        <img src="docs/screenshots/settings-general-light.png" alt="General settings: keystroke display, appearance with a live preview, position" width="400">
      </picture>
      <br><sub><b>General</b>: keystroke display, live preview, position</sub>
    </td>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-mouse-dark.png">
        <img src="docs/screenshots/settings-mouse-light.png" alt="Mouse settings: spotlight, cursor highlight, click ripples" width="400">
      </picture>
      <br><sub><b>Mouse</b>: spotlight, cursor highlight, click ripples</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-drawing-dark.png">
        <img src="docs/screenshots/settings-drawing-light.png" alt="Drawing settings: drawing mode, shape, draw-any-time gestures" width="400">
      </picture>
      <br><sub><b>Drawing</b>: drawing mode, shapes, quick-draw gestures</sub>
    </td>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-shortcuts-dark.png">
        <img src="docs/screenshots/settings-shortcuts-light.png" alt="Shortcuts settings: every global shortcut can be re-recorded" width="400">
      </picture>
      <br><sub><b>Shortcuts</b>: re-record any global shortcut</sub>
    </td>
  </tr>
  <tr>
    <td align="center" colspan="2">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-about-dark.png">
        <img src="docs/screenshots/settings-about-light.png" alt="About: version and update checks" width="400">
      </picture>
      <br><sub><b>About</b>: version and update notifications</sub>
    </td>
  </tr>
</table>

## 📦 Installation

To install GhostType, simply download the pre-built binary:

1. Go to the [Releases](https://github.com/anucha-p/GhostType/releases) page of this repository.
2. Download the latest `GhostType.zip` file.
3. Unzip the file and drag the `GhostType.app` into your `Applications` folder.
4. Launch the application.

> **Note on Permissions:** GhostType requires **Accessibility** permission (System Settings → Privacy & Security → Accessibility) to capture and display your keystrokes and mouse clicks globally. GhostType shows a prompt with a shortcut to that setting on first launch, and starts automatically once access is granted.
>
> **First launch:** release builds aren't notarized by Apple, so macOS may refuse to open the app the first time. Right-click `GhostType.app` → **Open**, or run `xattr -dr com.apple.quarantine /Applications/GhostType.app`.
>
> **Privacy:** keystrokes typed into password fields (secure input) are never displayed.

## ⌨️ Shortcuts

Defaults; everything except the drag gestures and drawing-mode keys can be changed in **Settings → Shortcuts**.

| Shortcut | Action |
| --- | --- |
| ⌃⌘K | Toggle keystroke display |
| ⌃⌘M | Toggle mouse highlight |
| ⌃⌘L | Toggle spotlight |
| ⌃⌘P | Toggle drawing mode |
| ⌃⌘/ | Pause / resume all modes |
| ⌃⌘R, then drag | Draw one rectangle (any time; Esc cancels) |
| ⌃⌘A, then drag | Draw one arrow (any time; Esc cancels) |
| ⌃ + drag | Draw the selected shape (in drawing mode; `1` = rectangle, `2` = arrow) |
| ⌃⌘ + drag | Draw a rectangle (any time) |
| ⌃⌥⌘ + drag | Draw an arrow (any time) |
| ⌃Z | Undo last drawing (only while drawing mode is on or drawings are visible) |
| ⌃X | Clear drawings (only while drawing mode is on or drawings are visible) |
| Esc | Exit drawing mode |

## 🛠️ Building from Source

If you prefer to build the app from source yourself, you can do so easily using the provided build script.

### Prerequisites
- macOS
- Xcode Command Line Tools (or full Xcode) installed. You can install these by running `xcode-select --install` in your terminal.

### Steps
1. Clone this repository:
   ```bash
   git clone https://github.com/anucha-p/GhostType.git
   cd GhostType
   ```
2. Run the build script:
   ```bash
   ./build.sh
   ```
3. The compiled app and a distributable ZIP file will be placed in the `build/` directory.

The build produces a universal binary (Apple Silicon + Intel), ad-hoc signed by default. Options:

- `ARCHS=arm64 ./build.sh` builds for one architecture only (faster).
- `SIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./build.sh` signs with your certificate. With ad-hoc signing macOS treats every rebuild as a new app, so you have to grant Accessibility permission again after each build; a stable certificate avoids that. List your identities with `security find-identity -v -p codesigning`.

### Publishing a release

The update check compares the latest GitHub release tag (e.g. `v1.2.0`) with `CFBundleShortVersionString` in `Info.plist.template`. Before tagging a release, bump that version (and `CFBundleVersion`) to match the tag, otherwise users are told to update to the version they already have. Attach the `GhostType.zip` from `build/` to the release.

## 🤝 Contributing

Contributions, issues, and feature requests are welcome! Feel free to check the [issues page](https://github.com/anucha-p/GhostType/issues).

## 📄 License

GhostType is released under the [MIT License](LICENSE). You're free to use, copy, modify, merge, publish, distribute, sublicense and sell it, for personal or commercial purposes, as long as the copyright and license notice are included. The software is provided "as is", without warranty of any kind.
