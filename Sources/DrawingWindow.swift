import SwiftUI
import AppKit

class DrawingOverlayWindow: NSWindow {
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

struct ArrowShape: Shape {
    var start: CGPoint
    var end: CGPoint
    
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        
        let dx = end.x - start.x
        let dy = end.y - start.y
        let angle = atan2(dy, dx)
        let headLength: CGFloat = 20
        let headAngle: CGFloat = .pi / 6
        
        let p1 = CGPoint(x: end.x - headLength * cos(angle - headAngle),
                         y: end.y - headLength * sin(angle - headAngle))
        let p2 = CGPoint(x: end.x - headLength * cos(angle + headAngle),
                         y: end.y - headLength * sin(angle + headAngle))
        
        path.move(to: end)
        path.addLine(to: p1)
        path.move(to: end)
        path.addLine(to: p2)
        
        return path
    }
}

struct DrawingView: View {
    @ObservedObject var appState: AppState
    
    var body: some View {
        ZStack {
            ForEach(appState.drawings) { drawing in
                renderDrawing(drawing)
            }
            
            if let current = appState.currentDrawing {
                renderDrawing(current)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    @ViewBuilder
    func renderDrawing(_ drawing: AppState.Drawing) -> some View {
        let rect = CGRect(
            x: min(drawing.startPoint.x, drawing.endPoint.x),
            y: min(drawing.startPoint.y, drawing.endPoint.y),
            width: abs(drawing.endPoint.x - drawing.startPoint.x),
            height: abs(drawing.endPoint.y - drawing.startPoint.y)
        )
        
        if drawing.type == .rectangle {
            Rectangle()
                .stroke(drawing.color, lineWidth: 4)
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
        } else {
            ArrowShape(start: drawing.startPoint, end: drawing.endPoint)
                .stroke(drawing.color, lineWidth: 4)
        }
    }
}

class DrawingWindowController {
    let window: DrawingOverlayWindow
    let appState: AppState
    
    init(appState: AppState) {
        self.appState = appState
        window = DrawingOverlayWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: DrawingView(appState: appState))
        window.makeKeyAndOrderFront(nil)
        
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.updatePosition()
        }
        updatePosition()
    }
    
    func updatePosition() {
        guard let screen = NSScreen.main else { return }
        window.setFrame(screen.frame, display: true)
    }
}
