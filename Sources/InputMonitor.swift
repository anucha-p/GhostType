import AppKit
import Foundation
import CoreGraphics

func eventTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<InputMonitor>.fromOpaque(refcon).takeUnretainedValue()
    
    if let nsEvent = NSEvent(cgEvent: event) {
        monitor.handleEvent(nsEvent)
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
            options: .listenOnly,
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
    
    func stop() {
        if let eventTap = eventTap, let runLoopSource = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
    }
    
    func handleEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseUp, .rightMouseUp, .otherMouseUp, .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            handleMouse(event)
        case .keyDown, .flagsChanged:
            handleKey(event)
        default:
            break
        }
    }
    
    private func handleMouse(_ event: NSEvent) {
        let mouseLoc = NSEvent.mouseLocation
        mouseWindowController.updatePosition(to: mouseLoc)
        
        let flags = event.modifierFlags.intersection([.deviceIndependentFlagsMask])
        let modMask: NSEvent.ModifierFlags = [.command, .control, .option, .shift]
        let currentMods = flags.intersection(modMask).rawValue
        
        let isDrawingRect = currentMods == UInt64(appState.rectShortcutModifiers)
        let isDrawingArrow = currentMods == UInt64(appState.arrowShortcutModifiers)
        
        switch event.type {
        case .leftMouseDown:
            appState.isMouseDown = true
            if isDrawingRect || isDrawingArrow {
                appState.currentDrawing = AppState.Drawing(
                    type: isDrawingRect ? .rectangle : .arrow,
                    startPoint: mouseLoc,
                    endPoint: mouseLoc,
                    color: (HighlightColorChoice(rawValue: appState.highlightColorIndex) ?? .yellow).color
                )
            } else {
                if appState.isKeyCastingEnabled {
                    appState.addKeys("🖱 Left Click")
                }
            }
            isTypingWord = false
        case .leftMouseDragged:
            if var current = appState.currentDrawing {
                current.endPoint = mouseLoc
                appState.currentDrawing = current
            }
        case .leftMouseUp:
            appState.isMouseDown = false
            if let current = appState.currentDrawing {
                appState.drawings.append(current)
                appState.currentDrawing = nil
            }
        case .rightMouseDown:
            if appState.isKeyCastingEnabled {
                appState.addKeys("🖱 Right Click")
            }
            isTypingWord = false
        default:
            break
        }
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
    
    private func handleKey(_ event: NSEvent) {
        if event.type == .flagsChanged {
            let newFlags = event.modifierFlags.intersection([.deviceIndependentFlagsMask])
            let oldMods = currentModifiers.intersection([.control, .option, .shift, .command, .capsLock, .function])
            let newMods = newFlags.intersection([.control, .option, .shift, .command, .capsLock, .function])
            currentModifiers = newFlags
            
            if !appState.isKeyCastingEnabled { return }
            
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
            return
        }
        
        guard event.type == .keyDown else { return }
        
        // --- Special Case: Clear Drawings (Cmd + Shift + X) ---
        if event.modifierFlags.contains([.command, .shift]) && event.keyCode == 7 { // 7 is 'X'
            appState.drawings.removeAll()
            return
        }
        
        if !appState.isKeyCastingEnabled { return }
        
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
    }
}
