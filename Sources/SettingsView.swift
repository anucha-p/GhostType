import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        TabView {
            GeneralSettingsView(appState: appState)
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            MouseSettingsView(appState: appState)
                .tabItem {
                    Label("Mouse", systemImage: "mouse")
                }

            DrawingSettingsView(appState: appState)
                .tabItem {
                    Label("Drawing", systemImage: "pencil.tip.crop.circle")
                }

            ShortcutsSettingsView(appState: appState)
                .tabItem {
                    Label("Shortcuts", systemImage: "command")
                }
        }
        .frame(width: 540, height: 600)
        .padding()
    }
}

struct GeneralSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section(header: Text("Keystroke Overlay").fontWeight(.bold)) {
                Toggle("Enable Key Casting (\(appState.shortcut(for: .toggleKeyCasting).display))", isOn: $appState.isKeyCastingEnabled)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Font Size: \(Int(appState.fontSize)) pt")
                    Slider(value: $appState.fontSize, in: 12...72, step: 4)
                        .tint(.blue)
                }
                .padding(.vertical, 5)
            }

            Section(header: Text("What to Show").fontWeight(.bold)) {
                Picker("Show", selection: $appState.keystrokeFilter) {
                    ForEach(KeystrokeFilter.allCases, id: \.rawValue) { filter in
                        Text(filter.title).tag(filter.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Text(appState.showsShortcutsOnly
                     ? "Only combinations with ⌘, ⌃ or ⌥ are shown. Plain typing stays private."
                     : "Everything you type is shown. Repeated shortcuts and keys collapse into ×N.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Toggle("Show mouse clicks", isOn: $appState.showClicksInOverlay)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Keep on screen: \(String(format: "%.1f", appState.keyDisplayDuration)) s")
                    Slider(value: $appState.keyDisplayDuration, in: 1...6, step: 0.5)
                }

                Stepper("Lines on screen: \(appState.maxKeyLines)", value: $appState.maxKeyLines, in: 1...8)
            }

            Section(header: Text("Overlay Position").fontWeight(.bold)) {
                Picker("Position", selection: $appState.overlayCorner) {
                    ForEach(OverlayCorner.allCases, id: \.rawValue) { corner in
                        Text(corner.title).tag(corner.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("Show on the display under the cursor", isOn: $appState.overlayFollowsCursor)
            }

            Section(header: Text("App Behavior").fontWeight(.bold)) {
                Toggle("Show in Dock", isOn: Binding(
                    get: { NSApp.activationPolicy() == .regular },
                    set: { show in
                        if show {
                            NSApp.setActivationPolicy(.regular)
                        } else {
                            NSApp.setActivationPolicy(.accessory)
                        }
                    }
                ))

                HStack {
                    Text("Pause / Resume All")
                    Spacer()
                    Text(appState.shortcut(for: .pauseAll).display).foregroundColor(.secondary)
                }
            }
        }
    }
}

struct MouseSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section(header: Text("Highlight").fontWeight(.bold)) {
                Toggle("Enable Mouse Highlight (\(appState.shortcut(for: .toggleMouseHighlight).display))", isOn: $appState.showMouseHighlight)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Highlight Color")
                    HStack(spacing: 15) {
                        ForEach(HighlightColorChoice.allCases, id: \.rawValue) { choice in
                            Circle()
                                .fill(choice.color)
                                .frame(width: 24, height: 24)
                                .overlay(
                                    Circle()
                                        .stroke(Color.white, lineWidth: appState.highlightColorIndex == choice.rawValue ? 3 : 0)
                                )
                                .shadow(radius: appState.highlightColorIndex == choice.rawValue ? 4 : 0)
                                .onTapGesture {
                                    appState.highlightColorIndex = choice.rawValue
                                }
                        }
                    }
                }
                .padding(.vertical, 8)
            }

            Section(header: Text("Clicks").fontWeight(.bold)) {
                Toggle("Show click ripples", isOn: $appState.showClickRipples)
                Text("Left click: highlight color · Right click: contrasting color · Double click: double ring")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section(header: Text("Spotlight").fontWeight(.bold)) {
                Toggle("Spotlight (\(appState.shortcut(for: .toggleSpotlight).display))", isOn: $appState.isSpotlightActive)
                Text("Dims the screen except for a circle around the cursor.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Dimming: \(Int(appState.spotlightDim * 100))%")
                    Slider(value: $appState.spotlightDim, in: 0.2...0.9, step: 0.05)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Circle size: \(Int(appState.spotlightRadius)) pt")
                    Slider(value: $appState.spotlightRadius, in: 60...400, step: 10)
                }
            }
        }
    }
}

struct DrawingSettingsView: View {
    @ObservedObject var appState: AppState

    private func row(_ keys: String, _ text: String) -> some View {
        HStack {
            Text(keys).bold().frame(width: 90, alignment: .leading)
            Text(text)
        }
    }

    var body: some View {
        Form {
            Section(header: Text("Drawing Tools").fontWeight(.bold)) {
                Toggle("Enable Drawing Mode", isOn: $appState.isDrawingModeActive)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Shortcuts & Commands:")
                        .fontWeight(.semibold)
                        .padding(.bottom, 2)

                    Group {
                        row(appState.shortcut(for: .toggleDrawingMode).display, "Toggle Drawing Mode")
                        row("⌃ drag", "Draw selected shape (in Drawing Mode)")
                        row("1, 2", "Select Rectangle / Arrow (in Drawing Mode)")
                        row("Esc", "Exit Drawing Mode")
                    }
                    Group {
                        row(appState.shortcut(for: .drawRectangleOnce).display, "Draw one rectangle, then drag (any time)")
                        row(appState.shortcut(for: .drawArrowOnce).display, "Draw one arrow, then drag (any time)")
                        row("⌃⌘ drag", "Draw a rectangle (any time)")
                        row("⌃⌥⌘ drag", "Draw an arrow (any time)")
                        row(appState.shortcut(for: .undoDrawing).display, "Undo Last Drawing")
                        row(appState.shortcut(for: .clearDrawings).display, "Clear All Drawings")
                    }
                }
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.vertical, 8)

                Button(role: .destructive) {
                    appState.clearDrawings()
                } label: {
                    Label("Clear All Drawings", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            Text("Shortcuts can be changed in the Shortcuts tab.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

struct ShortcutsSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section(header: Text("Global Shortcuts").fontWeight(.bold)) {
                ForEach(ShortcutAction.allCases) { action in
                    HStack {
                        Text(action.title)
                        Spacer()
                        ShortcutRecorderButton(appState: appState, action: action)
                    }
                }
            }

            Text("Click a shortcut, then press the new keys. Esc cancels, ⌫ removes the shortcut. Shortcuts need ⌃, ⌥ or ⌘ (F-keys work alone). If the keys are already used by another action, that action loses its shortcut. Undo and Clear only take their keys while drawings are visible.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button("Restore Defaults") {
                appState.recordingShortcut = nil
                appState.resetShortcuts()
            }
        }
    }
}

struct ShortcutRecorderButton: View {
    @ObservedObject var appState: AppState
    let action: ShortcutAction

    private var isRecording: Bool { appState.recordingShortcut == action }

    var body: some View {
        // The key press itself is captured by InputMonitor's event tap while recordingShortcut is set.
        Button {
            appState.recordingShortcut = action
        } label: {
            Text(isRecording ? "Press keys…" : appState.shortcut(for: action).display)
                .frame(minWidth: 100)
                .foregroundColor(isRecording ? .accentColor : .primary)
        }
        .buttonStyle(.bordered)
    }
}
