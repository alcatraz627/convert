import ClaudeMacKit
import SwiftUI

/// Every colour and the text size, in one place.
enum Theme {
    static let teal = Color(red: 0.10, green: 0.62, blue: 0.60)
    static let indigo = Color(red: 0.36, green: 0.38, blue: 0.86)
    static let amber = Color(nsColor: .systemOrange)
    static let red = Color(nsColor: .systemRed)
    static let green = Color(nsColor: .systemGreen)
    static let yellow = Color(nsColor: .systemYellow)

    /// The commands' own word for what a conversion keeps, in its colour.
    static func tint(_ fidelity: String) -> Color {
        switch fidelity {
        case "faithful": return green
        case "simplified": return teal
        case "lossy": return amber
        case "double-lossy": return red
        default: return .secondary
        }
    }
}

/// With no menu bar icon, a window behind others is found again only through
/// the Dock, so here the switch starts on. Registered, not written: a stored
/// choice still wins.
enum Dock {
    static let onByDefault = true
    static func register() { UserDefaults.standard.register(defaults: [DockPresence.switcherKey: onByDefault]) }
}

/// The theme and the text size the owner chose.
@MainActor
final class LookStore: ObservableObject {
    static let shared = LookStore()
    @Published var look: SettingsKit.Look {
        didSet { UserDefaults.standard.set(look.rawValue, forKey: "look"); look.apply() }
    }
    @Published var size: SettingsKit.Size {
        willSet { TextSize.factor = newValue.text() }   // before the views are drawn again
        didSet { UserDefaults.standard.set(size.rawValue, forKey: "textSize") }
    }

    private init() {
        let d = UserDefaults.standard
        look = d.string(forKey: "look").flatMap(SettingsKit.Look.init) ?? .system
        size = d.string(forKey: "textSize").flatMap(SettingsKit.Size.init) ?? .medium
        TextSize.factor = size.text()
    }
}

/// How much larger or smaller everything is drawn. `12.pt` is 12 points at medium.
enum TextSize { nonisolated(unsafe) static var factor: CGFloat = 1 }
extension Int { var pt: CGFloat { CGFloat(self) * TextSize.factor } }
extension Double { var pt: CGFloat { CGFloat(self) * TextSize.factor } }

/// Draws its content again from the start when the size changes, since every
/// measurement is read while drawing.
struct Scaled<Content: View>: View {
    @ObservedObject private var store = LookStore.shared
    @ViewBuilder var content: () -> Content
    var body: some View { content().id(store.size).environment(\.settingsKitScale, TextSize.factor) }
}

enum Sizes {
    static func words(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
}

/// A small word on its own colour.
struct Chip: View {
    let text: String
    let tint: Color
    var body: some View {
        Text(text)
            .font(.system(size: 10.pt, weight: .semibold))
            .padding(.horizontal, 6.pt).padding(.vertical, 1.5.pt)
            .background(Capsule().fill(tint.opacity(0.2)))
            .foregroundStyle(tint)
            .fixedSize()
    }
}

/// A button that is an icon and a word, with a shade under the pointer.
struct QuietButton: View {
    let title: String
    let symbol: String
    var tint: Color = .primary
    var help: String?
    let act: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: act) {
            Label(title, systemImage: symbol)
                .font(.system(size: 11.5.pt, weight: .medium))
                .foregroundStyle(tint)
                .padding(.horizontal, 8.pt).padding(.vertical, 4.pt)
                .background(RoundedRectangle(cornerRadius: 6.pt).fill(Color.primary.opacity(over ? 0.12 : 0.05)))
                .contentShape(Rectangle())
                .fixedSize()
        }
        .buttonStyle(KitPressStyle())
        .onHover { over = $0 }
        .animation(KitMotion.fast, value: over)
        .help(help ?? title)
    }
}

/// An icon alone, with its words for the pointer and for VoiceOver.
struct IconButton: View {
    let symbol: String
    let label: String
    var tint: Color = .secondary
    let act: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: act) {
            Image(systemName: symbol)
                .font(.system(size: 11.5.pt, weight: .semibold))
                .foregroundStyle(over ? Color.primary : tint)
                .frame(width: 24.pt, height: 22.pt)
                .background(RoundedRectangle(cornerRadius: 6.pt).fill(Color.primary.opacity(over ? 0.12 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(KitPressStyle())
        .onHover { over = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}
