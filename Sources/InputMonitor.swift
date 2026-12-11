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
        let mouseLoc = NSEvent.mouseLocation
        mouseWindowController.updatePosition(to: mouseLoc)
        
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
            
            let color = (HighlightColorChoice(rawValue: appState.highlightColorIndex) ?? .yellow).color
            if isDrawingMode && isHoldingCtrl {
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
                if appState.isKeyCastingEnabled {
                    appState.addKeys("🖱 Left Click")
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
            if appState.isKeyCastingEnabled {
                appState.addKeys("🖱 Right Click")
            }
            showRipple(at: mouseLoc, isRight: true, clickCount: event.clickCount)
            isTypingWord = false
        default:
            break
        }
        return false
    }
    
    private func showRipple(at point: CGPoint, isRight: Bool, clickCount: Int) {
        guard appState.showMouseHighlight && appState.showClickRipples else { return }
        let choice = HighlightColorChoice(rawValue: appState.highlightColorIndex) ?? .yellow
        appState.addRipple(at: point,
                           color: isRight ? choice.contrastColor : choice.color,
                           isDouble: clickCount >= 2)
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
        
        // --- Global toggles (default ⌃⌘ + P / K / M / /) ---
        // Require an exact modifier match so e.g. ⌃⌘⇧K is left to other apps.
        let pressedMods = event.modifierFlags.intersection([.command, .control, .option, .shift])
        
        if pressedMods.rawValue == UInt(appState.toggleShortcutModifiers) {
            if event.keyCode == appState.toggleDrawingShortcutKey {
                appState.isDrawingModeActive.toggle()
                return true
            }
            if event.keyCode == appState.toggleKeycastingShortcutKey {
                appState.isKeyCastingEnabled.toggle()
                return true
            }
            if event.keyCode == appState.toggleMouseShortcutKey {
                appState.showMouseHighlight.toggle()
                return true
            }
            if event.keyCode == appState.toggleAllShortcutKey {
                appState.toggleAllModes()
                return true
            }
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

        // --- Special Case: Clear Drawings (Control + X) ---
        // Only intercept while drawing mode is on or drawings are on screen, so ⌃X
        // keeps working in other apps (terminal, nano, emacs, ...).
        if pressedMods == .control && event.keyCode == 7 // 7 is 'X'
            && (appState.isDrawingModeActive || !appState.drawings.isEmpty) {
            appState.drawings.removeAll()
            appState.currentDrawing = nil
            return true
        }
        
        // --- Undo Last Drawing (Control + Z), same rule as ⌃X ---
        if pressedMods == .control && event.keyCode == 6 // 6 is 'Z'
            && (appState.isDrawingModeActive || !appState.drawings.isEmpty) {
            appState.undoLastDrawing()
            return true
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
        
        var charStr = ""
        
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
            if let chars = event.charactersIgnoringModifiers {
                charStr = hasModifiers ? chars.uppercased() : chars
                
                if charStr.count == 1 {
                    let scalar = charStr.unicodeScalars.first!.value
                    if scalar >= 0xF704 && scalar <= 0xF72F {
                        let fNum = scalar - 0xF704 + 1
                        charStr = "F\(fNum)"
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
                    appState.replaceLast(combo)
                } else {
                    appState.addKeys(combo)
                }
            }
            isTypingWord = false
        } else {
            let now = Date()
            if charStr.count == 1 && isTypingWord && now.timeIntervalSince(lastStrokeTime) < 1.0 && charStr != "␣ Space" {
                appState.appendChar(charStr)
            } else {
                appState.addKeys(charStr)
                isTypingWord = (charStr.count == 1)
            }
            lastStrokeTime = now
        }
        
        return false
    }
}
