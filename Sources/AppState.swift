import Foundation
import SwiftUI
import Combine

struct KeyHistory: Identifiable, Equatable {
    let id = UUID()
    var keys: String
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
    
    // Global toggles: toggleShortcutModifiers + key. (⌃⌘D is avoided: it's macOS "Look Up".)
    @Published var toggleDrawingShortcutKey: Int = 35 // 'P' (pen)
    @Published var toggleKeycastingShortcutKey: Int = 40 // 'K'
    @Published var toggleMouseShortcutKey: Int = 46 // 'M'
    @Published var toggleAllShortcutKey: Int = 44 // '/'
    @Published var toggleShortcutModifiers: UInt = UInt(NSEvent.ModifierFlags([.command, .control]).rawValue)
    
    @Published var isDrawingModeActive: Bool = false {
        didSet {
            if !isDrawingModeActive {
                drawings.removeAll()
            }
        }
    }
    @Published var selectedDrawingType: DrawingType = .rectangle
    
    @Published var isMouseDown: Bool = false
    
    private var lastActiveStates: (casting: Bool, mouse: Bool, drawing: Bool)?
    
    func toggleAllModes() {
        if isKeyCastingEnabled || showMouseHighlight || isDrawingModeActive {
            // Save state and turn all off
            lastActiveStates = (isKeyCastingEnabled, showMouseHighlight, isDrawingModeActive)
            isKeyCastingEnabled = false
            showMouseHighlight = false
            isDrawingModeActive = false
        } else {
            // Restore state
            if let last = lastActiveStates {
                isKeyCastingEnabled = last.casting
                showMouseHighlight = last.mouse
                isDrawingModeActive = last.drawing
            } else {
                // Default: Enable main features
                isKeyCastingEnabled = true
                showMouseHighlight = true
            }
        }
    }
    
    private let keyDisplayDuration: TimeInterval = 2.5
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
    
    func addKeys(_ keys: String) {
        DispatchQueue.main.async {
            let history = KeyHistory(keys: keys)
            self.keyHistories.append(history)
            if self.keyHistories.count > 4 {
                let removed = self.keyHistories.removeFirst()
                self.removalWorkItems.removeValue(forKey: removed.id)?.cancel()
            }
            self.scheduleRemoval(for: history.id)
        }
    }
    
    func appendChar(_ char: String) {
        DispatchQueue.main.async {
            if var last = self.keyHistories.last {
                last.keys += char
                self.keyHistories[self.keyHistories.count - 1] = last
                self.scheduleRemoval(for: last.id)
            } else {
                self.addKeys(char)
            }
        }
    }
    
    func replaceLast(_ text: String) {
        DispatchQueue.main.async {
            if var last = self.keyHistories.last {
                last.keys = text
                self.keyHistories[self.keyHistories.count - 1] = last
                self.scheduleRemoval(for: last.id)
            } else {
                self.addKeys(text)
            }
        }
    }
}
