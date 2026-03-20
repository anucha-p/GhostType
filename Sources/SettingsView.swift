import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var appState: AppState
    
    var body: some View {
        Form {
            Section(header: Text("Keystroke Overlay")) {
                Toggle("Enable Key Casting", isOn: $appState.isKeyCastingEnabled)
                
                HStack {
                    Text("Font Size")
                    Slider(value: $appState.fontSize, in: 12...72, step: 4)
                    Text("\(Int(appState.fontSize)) pt")
                }
            }
            
            Section(header: Text("Drawing Shortcuts")) {
                Text("Hold modifiers + drag to draw on screen.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                ShortcutConfigView(
                    label: "Rectangle",
                    key: $appState.rectShortcutKey,
                    modifiers: $appState.rectShortcutModifiers
                )
                
                ShortcutConfigView(
                    label: "Arrow",
                    key: $appState.arrowShortcutKey,
                    modifiers: $appState.arrowShortcutModifiers
                )
                
                Button("Clear All Drawings") {
                    appState.drawings.removeAll()
                }
                .keyboardShortcut("x", modifiers: [.command, .shift])
            }
            
            Section(header: Text("App Behavior")) {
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
                Text("Enabling this makes the app easier to find in the Dock and Force Quit window.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .frame(width: 400)
    }
}

struct ShortcutConfigView: View {
    let label: String
    @Binding var key: Int
    @Binding var modifiers: UInt
    
    var body: some View {
        HStack {
            Text(label)
                .frame(width: 80, alignment: .leading)
            
            // Simplified modifier picker
            Toggle("⌘", isOn: modifierBinding(.command))
            Toggle("⌥", isOn: modifierBinding(.option))
            Toggle("⌃", isOn: modifierBinding(.control))
            Toggle("⇧", isOn: modifierBinding(.shift))
            
            // Simple key code to character map (subset)
            Picker("", selection: $key) {
                Text("A").tag(0)
                Text("B").tag(11)
                Text("C").tag(8)
                Text("D").tag(2)
                Text("E").tag(14)
                Text("F").tag(3)
                Text("G").tag(5)
                Text("H").tag(4)
                Text("I").tag(34)
                Text("J").tag(38)
                Text("K").tag(40)
                Text("L").tag(37)
                Text("M").tag(46)
                Text("N").tag(45)
                Text("O").tag(31)
                Text("P").tag(35)
                Text("Q").tag(12)
                Text("R").tag(15)
                Text("S").tag(1)
                Text("T").tag(17)
                Text("U").tag(32)
                Text("V").tag(9)
                Text("W").tag(13)
                Text("X").tag(7)
                Text("Y").tag(16)
                Text("Z").tag(6)
            }
            .pickerStyle(.menu)
            .frame(width: 60)
        }
    }
    
    private func modifierBinding(_ flag: NSEvent.ModifierFlags) -> Binding<Bool> {
        Binding(
            get: { NSEvent.ModifierFlags(rawValue: modifiers).contains(flag) },
            set: { enabled in
                var newFlags = NSEvent.ModifierFlags(rawValue: modifiers)
                if enabled {
                    newFlags.insert(flag)
                } else {
                    newFlags.remove(flag)
                }
                modifiers = newFlags.rawValue
            }
        )
    }
}
