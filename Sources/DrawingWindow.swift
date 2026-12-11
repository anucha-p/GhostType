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
        // These windows are closed and replaced when displays change; ARC owns them,
        // so AppKit must not also release them on close.
        self.isReleasedWhenClosed = false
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
        let headLength: CGFloat = 24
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
    let screenFrame: CGRect
    let isMainScreen: Bool

    var body: some View {
        ZStack {
            ForEach(appState.drawings) { drawing in
                renderDrawing(drawing)
            }

            if let current = appState.currentDrawing {
                renderDrawing(current)
            }
            
            ForEach(appState.clickRipples) { ripple in
                RippleView(ripple: ripple, center: screenToWindow(ripple.point))
            }
            
            // --- Hint Overlay (Only on main screen or all? Let's do all for visibility) ---
            if appState.isDrawingModeActive && isMainScreen {
                let corner = (OverlayCorner(rawValue: appState.overlayCorner) ?? .bottomRight).opposite
                
                VStack {
                    if corner == .bottomLeft || corner == .bottomRight { Spacer() }
                    
                    HStack {
                        if corner == .topRight || corner == .bottomRight { Spacer() }
                        
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "paintbrush.fill")
                                Text("Drawing")
                                    .fontWeight(.bold)
                            }
                            .font(.system(size: 14))
                            .foregroundColor(.yellow)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                MiniHintItem(label: "1", desc: "Rect", isActive: appState.selectedDrawingType == .rectangle)
                                MiniHintItem(label: "2", desc: "Arrow", isActive: appState.selectedDrawingType == .arrow)
                                MiniHintItem(label: "⌃", desc: "Draw", isActive: appState.isMouseDown)
                                MiniHintItem(label: appState.shortcut(for: .undoDrawing).display, desc: "Undo", isActive: false)
                                MiniHintItem(label: appState.shortcut(for: .clearDrawings).display, desc: "Clear", isActive: false)
                                MiniHintItem(label: "Esc", desc: "Exit", isActive: false)
                            }
                        }
                        .padding(12)
                        .background(VisualEffectView(material: .hudWindow, blendingMode: .withinWindow).cornerRadius(10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.1), lineWidth: 1))
                        .shadow(radius: 10)
                        
                        if corner == .topLeft || corner == .bottomLeft { Spacer() }
                    }
                    
                    if corner == .topLeft || corner == .topRight { Spacer() }
                }
                .padding(30)
                .transition(.opacity.combined(with: .scale))
            }
            
            // --- "Draw once" hint (after ⌃⌘R / ⌃⌘A) ---
            if let armed = appState.armedDrawingType {
                VStack {
                    HStack(spacing: 8) {
                        Image(systemName: armed == .rectangle ? "rectangle" : "arrow.up.right")
                        Text("Drag to draw \(armed == .rectangle ? "a rectangle" : "an arrow") · Esc to cancel")
                            .fontWeight(.semibold)
                    }
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(VisualEffectView(material: .hudWindow, blendingMode: .withinWindow).cornerRadius(10))
                    .shadow(radius: 10)
                    Spacer()
                }
                .padding(.top, 40)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(), value: appState.isDrawingModeActive)
        .animation(.easeInOut(duration: 0.15), value: appState.armedDrawingType)
    }

    @ViewBuilder
    func renderDrawing(_ drawing: AppState.Drawing) -> some View {
        // Transform screen coordinates to window coordinates
        let start = screenToWindow(drawing.startPoint)
        let end = screenToWindow(drawing.endPoint)

        if drawing.type == .rectangle {
            let rect = CGRect(
                x: min(start.x, end.x),
                y: min(start.y, end.y),
                width: abs(end.x - start.x),
                height: abs(end.y - start.y)
            )

            Rectangle()
                .stroke(drawing.color, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                .shadow(color: drawing.color.opacity(0.5), radius: 2)
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
        } else {
            ArrowShape(start: start, end: end)
                .stroke(drawing.color, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                .shadow(color: drawing.color.opacity(0.5), radius: 2)
        }
    }

    private func screenToWindow(_ point: CGPoint) -> CGPoint {
        // Convert screen coordinates (bottom-left origin) to window coordinates (top-left origin)
        return CGPoint(
            x: point.x - screenFrame.minX,
            y: screenFrame.maxY - point.y
        )
    }
}

/// An expanding, fading ring shown where the user clicked. Double-clicks get a second inner ring.
struct RippleView: View {
    let ripple: AppState.ClickRipple
    let center: CGPoint
    @State private var expanded = false
    
    var body: some View {
        ZStack {
            Circle()
                .stroke(ripple.color, lineWidth: 4)
            if ripple.isDouble {
                Circle()
                    .stroke(ripple.color, lineWidth: 3)
                    .scaleEffect(0.6)
            }
        }
        .frame(width: 70, height: 70)
        .scaleEffect(expanded ? 1.5 : 0.2)
        .opacity(expanded ? 0 : 0.9)
        .shadow(color: ripple.color.opacity(0.5), radius: 3)
        .position(center)
        .onAppear {
            withAnimation(.easeOut(duration: AppState.rippleDuration)) {
                expanded = true
            }
        }
    }
}

struct MiniHintItem: View {
    let label: String
    let desc: String
    let isActive: Bool
    
    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(isActive ? Color.yellow : Color.white.opacity(0.2))
                .foregroundColor(isActive ? .black : .white)
                .cornerRadius(4)
            
            Text(desc)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(isActive ? .yellow : .white.opacity(0.7))
        }
    }
}

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }
    
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

class DrawingWindowController {
    var windows: [DrawingOverlayWindow] = []
    let appState: AppState

    init(appState: AppState) {
        self.appState = appState
        updatePosition()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.updatePosition()
        }
    }

    func updatePosition() {
        // Close existing windows
        for window in windows {
            window.close()
        }
        windows.removeAll()

        let screens = NSScreen.screens
        for (index, screen) in screens.enumerated() {
            let frame = screen.frame
            let window = DrawingOverlayWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
            
            // Pass the screen frame to the view for coordinate transformation
            let drawingView = DrawingView(appState: appState, screenFrame: frame, isMainScreen: index == 0)
            window.contentView = NSHostingView(rootView: drawingView)
            window.setFrame(frame, display: true)
            window.makeKeyAndOrderFront(nil)
            windows.append(window)
        }
    }
}
