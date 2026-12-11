import SwiftUI
import AppKit
import Combine

class MouseHighlightWindow: NSWindow {
    override init(contentRect: NSRect, styleMask style: NSWindow.StyleMask, backing backingStore: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: style, backing: backingStore, defer: flag)
        self.isOpaque = false
        self.backgroundColor = NSColor.clear
        self.level = NSWindow.Level(Int(CGShieldingWindowLevel()))
        self.ignoresMouseEvents = true
        self.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        self.hasShadow = false
    }
    
    override var canBecomeKey: Bool { return false }
}

struct MouseHighlightView: View {
    @ObservedObject var appState: AppState
    var body: some View {
        ZStack {
            if appState.showMouseHighlight {
                let color = (HighlightColorChoice(rawValue: appState.highlightColorIndex) ?? .yellow).color
                
                Circle()
                    .fill(appState.isMouseDown ? color.opacity(0.6) : color.opacity(0.35))
                    .frame(width: appState.isMouseDown ? 80 : 50, height: appState.isMouseDown ? 80 : 50)
                    .overlay(
                        Circle()
                            .stroke(color, lineWidth: 2)
                            .frame(width: appState.isMouseDown ? 80 : 50, height: appState.isMouseDown ? 80 : 50)
                    )
                    .animation(.spring(response: 0.2, dampingFraction: 0.5), value: appState.isMouseDown)
            }
        }
        .frame(width: 150, height: 150)
    }
}

class MouseWindowController {
    let window: MouseHighlightWindow
    let appState: AppState
    private var cancellable: AnyCancellable?
    
    init(appState: AppState) {
        self.appState = appState
        let rect = NSRect(x: 0, y: 0, width: 150, height: 150)
        window = MouseHighlightWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: MouseHighlightView(appState: appState))
        window.makeKeyAndOrderFront(nil)
        
        // Follow the setting however it changes (menu, settings window, ⌃⌘M, pause-all)
        cancellable = appState.$showMouseHighlight
            .receive(on: DispatchQueue.main)
            .sink { [weak self] show in
                self?.window.alphaValue = show ? 1.0 : 0.0
            }
    }
    
    func updatePosition(to loc: NSPoint) {
        window.setFrameOrigin(NSPoint(x: loc.x - 75, y: loc.y - 75))
    }
    
}
