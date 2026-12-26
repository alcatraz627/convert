import ClaudeMacKit
import SwiftUI

/// What the file becomes, the few settings that matter for it, and what comes out different.
struct SidePanel: View {
    @ObservedObject var store: Store
    let actions: Actions

    var body: some View {
        if let item = store.item {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20.pt) {
                        targets(item)
                        if store.offer(item) != nil { settings(item) }
                    }
                    .padding(.horizontal, 14.pt).padding(.vertical, 16.pt)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicatorsFlash(trigger: store.choices[item.family]?.to)
                // What a person has to know before saving never scrolls away.
                if store.offer(item) != nil, let line = store.command(item.id) {
                    Rectangle().fill(Paint.line).frame(height: 1)
                    VStack(alignment: .leading, spacing: 12.pt) {
                        changes(item)
                        KitCommandBox(line, shown: short(line, item), lines: 3, copy: actions.copy)
                    }
                    .padding(14.pt)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    /// The line with the file by its name alone, and the home folder as a tilde.
    private func short(_ line: String, _ item: Item) -> String {
        line.replacingOccurrences(of: Shell.line([item.url.path]), with: Shell.line([item.name])).replacingOccurrences(of: NSHomeDirectory() + "/", with: "~/")
    }

    // MARK: What it becomes

    private func targets(_ item: Item) -> some View {
        // A few get a line each; many go two to a line.
        let list = store.targets(item.family), few = list.count < 5, n = store.items(item.family).filter { !store.cannot($0) }.count
        return section("Turn \(n > 1 ? item.family.words(n) : "it") into") {
            LazyVGrid(columns: few ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: 8.pt), GridItem(.flexible())], spacing: 8.pt) {
                ForEach(Array(list.enumerated()), id: \.element) { i, to in
                    let on = store.choices[item.family]?.to == to
                    let same = store.items(item.family).allSatisfy { store.catalog.format($0.url) == to }
                    let silent = item.family == .video && Formats.symbol(to) == "waveform"
                    Pick(id: to, key: i < 9 ? i + 1 : nil, on: on, wide: few, name: Names.format(to),
                         under: on ? item.made.map { Sizes.words($0.bytes) } : store.lastPick(item.family) == to ? "Last time" : same ? "Smaller" : silent ? "Sound only" : item.family == .picture && to == "gif" ? "256 colours" : Formats.purpose(to)) {
                        store.pick(item.family, to)
                    }
                    .disabled(store.saving)
                }
            }
        }
    }

    /// One format to press, with the key that does the same while the pointer is on it.
    private struct Pick: View {
        let id: String, key: Int?, on: Bool, wide: Bool, name: String, under: String?, act: () -> Void
        @State private var over = false
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 9.pt, style: .continuous)
            Button(action: act) {
                HStack(spacing: (wide ? 12 : 8).pt) {
                    FormatMark(id: id, tall: wide ? 36 : 28)
                    VStack(alignment: .leading, spacing: (wide ? 2 : 1).pt) {
                        Text(name).font(Paint.font(wide ? 14 : 13, .semibold)).foregroundStyle(Paint.ink)
                        if let under { Text(under).font(Paint.font(wide ? 12 : 11.5)).foregroundStyle(on ? Paint.app : Paint.ink3).monospacedDigit() }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, (wide ? 11 : 9).pt).frame(height: (wide ? 56 : 48).pt)
                .background(shape.fill(Paint.raised))
                .overlay(shape.fill(on ? Paint.app.opacity(0.12) : over ? Paint.hover : .clear))
                .overlay(shape.strokeBorder(on ? Paint.app : Paint.line, lineWidth: on ? 1.5 : 1))
                .overlay(alignment: .topTrailing) { if over, !on, enabled, let key { Text("\(key)").font(Paint.font(10.5, .medium)).foregroundStyle(Paint.ink3).monospacedDigit().padding(.top, 5.pt).padding(.trailing, 7.pt) } }
                .contentShape(Rectangle())
            }
            .buttonStyle(KitPressStyle(depth: 0.98)).onHover { over = $0 }
            .opacity(enabled ? 1 : 0.55)
            .animation(KitMotion.fast, value: on).animation(KitMotion.fast, value: over)
            .help(key.map { "Key \($0)" } ?? "")
            .accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    // MARK: Its settings

    @ViewBuilder private func settings(_ item: Item) -> some View {
        let all = store.catalog.settings(store.offer(item)!), flags = Set(all.map(\.flag)), family = item.family
        let sheets = store.sheets(item)?.filter { $0.cols > 0 } ?? []
        if flags.contains("--max-bytes") { SizeLimit(store: store, family: family, same: store.offer(item)!.sameKind) }
        if flags.contains("--sheet"), sheets.count > 1 {
            section("Sheets") {
                VStack(spacing: 0) {
                    ForEach(sheets, id: \.name) { s in
                        KitCheck(s.name, note: s.rows == 1 ? "1 row" : "\(s.rows.formatted()) rows", on: !item.without.contains(s.name)) { store.toggle(sheet: s.name) }
                    }
                }
            }
        }
        if flags.contains("--text") {
            section("Numbers") {
                VStack(spacing: 0) {
                    radio("As numbers", value(family, "--text") == nil) { store.set(family, "--text", nil) }
                    radio("As they are written", value(family, "--text") != nil) { store.set(family, "--text", "on") }
                }
            }
        }
        if flags.contains("--max-side"), !flags.contains("--max-bytes") {
            section("Longest side") {
                let now = value(family, "--max-side"), moving = store.choices[family]?.to == "gif", same = store.offer(item)?.sameKind ?? false
                VStack(spacing: 0) {
                    ForEach(moving ? ["1280", nil, "480", "320"] : (same ? [] : [nil]) + ["1920", "1280", "720", "480"], id: \.self) { n in
                        radio(n.map { "\($0) px" } ?? (moving ? "640 px" : "As it is"), note: n == nil && moving ? "Usual" : nil, now == n) { store.set(family, "--max-side", n) }
                    }
                }
            }
        }
        if flags.contains("--page"), let pages = item.made?.report.info.pages ?? nil, pages > 1 {
            let page = value(family, "--page").flatMap(Int.init) ?? 1
            section("Page") { KitStepper("\(page) of \(pages)", value: page, in: 1...pages) { store.set(family, "--page", $0 == 1 ? nil : String($0)) }.disabled(store.saving) }
        }
        // Where pictures go follows from where the file is saved.
        let shown: Set<String> = ["--media", "--max-bytes", "--sheet", "--all-sheets", "--text", "--max-side", "--page"]
        let more = all.filter { !shown.contains($0.flag) || $0.flag == "--max-side" && flags.contains("--max-bytes") }
        if !more.isEmpty { MoreSettings(store: store, family: family, settings: more).id("\(family)\(store.choices[family]?.to ?? "")") }
    }

    private func value(_ family: Family, _ flag: String) -> String? { store.choices[family]?.values[flag] }
    private func radio(_ title: String, note: String? = nil, _ on: Bool, _ act: @escaping () -> Void) -> some View { KitRadio(title, note: note, on: on, act: act).disabled(store.saving) }

    // MARK: What changes

    @ViewBuilder private func changes(_ item: Item) -> some View {
        let report = item.made?.report ?? (item.family == .table && !store.looking.contains(item.id) ? store.tables[item.id] : nil)
        if report == nil, item.busy { section("What changes") { ProgressView().controlSize(.small) } }
        if let report {
            section("What changes") {
                let list = (report.changes ?? []).sorted { Changed.loud($0) && !Changed.loud($1) }
                ViewThatFits(in: .vertical) {
                    lines(item, report, list)
                    ScrollView { lines(item, report, list).frame(maxWidth: .infinity, alignment: .leading) }
                }
                .frame(maxHeight: 150.pt)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private func lines(_ item: Item, _ report: Report, _ list: [Report.Change]) -> some View {
        VStack(alignment: .leading, spacing: 7.pt) {
            if list.isEmpty {
                mark("checkmark.circle.fill", Paint.green, item.family == .table || report.fidelity == "faithful" ? "Nothing changes" : "Nothing you would notice")
            }
            ForEach(list, id: \.text) { change in mark(Changed.loud(change) ? "exclamationmark.triangle.fill" : "circle.lefthalf.filled", Changed.loud(change) ? Paint.bad : Paint.amber, change.text) }
        }
    }
    private func mark(_ symbol: String, _ tint: Color, _ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8.pt) {
            Image(systemName: symbol).font(Paint.font(11.5)).foregroundStyle(tint).frame(width: 14.pt)
            Text(words).font(Paint.font(12.5)).foregroundStyle(Paint.ink).lineSpacing(Paint.t(2)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ inside: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8.pt) {
            KitHead(title)
            inside()
        }
    }
}

/// Which changes mean something of the file is not in the result.
enum Changed {
    static func loud(_ change: Report.Change) -> Bool {
        ["sheets_left_out", "frames_left_out", "pages_left_out", "pictures_missing", "no_text_found", "text_cut", "duplicate_keys_left_out", "formulas_without_result"].contains(change.code)
    }
}

/// "The form says under 500 KB."
private struct SizeLimit: View {
    @ObservedObject var store: Store
    let family: Family
    let same: Bool
    @State private var own = ""
    @State private var typing = false

    var body: some View {
        let now = store.choices[family]?.values["--max-bytes"].flatMap(Int.init), usual = [500_000, 1_000_000]
        VStack(alignment: .leading, spacing: 8.pt) {
            KitHead("Size")
            VStack(alignment: .leading, spacing: 0) {
                if !same { KitRadio("Full size", on: now == nil) { store.set(family, "--max-bytes", nil) } }
                ForEach(usual, id: \.self) { n in KitRadio("Under \(Sizes.words(Int64(n)))", on: now == n) { store.set(family, "--max-bytes", String(n)) } }
                HStack(spacing: 8.pt) {
                    KitRadio("Under", on: now.map { !usual.contains($0) } ?? false) { if own.isEmpty { own = "200" }; pass() }.fixedSize()
                    KitField("200", text: $own, right: true, height: 28, typing: { typing = $0 }, send: pass) { Text("KB").font(Paint.font(12)).foregroundStyle(Paint.ink3) }
                        .frame(width: 80.pt)
                        .onChange(of: own) { _, text in let digits = text.filter(\.isNumber); if digits != text || digits.count > 7 { own = String(digits.prefix(7)) }; if typing { store.typed = pass } }
                        .accessibilityLabel("Under, in KB")
                }
            }
            // Fitting a size takes a few seconds, so it waits for the typing to end.
            .task(id: own) { guard typing else { return }; try? await Task.sleep(for: .seconds(0.7)); if !Task.isCancelled { pass() } }
        }
        .disabled(store.saving)
        .onAppear { if let now, !usual.contains(now) { own = String(now / 1000) } }
        .onChange(of: now) { _, n in if let n, !usual.contains(n), !typing { own = String(n / 1000) } }
    }
    private func pass() {
        store.typed = nil
        if let n = Int(own.isEmpty ? "200" : own), n > 0, n < 10_000_000 { store.set(family, "--max-bytes", String(n * 1000)) }
    }
}

/// The rest of what the command takes, drawn from its own description.
private struct MoreSettings: View {
    @ObservedObject var store: Store
    let family: Family
    let settings: [Setting]
    @State private var open: Bool

    init(store: Store, family: Family, settings: [Setting]) {
        (self.store, self.family, self.settings) = (store, family, settings)
        _open = State(initialValue: settings.contains { store.choices[family]?.values[$0.flag] != nil })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8.pt) {
            Button { open.toggle() } label: {
                HStack(spacing: 6.pt) {
                    KitHead("More settings")
                    Image(systemName: "chevron.right").font(Paint.font(9, .bold)).foregroundStyle(Paint.ink3).rotationEffect(.degrees(open ? 90 : 0))
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityValue(open ? "Open" : "Closed")
            if open {
                VStack(alignment: .leading, spacing: 4.pt) {
                    ForEach(settings, id: \.flag) { s in
                        if s.type == "bool" {
                            KitCheck(s.label, on: value(s) != nil) { store.set(family, s.flag, value(s) == nil ? "on" : nil) }.help(s.flag)
                        } else {
                            HStack(spacing: 8.pt) {
                                Text(s.label).font(Paint.font(13)).foregroundStyle(Paint.ink2).help(s.flag)
                                Spacer(minLength: 4.pt)
                                TypedField(store: store, setting: s, start: value(s) ?? "") { store.set(family, s.flag, $0.isEmpty ? nil : $0) }
                            }
                        }
                    }
                }
            }
        }
        .disabled(store.saving)
        .animation(KitMotion.slow, value: open)
    }
    private func value(_ s: Setting) -> String? { store.choices[family]?.values[s.flag] }
}

/// A number or a word. It is passed on once the typing stops and a number is in its range.
private struct TypedField: View {
    let store: Store
    let setting: Setting
    let start: String
    let commit: (String) -> Void
    @State private var text = ""

    var body: some View {
        KitField(setting.standard ?? "", text: $text, right: setting.type == "int", height: 28, send: pass) { EmptyView() }
            .frame(width: 92.pt)
            .onAppear { text = start }
            .onChange(of: start) { _, s in text = s }
            .onChange(of: text) { _, now in if now != start { store.typed = pass } }
            .task(id: text) { try? await Task.sleep(for: .seconds(0.7)); if !Task.isCancelled { pass() } }
            .accessibilityLabel(setting.label)
    }

    private func pass() {
        store.typed = nil
        if setting.type == "int" {
            let digits = text.filter(\.isNumber)
            if digits != text { text = digits; return }
            if let n = Int(digits), n < setting.min ?? n || n > setting.max ?? n { return }
        }
        if text != start { commit(text) }
    }
}
