import ClaudeMacKit
import SwiftUI

/// One kind of file: what it can become, the settings of the pick, and its files.
struct GroupCard: View {
    @ObservedObject var store: Store
    let group: FileGroup
    let actions: Actions
    @Namespace private var lit

    var body: some View {
        VStack(alignment: .leading, spacing: 10.pt) {
            HStack(spacing: 8.pt) {
                Text(group.title).font(.system(size: 13.pt, weight: .bold))
                Text(count).font(.system(size: 11.pt)).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if store.focusedGroup?.id == group.id, group.offers.count > 1 {
                    Text("Keys 1 to \(min(group.offers.count, 9))").font(.system(size: 10.pt)).foregroundStyle(.tertiary)
                }
            }
            // A few files read first: the file, then what it can become. A long list goes
            // under the choice, so the choice for all of them is never scrolled away.
            if group.items.count <= 3 { rows }
            if !group.offers.isEmpty {
                targets
                if let offer = store.offer(for: group) {
                    let settings = store.catalog.settings(offer)
                    if !settings.isEmpty { OptionsBox(store: store, group: group, settings: settings, open: !offer.pair.requires.isEmpty).id(offer.id) }
                }
            } else if store.loaded {
                nothing
            }
            if group.items.count > 3 { rows }
        }
        .padding(12.pt)
        .modifier(SettingsKit.Surface())
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(group.items.enumerated()), id: \.element.id) { i, item in
                if i > 0 { Divider().padding(.leading, 34.pt) }
                FileRow(store: store, item: item, actions: actions).id(item.id)
            }
        }
    }

    private var count: String {
        let n = group.items.count, bytes = group.items.reduce(0) { $0 + $1.bytes }
        let what = group.id == "folder" ? "folder" : "file"
        return (n == 1 ? "1 \(what)" : "\(n) \(what)s") + (bytes > 0 ? "  \u{00B7}  " + Sizes.words(bytes) : "")
    }

    private var nothing: some View {
        HStack(spacing: 8.pt) {
            Image(systemName: "nosign").foregroundStyle(Theme.amber)
            Text(group.id == "folder" ? "A folder cannot be converted" : "No conversion for this kind").font(.system(size: 12.pt))
            Spacer()
        }
    }

    private var targets: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140.pt), spacing: 8.pt)], alignment: .leading, spacing: 8.pt) {
            ForEach(Array(group.offers.enumerated()), id: \.element.id) { i, offer in
                TargetCard(offer: offer, number: i < 9 ? i + 1 : nil, on: store.offer(for: group)?.id == offer.id, lit: lit) {
                    store.pick(group.id, offer.id)
                }
                .disabled(store.running || !offer.pair.available)
            }
        }
        .animation(KitMotion.move, value: store.choices[group.id]?.offer)
    }
}

/// One thing the kind can become, with what that costs on its face.
struct TargetCard: View {
    let offer: Offer
    let number: Int?
    let on: Bool
    let lit: Namespace.ID
    let pick: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 4.pt) {
                HStack(spacing: 5.pt) {
                    Text(offer.pair.to.uppercased()).font(.system(size: 15.pt, weight: .bold, design: .rounded))
                    if offer.sameKind { Text("smaller").font(.system(size: 10.pt, weight: .medium)).foregroundStyle(.secondary) }
                    Spacer(minLength: 0)
                    if let number { Text("\(number)").font(.system(size: 9.5.pt, weight: .medium, design: .rounded)).foregroundStyle(.tertiary) }
                }
                Chip(text: offer.pair.available ? offer.pair.fidelity : "unavailable", tint: offer.pair.available ? Theme.tint(offer.pair.fidelity) : .secondary)
                Text(offer.pair.available ? (offer.pair.lost.isEmpty ? "Nothing lost" : offer.pair.lost) : (offer.pair.needs ?? ""))
                    .font(.system(size: 10.5.pt)).foregroundStyle(.secondary)
                    // What is lost is read before the press, so it is never cut short.
                    .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(8.pt)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                let r = RoundedRectangle(cornerRadius: 9.pt, style: .continuous)
                ZStack {
                    r.fill(Color.primary.opacity(over && !on ? 0.09 : 0.045))
                    if on {
                        r.fill(Theme.teal.opacity(0.2)).overlay(r.strokeBorder(Theme.teal, lineWidth: 1.5.pt)).matchedGeometryEffect(id: "lit", in: lit)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(KitPressStyle(depth: 0.97))
        .onHover { over = $0 }
        .animation(KitMotion.fast, value: over)
        .opacity(offer.pair.available ? 1 : 0.5)
        .help(offer.pair.lost.isEmpty ? offer.pair.to : "Loses: \(offer.pair.lost)")
        .accessibilityLabel("\(offer.pair.to), \(offer.pair.fidelity). \(offer.pair.lost)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The settings the picked command takes, drawn from its own description of them.
struct OptionsBox: View {
    @ObservedObject var store: Store
    let group: FileGroup
    let settings: [Setting]
    @State private var open: Bool

    init(store: Store, group: FileGroup, settings: [Setting], open: Bool) {
        (self.store, self.group, self.settings) = (store, group, settings)
        _open = State(initialValue: open || !(store.choices[group.id]?.values.isEmpty ?? true))
    }

    /// What the first file's answer said about itself, for a sheet list or a page count.
    private var info: Report.Info? {
        for item in group.items {
            if case .ready(let r) = item.state { return r.info }
            if case .done(let r, _) = item.state { return r.info }
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8.pt) {
            Button { open.toggle() } label: {
                HStack(spacing: 5.pt) {
                    Image(systemName: "chevron.right").font(.system(size: 9.pt, weight: .bold)).rotationEffect(.degrees(open ? 90 : 0))
                    Text("Options").font(.system(size: 11.5.pt, weight: .semibold))
                    let set = store.choices[group.id]?.values.values.filter { !$0.isEmpty }.count ?? 0
                    if set > 0 { Chip(text: "\(set) set", tint: Theme.teal) }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Open" : "Closed")
            if open {
                let toggles = settings.filter { $0.type == "bool" }, others = settings.filter { $0.type != "bool" }
                if !toggles.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170.pt), spacing: 8.pt, alignment: .leading)], alignment: .leading, spacing: 6.pt) {
                        ForEach(toggles, id: \.flag) { s in
                            Toggle(isOn: Binding(get: { value(s) != nil }, set: { store.set(group.id, s.flag, $0 ? "on" : nil) })) {
                                Text(s.label).font(.system(size: 11.5.pt))
                            }
                            .toggleStyle(.checkbox)
                            .help(s.flag)
                        }
                    }
                }
                ForEach(others, id: \.flag) { s in
                    HStack(spacing: 8.pt) {
                        Text(s.label).font(.system(size: 11.5.pt)).frame(width: 130.pt, alignment: .leading).help(s.flag)
                        field(s)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(.horizontal, 10.pt).padding(.vertical, 8.pt)
        .background(RoundedRectangle(cornerRadius: 8.pt).fill(Color.primary.opacity(0.035)))
        .disabled(store.running)
        .animation(KitMotion.slow, value: open)
    }

    private func value(_ s: Setting) -> String? { store.choices[group.id]?.values[s.flag] }

    @ViewBuilder private func field(_ s: Setting) -> some View {
        if s.flag == "--sheet", let sheets = info?.sheets, sheets.count > 0 {
            Picker(s.label, selection: Binding(get: { value(s) ?? sheets[0] }, set: { store.set(group.id, s.flag, $0 == sheets[0] ? nil : $0) })) {
                ForEach(sheets, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().fixedSize()
        } else if s.type == "int", let low = s.min, let high = s.max, high - low <= 100 {
            SliderField(low: low, high: high, value: value(s).flatMap(Int.init), standard: s.standard.flatMap(Int.init)) {
                store.set(group.id, s.flag, $0.map(String.init))
            }
        } else {
            TypedField(setting: s, start: value(s) ?? "") { store.set(group.id, s.flag, $0.isEmpty ? nil : $0) }
            if s.flag == "--page", let pages = info?.pages { Text("of \(pages)").font(.system(size: 11.pt)).foregroundStyle(.secondary) }
        }
    }
}

private struct SliderField: View {
    let low: Int, high: Int, value: Int?, standard: Int?, commit: (Int?) -> Void
    @State private var at: Double = 0
    @State private var held = false

    var body: some View {
        HStack(spacing: 8.pt) {
            Slider(value: $at, in: Double(low)...Double(high)) { editing in
                held = editing
                if !editing { commit(Int(at.rounded())) }
            }
            .frame(width: 160.pt)
            Text(held || value != nil ? "\(Int(at.rounded()))" : standard.map(String.init) ?? "Default")
                .font(.system(size: 11.pt)).monospacedDigit().foregroundStyle(value == nil && !held ? .secondary : .primary)
                .frame(width: 46.pt, alignment: .leading)
            if value != nil { IconButton(symbol: "arrow.uturn.backward", label: "Back to the default") { commit(nil) } }
        }
        .onAppear { at = Double(value ?? standard ?? (low + high) * 3 / 4) }
        .onChange(of: value) { _, v in if let v { at = Double(v) } }
    }
}

/// A number or a word. It is passed on once it can be: a number inside its range.
private struct TypedField: View {
    let setting: Setting
    let start: String
    let commit: (String) -> Void
    @State private var text = ""

    var body: some View {
        TextField(setting.standard ?? (setting.type == "int" ? "Default" : ""), text: $text)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 11.5.pt))
            .frame(width: (setting.type == "int" ? 90 : 190).pt)
            .onAppear { text = start }
            .onChange(of: start) { _, s in text = s }
            .onSubmit { pass() }
            .onChange(of: text) { _, _ in pass() }
            .accessibilityLabel(setting.label)
    }

    private func pass() {
        if setting.type == "int" {
            let digits = text.filter(\.isNumber)
            if digits != text { text = digits; return }
            if let n = Int(digits), n < setting.min ?? n || n > setting.max ?? n { return }
        }
        if text != start { commit(text) }
    }
}
