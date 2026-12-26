import ClaudeMacKit
import SwiftUI

typealias Paint = KitPaint

/// The three colours of the app's own drawings: its icon and the picture behind its name.
enum Theme {
    static let teal = Color(red: 0.10, green: 0.62, blue: 0.60)
    static let indigo = Color(red: 0.36, green: 0.38, blue: 0.86)
    static let yellow = Color(nsColor: .systemYellow)
    /// The wash of a cell that differs. The amber of words is too brown for it on white.
    static let differs = Paint.both(0xE59A1E, 0xE3AE58)

    /// Set once, before the first window: every shared part takes its colour from here.
    @MainActor static func start() {
        Paint.app = Paint.teal
        SettingsKit.paint = (Paint.ground, Paint.side, Paint.solid(Paint.teal))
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
        willSet { Paint.size = newValue }   // before the views are drawn again
        didSet { UserDefaults.standard.set(size.rawValue, forKey: "textSize") }
    }

    private init() {
        let d = UserDefaults.standard
        look = d.string(forKey: "look").flatMap(SettingsKit.Look.init) ?? .system
        size = d.string(forKey: "textSize").flatMap(SettingsKit.Size.init) ?? .medium
        Paint.size = size
    }
}

/// `12.pt` is 12 points of room at medium, and follows the text size chosen. Words use `Paint.font`.
extension Int { var pt: CGFloat { Paint.s(CGFloat(self)) } }
extension Double { var pt: CGFloat { Paint.s(CGFloat(self)) } }

/// Draws its content again from the start when the size changes, since every
/// measurement is read while drawing.
struct Scaled<Content: View>: View {
    @ObservedObject private var store = LookStore.shared
    @ViewBuilder var content: () -> Content
    var body: some View { content().id(store.size).environment(\.settingsKitScale, store.size.text()).tint(Paint.app) }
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
        .stroke(Paint.green, style: StrokeStyle(lineWidth: 2.pt, lineCap: .round, lineJoin: .round))
        .frame(width: 14.pt, height: 13.pt)
        .onAppear { withAnimation(.easeOut(duration: 0.4)) { drawn = 1 } }
        .accessibilityLabel("Saved")
    }
}
