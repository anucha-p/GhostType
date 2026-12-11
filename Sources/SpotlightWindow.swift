import SwiftUI
import AppKit

/// Cursor position, kept separate from AppState so mouse moves only redraw the spotlight.
final class CursorModel: ObservableObject {
    @Published var location: CGPoint = .zero  // screen coordinates (bottom-left origin)
}

/// The whole rect with a circular hole cut out (filled with the even-odd rule).
struct SpotlightShape: Shape {
    var center: CGPoint
    var radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                   width: radius * 2, height: radius * 2))
        return path
    }
}

struct SpotlightView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var cursor: CursorModel
    let screenFrame: CGRect

    var body: some View {
        ZStack {
            if appState.isSpotlightActive {
                SpotlightShape(center: toWindow(cursor.location), radius: CGFloat(appState.spotlightRadius))
                    .fill(Color.black.opacity(appState.spotlightDim), style: FillStyle(eoFill: true))
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.2), value: appState.isSpotlightActive)
    }

    /// Screen coordinates (bottom-left origin) → window coordinates (top-left origin).
    private func toWindow(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - screenFrame.minX, y: screenFrame.maxY - point.y)
    }
}

/// One dimming window per display, just below the other overlays
/// (drawings, keystrokes and the mouse highlight stay visible on top).
class SpotlightWindowController {
    private var windows: [DrawingOverlayWindow] = []
    private let appState: AppState

    init(appState: AppState) {
        self.appState = appState
        rebuildWindows()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.rebuildWindows()
        }
    }

    private func rebuildWindows() {
        for window in windows {
            window.close()
        }
        windows.removeAll()

        for screen in NSScreen.screens {
            let frame = screen.frame
            let window = DrawingOverlayWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
            window.contentView = NSHostingView(rootView: SpotlightView(appState: appState, cursor: appState.cursor, screenFrame: frame))
            window.setFrame(frame, display: true)
            window.orderFrontRegardless()
            windows.append(window)
        }
    }
}
