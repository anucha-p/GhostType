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
    let updateChecker = UpdateChecker()
    var keystrokeWindowController: KeystrokeWindowController!
    var mouseWindowController: MouseWindowController!
    var drawingWindowController: DrawingWindowController!
    var spotlightWindowController: SpotlightWindowController!
    var inputMonitor: InputMonitor!
    var statusItem: NSStatusItem!
    
    // --- Settings Window ---
    var settingsWindowController: SettingsWindowController?
    
    var permissionTimer: Timer?
    var permissionWindow: NSWindow?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        checkAccessibility()
        updateChecker.start() // independent of Accessibility access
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
        
        spotlightWindowController = SpotlightWindowController(appState: appState)
        keystrokeWindowController = KeystrokeWindowController(appState: appState)
        mouseWindowController = MouseWindowController(appState: appState)
        drawingWindowController = DrawingWindowController(appState: appState)
        inputMonitor = InputMonitor(appState: appState, mouseWindowController: mouseWindowController)
        
        setupMenu()
        inputMonitor.start()
        
        // Keep the keystroke overlay in the chosen corner however the setting changes
        appState.$overlayCorner
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.keystrokeWindowController.updatePosition() }
            .store(in: &cancellables)
    }
    
    private var cancellables = Set<AnyCancellable>()
    
    // Menu items whose state is refreshed each time the menu opens
    private var pauseAllItem: NSMenuItem?
    private var castingItem: NSMenuItem?
    private var highlightItem: NSMenuItem?
    private var drawingItem: NSMenuItem?
    private var spotlightItem: NSMenuItem?
    private var rectOnceItem: NSMenuItem?
    private var arrowOnceItem: NSMenuItem?
    private var undoItem: NSMenuItem?
    private var clearItem: NSMenuItem?
    private var cornerItems: [NSMenuItem] = []
    private var colorItems: [NSMenuItem] = []
    private var dockItem: NSMenuItem?
    
    /// Builds the status bar menu once. Item states are updated in `menuNeedsUpdate`,
    /// so toggles made with global shortcuts or in Settings are always reflected.
    func setupMenu() {
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        }
        
        guard let statusItem = statusItem else { return }
        
        if let btn = statusItem.button {
            if let image = NSImage(named: "MenuBarIcon") {
                // Monochrome template: macOS tints it for light/dark menu bars and highlight
                image.size = NSSize(width: 18, height: 18)
                image.isTemplate = true
                btn.image = image
            } else if let image = NSImage(systemSymbolName: "paintbrush.fill", accessibilityDescription: "GhostType") {
                image.isTemplate = true
                btn.image = image
            } else {
                btn.title = "👻"
            }
        }
        
        let menu = NSMenu()
        menu.delegate = self
        
        func item(_ title: String, _ action: Selector?, key: String = "", mods: NSEvent.ModifierFlags = [.command]) -> NSMenuItem {
            let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
            it.keyEquivalentModifierMask = mods
            it.target = self
            return it
        }
        
        // --- Settings & Master Toggle ---
        menu.addItem(item("Settings...", #selector(showSettings), key: ","))
        menu.addItem(item("Check for Updates…", #selector(checkForUpdates)))
        
        let pauseAll = item("Pause All Modes", #selector(toggleAll), key: "/", mods: [.command, .control])
        menu.addItem(pauseAll)
        pauseAllItem = pauseAll
        
        menu.addItem(NSMenuItem.separator())
        
        // --- Modes ---
        let casting = item("Enable Keystroke Casting", #selector(toggleKeyCasting), key: "k", mods: [.command, .control])
        menu.addItem(casting)
        castingItem = casting
        
        let highlight = item("Enable Mouse Highlight", #selector(toggleMouseHighlight), key: "m", mods: [.command, .control])
        menu.addItem(highlight)
        highlightItem = highlight
        
        let spotlight = item("Spotlight", #selector(toggleSpotlight))
        menu.addItem(spotlight)
        spotlightItem = spotlight
        
        let drawing = item("Enable Drawing Mode", #selector(toggleDrawingMode), key: "p", mods: [.command, .control])
        menu.addItem(drawing)
        drawingItem = drawing
        
        menu.addItem(NSMenuItem.separator())
        
        let rectOnce = item("Draw One Rectangle", #selector(drawRectangleOnce))
        menu.addItem(rectOnce)
        rectOnceItem = rectOnce
        
        let arrowOnce = item("Draw One Arrow", #selector(drawArrowOnce))
        menu.addItem(arrowOnce)
        arrowOnceItem = arrowOnce
        
        let undo = item("Undo Last Drawing", #selector(undoDrawing), key: "z", mods: [.control])
        menu.addItem(undo)
        undoItem = undo
        
        let clear = item("Clear All Drawings", #selector(clearDrawings), key: "x", mods: [.control])
        menu.addItem(clear)
        clearItem = clear
        
        menu.addItem(NSMenuItem.separator())
        
        // --- Overlay corner ---
        let cornerTitle = NSMenuItem(title: "Overlay Position", action: nil, keyEquivalent: "")
        cornerTitle.isEnabled = false
        menu.addItem(cornerTitle)
        
        cornerItems = OverlayCorner.allCases.map { corner in
            let it = item("  " + corner.title, #selector(setCorner(_:)))
            it.tag = corner.rawValue
            menu.addItem(it)
            return it
        }
        menu.addItem(NSMenuItem.separator())
        
        // --- Font size ---
        let fontTitle = NSMenuItem(title: "Keystroke Font Size", action: nil, keyEquivalent: "")
        fontTitle.isEnabled = false
        menu.addItem(fontTitle)
        
        menu.addItem(item("  Increase Size", #selector(incFont), key: "+"))
        menu.addItem(item("  Decrease Size", #selector(decFont), key: "-"))
        menu.addItem(NSMenuItem.separator())
        
        // --- Highlight / drawing color ---
        let colorMenu = NSMenu()
        let colorItem = NSMenuItem(title: "Highlight Color", action: nil, keyEquivalent: "")
        colorItem.submenu = colorMenu
        
        colorItems = HighlightColorChoice.allCases.map { color in
            let it = item(color.title, #selector(setColor(_:)))
            it.tag = color.rawValue
            colorMenu.addItem(it)
            return it
        }
        menu.addItem(colorItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // --- Dock Icon ---
        let dock = item("Show in Dock", #selector(toggleDockIcon))
        menu.addItem(dock)
        dockItem = dock
        
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit GhostType", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        
        statusItem.menu = menu
        refreshMenuState()
    }
    
    func refreshMenuState() {
        let anyActive = appState.isAnyModeActive
        pauseAllItem?.title = anyActive ? "Pause All Modes" : "Resume All Modes"
        spotlightItem?.state = appState.isSpotlightActive ? .on : .off
        rectOnceItem?.state = appState.armedDrawingType == .rectangle ? .on : .off
        arrowOnceItem?.state = appState.armedDrawingType == .arrow ? .on : .off
        
        // Show the configured shortcuts next to the menu items
        applyShortcut(.pauseAll, to: pauseAllItem)
        applyShortcut(.toggleKeyCasting, to: castingItem)
        applyShortcut(.toggleMouseHighlight, to: highlightItem)
        applyShortcut(.toggleSpotlight, to: spotlightItem)
        applyShortcut(.toggleDrawingMode, to: drawingItem)
        applyShortcut(.drawRectangleOnce, to: rectOnceItem)
        applyShortcut(.drawArrowOnce, to: arrowOnceItem)
        applyShortcut(.undoDrawing, to: undoItem)
        applyShortcut(.clearDrawings, to: clearItem)
        castingItem?.state = appState.isKeyCastingEnabled ? .on : .off
        highlightItem?.state = appState.showMouseHighlight ? .on : .off
        drawingItem?.state = appState.isDrawingModeActive ? .on : .off
        for it in cornerItems { it.state = (it.tag == appState.overlayCorner) ? .on : .off }
        for it in colorItems { it.state = (it.tag == appState.highlightColorIndex) ? .on : .off }
        dockItem?.state = (NSApp.activationPolicy() == .regular) ? .on : .off
    }
    
    private func applyShortcut(_ action: ShortcutAction, to item: NSMenuItem?) {
        guard let item = item else { return }
        let shortcut = appState.shortcut(for: action)
        // Menu key equivalents take a single character; other keys (F5, arrows, …) are left off.
        if shortcut.isEnabled && shortcut.label.count == 1 {
            item.keyEquivalent = shortcut.label.lowercased()
            item.keyEquivalentModifierMask = shortcut.modifierFlags
        } else {
            item.keyEquivalent = ""
            item.keyEquivalentModifierMask = []
        }
    }
    
    @objc func toggleAll() {
        appState.toggleAllModes()
    }
    
    @objc func showSettings() {
        if settingsWindowController == nil {
            let controller = SettingsWindowController(appState: appState, updateChecker: updateChecker)
            // Stop recording a shortcut if Settings closes mid-recording
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: controller.window, queue: .main) { [weak self] _ in
                self?.appState.recordingShortcut = nil
            }
            settingsWindowController = controller
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.makeKeyAndOrderFront(nil)
    }
    
    @objc func checkForUpdates() {
        updateChecker.check(userInitiated: true)
    }
    
    @objc func toggleKeyCasting() {
        appState.isKeyCastingEnabled.toggle()
    }
    
    @objc func toggleMouseHighlight() {
        appState.showMouseHighlight.toggle()
    }
    
    @objc func toggleSpotlight() {
        appState.isSpotlightActive.toggle()
    }
    
    @objc func drawRectangleOnce() {
        appState.armDrawing(.rectangle)
    }
    
    @objc func drawArrowOnce() {
        appState.armDrawing(.arrow)
    }
    
    @objc func toggleDrawingMode() {
        appState.isDrawingModeActive.toggle()
    }
    
    @objc func undoDrawing() {
        appState.undoLastDrawing()
    }
    
    @objc func clearDrawings() {
        appState.clearDrawings()
    }
    
    @objc func toggleDockIcon() {
        if NSApp.activationPolicy() == .regular {
            NSApp.setActivationPolicy(.accessory)
        } else {
            NSApp.setActivationPolicy(.regular)
        }
    }
    
    @objc func incFont() {
        if appState.fontSize < 72 {
            appState.fontSize += 4
        }
    }
    
    @objc func decFont() {
        if appState.fontSize > 12 {
            appState.fontSize -= 4
        }
    }
    
    @objc func setCorner(_ sender: NSMenuItem) {
        appState.overlayCorner = sender.tag
    }
    
    @objc func setColor(_ sender: NSMenuItem) {
        appState.highlightColorIndex = sender.tag
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshMenuState()
    }
}
