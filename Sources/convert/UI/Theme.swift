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

    private static func both(_ light: NSColor, _ dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
    /// Behind the list and the choices, a step away from the file.
    static let side = both(NSColor(white: 0.965, alpha: 1), NSColor(white: 0.115, alpha: 1))
    /// The lit one of a few choices.
    static let lit = both(.white, NSColor(white: 0.36, alpha: 1))
    /// A table's heading, which rows pass under.
    static let head = both(NSColor(white: 0.93, alpha: 1), NSColor(white: 0.2, alpha: 1))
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
    private static var known: [URL: (Int, Int)?] = [:]
    /// A picture's width and height, read from its first bytes once.
    static func pixels(_ item: Item) -> (Int, Int)? {
        guard item.family == .picture else { return nil }
        if let kept = known[item.url] { return kept }
        var found: (Int, Int)?
        if let source = CGImageSourceCreateWithURL(item.url as CFURL, nil), let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let w = all[kCGImagePropertyPixelWidth] as? Int, let h = all[kCGImagePropertyPixelHeight] as? Int {
            // Held sideways, a phone writes the turn beside the picture.
            found = (all[kCGImagePropertyOrientation] as? Int ?? 1) >= 5 ? (h, w) : (w, h)
        }
        known[item.url] = found
        return found
    }
    /// "Today", "Yesterday", "Tuesday", then the date.
    static func day(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if days == 1 { return "Yesterday" }
        return days < 7 ? date.formatted(.dateTime.weekday(.wide)) : date.formatted(.dateTime.day().month(.wide))
    }
}

/// A quiet button: its words, and a shade under the pointer.
struct FlatButton: ButtonStyle {
    var tint: Color = .primary
    var rest = 0.0
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, tint: tint, rest: rest) }
    private struct Face: View {
        let configuration: ButtonStyle.Configuration
        let tint: Color, rest: Double
        @State private var over = false
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .font(.system(size: 12.5.pt, weight: .medium))
                .foregroundStyle(enabled ? tint : Color.secondary.opacity(0.5))
                .padding(.horizontal, 8.pt).frame(height: 26.pt)
                .background(RoundedRectangle(cornerRadius: 6.pt).fill(tint.opacity(!enabled ? 0 : configuration.isPressed ? 0.24 : over ? 0.12 : rest)))
                .contentShape(Rectangle())
                .fixedSize()
                .onHover { over = $0 }
                .scaleEffect(configuration.isPressed && !KitMotion.still ? 0.97 : 1)
                .animation(KitMotion.fast, value: over)
        }
    }
}

/// The one press that does the work.
struct MainButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13.pt, weight: .semibold))
            .foregroundStyle(enabled ? Color.white : Color.secondary)
            .padding(.horizontal, 16.pt).frame(height: 32.pt)
            .background(RoundedRectangle(cornerRadius: 7.pt).fill(enabled ? Color.accentColor.opacity(configuration.isPressed ? 0.8 : 1) : Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
            .fixedSize()
    }
}

/// A few choices side by side, one of them lit.
struct Segments<Value: Equatable>: View {
    let options: [(String, Value)]
    let chosen: Value
    let pick: (Value) -> Void
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { name, value in
                Button { pick(value) } label: {
                    Text(name).font(.system(size: 12.5.pt, weight: chosen == value ? .medium : .regular))
                        .foregroundStyle(chosen == value ? Color.primary : Color.secondary)
                        .padding(.horizontal, 11.pt).frame(height: 24.pt)
                        .background(RoundedRectangle(cornerRadius: 6.pt).fill(chosen == value ? Theme.lit : .clear).shadow(color: .black.opacity(chosen == value ? 0.18 : 0), radius: 1.5, y: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen == value ? .isSelected : [])
            }
        }
        .padding(2.pt)
        .background(RoundedRectangle(cornerRadius: 8.pt).fill(Color.primary.opacity(0.06)))
    }
}

/// A tick that draws itself once when a file is saved.
struct Tick: View {
    @State private var drawn: CGFloat = 0
    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 2.pt, y: 7.pt))
            p.addLine(to: CGPoint(x: 5.5.pt, y: 10.5.pt))
            p.addLine(to: CGPoint(x: 12.pt, y: 3.pt))
        }
        .trim(from: 0, to: KitMotion.still ? 1 : drawn)
        .stroke(Theme.green, style: StrokeStyle(lineWidth: 2.pt, lineCap: .round, lineJoin: .round))
        .frame(width: 14.pt, height: 13.pt)
        .onAppear { withAnimation(.easeOut(duration: 0.4)) { drawn = 1 } }
        .accessibilityLabel("Saved")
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
