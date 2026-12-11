import AppKit

/// A keyboard shortcut: a key code plus an exact set of modifiers (⌃⌥⇧⌘).
/// `label` is how the key is shown (captured when the shortcut is recorded).
struct KeyShortcut: Codable, Equatable {
    var keyCode: Int
    var modifiers: UInt
    var label: String

    static let relevantModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    /// A shortcut that never matches (the action has no shortcut).
    static let disabled = KeyShortcut(keyCode: -1, modifiers: [], label: "")

    init(keyCode: Int, modifiers: NSEvent.ModifierFlags, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(KeyShortcut.relevantModifiers).rawValue
        self.label = label
    }

    var isEnabled: Bool { keyCode >= 0 }

    var modifierFlags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    /// e.g. "⌃⌘K", or "—" when disabled.
    var display: String {
        guard isEnabled else { return "—" }
        let flags = modifierFlags
        var s = ""
        if flags.contains(.control) { s += "⌃" }
        if flags.contains(.option) { s += "⌥" }
        if flags.contains(.shift) { s += "⇧" }
        if flags.contains(.command) { s += "⌘" }
        return s + label
    }

    /// Same keys, ignoring the display label.
    func hasSameKeys(as other: KeyShortcut) -> Bool {
        isEnabled && other.isEnabled && keyCode == other.keyCode && modifiers == other.modifiers
    }

    func matches(keyCode: UInt16, modifiers pressed: NSEvent.ModifierFlags) -> Bool {
        isEnabled
            && Int(keyCode) == self.keyCode
            && pressed.intersection(KeyShortcut.relevantModifiers).rawValue == modifiers
    }

    // MARK: - Key labels

    private static let functionKeys: [Int: Int] = [
        122: 1, 120: 2, 99: 3, 118: 4, 96: 5, 97: 6, 98: 7, 100: 8, 101: 9, 109: 10,
        103: 11, 111: 12, 105: 13, 107: 14, 113: 15, 106: 16, 64: 17, 79: 18, 80: 19, 90: 20,
    ]

    static func isFunctionKey(_ keyCode: Int) -> Bool {
        functionKeys[keyCode] != nil
    }

    /// A readable name for a key, used when recording a shortcut.
    static func label(keyCode: Int, characters: String?) -> String {
        switch keyCode {
        case 36: return "↩"
        case 48: return "⇥"
        case 49: return "Space"
        case 51: return "⌫"
        case 53: return "⎋"
        case 117: return "⌦"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        case 115: return "↖"
        case 119: return "↘"
        case 116: return "⇞"
        case 121: return "⇟"
        default:
            if let n = functionKeys[keyCode] { return "F\(n)" }
            let chars = (characters ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return chars.isEmpty ? "#\(keyCode)" : chars.uppercased()
        }
    }
}

/// Every action that has a global, configurable shortcut.
enum ShortcutAction: String, CaseIterable, Identifiable {
    case toggleKeyCasting
    case toggleMouseHighlight
    case toggleSpotlight
    case toggleDrawingMode
    case pauseAll
    case drawRectangleOnce
    case drawArrowOnce
    case undoDrawing
    case clearDrawings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .toggleKeyCasting: return "Toggle Keystroke Display"
        case .toggleMouseHighlight: return "Toggle Mouse Highlight"
        case .toggleSpotlight: return "Toggle Spotlight"
        case .toggleDrawingMode: return "Toggle Drawing Mode"
        case .pauseAll: return "Pause / Resume All"
        case .drawRectangleOnce: return "Draw One Rectangle"
        case .drawArrowOnce: return "Draw One Arrow"
        case .undoDrawing: return "Undo Last Drawing"
        case .clearDrawings: return "Clear All Drawings"
        }
    }

    var defaultShortcut: KeyShortcut {
        let ctrlCmd: NSEvent.ModifierFlags = [.control, .command]
        switch self {
        case .toggleKeyCasting: return KeyShortcut(keyCode: 40, modifiers: ctrlCmd, label: "K")
        case .toggleMouseHighlight: return KeyShortcut(keyCode: 46, modifiers: ctrlCmd, label: "M")
        case .toggleSpotlight: return KeyShortcut(keyCode: 37, modifiers: ctrlCmd, label: "L")
        case .toggleDrawingMode: return KeyShortcut(keyCode: 35, modifiers: ctrlCmd, label: "P")
        case .pauseAll: return KeyShortcut(keyCode: 44, modifiers: ctrlCmd, label: "/")
        case .drawRectangleOnce: return KeyShortcut(keyCode: 15, modifiers: ctrlCmd, label: "R")
        case .drawArrowOnce: return KeyShortcut(keyCode: 0, modifiers: ctrlCmd, label: "A")
        case .undoDrawing: return KeyShortcut(keyCode: 6, modifiers: [.control], label: "Z")
        case .clearDrawings: return KeyShortcut(keyCode: 7, modifiers: [.control], label: "X")
        }
    }
}
