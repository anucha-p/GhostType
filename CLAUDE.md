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
4. Compiles all Swift files from `Sources/` directory using `swiftc` with `-parse-as-library`
5. Creates a distributable ZIP file for GitHub releases

The app requires macOS 12.0+ (`LSMinimumSystemVersion` in Info.plist).

**Note**: The build system uses `swiftc` directly, not Swift Package Manager. When adding new files, update `build.sh` to include them in compilation.

## Architecture Overview

GhostType is a native macOS menu bar app (LSUIElement=true) that uses global event monitoring to display keystrokes and mouse actions on screen.

### Core Components

**AppState (Sources/AppState.swift)**
- Central `ObservableObject` managing all app state
- Uses `UserDefaults` to persist settings (auto-saves on `didSet`)
- Manages: key history, overlay position, font size, colors, drawing shortcuts, drawings list
- Key history auto-removes entries after 2.5 seconds (max 4 entries)

**InputMonitor (Sources/InputMonitor.swift)**
- Uses `CGEvent.tapCreate()` to capture global keyboard/mouse events
- Callback function `eventTapCallback` bridges to Swift via `UnsafeMutableRawPointer`
- Handles typing detection: groups rapid keystrokes (<1s apart) into single words
- Drawing mode: checks if modifier keys match `rectShortcutModifiers` or `arrowShortcutModifiers`
- Ctrl+X clears all drawings (only intercepted while drawing mode is on or drawings are visible)
- Keystrokes are not displayed while secure input (password fields) is active

**Window Controllers (three overlay windows)**
1. `KeystrokeWindowController` (OverlayWindow.swift) - Displays key history in corner
2. `MouseWindowController` (MouseWindow.swift) - Circular highlight around cursor
3. `DrawingWindowController` (DrawingWindow.swift) - Full-screen overlay for rectangles/arrows

All windows:
- Use `.screenSaver` level to stay on top
- Set `ignoresMouseEvents = true` to pass through clicks
- Use transparent backgrounds with `isOpaque = false`
- Subscribe to `NSApplication.didChangeScreenParametersNotification` for screen resize

**App Entry (GhostTypeApp.swift)**
- `GhostTypeApp` struct with `@NSApplicationDelegateAdaptor`
- `AppDelegate` manages window controllers, input monitor, and status bar menu
- Checks and prompts for Accessibility permissions on launch using `AXIsProcessTrustedWithOptions`

**Settings (SettingsView.swift)**
- SwiftUI form with sections for keystroke, drawing shortcuts, and app behavior
- `ShortcutConfigView` provides UI for customizing modifier keys (⌘⌥⌃⇧) + key code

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
