import SwiftUI
import AppKit
import Combine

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
    
    var permissionTimer: Timer?
    var permissionWindow: NSWindow?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        checkAccessibility()
    }
    
    func checkAccessibility() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as NSString: false]
        let accessEnabled = AXIsProcessTrustedWithOptions(options)
        
        if accessEnabled {
            permissionTimer?.invalidate()
            permissionWindow?.close()
            setupApp()
        } else {
            showAccessibilityPrompt()
        }
    }
    
    func showAccessibilityPrompt() {
        if permissionWindow != nil { return }
        
        let alertView = VStack(spacing: 20) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 40))
                .foregroundColor(.orange)
            
            Text("Accessibility Access Required")
                .font(.headline)
            
            Text("GhostType needs permission to monitor keystrokes and mouse events for overlay and drawing features.")
                .multilineTextAlignment(.center)
                .font(.subheadline)
                .foregroundColor(.secondary)
            
            VStack(spacing: 12) {
                Button("Open System Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
                .buttonStyle(.borderedProminent)
                
                Button("Check Again") {
                    self.checkAccessibility()
                }
                
                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .foregroundColor(.red)
            }
        }
        .padding(30)
        .frame(width: 350)
        
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 350, height: 400),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false)
        window.center()
        window.title = "GhostType Permissions"
        window.contentView = NSHostingView(rootView: alertView)
        window.isReleasedWhenClosed = false
        window.level = .floating
        
        self.permissionWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        
        // Poll every 2 seconds
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.checkAccessibility()
        }
    }
    
    func setupApp() {
        if inputMonitor != nil { return } // Already setup
        
        keystrokeWindowController = KeystrokeWindowController(appState: appState)
        mouseWindowController = MouseWindowController(appState: appState)
        drawingWindowController = DrawingWindowController(appState: appState)
        inputMonitor = InputMonitor(appState: appState, mouseWindowController: mouseWindowController)
        
        setupMenu()
        inputMonitor.start()
        
        // Observe Drawing Mode to update menu checkmark
        appState.$isDrawingModeActive.sink { [weak self] isActive in
            DispatchQueue.main.async {
                self?.updateDrawingMenu(isActive)
            }
        }.store(in: &cancellables)
    }
    
    private var cancellables = Set<AnyCancellable>()
    private var drawingMenuItem: NSMenuItem?
    
    func updateDrawingMenu(_ isActive: Bool) {
        drawingMenuItem?.state = isActive ? .on : .off
    }
    
    func setupMenu() {
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        }
        
        guard let statusItem = statusItem else { return }
        
        if let btn = statusItem.button {
            if let image = NSImage(named: "AppIcon") {
                let size = NSSize(width: 18, height: 18)
                image.size = size
                image.isTemplate = false // AppIcon is likely color, don't use template
                btn.image = image
            } else if let image = NSImage(systemSymbolName: "paintbrush.fill", accessibilityDescription: "GhostType") {
                image.isTemplate = true
                btn.image = image
            } else {
                btn.title = "👻"
            }
        }
        
        let menu = NSMenu()
        
        // --- Settings & Master Toggle ---
        menu.addItem(NSMenuItem(title: "Settings...", action: #selector(showSettings), keyEquivalent: ","))
        
        let allToggleItem = NSMenuItem(title: "Pause All Modes", action: #selector(toggleAll), keyEquivalent: "/")
        allToggleItem.keyEquivalentModifierMask = [.command, .control]
        allToggleItem.target = self
        menu.addItem(allToggleItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // --- Grouped Settings ---
        let castingItem = NSMenuItem(title: "Enable Keystroke Casting", action: #selector(toggleKeyCasting), keyEquivalent: "k")
        castingItem.keyEquivalentModifierMask = [.command, .control]
        castingItem.state = appState.isKeyCastingEnabled ? .on : .off
        castingItem.target = self
        menu.addItem(castingItem)
        
        let highlightItem = NSMenuItem(title: "Enable Mouse Highlight", action: #selector(toggleMouseHighlight), keyEquivalent: "m")
        highlightItem.keyEquivalentModifierMask = [.command, .control]
        highlightItem.state = appState.showMouseHighlight ? .on : .off
        highlightItem.target = self
        menu.addItem(highlightItem)
        
        let drawingItem = NSMenuItem(title: "Enable Drawing Mode", action: #selector(toggleDrawingMode), keyEquivalent: "d")
        drawingItem.keyEquivalentModifierMask = [.command, .control]
        drawingItem.state = appState.isDrawingModeActive ? .on : .off
        drawingItem.target = self
        menu.addItem(drawingItem)
        self.drawingMenuItem = drawingItem
        
        menu.addItem(NSMenuItem.separator())
        
        let clearDrawingItem = NSMenuItem(title: "Clear All Drawings", action: #selector(clearDrawings), keyEquivalent: "x")
        clearDrawingItem.keyEquivalentModifierMask = [.control]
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
    
    @objc func toggleAll() {
        appState.toggleAllModes()
        setupMenu()
    }
    
    @objc func showSettings() {
        if settingsWindow == nil {
            let contentView = SettingsView(appState: appState)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 580),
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
    
    @objc func toggleMouseHighlight() {
        appState.showMouseHighlight.toggle()
        setupMenu()
    }
    
    @objc func toggleDrawingMode() {
        appState.isDrawingModeActive.toggle()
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
