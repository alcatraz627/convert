import AppKit
import SwiftUI

/// The look the windowed apps share: cool greys, a few tints of equal weight, one type scale, and
/// one drawing for each role. An app sets its colour and its size once and takes everything from here.
public enum KitPaint {
    /// The text size in use. The app makes its root view again when it changes.
    nonisolated(unsafe) public static var size = SettingsKit.Size.medium
    /// The app's own colour: what is chosen, a focus ring, the main button.
    nonisolated(unsafe) public static var app = blue

    /// Text at the size in use.
    public static func t(_ points: CGFloat) -> CGFloat { points * size.text() }
    /// Padding, gaps, corners and drawings at the size in use.
    public static func s(_ points: CGFloat) -> CGFloat { points * size.space() }
    public static func font(_ points: CGFloat, _ weight: Font.Weight = .regular, mono: Bool = false) -> Font {
        .system(size: t(points), weight: weight, design: mono ? .monospaced : .default)
    }

    public static func both(_ light: UInt32, _ dark: UInt32, _ lightAlpha: CGFloat = 1, _ darkAlpha: CGFloat = 1) -> Color {
        func colour(_ rgb: UInt32, _ alpha: CGFloat) -> NSColor {
            NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: alpha)
        }
        return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? colour(dark, darkAlpha) : colour(light, lightAlpha) })
    }

    // Surfaces, from the one furthest back.
    public static let side = both(0xF3F5F8, 0x15171B)
    public static let ground = both(0xFFFFFF, 0x1B1D22)
    public static let raised = both(0xFFFFFF, 0x25282F)
    /// What lies behind a picture, a block of code or a command.
    public static let well = both(0xEDF0F5, 0x101216)
    /// Where something is typed or picked, and the edge of it.
    public static let field = both(0xFFFFFF, 0x292C33)
    public static let edge = both(0x1B2436, 0xDCE6FF, 0.20, 0.16)
    /// The lit one of a few.
    public static let lit = both(0xFFFFFF, 0x474D59)
    public static let line = both(0x1B2436, 0xDCE6FF, 0.11, 0.10)
    public static let hover = both(0x1B2436, 0xDCE6FF, 0.05, 0.06)
    public static let track = both(0x1B2436, 0xDCE6FF, 0.08, 0.09)

    // Words: what matters, what explains, what is rarely read.
    public static let ink = both(0x171A21, 0xEEF1F6)
    /// A page of words: softer than a title, or it glares in the dark.
    public static let read = both(0x232832, 0xCDD2DB)
    public static let ink2 = both(0x4A5160, 0xB4BAC6)
    public static let ink3 = both(0x666E7D, 0x8D94A2)

    // Tints: what kind of thing it is, its state, or what is chosen.
    public static let teal = both(0x0C7A72, 0x4FC4B7)
    public static let blue = both(0x2563C9, 0x76A9F9)
    public static let violet = both(0x6A4FCB, 0xA997F2)
    public static let amber = both(0x955E06, 0xE3AE58)
    public static let coral = both(0xC0432B, 0xF08A74)
    public static let green = both(0x1D7C49, 0x5FC58C)
    public static let rose = both(0xB13872, 0xE98BB3)
    public static let slate = both(0x5F6878, 0x98A1B0)
    public static let warn = amber, bad = both(0xC22F2B, 0xF27B72), good = green

    /// Dark enough in both themes for white words on it.
    public static func solid(_ tint: Color) -> Color {
        switch tint {
        case teal: return both(0x0F857C, 0x15857B)
        case blue: return both(0x2B6BD8, 0x3069CF)
        case bad: return both(0xC8322E, 0xC43E39)
        default: return tint
        }
    }

    static func shape(_ radius: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: s(radius), style: .continuous) }
}

private typealias P = KitPaint

// MARK: Buttons

/// Every button but the segments: quiet at rest, soft when it leads its group, main for the one press that does the work.
public struct KitButton: ButtonStyle {
    public enum Kind { case quiet, soft, main }
    let kind: Kind, tint: Color?, over: Color?, small: Bool, gives: Bool
    /// `over` colours it under the pointer only, for a button that should not shout until then.
    /// `gives` lets its words be cut when room is short; no other button is ever cut.
    public init(_ kind: Kind = .quiet, tint: Color? = nil, over: Color? = nil, small: Bool = false, gives: Bool = false) {
        (self.kind, self.tint, self.over, self.small, self.gives) = (kind, tint, over, small, gives)
    }
    public func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, look: self) }

    private struct Face: View {
        let configuration: ButtonStyle.Configuration
        let look: KitButton
        @State private var hot = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let shape = P.shape(look.kind == .main ? 7 : 6)
            configuration.label
                .labelStyle(Pair(tint: icon))
                .font(P.font(look.kind == .main ? 13 : 12.5, look.kind == .main ? .semibold : .medium))
                .foregroundStyle(words)
                .lineLimit(1)
                .padding(.horizontal, P.s(look.kind == .main ? 15 : 9))
                .frame(minHeight: P.s(look.kind == .main ? 32 : look.small ? 22 : 27))
                .background { ground(shape) }
                .fixedSize(horizontal: !look.gives, vertical: false)
                .contentShape(Rectangle())
                .onHover { hot = $0 }
                .scaleEffect(configuration.isPressed && !KitMotion.still ? 0.97 : 1)
                .animation(KitMotion.fast, value: hot)
                .animation(KitMotion.fast, value: configuration.isPressed)
        }
        private var tint: Color? { hot ? look.over ?? look.tint : look.tint }
        private var words: Color {
            if !enabled { return P.ink3.opacity(0.7) }
            return look.kind == .main ? .white : tint ?? P.ink
        }
        private var icon: Color { !enabled ? P.ink3.opacity(0.7) : look.kind == .main ? .white.opacity(0.92) : tint ?? P.ink2 }

        @ViewBuilder private func ground(_ shape: RoundedRectangle) -> some View {
            let down = configuration.isPressed
            switch look.kind {
            case .main:
                if enabled {
                    shape.fill(P.solid(look.tint ?? P.app))
                        .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.13), .clear], startPoint: .top, endPoint: .bottom)))
                        .overlay(shape.strokeBorder(.black.opacity(0.14), lineWidth: 0.5))
                        .brightness(down ? -0.06 : hot ? 0.04 : 0)
                        .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                } else { shape.fill(P.track) }
            case .soft:
                shape.fill(tint == nil ? AnyShapeStyle(P.track) : AnyShapeStyle(tint!.opacity(0.14)))
                    .opacity(enabled ? 1 : 0.6)
                    .overlay(shape.fill(tint ?? P.ink).opacity(!enabled ? 0 : down ? 0.14 : hot ? 0.07 : 0))
            case .quiet:
                shape.fill(tint ?? P.ink).opacity(!enabled ? 0 : down ? 0.17 : hot ? 0.09 : 0)
            }
        }
    }

    /// An icon that sits a little back from its word.
    private struct Pair: LabelStyle {
        let tint: Color
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: P.s(5.5)) {
                configuration.icon.font(P.font(11.5, .medium)).foregroundStyle(tint)
                configuration.title
            }
        }
    }
}

/// An icon alone, with its words for the pointer and for VoiceOver.
public struct KitIconButton: View {
    let symbol: String, label: String, tint: Color?, over: Color?, act: () -> Void
    @State private var hot = false
    @Environment(\.isEnabled) private var enabled
    public init(_ symbol: String, _ label: String, tint: Color? = nil, over: Color? = nil, act: @escaping () -> Void) {
        (self.symbol, self.label, self.tint, self.over, self.act) = (symbol, label, tint, over, act)
    }
    public var body: some View {
        Button(action: act) {
            Image(systemName: symbol)
                .font(P.font(12.5, .medium))
                .foregroundStyle(!enabled ? P.ink3.opacity(0.6) : hot ? over ?? P.ink : tint ?? P.ink2)
                .frame(width: P.s(28), height: P.s(26))
                .background(P.shape(6).fill(hot && enabled ? P.hover : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(KitPressStyle())
        .onHover { hot = $0 }
        .animation(KitMotion.fast, value: hot)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A few choices side by side, with one lit surface that slides to the chosen one.
public struct KitSegments<Value: Equatable>: View {
    let options: [(name: String, symbol: String?, value: Value)], chosen: Value?, pick: (Value) -> Void
    @State private var over: String?
    @Namespace private var spot
    @Environment(\.isEnabled) private var enabled
    public init(_ options: [(name: String, symbol: String?, value: Value)], chosen: Value?, pick: @escaping (Value) -> Void) {
        (self.options, self.chosen, self.pick) = (options, chosen, pick)
    }
    public var body: some View {
        HStack(spacing: P.s(1)) {
            ForEach(options, id: \.name) { name, symbol, value in
                let on = chosen == value
                Button { pick(value) } label: {
                    HStack(spacing: P.s(5)) {
                        if let symbol { Image(systemName: symbol).font(P.font(11, .medium)) }
                        Text(name).font(P.font(12.5, .medium)).lineLimit(1)
                    }
                    .foregroundStyle(on || over == name ? P.ink : P.ink2)
                    .padding(.horizontal, P.s(11)).frame(height: P.s(24))
                    .background {
                        if on {
                            P.shape(5.5).fill(P.lit).shadow(color: .black.opacity(0.22), radius: 1.5, y: 0.5)
                                .matchedGeometryEffect(id: "lit", in: spot)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { if $0 { over = name } else if over == name { over = nil } }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(P.s(2))
        .background(P.shape(7.5).fill(P.track))
        .opacity(enabled ? 1 : 0.5)
        .animation(KitMotion.slow, value: options.first { $0.value == chosen }?.name)
        .animation(KitMotion.fast, value: over)
        .fixedSize()
    }
}

// MARK: Fields

/// The ground of anything that holds a value, typed or picked: one flat fill, one edge, and a ring while it has the keyboard.
public struct KitWell: ViewModifier {
    let lit: Bool, height: CGFloat
    public init(lit: Bool, height: CGFloat = 30) { (self.lit, self.height) = (lit, height) }
    public func body(content: Content) -> some View {
        let shape = P.shape(7)
        content
            .frame(height: P.s(height))
            .background { shape.fill(P.field).overlay(shape.strokeBorder(P.edge, lineWidth: 1)) }
            .overlay { shape.strokeBorder(P.app, lineWidth: 2).opacity(lit ? 1 : 0) }
            .animation(KitMotion.fast, value: lit)
    }
}

/// One line of text in a well, with something before it and something after it.
public struct KitField<Before: View, After: View>: View {
    let hint: String, right: Bool, height: CGFloat, joined: Bool, before: Before, after: After, send: () -> Void
    @Binding var text: String
    @FocusState private var focused: Bool
    @State private var cut = false
    let typing: (Bool) -> Void
    /// `joined` keeps what comes after right behind the words, as a file's ending stands to its name.
    public init(_ hint: String, text: Binding<String>, right: Bool = false, height: CGFloat = 30, joined: Bool = false, typing: @escaping (Bool) -> Void = { _ in }, send: @escaping () -> Void = {},
                @ViewBuilder before: () -> Before, @ViewBuilder after: () -> After) {
        (self.hint, self.right, self.height, self.joined, self.typing, self.send, self.before, self.after) = (hint, right, height, joined, typing, send, before(), after())
        _text = text
    }
    public var body: some View {
        HStack(spacing: joined ? 0 : P.s(6)) {
            before
            if joined {
                // As wide as its words, and never so wide that the ending is pushed out.
                // A field with the keyboard is drawn a little wider than it is, so a name cut short stands further off.
                let shown = text.isEmpty ? hint : text, whole = (shown as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: P.t(13))]).width
                Text(shown).font(P.font(13)).lineLimit(1)
                    .background(GeometryReader { space in Color.clear.onChange(of: space.size.width < whole - 1, initial: true) { cut = $1 } })
                    .padding(.trailing, cut ? 0 : 3).opacity(0).overlay(alignment: .leading) { field }
                after.padding(.leading, cut ? 5 : 0).offset(x: cut ? 0 : -2)
                Spacer(minLength: 0)
            } else { field; after }
        }
        .padding(.horizontal, P.s(10))
        .modifier(KitWell(lit: focused, height: height))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onChange(of: focused) { _, on in typing(on) }
    }
    private var field: some View {
        TextField(hint, text: $text)
            .textFieldStyle(.plain).font(P.font(13)).foregroundStyle(P.ink)
            .multilineTextAlignment(right ? .trailing : .leading)
            .focused($focused).onSubmit(send)
    }
}
public extension KitField where Before == EmptyView {
    init(_ hint: String, text: Binding<String>, right: Bool = false, height: CGFloat = 30, joined: Bool = false, typing: @escaping (Bool) -> Void = { _ in }, send: @escaping () -> Void = {}, @ViewBuilder after: () -> After) {
        self.init(hint, text: text, right: right, height: height, joined: joined, typing: typing, send: send, before: { EmptyView() }, after: after)
    }
}

/// A button that opens a menu: what is chosen now, and two small arrows that say so.
public struct KitPop<Items: View>: View {
    let title: String, symbol: String?, tint: Color?, height: CGFloat, items: Items
    @State private var hot = false
    @Environment(\.isEnabled) private var enabled
    public init(_ title: String, symbol: String? = nil, tint: Color? = nil, height: CGFloat = 30, @ViewBuilder items: () -> Items) {
        (self.title, self.symbol, self.tint, self.height, self.items) = (title, symbol, tint, height, items())
    }
    public var body: some View {
        // The menu's own button is laid clear over the drawing: macOS would draw it its own way.
        HStack(spacing: P.s(7)) {
            if let symbol { Image(systemName: symbol).font(P.font(12, .medium)).foregroundStyle(tint ?? P.ink2) }
            Text(title).font(P.font(13)).foregroundStyle(P.ink).lineLimit(1).truncationMode(.middle)
            Image(systemName: "chevron.up.chevron.down").font(P.font(9, .semibold)).foregroundStyle(P.ink3)
        }
        .padding(.leading, P.s(10)).padding(.trailing, P.s(8)).frame(height: P.s(height))
        .background {
            let shape = P.shape(7)
            shape.fill(P.field).overlay(shape.fill(hot ? P.hover : .clear)).overlay(shape.strokeBorder(P.edge, lineWidth: 1))
        }
        .opacity(enabled ? 1 : 0.5)
        .accessibilityHidden(true)
        .overlay {
            Menu { items } label: { Text(title).frame(maxWidth: .infinity, maxHeight: .infinity) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .opacity(0.02)
        }
        .onHover { hot = $0 }
        .animation(KitMotion.fast, value: hot)
    }
}

/// A box that is ticked, half ticked when it covers a part, or out of reach.
public struct KitTick: View {
    public enum State { case off, none, some, all }
    let state: State, name: String, press: () -> Void
    @SwiftUI.State private var hot = false
    public init(_ state: State, _ name: String, press: @escaping () -> Void) { (self.state, self.name, self.press) = (state, name, press) }
    public var body: some View {
        let on = state == .all || state == .some, shape = P.shape(4.5)
        Button(action: press) {
            ZStack {
                if on { shape.fill(P.solid(P.app)).overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .top, endPoint: .bottom))) }
                else { shape.fill(P.well.opacity(state == .off ? 0.4 : 1)).overlay(shape.strokeBorder(P.ink3.opacity(state == .off ? 0.25 : hot ? 1 : 0.6), lineWidth: 1)) }
                Image(systemName: state == .some ? "minus" : "checkmark").font(P.font(9, .heavy)).foregroundStyle(.white).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.5)
            }
            .frame(width: P.s(16), height: P.s(16))
            .padding(P.s(6)).contentShape(Rectangle()).padding(-P.s(6))
        }
        .buttonStyle(.plain)
        .onHover { hot = $0 }
        .animation(KitMotion.fast, value: on)
        .accessibilityLabel(state == .all ? "Untick \(name)" : "Tick \(name)")
    }
}

/// One of a few, one under another.
public struct KitRadio: View {
    let title: String, note: String?, on: Bool, act: () -> Void
    @State private var hot = false
    public init(_ title: String, note: String? = nil, on: Bool, act: @escaping () -> Void) { (self.title, self.note, self.on, self.act) = (title, note, on, act) }
    public var body: some View {
        Button(action: act) {
            HStack(spacing: P.s(8)) {
                ZStack {
                    Circle().fill(on ? P.solid(P.app) : P.well)
                    Circle().strokeBorder(on ? .clear : P.ink3.opacity(hot ? 1 : 0.6), lineWidth: 1)
                    Circle().fill(.white).frame(width: P.s(6), height: P.s(6)).opacity(on ? 1 : 0)
                }
                .frame(width: P.s(16), height: P.s(16))
                Text(title).font(P.font(13)).foregroundStyle(on ? P.ink : P.ink2)
                if let note { Text(note).font(P.font(12)).foregroundStyle(P.ink3) }
                Spacer(minLength: 0)
            }
            .frame(height: P.s(28)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hot = $0 }
        .animation(KitMotion.fast, value: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A box with its words, the whole line answering a press.
public struct KitCheck: View {
    let title: String, note: String?, on: Bool, act: () -> Void
    public init(_ title: String, note: String? = nil, on: Bool, act: @escaping () -> Void) { (self.title, self.note, self.on, self.act) = (title, note, on, act) }
    public var body: some View {
        Button(action: act) {
            HStack(spacing: P.s(8)) {
                KitTick(on ? .all : .none, title, press: act).allowsHitTesting(false).accessibilityHidden(true)
                Text(title).font(P.font(13)).foregroundStyle(on ? P.ink : P.ink2).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: P.s(4))
                if let note { Text(note).font(P.font(12)).foregroundStyle(P.ink3).monospacedDigit().fixedSize() }
            }
            .frame(height: P.s(28)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One less, the number, one more.
public struct KitStepper: View {
    let words: String, value: Int, range: ClosedRange<Int>, set: (Int) -> Void
    public init(_ words: String, value: Int, in range: ClosedRange<Int>, set: @escaping (Int) -> Void) { (self.words, self.value, self.range, self.set) = (words, value, range, set) }
    public var body: some View {
        HStack(spacing: 0) {
            KitIconButton("minus", "Less") { set(value - 1) }.disabled(value <= range.lowerBound)
            Text(words).font(P.font(13)).foregroundStyle(P.ink).monospacedDigit().frame(maxWidth: .infinity)
            KitIconButton("plus", "More") { set(value + 1) }.disabled(value >= range.upperBound)
        }
        .padding(.horizontal, P.s(2)).modifier(KitWell(lit: false))
    }
}

// MARK: Marks

/// What kind of thing a row is: its symbol on a wash of its tint.
public struct KitTile: View {
    let symbol: String, tint: Color, side: CGFloat
    public init(_ symbol: String, _ tint: Color, side: CGFloat = 28) { (self.symbol, self.tint, self.side) = (symbol, tint, side) }
    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: P.s(side * 0.46), weight: .medium)).foregroundStyle(tint)
            .frame(width: P.s(side), height: P.s(side))
            .background {
                let shape = P.shape(side * 0.26)
                shape.fill(tint.opacity(0.15)).overlay(shape.strokeBorder(tint.opacity(0.14), lineWidth: 0.5))
            }
            .accessibilityHidden(true)
    }
}

/// A small state word: "In use", "Put back".
public struct KitChip: View {
    let text: String, tint: Color, symbol: String?
    public init(_ text: String, tint: Color = KitPaint.slate, symbol: String? = nil) { (self.text, self.tint, self.symbol) = (text, tint, symbol) }
    public var body: some View {
        HStack(spacing: P.s(3.5)) {
            if let symbol { Image(systemName: symbol).font(P.font(9.5, .semibold)) }
            Text(text).lineLimit(1)
        }
        .font(P.font(11, .medium)).foregroundStyle(tint)
        .padding(.horizontal, P.s(6.5)).frame(height: P.s(18))
        .background(Capsule().fill(tint.opacity(0.14)))
        .fixedSize()
    }
}

/// A share of the largest, as a bar.
public struct KitBar: View {
    let share: Double, tint: Color, height: CGFloat
    public init(_ share: Double, _ tint: Color, height: CGFloat = 5) { (self.share, self.tint, self.height) = (share, tint, height) }
    public var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(P.track)
                if share > 0 { Capsule().fill(tint).frame(width: max(space.size.width * min(share, 1), P.s(height))) }
            }
        }
        .frame(height: P.s(height))
        .accessibilityHidden(true)
    }
}

/// A key as it is on the keyboard.
public struct KitKey: View {
    let keys: String
    public init(_ keys: String) { self.keys = keys }
    public var body: some View {
        Text(keys).font(P.font(11.5, .medium)).foregroundStyle(P.ink2)
            .padding(.horizontal, P.s(7)).frame(minWidth: P.s(24)).frame(height: P.s(21))
            .background {
                let shape = P.shape(5)
                shape.fill(P.raised).overlay(shape.strokeBorder(P.line, lineWidth: 1)).shadow(color: .black.opacity(0.14), radius: 0, y: 1)
            }
            .fixedSize()
    }
}

// MARK: Surfaces

/// A card: a step up from what it lies on, with a hairline round it.
public struct KitCard: ViewModifier {
    let radius: CGFloat
    public init(radius: CGFloat = 10) { self.radius = radius }
    public func body(content: Content) -> some View {
        let shape = P.shape(radius)
        content.background(shape.fill(P.raised)).overlay(shape.strokeBorder(P.line, lineWidth: 1))
    }
}

/// The line over a part of a panel.
public struct KitHead: View {
    let title: String, note: String?
    public init(_ title: String, note: String? = nil) { (self.title, self.note) = (title, note) }
    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: P.s(7)) {
            Text(title).font(P.font(12.5, .semibold)).foregroundStyle(P.ink)
            if let note { Text(note).font(P.font(12)).foregroundStyle(P.ink3) }
        }
    }
}

/// A command as it will run, ready to copy.
public struct KitCommandBox: View {
    let text: String, shown: String, lines: Int?, copy: (String) -> Void
    @State private var copied = false
    /// `shown` is a shorter way to write the same line; what is copied is always the whole of it.
    public init(_ text: String, shown: String? = nil, lines: Int? = nil, copy: @escaping (String) -> Void) { (self.text, self.shown, self.lines, self.copy) = (text, shown ?? text, lines, copy) }
    public var body: some View {
        HStack(alignment: .top, spacing: P.s(6)) {
            Text("$").foregroundStyle(P.ink3)
            // A flag stays whole at the end of a line. Its hidden joins are never copied: only the full line can be selected.
            Group {
                if shown == text { Text(text).textSelection(.enabled) } else { Text(shown.replacingOccurrences(of: "--", with: "-\u{2060}-\u{2060}")) }
            }
            .foregroundStyle(P.ink2).lineLimit(lines).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
            KitIconButton(copied ? "checkmark" : "doc.on.doc", copied ? "Copied" : "Copy command", tint: copied ? P.good : nil) {
                copy(text); copied = true
                Task { try? await Task.sleep(for: .seconds(1.6)); copied = false }
            }
            .padding(.vertical, -P.s(5)).padding(.trailing, -P.s(4))
        }
        .font(P.font(12, mono: true)).lineSpacing(P.s(3.5))
        .padding(.horizontal, P.s(10)).padding(.vertical, P.s(8))
        .background {
            let shape = P.shape(8)
            shape.fill(P.well).overlay(shape.strokeBorder(P.line, lineWidth: 0.5))
        }
        .help(text.count < 500 ? text : "")
    }
}

/// A place with nothing in it, a wait, or a refusal: a mark, what it is, and the way on.
public struct KitEmpty<Way: View>: View {
    let symbol: String, tint: Color, title: String, note: String?, way: Way
    public init(_ symbol: String, _ title: String, note: String? = nil, tint: Color = KitPaint.slate, @ViewBuilder way: () -> Way) {
        (self.symbol, self.title, self.note, self.tint, self.way) = (symbol, title, note, tint, way())
    }
    public var body: some View {
        VStack(spacing: P.s(12)) {
            KitTile(symbol, tint, side: 52)
            VStack(spacing: P.s(5)) {
                Text(title).font(P.font(15, .semibold)).foregroundStyle(P.ink).textSelection(.enabled)
                if let note { Text(note).font(P.font(13)).foregroundStyle(P.ink2).textSelection(.enabled) }
            }
            .multilineTextAlignment(.center).lineSpacing(P.s(2.5)).frame(maxWidth: P.s(400))
            way
        }
        .padding(P.s(24))
    }
}
public extension KitEmpty where Way == EmptyView {
    init(_ symbol: String, _ title: String, note: String? = nil, tint: Color = KitPaint.slate) { self.init(symbol, title, note: note, tint: tint) { EmptyView() } }
}

/// One setting: its name, a line about it, and its control at the end.
public struct KitSetting<Control: View>: View {
    let title: String, note: String?, control: Control
    public init(_ title: String, note: String? = nil, @ViewBuilder control: () -> Control) { (self.title, self.note, self.control) = (title, note, control()) }
    public var body: some View {
        HStack(spacing: P.s(14)) {
            VStack(alignment: .leading, spacing: P.s(2)) {
                Text(title).font(P.font(13, .medium)).foregroundStyle(P.ink)
                if let note { Text(note).font(P.font(12)).foregroundStyle(P.ink3).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: P.s(8))
            control
        }
        .padding(.horizontal, P.s(14)).padding(.vertical, P.s(9)).frame(minHeight: P.s(50))
    }
}

/// A page of settings: one column in the middle, under the page's name and in line with it.
public struct KitSheet<Inside: View>: View {
    public static var width: CGFloat { 740 }
    let inside: Inside
    public init(@ViewBuilder _ inside: () -> Inside) { self.inside = inside() }
    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: P.s(24)) { inside }
                .padding(.horizontal, P.s(20)).padding(.top, P.s(16)).padding(.bottom, P.s(28))
                .frame(maxWidth: P.s(Self.width), alignment: .topLeading).frame(maxWidth: .infinity)
        }
    }
}

/// Settings that belong together, on one card with a line between each.
public struct KitSettings<Rows: View>: View {
    let title: String?, rows: Rows
    public init(_ title: String? = nil, @ViewBuilder rows: () -> Rows) { (self.title, self.rows) = (title, rows()) }
    public var body: some View {
        VStack(alignment: .leading, spacing: P.s(7)) {
            if let title { KitHead(title).padding(.leading, P.s(2)) }
            VStack(spacing: 0) {
                _VariadicView.Tree(Lined()) { rows }
            }
            .modifier(KitCard())
        }
    }
    private struct Lined: _VariadicView.MultiViewRoot {
        func body(children: _VariadicView.Children) -> some View {
            ForEach(children) { child in
                child
                if child.id != children.last?.id { Rectangle().fill(P.line).frame(height: 1).padding(.leading, P.s(14)) }
            }
        }
    }
}
