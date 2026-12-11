import SwiftUI
import AppKit

// MARK: - Window

/// Settings window with System Settings–style toolbar tabs (icon + label). The window
/// resizes to each tab's height when switching.
final class SettingsWindowController: NSWindowController {
    private final class TabController: NSTabViewController {
        override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
            super.tabView(tabView, didSelect: tabViewItem)
            guard let window = view.window,
                  let size = tabViewItem?.viewController?.preferredContentSize,
                  size != .zero else { return }
            // Keep the top edge fixed while the window grows or shrinks.
            let content = window.contentRect(forFrameRect: window.frame)
            let newContent = NSRect(x: content.minX, y: content.maxY - size.height,
                                    width: size.width, height: size.height)
            window.setFrame(window.frameRect(forContentRect: newContent), display: true,
                            animate: window.isVisible)
        }
    }

    static let width: CGFloat = 520

    init(appState: AppState, updateChecker: UpdateChecker) {
        let tabs = TabController()
        tabs.tabStyle = .toolbar

        func add<V: View>(_ title: String, _ symbol: String, height: CGFloat, _ view: V) {
            let host = NSHostingController(rootView: view.frame(width: SettingsWindowController.width))
            host.preferredContentSize = NSSize(width: SettingsWindowController.width, height: height)
            let item = NSTabViewItem(viewController: host)
            item.label = title
            host.title = title // shown as the window title, like System Settings
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            tabs.addTabViewItem(item)
        }
        add("General", "keyboard", height: 796, GeneralSettingsView(appState: appState))
        add("Mouse", "cursorarrow.rays", height: 476, MouseSettingsView(appState: appState))
        add("Drawing", "pencil.tip.crop.circle", height: 460, DrawingSettingsView(appState: appState))
        add("Shortcuts", "command", height: 662, ShortcutsSettingsView(appState: appState))
        add("About", "info.circle", height: 362, AboutSettingsView(updateChecker: updateChecker))

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.toolbarStyle = .preference
        window.setContentSize(tabs.tabViewItems[0].viewController!.preferredContentSize)
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

// MARK: - Building blocks

/// Grouped (System Settings) form style on macOS 13+, the default form elsewhere.
private struct SettingsFormStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 13.0, *) {
            content.formStyle(.grouped)
        } else {
            content.padding()
        }
    }
}

private extension View {
    func settingsForm() -> some View { modifier(SettingsFormStyle()) }
}

/// A key combination drawn as a small muted keycap, e.g. ⌃⌘K.
struct ShortcutBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.callout, design: .rounded).weight(.medium))
            .foregroundColor(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.secondary.opacity(0.15)))
    }
}

/// A mode switch with an optional description and its current global shortcut on the right.
struct ModeToggle: View {
    @ObservedObject var appState: AppState
    let title: String
    var subtitle: String? = nil
    let action: ShortcutAction
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle = subtitle {
                    Text(subtitle).font(.caption).foregroundColor(.secondary)
                }
            }
            Spacer()
            let shortcut = appState.shortcut(for: action)
            if shortcut.isEnabled {
                ShortcutBadge(text: shortcut.display)
            }
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}

/// Label · slider (no tick marks) · current value. Values snap to `step`.
struct ValueSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
            Slider(value: Binding(
                get: { value },
                set: { value = (($0 / step).rounded() * step).clamped(to: range) }
            ), in: range)
            Text(format(value))
                .monospacedDigit()
                .foregroundColor(.secondary)
                .frame(width: 52, alignment: .trailing)
        }
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}

/// "⌃⌘" for a raw modifier mask.
private func modifierSymbols(_ raw: UInt) -> String {
    KeyShortcut(keyCode: 0, modifiers: NSEvent.ModifierFlags(rawValue: raw), label: "").display
}

// MARK: - General

struct GeneralSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section {
                ModeToggle(appState: appState, title: "Show keystrokes",
                           action: .toggleKeyCasting, isOn: $appState.isKeyCastingEnabled)

                Picker("Show", selection: $appState.keystrokeFilter) {
                    ForEach(KeystrokeFilter.allCases, id: \.rawValue) { filter in
                        Text(filter.title).tag(filter.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("Include mouse clicks", isOn: $appState.showClicksInOverlay)
            } header: {
                Text("Keystrokes")
            } footer: {
                Text(appState.showsShortcutsOnly
                     ? "Only combinations with ⌘, ⌃ or ⌥ are shown. Plain typing stays private."
                     : "Everything you type is shown. Repeated shortcuts and keys collapse into ×N.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Appearance") {
                ValueSlider(title: "Font size",
                            value: Binding(get: { Double(appState.fontSize) },
                                           set: { appState.fontSize = CGFloat($0) }),
                            range: 12...72, step: 2) { "\(Int($0)) pt" }

                KeystrokePreview(fontSize: appState.fontSize)

                ValueSlider(title: "Keep on screen", value: $appState.keyDisplayDuration,
                            range: 1...6, step: 0.5) { String(format: "%.1f s", $0) }

                Stepper(value: $appState.maxKeyLines, in: 1...8) {
                    HStack {
                        Text("Lines on screen")
                        Spacer()
                        Text("\(appState.maxKeyLines)").monospacedDigit().foregroundColor(.secondary)
                    }
                }
            }

            Section("Position") {
                Picker("Corner", selection: $appState.overlayCorner) {
                    ForEach(OverlayCorner.allCases, id: \.rawValue) { corner in
                        Text(corner.title).tag(corner.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .fixedSize()

                Toggle("Show on the display under the cursor", isOn: $appState.overlayFollowsCursor)
            }

            Section("App") {
                Toggle("Show in Dock", isOn: Binding(
                    get: { NSApp.activationPolicy() == .regular },
                    set: { NSApp.setActivationPolicy($0 ? .regular : .accessory) }
                ))

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("All modes")
                        Text(appState.isAnyModeActive ? "Turn everything off for a moment" : "Everything is paused")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    let shortcut = appState.shortcut(for: .pauseAll)
                    if shortcut.isEnabled { ShortcutBadge(text: shortcut.display) }
                    Button(appState.isAnyModeActive ? "Pause All" : "Resume") {
                        appState.toggleAllModes()
                    }
                }
            }
        }
        .settingsForm()
    }
}

/// App identity plus update checks (GitHub Releases).
struct AboutSettingsView: View {
    @ObservedObject var updateChecker: UpdateChecker

    private var statusText: String {
        if updateChecker.isChecking { return "Checking…" }
        if let version = updateChecker.availableVersion { return "Version \(version) is available" }
        guard let last = updateChecker.lastChecked else { return "Not checked yet" }
        if Date().timeIntervalSince(last) < 60 { return "Up to date · checked just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Up to date · checked \(formatter.localizedString(for: last, relativeTo: Date()))"
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("GhostType").font(.title2.weight(.semibold))
                        Text("Version \(UpdateChecker.currentVersion)").foregroundColor(.secondary)
                        Link("github.com/\(UpdateChecker.repository)",
                             destination: URL(string: "https://github.com/\(UpdateChecker.repository)")!)
                            .font(.caption)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Software update")
                        Text(statusText)
                            .font(.caption)
                            .foregroundColor(updateChecker.availableVersion == nil ? .secondary : .accentColor)
                    }
                    Spacer()
                    Button("Check Now") { updateChecker.check(userInitiated: true) }
                        .disabled(updateChecker.isChecking)
                }

                Toggle("Check for updates automatically", isOn: $updateChecker.automaticallyChecks)

                HStack {
                    Text("All releases and release notes")
                    Spacer()
                    Link("Open on GitHub", destination: UpdateChecker.releasesPage)
                }
            } header: {
                Text("Updates")
            } footer: {
                Text("GhostType checks GitHub for a new release once a day. Nothing is downloaded or installed automatically.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .settingsForm()
    }
}

/// What a key looks like in the overlay at the chosen font size.
struct KeystrokePreview: View {
    let fontSize: CGFloat

    var body: some View {
        HStack {
            Spacer()
            Text("⌘ ⇧ K")
                .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.4)))
                .shadow(color: .black.opacity(0.3), radius: 6, x: 0, y: 3)
            Spacer()
        }
        .padding(.vertical, 10)
        .background(
            // A stand-in "desktop" so the translucent bubble reads like it does on screen.
            RoundedRectangle(cornerRadius: 8)
                .fill(LinearGradient(colors: [Color(red: 0.45, green: 0.52, blue: 0.75),
                                              Color(red: 0.62, green: 0.45, blue: 0.70)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .clipped()
        .accessibilityHidden(true)
    }
}

// MARK: - Mouse

struct MouseSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section("Spotlight") {
                ModeToggle(appState: appState, title: "Spotlight",
                           subtitle: "Dims the screen except for a circle around the cursor",
                           action: .toggleSpotlight, isOn: $appState.isSpotlightActive)

                Group {
                    ValueSlider(title: "Dimming", value: $appState.spotlightDim,
                                range: 0.2...0.9, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                    ValueSlider(title: "Circle size", value: $appState.spotlightRadius,
                                range: 60...400, step: 10) { "\(Int($0)) pt" }
                }
                .disabled(!appState.isSpotlightActive)
            }

            Section("Cursor Highlight") {
                ModeToggle(appState: appState, title: "Highlight cursor",
                           action: .toggleMouseHighlight, isOn: $appState.showMouseHighlight)

                HStack {
                    Text("Color")
                    Spacer()
                    HStack(spacing: 12) {
                        ForEach(HighlightColorChoice.allCases, id: \.rawValue) { choice in
                            let selected = appState.highlightColorIndex == choice.rawValue
                            Circle()
                                .fill(choice.color)
                                .frame(width: 20, height: 20)
                                .overlay(Circle().stroke(Color.primary.opacity(0.8), lineWidth: selected ? 2 : 0)
                                            .padding(-3))
                                .contentShape(Circle())
                                .onTapGesture { appState.highlightColorIndex = choice.rawValue }
                                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                }
            }

            Section {
                Toggle("Show click ripples", isOn: $appState.showClickRipples)
                    .disabled(!appState.showMouseHighlight)
            } header: {
                Text("Clicks")
            } footer: {
                Text("Shown while the cursor highlight is on. Left click: highlight color · Right click: contrasting color · Double click: double ring.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .settingsForm()
    }
}

// MARK: - Drawing

struct DrawingSettingsView: View {
    @ObservedObject var appState: AppState

    private func gestureRow(_ keys: String, _ text: String) -> some View {
        HStack {
            Text(text)
            Spacer()
            ShortcutBadge(text: keys)
        }
    }

    var body: some View {
        Form {
            Section {
                ModeToggle(appState: appState, title: "Drawing mode",
                           subtitle: "Hold ⌃ and drag to draw the selected shape",
                           action: .toggleDrawingMode, isOn: $appState.isDrawingModeActive)

                Picker("Shape", selection: $appState.selectedDrawingType) {
                    Text("Rectangle").tag(AppState.DrawingType.rectangle)
                    Text("Arrow").tag(AppState.DrawingType.arrow)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Drawing Mode")
            } footer: {
                Text("In drawing mode, press 1 for rectangle, 2 for arrow, Esc to exit.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section {
                gestureRow("\(modifierSymbols(appState.rectShortcutModifiers)) drag", "Draw a rectangle")
                gestureRow("\(modifierSymbols(appState.arrowShortcutModifiers)) drag", "Draw an arrow")
            } header: {
                Text("Draw Any Time")
            } footer: {
                Text("Draw One Rectangle / Arrow, Undo and Clear are set in the Shortcuts tab.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("On Screen") {
                HStack {
                    Text(appState.drawings.isEmpty
                         ? "No drawings"
                         : "\(appState.drawings.count) drawing\(appState.drawings.count == 1 ? "" : "s")")
                        .foregroundColor(appState.drawings.isEmpty ? .secondary : .primary)
                    Spacer()
                    Button("Undo") { appState.undoLastDrawing() }
                    Button("Clear All", role: .destructive) { appState.clearDrawings() }
                }
                .disabled(appState.drawings.isEmpty)
            }
        }
        .settingsForm()
    }
}

// MARK: - Shortcuts

struct ShortcutsSettingsView: View {
    @ObservedObject var appState: AppState

    private static let modes: [ShortcutAction] = [
        .toggleKeyCasting, .toggleMouseHighlight, .toggleSpotlight, .toggleDrawingMode, .pauseAll,
    ]
    private static let drawing: [ShortcutAction] = [
        .drawRectangleOnce, .drawArrowOnce, .undoDrawing, .clearDrawings,
    ]

    private func rows(_ actions: [ShortcutAction]) -> some View {
        ForEach(actions) { action in
            HStack {
                Text(action.title)
                Spacer()
                ShortcutRecorderButton(appState: appState, action: action)
            }
        }
    }

    var body: some View {
        Form {
            Section("Modes") {
                rows(Self.modes)
            }

            Section {
                rows(Self.drawing)
            } header: {
                Text("Drawing")
            } footer: {
                Text("Click a shortcut, then press the new keys. Esc cancels, ⌫ removes it. Shortcuts need ⌃, ⌥ or ⌘ (F-keys work alone). Keys already used by another action move to this one. Undo and Clear only take their keys while drawings are visible.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                HStack {
                    Spacer()
                    Button("Restore Defaults") {
                        appState.recordingShortcut = nil
                        appState.resetShortcuts()
                    }
                }
            }
        }
        .settingsForm()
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
                .frame(minWidth: 90)
                .foregroundColor(isRecording ? .accentColor : .primary)
        }
        .buttonStyle(.bordered)
    }
}
