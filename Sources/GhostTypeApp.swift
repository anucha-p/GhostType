import SwiftUI
import AppKit

@main
struct GhostTypeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var appState = AppState()
    var keystrokeWindowController: KeystrokeWindowController!
    var mouseWindowController: MouseWindowController!
    var drawingWindowController: DrawingWindowController!
    var inputMonitor: InputMonitor!
    var statusItem: NSStatusItem!
    
    // --- Settings Window ---
    var settingsWindow: NSWindow?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as NSString: true]
        let accessEnabled = AXIsProcessTrustedWithOptions(options)
        
        if !accessEnabled {
            let alert = NSAlert()
            alert.messageText = "Accessibility Permissions Required"
            alert.informativeText = "GhostType needs Accessibility permissions to monitor your keystrokes globally. Please grant them in System Settings > Privacy & Security > Accessibility, then restart the app."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Open Security Settings")
            alert.addButton(withTitle: "Quit")
            
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            NSApplication.shared.terminate(self)
            return
        }
        
        keystrokeWindowController = KeystrokeWindowController(appState: appState)
        mouseWindowController = MouseWindowController(appState: appState)
        drawingWindowController = DrawingWindowController(appState: appState)
        inputMonitor = InputMonitor(appState: appState, mouseWindowController: mouseWindowController)
        
        setupMenu()
        inputMonitor.start()
    }
    
    func setupMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: 28) // Fixed length for icon
        if let btn = statusItem.button {
            if let image = NSImage(named: "AppIcon") {
                let size = NSSize(width: 18, height: 18)
                image.size = size
                image.isTemplate = true // Ensures it works in both light and dark modes
                btn.image = image
            } else {
                btn.title = "👻"
            }
        }
        
        let menu = NSMenu()
        
        // --- New Settings Item ---
        menu.addItem(NSMenuItem(title: "Settings...", action: #selector(showSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        
        // --- Key Casting ---
        let castingItem = NSMenuItem(title: "Enable Key Casting", action: #selector(toggleKeyCasting), keyEquivalent: "")
        castingItem.state = appState.isKeyCastingEnabled ? .on : .off
        castingItem.target = self
        menu.addItem(castingItem)
        menu.addItem(NSMenuItem.separator())
        
        // --- Drawing ---
        let clearDrawingItem = NSMenuItem(title: "Clear Drawings", action: #selector(clearDrawings), keyEquivalent: "x")
        clearDrawingItem.keyEquivalentModifierMask = [.command, .shift]
        clearDrawingItem.target = self
        menu.addItem(clearDrawingItem)
        menu.addItem(NSMenuItem.separator())
        
        // --- Overlay corner ---
        let cornerTitle = NSMenuItem(title: "Overlay Position", action: nil, keyEquivalent: "")
        cornerTitle.isEnabled = false
        menu.addItem(cornerTitle)
        
        for corner in OverlayCorner.allCases {
            let cItem = NSMenuItem(title: "  " + corner.title, action: #selector(setCorner(_:)), keyEquivalent: "")
            cItem.tag = corner.rawValue
            cItem.state = (appState.overlayCorner == corner.rawValue) ? .on : .off
            cItem.target = self
            menu.addItem(cItem)
        }
        menu.addItem(NSMenuItem.separator())
        
        // --- Font size ---
        let fontTitle = NSMenuItem(title: "Keystroke Font Size", action: nil, keyEquivalent: "")
        fontTitle.isEnabled = false
        menu.addItem(fontTitle)
        
        let increaseFont = NSMenuItem(title: "  Increase Size", action: #selector(incFont), keyEquivalent: "+")
        increaseFont.target = self
        let decreaseFont = NSMenuItem(title: "  Decrease Size", action: #selector(decFont), keyEquivalent: "-")
        decreaseFont.target = self
        
        menu.addItem(increaseFont)
        menu.addItem(decreaseFont)
        menu.addItem(NSMenuItem.separator())
        
        // --- Mouse Highlight ---
        let mouseTitle = NSMenuItem(title: "Mouse Highlight", action: nil, keyEquivalent: "")
        mouseTitle.isEnabled = false
        menu.addItem(mouseTitle)
        
        let hlItem = NSMenuItem(title: "  Enable Highlight", action: #selector(toggleHighlight), keyEquivalent: "")
        hlItem.state = appState.showMouseHighlight ? .on : .off
        hlItem.target = self
        menu.addItem(hlItem)
        
        let colorMenu = NSMenu()
        let colorItem = NSMenuItem(title: "  Highlight Color", action: nil, keyEquivalent: "")
        colorItem.submenu = colorMenu
        
        for color in HighlightColorChoice.allCases {
            let colItem = NSMenuItem(title: color.title, action: #selector(setColor(_:)), keyEquivalent: "")
            colItem.tag = color.rawValue
            colItem.state = (appState.highlightColorIndex == color.rawValue) ? .on : .off
            colItem.target = self
            colorMenu.addItem(colItem)
        }
        menu.addItem(colorItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // --- Dock Icon / UI Helper ---
        let dockItem = NSMenuItem(title: "Show in Dock", action: #selector(toggleDockIcon), keyEquivalent: "")
        dockItem.state = (NSApp.activationPolicy() == .regular) ? .on : .off
        dockItem.target = self
        menu.addItem(dockItem)
        
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit GhostType", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        
        statusItem.menu = menu
    }
    
    @objc func showSettings() {
        if settingsWindow == nil {
            let contentView = SettingsView(appState: appState)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered, defer: false)
            window.center()
            window.title = "GhostType Settings"
            window.contentView = NSHostingView(rootView: contentView)
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    
    @objc func toggleKeyCasting() {
        appState.isKeyCastingEnabled.toggle()
        setupMenu()
    }
    
    @objc func clearDrawings() {
        appState.drawings.removeAll()
    }
    
    @objc func toggleDockIcon() {
        if NSApp.activationPolicy() == .regular {
            NSApp.setActivationPolicy(.accessory)
        } else {
            NSApp.setActivationPolicy(.regular)
        }
        setupMenu()
    }
    
    @objc func incFont() {
        appState.fontSize += 4
    }
    
    @objc func decFont() {
        if appState.fontSize > 12 {
            appState.fontSize -= 4
        }
    }
    
    @objc func toggleHighlight(_ sender: NSMenuItem) {
        appState.showMouseHighlight.toggle()
        setupMenu()
        mouseWindowController.updateVisibility()
    }
    
    @objc func setCorner(_ sender: NSMenuItem) {
        appState.overlayCorner = sender.tag
        setupMenu()
        keystrokeWindowController.updatePosition()
    }
    
    @objc func setColor(_ sender: NSMenuItem) {
        appState.highlightColorIndex = sender.tag
        setupMenu()
    }
}
