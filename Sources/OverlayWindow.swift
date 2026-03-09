import SwiftUI
import AppKit

class KeystrokeOverlayWindow: NSWindow {
    override init(contentRect: NSRect, styleMask style: NSWindow.StyleMask, backing backingStore: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: style, backing: backingStore, defer: flag)
        self.isOpaque = false
        self.backgroundColor = NSColor.clear
        self.level = .screenSaver
        self.ignoresMouseEvents = true
        self.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        self.hasShadow = false
    }
    
    override var canBecomeKey: Bool { return false }
}

struct OverlayView: View {
    @ObservedObject var appState: AppState
    
    var hAlignment: HorizontalAlignment {
        let corner = OverlayCorner(rawValue: appState.overlayCorner) ?? .bottomRight
        return (corner == .topLeft || corner == .bottomLeft) ? .leading : .trailing
    }
    
    var body: some View {
        VStack(alignment: hAlignment, spacing: 12) {
            let corner = OverlayCorner(rawValue: appState.overlayCorner) ?? .bottomRight
            if corner == .bottomLeft || corner == .bottomRight {
                Spacer()
            }
            
            ForEach(appState.keyHistories) { history in
                Text(history.keys)
                    .font(.system(size: appState.fontSize, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color.black.opacity(0.4))
                    )
                    .shadow(color: .black.opacity(0.3), radius: 6, x: 0, y: 3)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
            
            if corner == .topLeft || corner == .topRight {
                Spacer()
            }
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: (OverlayCorner(rawValue: appState.overlayCorner) ?? .bottomRight) == .bottomRight ? .bottomTrailing :
                (OverlayCorner(rawValue: appState.overlayCorner) ?? .bottomRight) == .bottomLeft ? .bottomLeading :
                (OverlayCorner(rawValue: appState.overlayCorner) ?? .bottomRight) == .topLeft ? .topLeading : .topTrailing)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: appState.keyHistories)
    }
}

class KeystrokeWindowController {
    let window: KeystrokeOverlayWindow
    let appState: AppState
    
    init(appState: AppState) {
        self.appState = appState
        window = KeystrokeOverlayWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: OverlayView(appState: appState))
        window.makeKeyAndOrderFront(nil)
        
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.updatePosition()
        }
        updatePosition()
    }
    
    func updatePosition() {
        guard let screen = NSScreen.main else { return }
        window.setFrame(screen.visibleFrame, display: true)
    }
}
