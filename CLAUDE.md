# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build Commands

```bash
# Build the macOS app from source
./build.sh
```

The build script:
1. Cleans the `build/` directory
2. Creates the app bundle structure
3. Copies `Info.plist.template` to `build/GhostType.app/Contents/Info.plist`
4. Compiles all Swift files from `Sources/` with `swiftc -parse-as-library -O`, once per architecture in `ARCHS` (default `arm64 x86_64`), and merges them with `lipo` into a universal binary
5. Code-signs the bundle with `SIGN_IDENTITY` (default `-`, ad-hoc)
6. Creates a distributable ZIP file for GitHub releases with `ditto`

The app requires macOS 12.0+ (`LSMinimumSystemVersion` in Info.plist).

**Icons**: `swift generate_icon.swift` redraws the icons with CoreGraphics and writes `icon.png`, `MyIcon.iconset/`, `AppIcon.icns` (app icon) and `MenuBarIcon.png` / `@2x` (monochrome template image for the status item). `build.sh` copies `AppIcon.icns` and the menu bar PNGs into `Contents/Resources`.

**Note**: The build system uses `swiftc` directly, not Swift Package Manager. When adding new files, update `build.sh` to include them in compilation.

## Architecture Overview

GhostType is a native macOS menu bar app (LSUIElement=true) that uses global event monitoring to display keystrokes and mouse actions on screen.

### Core Components

**AppState (Sources/AppState.swift)**
- Central `ObservableObject` managing all app state
- Uses `UserDefaults` to persist settings (auto-saves on `didSet`)
- Manages: key history, overlay position, font size, colors, shortcuts, drawings list, spotlight state
- Key history display options: `keystrokeFilter` (all / shortcuts only), `keyDisplayDuration`, `maxKeyLines`, `showClicksInOverlay`. Entries added with `collapsible: true` (shortcuts, named keys, clicks) merge into a `×N` count when repeated
- Shortcuts: `customShortcuts` stores only user-changed bindings (JSON in UserDefaults key `shortcuts`); `shortcut(for:)` falls back to `ShortcutAction.defaultShortcut`. `setShortcut` removes the same keys from other actions
- Key history auto-removes entries `keyDisplayDuration` seconds (default 2.5) after their last update (max `maxKeyLines`, default 4)
- The keystroke overlay moves to the display under the cursor when `overlayFollowsCursor` is on (checked whenever `keyHistories` changes)

**InputMonitor (Sources/InputMonitor.swift)**
- Uses `CGEvent.tapCreate()` to capture global keyboard/mouse events
- Callback function `eventTapCallback` bridges to Swift via `UnsafeMutableRawPointer`
- Handles typing detection: groups rapid keystrokes (<1s apart) into single words
- Drawing: in drawing mode ⌃+drag draws the selected shape; at any time, modifiers matching `rectShortcutModifiers` (⌃⌘) or `arrowShortcutModifiers` (⌃⌥⌘) + drag draw a rectangle/arrow. Mouse events of a drawing gesture are suppressed so they don't reach the app underneath
- Global shortcuts: every `ShortcutAction` is matched (exact modifiers) and run in `perform(_:)`; defaults ⌃⌘ + K (key casting), M (mouse highlight), L (spotlight), P (drawing mode), / (pause all), R / A (draw one rectangle / arrow), and ⌃Z / ⌃X (undo / clear)
- Shortcut recording: while `AppState.recordingShortcut` is set (Settings → Shortcuts), the next key press is captured by the event tap and saved (Esc cancels, ⌫ removes; needs ⌃/⌥/⌘ unless it's an F-key). A mouse click or closing Settings cancels recording
- "Draw once": `armedDrawingType` makes the next left-drag draw that shape without modifiers, then resets; Esc cancels
- Spotlight: while `isSpotlightActive`, mouse events update `AppState.cursor` (a separate `CursorModel`, so moves only redraw the spotlight)
- Re-enables the event tap if macOS disables it (`tapDisabledByTimeout` / `tapDisabledByUserInput`)
- Undo / clear drawings shortcuts (default ⌃Z / ⌃X) are only intercepted while drawing mode is on or drawings are visible
- Left/right clicks add a `ClickRipple` to `AppState.clickRipples` (shown only while the mouse highlight and `showClickRipples` are on); ripples are rendered by `DrawingView` on every display
- Keystrokes are not displayed while secure input (password fields) is active

**Shortcuts (Sources/Shortcuts.swift)**
- `KeyShortcut` (key code + exact ⌃⌥⇧⌘ modifiers + display label) and `ShortcutAction` (every configurable action with its title and default)

**UpdateChecker (Sources/UpdateChecker.swift)**
- Fetches `api.github.com/repos/anucha-p/GhostType/releases/latest` and compares `tag_name` with `CFBundleShortVersionString` (`isVersion(_:newerThan:)`, numeric, missing parts = 0, leading `v` ignored)
- Automatic check (`autoCheckUpdates`, default on) runs 5 s after launch and is re-evaluated hourly; it only hits GitHub if 24 h passed since `lastUpdateCheck`
- Alert offers Download (opens the release page), Later, or Skip This Version (`skippedUpdateVersion`; ignored by manual checks). Manual checks also report "up to date" and errors
- Owned by `AppDelegate`; used by the menu's **Check for Updates…** and the Settings → About tab
- Releases must bump `CFBundleShortVersionString` in `Info.plist.template` to match the tag

**Window Controllers (four overlay windows)**
1. `KeystrokeWindowController` (OverlayWindow.swift) - Displays key history in corner
2. `MouseWindowController` (MouseWindow.swift) - Circular highlight around cursor
3. `DrawingWindowController` (DrawingWindow.swift) - Full-screen overlay per display for rectangles/arrows, click ripples and hints
4. `SpotlightWindowController` (SpotlightWindow.swift) - Full-screen dimming per display, one level below `.screenSaver` so the other overlays stay on top

All windows:
- Use `.screenSaver` level to stay on top
- Set `ignoresMouseEvents = true` to pass through clicks
- Use transparent backgrounds with `isOpaque = false`
- Subscribe to `NSApplication.didChangeScreenParametersNotification` for screen resize

**App Entry (GhostTypeApp.swift)**
- `GhostTypeApp` struct with `@NSApplicationDelegateAdaptor`
- `AppDelegate` manages window controllers, input monitor, and status bar menu (built once; item states refreshed in `menuNeedsUpdate`)
- Checks and prompts for Accessibility permissions on launch using `AXIsProcessTrustedWithOptions`

**Settings (SettingsView.swift)**
- `SettingsWindowController`: an `NSTabViewController` with `.toolbar` tab style (icon + label tabs, window titled after the tab); each tab is an `NSHostingController` with a fixed `preferredContentSize` height, and the window resizes to it on tab switch. If you add rows to a tab, raise its height in `SettingsWindowController.init`
- Each tab is a SwiftUI `Form` with `.formStyle(.grouped)` on macOS 13+ (plain form on macOS 12) via `.settingsForm()`
- Reusable rows: `ModeToggle` (switch + live shortcut badge), `ValueSlider` (label · slider without ticks · value), `ShortcutBadge`, `ShortcutRecorderButton`
- Tabs: General (keystroke display, appearance with a live `KeystrokePreview`, position, app/pause all), Mouse (spotlight, cursor highlight, click ripples), Drawing (drawing mode + shape, fixed modifier-drag gestures, undo/clear), Shortcuts (recorders grouped into Modes / Drawing, Restore Defaults), About (icon, version, update status, Check Now, auto-check toggle, GitHub links)

### Data Flow

1. `InputMonitor` captures events via CGEvent tap → calls `handleEvent()`
2. Events update `AppState` (add keys, update drawing, set mouse state)
3. Window controllers observe `@Published` properties in `AppState` via `@ObservedObject`
4. SwiftUI views automatically re-render when state changes

### Key Implementation Details

- **Key code mapping**: Uses raw `event.keyCode` values (0= A, 7=X, 15=R, etc.)
- **Modifier flags**: Bitwise operations on `NSEvent.ModifierFlags.rawValue`
- **Drawing shapes**:
  - Rectangle: standard SwiftUI `Rectangle().stroke()`
  - Arrow: Custom `ArrowShape` using trigonometry for arrowhead
- **Coordinate system**: `NSEvent.mouseLocation` returns bottom-left origin (screen coordinates)
- **Memory management**: Window controllers use `Unmanaged` for passing self to C callbacks

### Development Notes

- To test changes, you need to rebuild and relaunch the app (no hot reload)
- The app runs as an accessory app (no dock icon) - use the menu bar icon to quit
- Accessibility permissions must be granted in System Settings > Privacy & Security > Accessibility
- All Swift files are compiled together; no modules or imports between source files
