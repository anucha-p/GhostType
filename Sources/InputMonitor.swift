import AppKit
import Foundation
import CoreGraphics
import Carbon // IsSecureEventInputEnabled

func eventTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<InputMonitor>.fromOpaque(refcon).takeUnretainedValue()
    
    // macOS disables the tap if a callback is too slow or the user interrupts it.
    // Re-enable it, otherwise the app silently stops receiving events.
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        monitor.reenableTap()
        return Unmanaged.passUnretained(event)
    }
    
    if let nsEvent = NSEvent(cgEvent: event) {
        if monitor.handleEvent(nsEvent) {
            return nil // Suppress event
        }
    }
    
    return Unmanaged.passUnretained(event)
}

class InputMonitor {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    
    private let appState: AppState
    private let mouseWindowController: MouseWindowController
    private var currentModifiers: NSEvent.ModifierFlags = []
    
    private var lastStrokeTime = Date()
    private var isTypingWord = false
    private var lastFlagsString = ""
    /// True between the mouse-down that starts a drawing and its mouse-up.
    /// Those mouse events are swallowed so they don't click the app underneath.
    private var isDrawingGesture = false
    
    init(appState: AppState, mouseWindowController: MouseWindowController) {
        self.appState = appState
        self.mouseWindowController = mouseWindowController
    }
    
    func start() {
        let mask = (1 as UInt64) << CGEventType.keyDown.rawValue |
                   (1 as UInt64) << CGEventType.flagsChanged.rawValue |
                   (1 as UInt64) << CGEventType.leftMouseDown.rawValue |
                   (1 as UInt64) << CGEventType.leftMouseUp.rawValue |
                   (1 as UInt64) << CGEventType.rightMouseDown.rawValue |
                   (1 as UInt64) << CGEventType.rightMouseUp.rawValue |
                   (1 as UInt64) << CGEventType.otherMouseDown.rawValue |
                   (1 as UInt64) << CGEventType.otherMouseUp.rawValue |
                   (1 as UInt64) << CGEventType.mouseMoved.rawValue |
                   (1 as UInt64) << CGEventType.leftMouseDragged.rawValue |
                   (1 as UInt64) << CGEventType.rightMouseDragged.rawValue |
                   (1 as UInt64) << CGEventType.otherMouseDragged.rawValue
        
        eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: eventTapCallback,
            userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        )
        
        if let eventTap = eventTap {
            runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
            if let runLoopSource = runLoopSource {
                CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
        }
        
        mouseWindowController.updatePosition(to: NSEvent.mouseLocation)
    }
    
    func reenableTap() {
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: true)
        }
    }
    
    func stop() {
        if let eventTap = eventTap, let runLoopSource = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
    }
    
    @discardableResult
    func handleEvent(_ event: NSEvent) -> Bool {
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseUp, .rightMouseUp, .otherMouseUp, .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            return handleMouse(event)
        case .keyDown, .flagsChanged:
            return handleKey(event)
        default:
            return false
        }
    }
    
    /// Returns true when the event should be suppressed (it belongs to a drawing gesture).
    private func handleMouse(_ event: NSEvent) -> Bool {
        let mouseLoc = Self.screenLocation(of: event)
        mouseWindowController.updatePosition(to: mouseLoc)
        if appState.isSpotlightActive {
            appState.cursor.location = mouseLoc
        }
        
        let flags = event.modifierFlags.intersection([.deviceIndependentFlagsMask])
        let modMask: NSEvent.ModifierFlags = [.command, .control, .option, .shift]
        let modsRaw = flags.intersection(modMask).rawValue
        
        let isDrawingRectShortcut = modsRaw == UInt64(appState.rectShortcutModifiers)
        let isDrawingArrowShortcut = modsRaw == UInt64(appState.arrowShortcutModifiers)
        
        let isDrawingMode = appState.isDrawingModeActive
        let isHoldingCtrl = flags.contains(.control)

        switch event.type {
        case .leftMouseDown:
            appState.isMouseDown = true
            isTypingWord = false
            // Clicking anywhere ends shortcut recording (clicking another shortcut button starts a new one).
            if appState.recordingShortcut != nil {
                appState.recordingShortcut = nil
            }
            
            let color = (HighlightColorChoice(rawValue: appState.highlightColorIndex) ?? .yellow).color
            if let armedType = appState.armedDrawingType {
                // "Draw once" shortcut: this drag draws one shape, no modifiers needed
                appState.currentDrawing = AppState.Drawing(
                    type: armedType,
                    startPoint: mouseLoc,
                    endPoint: mouseLoc,
                    color: color
                )
                isDrawingGesture = true
                return true
            } else if isDrawingMode && isHoldingCtrl {
                appState.currentDrawing = AppState.Drawing(
                    type: appState.selectedDrawingType,
                    startPoint: mouseLoc,
                    endPoint: mouseLoc,
                    color: color
                )
                isDrawingGesture = true
                return true
            } else if isDrawingRectShortcut || isDrawingArrowShortcut {
                appState.currentDrawing = AppState.Drawing(
                    type: isDrawingRectShortcut ? .rectangle : .arrow,
                    startPoint: mouseLoc,
                    endPoint: mouseLoc,
                    color: color
                )
                isDrawingGesture = true
                return true
            } else {
                if appState.isKeyCastingEnabled && appState.showClicksInOverlay {
                    appState.addKeys("🖱 Left Click", collapsible: true)
                }
                showRipple(at: mouseLoc, isRight: false, clickCount: event.clickCount)
            }
        case .leftMouseDragged:
            if isDrawingGesture {
                if var current = appState.currentDrawing {
                    current.endPoint = mouseLoc
                    appState.currentDrawing = current
                }
                return true
            }
        case .leftMouseUp:
            appState.isMouseDown = false
            if isDrawingGesture {
                isDrawingGesture = false
                appState.armedDrawingType = nil // a "draw once" shortcut is used up
                if var current = appState.currentDrawing {
                    current.endPoint = mouseLoc
                    // Ignore clicks without a real drag (they'd leave an invisible shape)
                    if hypot(current.endPoint.x - current.startPoint.x,
                             current.endPoint.y - current.startPoint.y) >= 4 {
                        appState.drawings.append(current)
                    }
                }
                appState.currentDrawing = nil
                return true
            }
        case .rightMouseDown:
            if appState.isKeyCastingEnabled && appState.showClicksInOverlay {
                appState.addKeys("🖱 Right Click", collapsible: true)
            }
            showRipple(at: mouseLoc, isRight: true, clickCount: event.clickCount)
            isTypingWord = false
        default:
            break
        }
        return false
    }
    
    /// The event's position in Cocoa screen coordinates (bottom-left origin).
    /// `NSEvent.mouseLocation` can't be used here: while a drawing gesture swallows the
    /// mouse-down, it stays frozen at the press point for the whole drag.
    private static func screenLocation(of event: NSEvent) -> CGPoint {
        guard let cgPoint = event.cgEvent?.location,
              let primary = NSScreen.screens.first else {
            return NSEvent.mouseLocation
        }
        // CG coordinates are top-left based, relative to the primary display.
        return CGPoint(x: cgPoint.x, y: primary.frame.maxY - cgPoint.y)
    }
    
    private func showRipple(at point: CGPoint, isRight: Bool, clickCount: Int) {
        guard appState.showMouseHighlight && appState.showClickRipples else { return }
        let choice = HighlightColorChoice(rawValue: appState.highlightColorIndex) ?? .yellow
        appState.addRipple(at: point,
                           color: isRight ? choice.contrastColor : choice.color,
                           isDouble: clickCount >= 2)
    }
    
    /// Runs a global shortcut. Returns false to let the key through to the frontmost app.
    private func perform(_ action: ShortcutAction) -> Bool {
        let drawingsRelevant = appState.isDrawingModeActive || !appState.drawings.isEmpty
        switch action {
        case .toggleKeyCasting:
            appState.isKeyCastingEnabled.toggle()
        case .toggleMouseHighlight:
            appState.showMouseHighlight.toggle()
        case .toggleSpotlight:
            appState.isSpotlightActive.toggle()
        case .toggleDrawingMode:
            appState.isDrawingModeActive.toggle()
        case .pauseAll:
            appState.toggleAllModes()
        case .drawRectangleOnce:
            appState.armDrawing(.rectangle)
        case .drawArrowOnce:
            appState.armDrawing(.arrow)
        case .undoDrawing:
            // Only taken while drawing mode is on or drawings are visible, so e.g. ⌃Z still
            // reaches the terminal otherwise.
            guard drawingsRelevant else { return false }
            appState.undoLastDrawing()
        case .clearDrawings:
            guard drawingsRelevant else { return false }
            appState.clearDrawings()
        }
        return true
    }
    
    /// Handles a key press while Settings is recording a shortcut.
    /// Esc cancels, ⌫/⌦ removes the shortcut; other keys need ⌃, ⌥ or ⌘ (F-keys may be bare).
    private func recordShortcut(_ event: NSEvent, modifiers: NSEvent.ModifierFlags, for action: ShortcutAction) {
        let keyCode = Int(event.keyCode)
        
        if modifiers.isEmpty && keyCode == 53 { // Esc
            appState.recordingShortcut = nil
            return
        }
        if modifiers.isEmpty && (keyCode == 51 || keyCode == 117) { // ⌫ / ⌦
            appState.setShortcut(.disabled, for: action)
            appState.recordingShortcut = nil
            return
        }
        
        let hasStrongModifier = !modifiers.intersection([.control, .option, .command]).isEmpty
        guard hasStrongModifier || KeyShortcut.isFunctionKey(keyCode) else {
            NSSound.beep() // a bare key would hijack normal typing; keep waiting
            return
        }
        
        let label = KeyShortcut.label(keyCode: keyCode, characters: event.charactersIgnoringModifiers)
        appState.setShortcut(KeyShortcut(keyCode: keyCode, modifiers: modifiers, label: label), for: action)
        appState.recordingShortcut = nil
    }
    
    private func getModifierString(flags: NSEvent.ModifierFlags) -> String {
        var parts: [String] = []
        if flags.contains(.control) { parts.append("⌃ Control") }
        if flags.contains(.option) { parts.append("⌥ Option") }
        if flags.contains(.shift) { parts.append("⇧ Shift") }
        if flags.contains(.command) { parts.append("⌘ Command") }
        if flags.contains(.capsLock) { parts.append("⇪ Caps Lock") }
        if flags.contains(.function) { parts.append("fn") }
        return parts.joined(separator: " + ")
    }
    
    private func getModifierStringShort(flags: NSEvent.ModifierFlags) -> String {
        var parts: [String] = []
        if flags.contains(.control) { parts.append("⌃") }
        if flags.contains(.option) { parts.append("⌥") }
        if flags.contains(.shift) { parts.append("⇧") }
        if flags.contains(.command) { parts.append("⌘") }
        return parts.joined(separator: "")
    }
    
    @discardableResult
    private func handleKey(_ event: NSEvent) -> Bool {
        if event.type == .flagsChanged {
            let newFlags = event.modifierFlags.intersection([.deviceIndependentFlagsMask])
            let oldMods = currentModifiers.intersection([.control, .option, .shift, .command, .capsLock, .function])
            let newMods = newFlags.intersection([.control, .option, .shift, .command, .capsLock, .function])
            currentModifiers = newFlags
            
            if !appState.isKeyCastingEnabled { return false }
            // In "shortcuts only" mode, modifiers alone (e.g. ⇧ for capitals) aren't shown
            if appState.showsShortcutsOnly { return false }
            
            if newMods.rawValue > oldMods.rawValue {
                let modStr = getModifierString(flags: newMods)
                if !modStr.isEmpty {
                    if lastFlagsString != "" && appState.keyHistories.last?.keys == lastFlagsString {
                        appState.replaceLast(modStr)
                    } else {
                        appState.addKeys(modStr)
                    }
                    lastFlagsString = modStr
                    isTypingWord = false
                }
            } else if newMods.rawValue == 0 {
                lastFlagsString = ""
            }
            return false
        }
        
        guard event.type == .keyDown else { return false }
        
        let pressedMods = event.modifierFlags.intersection(KeyShortcut.relevantModifiers)
        
        // --- Recording a new shortcut in Settings: capture this key press ---
        if let action = appState.recordingShortcut {
            recordShortcut(event, modifiers: pressedMods, for: action)
            return true
        }
        
        // --- Global shortcuts (configurable; exact modifier match) ---
        for action in ShortcutAction.allCases {
            if appState.shortcut(for: action).matches(keyCode: event.keyCode, modifiers: pressedMods) {
                if perform(action) {
                    return true
                }
            }
        }
        
        // --- Esc cancels a pending "draw once" ---
        if appState.armedDrawingType != nil && pressedMods.isEmpty && event.keyCode == 53 {
            appState.armedDrawingType = nil
            return true
        }
        
        // --- Modal shortcuts when drawing mode is active ---
        // Only bare keys, so ⌘1, ⌘⌥Esc (Force Quit) etc. still reach the system/apps.
        if appState.isDrawingModeActive && pressedMods.isEmpty {
            if event.keyCode == 53 { // Esc
                appState.isDrawingModeActive = false
                return true
            }
            if event.keyCode == 18 { // '1'
                appState.selectedDrawingType = .rectangle
                return true
            }
            if event.keyCode == 19 { // '2'
                appState.selectedDrawingType = .arrow
                return true
            }
        }

        if !appState.isKeyCastingEnabled { return false }
        
        // Never display keys typed into password fields or other secure input.
        if IsSecureEventInputEnabled() {
            isTypingWord = false
            return false
        }
        
        let hasCmd = currentModifiers.contains(.command)
        let hasCtrl = currentModifiers.contains(.control)
        let hasOpt = currentModifiers.contains(.option)
        let hasModifiers = hasCmd || hasCtrl || hasOpt || (currentModifiers.contains(.shift) && (hasCmd || hasCtrl || hasOpt))
        
        // "Shortcuts only" mode: show only combinations with ⌘, ⌃ or ⌥
        if appState.showsShortcutsOnly && !hasModifiers {
            isTypingWord = false
            return false
        }
        
        var charStr = ""
        var isNamedKey = true // Return, arrows, etc.: never merged into a typed word
        
        switch event.keyCode {
        case 36: charStr = "⏎ Return"
        case 48: charStr = "⇥ Tab"
        case 49: charStr = "␣ Space"
        case 51: charStr = "⌫ Backspace"
        case 53: charStr = "⎋ Esc"
        case 123: charStr = "←"
        case 124: charStr = "→"
        case 125: charStr = "↓"
        case 126: charStr = "↑"
        case 115: charStr = "↖ Home"
        case 119: charStr = "↘ End"
        case 116: charStr = "⇞ Page Up"
        case 121: charStr = "⇟ Page Down"
        default:
            isNamedKey = false
            if let chars = event.charactersIgnoringModifiers {
                charStr = hasModifiers ? chars.uppercased() : chars
                
                if charStr.count == 1 {
                    let scalar = charStr.unicodeScalars.first!.value
                    if scalar >= 0xF704 && scalar <= 0xF72F {
                        let fNum = scalar - 0xF704 + 1
                        charStr = "F\(fNum)"
                        isNamedKey = true
                    }
                }
            }
        }
        
        lastFlagsString = "" // Reset modifier tracking
        
        if hasModifiers {
            let mods = getModifierStringShort(flags: currentModifiers)
            let combo = mods + (charStr.isEmpty ? "" : " " + charStr)
            if !combo.isEmpty {
                if let last = appState.keyHistories.last?.keys, last == getModifierString(flags: currentModifiers) {
                    appState.replaceLast(combo, collapsible: true)
                } else {
                    appState.addKeys(combo, collapsible: true)
                }
            }
            isTypingWord = false
        } else {
            let now = Date()
            let isTypedChar = !isNamedKey && charStr.count == 1
            if isTypedChar && isTypingWord && now.timeIntervalSince(lastStrokeTime) < 1.0 {
                appState.appendChar(charStr)
            } else if !charStr.isEmpty {
                // Named keys (⏎, ←, F5, …) collapse into "×N" when repeated
                appState.addKeys(charStr, collapsible: !isTypedChar)
                isTypingWord = isTypedChar
            }
            lastStrokeTime = now
        }
        
        return false
    }
}
