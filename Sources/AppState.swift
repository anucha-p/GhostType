import Foundation
import SwiftUI
import Combine

struct KeyHistory: Identifiable, Equatable {
    let id = UUID()
    var keys: String
    /// How many times this exact entry was repeated in a row (shown as "×N").
    var count: Int = 1
    /// Whether a repeat of the same keys collapses into this entry (shortcuts, named keys, clicks;
    /// not plain typing, which is grouped into words instead).
    var collapsible: Bool = false
    
    var displayText: String {
        count > 1 ? "\(keys) ×\(count)" : keys
    }
}

enum KeystrokeFilter: Int, CaseIterable {
    case all, shortcutsOnly
    
    var title: String {
        switch self {
        case .all: return "All Keys"
        case .shortcutsOnly: return "Shortcuts Only"
        }
    }
}

enum OverlayCorner: Int, CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight
    
    var title: String {
        switch self {
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        }
    }
    
    var opposite: OverlayCorner {
        switch self {
        case .topLeft: return .bottomRight
        case .topRight: return .bottomLeft
        case .bottomLeft: return .topRight
        case .bottomRight: return .topLeft
        }
    }
}

enum HighlightColorChoice: Int, CaseIterable {
    case yellow, red, blue, green, purple
    
    var color: Color {
        switch self {
        case .yellow: return .yellow
        case .red: return .red
        case .blue: return .blue
        case .green: return .green
        case .purple: return .purple
        }
    }
    
    /// Contrasting color, used for right-click ripples.
    var contrastColor: Color {
        switch self {
        case .yellow: return .purple
        case .red: return .blue
        case .blue: return .orange
        case .green: return .pink
        case .purple: return .yellow
        }
    }
    
    var title: String {
        switch self {
        case .yellow: return "Yellow"
        case .red: return "Red"
        case .blue: return "Blue"
        case .green: return "Green"
        case .purple: return "Purple"
        }
    }
}

class AppState: ObservableObject {
    @Published var keyHistories: [KeyHistory] = []
    
    @Published var overlayCorner: Int = UserDefaults.standard.integer(forKey: "overlayCorner") {
        didSet { UserDefaults.standard.set(overlayCorner, forKey: "overlayCorner") }
    }
    
    @Published var showMouseHighlight: Bool = UserDefaults.standard.object(forKey: "showMouseHighlight") == nil ? true : UserDefaults.standard.bool(forKey: "showMouseHighlight") {
        didSet { UserDefaults.standard.set(showMouseHighlight, forKey: "showMouseHighlight") }
    }
    
    @Published var fontSize: CGFloat = UserDefaults.standard.object(forKey: "fontSize") == nil ? 36.0 : CGFloat(UserDefaults.standard.float(forKey: "fontSize")) {
        didSet { UserDefaults.standard.set(Float(fontSize), forKey: "fontSize") }
    }
    
    @Published var highlightColorIndex: Int = UserDefaults.standard.integer(forKey: "highlightColorIndex") {
        didSet { UserDefaults.standard.set(highlightColorIndex, forKey: "highlightColorIndex") }
    }
    
    /// Show the keystroke overlay on the display under the cursor (otherwise the main display).
    @Published var overlayFollowsCursor: Bool = UserDefaults.standard.object(forKey: "overlayFollowsCursor") == nil ? true : UserDefaults.standard.bool(forKey: "overlayFollowsCursor") {
        didSet { UserDefaults.standard.set(overlayFollowsCursor, forKey: "overlayFollowsCursor") }
    }
    
    /// Show an expanding ring where you click (only while the mouse highlight is on).
    @Published var showClickRipples: Bool = UserDefaults.standard.object(forKey: "showClickRipples") == nil ? true : UserDefaults.standard.bool(forKey: "showClickRipples") {
        didSet { UserDefaults.standard.set(showClickRipples, forKey: "showClickRipples") }
    }
    
    // --- Keystroke display options ---
    @Published var keystrokeFilter: Int = UserDefaults.standard.integer(forKey: "keystrokeFilter") {
        didSet { UserDefaults.standard.set(keystrokeFilter, forKey: "keystrokeFilter") }
    }
    
    var showsShortcutsOnly: Bool { keystrokeFilter == KeystrokeFilter.shortcutsOnly.rawValue }
    
    /// Seconds a key entry stays on screen after its last update.
    @Published var keyDisplayDuration: Double = UserDefaults.standard.object(forKey: "keyDisplayDuration") == nil ? 2.5 : UserDefaults.standard.double(forKey: "keyDisplayDuration") {
        didSet { UserDefaults.standard.set(keyDisplayDuration, forKey: "keyDisplayDuration") }
    }
    
    /// Maximum number of key entries on screen at once.
    @Published var maxKeyLines: Int = UserDefaults.standard.object(forKey: "maxKeyLines") == nil ? 4 : UserDefaults.standard.integer(forKey: "maxKeyLines") {
        didSet { UserDefaults.standard.set(maxKeyLines, forKey: "maxKeyLines") }
    }
    
    /// Show "🖱 Left Click" / "🖱 Right Click" entries in the keystroke overlay.
    @Published var showClicksInOverlay: Bool = UserDefaults.standard.object(forKey: "showClicksInOverlay") == nil ? true : UserDefaults.standard.bool(forKey: "showClicksInOverlay") {
        didSet { UserDefaults.standard.set(showClicksInOverlay, forKey: "showClicksInOverlay") }
    }
    
    // --- Spotlight ---
    /// Cursor position for the spotlight (only updated while the spotlight is on).
    let cursor = CursorModel()
    
    @Published var isSpotlightActive: Bool = false {
        didSet {
            if isSpotlightActive {
                cursor.location = NSEvent.mouseLocation
            }
        }
    }
    
    /// Opacity of the dimmed area (0...1).
    @Published var spotlightDim: Double = UserDefaults.standard.object(forKey: "spotlightDim") == nil ? 0.6 : UserDefaults.standard.double(forKey: "spotlightDim") {
        didSet { UserDefaults.standard.set(spotlightDim, forKey: "spotlightDim") }
    }
    
    /// Radius of the clear circle around the cursor, in points.
    @Published var spotlightRadius: Double = UserDefaults.standard.object(forKey: "spotlightRadius") == nil ? 160 : UserDefaults.standard.double(forKey: "spotlightRadius") {
        didSet { UserDefaults.standard.set(spotlightRadius, forKey: "spotlightRadius") }
    }
    
    @Published var isKeyCastingEnabled: Bool = UserDefaults.standard.object(forKey: "isKeyCastingEnabled") == nil ? true : UserDefaults.standard.bool(forKey: "isKeyCastingEnabled") {
        didSet { UserDefaults.standard.set(isKeyCastingEnabled, forKey: "isKeyCastingEnabled") }
    }
    
    // --- Drawing State ---
    enum DrawingType: String, Codable {
        case rectangle
        case arrow
    }

    struct Drawing: Identifiable, Equatable {
        let id = UUID()
        var type: DrawingType
        var startPoint: CGPoint
        var endPoint: CGPoint
        var color: Color
    }
    
    @Published var drawings: [Drawing] = []
    @Published var currentDrawing: Drawing?
    
    /// Set by a "draw once" shortcut: the next drag draws this shape, then it resets to nil.
    @Published var armedDrawingType: DrawingType?
    
    func armDrawing(_ type: DrawingType) {
        armedDrawingType = (armedDrawingType == type) ? nil : type
    }
    
    func clearDrawings() {
        drawings.removeAll()
        currentDrawing = nil
    }
    
    func undoLastDrawing() {
        if !drawings.isEmpty {
            drawings.removeLast()
        }
    }
    
    // --- Click Ripples ---
    struct ClickRipple: Identifiable, Equatable {
        let id = UUID()
        let point: CGPoint   // screen coordinates (bottom-left origin)
        let color: Color
        let isDouble: Bool
    }
    
    static let rippleDuration: TimeInterval = 0.5
    @Published var clickRipples: [ClickRipple] = []
    
    func addRipple(at point: CGPoint, color: Color, isDouble: Bool) {
        DispatchQueue.main.async {
            let ripple = ClickRipple(point: point, color: color, isDouble: isDouble)
            self.clickRipples.append(ripple)
            if self.clickRipples.count > 10 {
                self.clickRipples.removeFirst()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + AppState.rippleDuration + 0.1) {
                self.clickRipples.removeAll { $0.id == ripple.id }
            }
        }
    }
    
    // --- Shortcut Settings ---
    // Drawing shortcuts are modifier + drag (no key): hold the modifiers and drag with the mouse.
    @Published var rectShortcutModifiers: UInt = UserDefaults.standard.object(forKey: "rectShortcutModifiers") == nil ? UInt(NSEvent.ModifierFlags([.command, .control]).rawValue) : UInt(UserDefaults.standard.integer(forKey: "rectShortcutModifiers")) {
        didSet { UserDefaults.standard.set(Int(rectShortcutModifiers), forKey: "rectShortcutModifiers") }
    }
    
    @Published var arrowShortcutModifiers: UInt = UserDefaults.standard.object(forKey: "arrowShortcutModifiers") == nil ? UInt(NSEvent.ModifierFlags([.command, .control, .option]).rawValue) : UInt(UserDefaults.standard.integer(forKey: "arrowShortcutModifiers")) {
        didSet { UserDefaults.standard.set(Int(arrowShortcutModifiers), forKey: "arrowShortcutModifiers") }
    }
    
    // Global shortcuts (see Shortcuts.swift). Only customized ones are stored; the rest use defaults.
    @Published private(set) var customShortcuts: [String: KeyShortcut] = AppState.loadShortcuts() {
        didSet {
            if let data = try? JSONEncoder().encode(customShortcuts) {
                UserDefaults.standard.set(data, forKey: "shortcuts")
            }
        }
    }
    
    /// The action whose shortcut is being recorded in Settings (the next key press is captured).
    @Published var recordingShortcut: ShortcutAction?
    
    private static func loadShortcuts() -> [String: KeyShortcut] {
        guard let data = UserDefaults.standard.data(forKey: "shortcuts"),
              let saved = try? JSONDecoder().decode([String: KeyShortcut].self, from: data) else {
            return [:]
        }
        return saved
    }
    
    func shortcut(for action: ShortcutAction) -> KeyShortcut {
        customShortcuts[action.rawValue] ?? action.defaultShortcut
    }
    
    /// Assigns a shortcut. Any other action using the same keys loses its shortcut.
    func setShortcut(_ shortcut: KeyShortcut, for action: ShortcutAction) {
        var updated = customShortcuts
        if shortcut.isEnabled {
            for other in ShortcutAction.allCases where other != action {
                if self.shortcut(for: other).hasSameKeys(as: shortcut) {
                    updated[other.rawValue] = KeyShortcut.disabled
                }
            }
        }
        updated[action.rawValue] = shortcut
        customShortcuts = updated
    }
    
    func resetShortcuts() {
        customShortcuts = [:]
    }
    
    @Published var isDrawingModeActive: Bool = false {
        didSet {
            if !isDrawingModeActive {
                drawings.removeAll()
            }
        }
    }
    @Published var selectedDrawingType: DrawingType = .rectangle
    
    @Published var isMouseDown: Bool = false
    
    private var lastActiveStates: (casting: Bool, mouse: Bool, drawing: Bool, spotlight: Bool)?
    
    var isAnyModeActive: Bool {
        isKeyCastingEnabled || showMouseHighlight || isDrawingModeActive || isSpotlightActive
    }
    
    func toggleAllModes() {
        if isAnyModeActive {
            // Save state and turn all off
            lastActiveStates = (isKeyCastingEnabled, showMouseHighlight, isDrawingModeActive, isSpotlightActive)
            isKeyCastingEnabled = false
            showMouseHighlight = false
            isDrawingModeActive = false
            isSpotlightActive = false
            armedDrawingType = nil
        } else {
            // Restore state
            if let last = lastActiveStates {
                isKeyCastingEnabled = last.casting
                showMouseHighlight = last.mouse
                isDrawingModeActive = last.drawing
                isSpotlightActive = last.spotlight
            } else {
                // Default: Enable main features
                isKeyCastingEnabled = true
                showMouseHighlight = true
            }
        }
    }
    
    private var removalWorkItems: [UUID: DispatchWorkItem] = [:]
    
    /// (Re)starts the expiry timer for an entry. Called on creation and on every
    /// update, so a word being typed stays visible until typing pauses.
    private func scheduleRemoval(for id: UUID) {
        removalWorkItems[id]?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.removalWorkItems[id] = nil
            self.keyHistories.removeAll { $0.id == id }
        }
        removalWorkItems[id] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + keyDisplayDuration, execute: item)
    }
    
    /// Adds an entry. With `collapsible`, repeating the last entry's keys bumps its "×N" count instead.
    func addKeys(_ keys: String, collapsible: Bool = false) {
        DispatchQueue.main.async {
            if collapsible, var last = self.keyHistories.last, last.collapsible, last.keys == keys {
                last.count += 1
                self.keyHistories[self.keyHistories.count - 1] = last
                self.scheduleRemoval(for: last.id)
                return
            }
            
            let history = KeyHistory(keys: keys, collapsible: collapsible)
            self.keyHistories.append(history)
            while self.keyHistories.count > max(1, self.maxKeyLines) {
                let removed = self.keyHistories.removeFirst()
                self.removalWorkItems.removeValue(forKey: removed.id)?.cancel()
            }
            self.scheduleRemoval(for: history.id)
        }
    }
    
    func appendChar(_ char: String) {
        DispatchQueue.main.async {
            if var last = self.keyHistories.last, !last.collapsible {
                last.keys += char
                self.keyHistories[self.keyHistories.count - 1] = last
                self.scheduleRemoval(for: last.id)
            } else {
                self.addKeys(char)
            }
        }
    }
    
    func replaceLast(_ text: String, collapsible: Bool = false) {
        DispatchQueue.main.async {
            if var last = self.keyHistories.last {
                last.keys = text
                last.count = 1
                last.collapsible = collapsible
                self.keyHistories[self.keyHistories.count - 1] = last
                self.scheduleRemoval(for: last.id)
            } else {
                self.addKeys(text, collapsible: collapsible)
            }
        }
    }
}
