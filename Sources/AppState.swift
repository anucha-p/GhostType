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
    
    @Published var isMouseDown: Bool = false
    
    func addKeys(_ keys: String) {
        DispatchQueue.main.async {
            let history = KeyHistory(keys: keys)
            self.keyHistories.append(history)
            if self.keyHistories.count > 4 {
                self.keyHistories.removeFirst()
            }
            let id = history.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                if let index = self.keyHistories.firstIndex(where: { $0.id == id }) {
                    self.keyHistories.remove(at: index)
                }
            }
        }
    }
    
    func appendChar(_ char: String) {
        DispatchQueue.main.async {
            if var last = self.keyHistories.last {
                last.keys += char
                self.keyHistories[self.keyHistories.count - 1] = last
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
            } else {
                self.addKeys(text)
            }
        }
    }
}
