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
        }
        .frame(width: 500, height: 420)
        .padding()
    }
}

struct GeneralSettingsView: View {
    @ObservedObject var appState: AppState
    
    var body: some View {
        Form {
            Section(header: Text("Keystroke Overlay").fontWeight(.bold)) {
                Toggle("Enable Key Casting", isOn: $appState.isKeyCastingEnabled)
                
                VStack(alignment: .leading, spacing: 10) {
                    Text("Font Size: \(Int(appState.fontSize)) pt")
                    Slider(value: $appState.fontSize, in: 12...72, step: 4)
                        .tint(.blue)
                }
                .padding(.vertical, 5)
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
                    Text("Master Toggle Shortcut")
                    Spacer()
                    Text("⌃⌘/").foregroundColor(.secondary)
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
                Toggle("Enable Mouse Highlight", isOn: $appState.showMouseHighlight)
                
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
            
            Text("Tip: Toggle mouse highlight anytime with ⌃⌘M")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

struct DrawingSettingsView: View {
    @ObservedObject var appState: AppState
    
    var body: some View {
        Form {
            Section(header: Text("Drawing Tools").fontWeight(.bold)) {
                Toggle("Enable Drawing Mode", isOn: $appState.isDrawingModeActive)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("Shortcuts & Commands:")
                        .fontWeight(.semibold)
                        .padding(.bottom, 2)
                    
                    Group {
                        HStack {
                            Text("⌃⌘P").bold().frame(width: 80, alignment: .leading)
                            Text("Toggle Drawing Mode")
                        }
                        HStack {
                            Text("⌃ drag").bold().frame(width: 80, alignment: .leading)
                            Text("Draw selected shape (in Drawing Mode)")
                        }
                        HStack {
                            Text("⌃⌘ drag").bold().frame(width: 80, alignment: .leading)
                            Text("Draw a rectangle (any time)")
                        }
                        HStack {
                            Text("⌃⌥⌘ drag").bold().frame(width: 80, alignment: .leading)
                            Text("Draw an arrow (any time)")
                        }
                        HStack {
                            Text("⌃Z").bold().frame(width: 80, alignment: .leading)
                            Text("Undo Last Drawing")
                        }
                        HStack {
                            Text("⌃X").bold().frame(width: 80, alignment: .leading)
                            Text("Clear All Drawings")
                        }
                        HStack {
                            Text("1, 2").bold().frame(width: 80, alignment: .leading)
                            Text("Select Rectangle / Arrow")
                        }
                        HStack {
                            Text("Esc").bold().frame(width: 80, alignment: .leading)
                            Text("Exit Drawing Mode")
                        }
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                .padding(.vertical, 8)
                
                Button(role: .destructive) {
                    appState.drawings.removeAll()
                } label: {
                    Label("Clear All Drawings", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            
            Text("Pro tip: Hold ⌃ while in Drawing Mode to start drawing immediately.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}
