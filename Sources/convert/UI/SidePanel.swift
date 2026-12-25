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
                    VStack(alignment: .leading, spacing: 18.pt) {
                        targets(item)
                        if store.offer(item) != nil { settings(item) }
                    }
                    .padding(.horizontal, 16.pt).padding(.vertical, 14.pt)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicatorsFlash(trigger: store.choices[item.family]?.to)
                // What a person has to know before saving never scrolls away.
                if store.offer(item) != nil, let line = store.command(item.id) {
                    Divider()
                    VStack(alignment: .leading, spacing: 10.pt) {
                        changes(item)
                        Button { actions.copy(line) } label: { Label("Copy command", systemImage: "doc.on.doc") }
                            .buttonStyle(FlatButton(tint: .secondary)).help(line).padding(.leading, -8.pt)
                    }
                    .padding(.horizontal, 16.pt).padding(.top, 12.pt).padding(.bottom, 8.pt)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: What it becomes

    private func targets(_ item: Item) -> some View {
        let list = store.targets(item.family), n = store.items(item.family).filter { !store.cannot($0) }.count
        return section("Turn \(n > 1 ? item.family.words(n) : "it") into") {
            VStack(spacing: 1.pt) {
                ForEach(Array(list.enumerated()), id: \.element) { i, to in
                    let on = store.choices[item.family]?.to == to
                    let same = store.items(item.family).allSatisfy { store.catalog.format($0.url) == to }
                    Pick(on: on, title: same ? "\(Names.format(to)), smaller" : Names.format(to) + (item.family == .video && ["m4a", "mp3", "wav"].contains(to) ? ", sound only" : ""),
                         aside: on ? item.made.map { Sizes.words($0.bytes) } : store.lastPick(item.family) == to ? "last time" : nil) {
                        store.pick(item.family, to)
                    }
                    .help(i < 9 ? "Key \(i + 1)" : "")
                    .disabled(store.saving)
                }
            }
            .padding(.horizontal, -8.pt)
        }
    }

    private struct Pick: View {
        let on: Bool, title: String, aside: String?, act: () -> Void
        @State private var over = false
        var body: some View {
            Button(action: act) {
                HStack {
                    Text(title).font(.system(size: 13.pt, weight: on ? .semibold : .regular)).lineLimit(1)
                    Spacer(minLength: 4.pt)
                    if let aside { Text(aside).font(.system(size: 12.pt)).foregroundStyle(.secondary).monospacedDigit().fixedSize() }
                }
                .padding(.horizontal, 8.pt).frame(height: 27.pt)
                .background(RoundedRectangle(cornerRadius: 6.pt).fill(on ? Color.accentColor.opacity(0.2) : Color.primary.opacity(over ? 0.06 : 0)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).onHover { over = $0 }
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    // MARK: Its settings

    @ViewBuilder private func settings(_ item: Item) -> some View {
        let all = store.catalog.settings(store.offer(item)!), flags = Set(all.map(\.flag)), family = item.family
        let sheets = store.sheets(item)?.filter { $0.cols > 0 } ?? []
        if flags.contains("--max-bytes") { SizeLimit(store: store, family: family, same: store.offer(item)!.sameKind) }
        if flags.contains("--sheet"), sheets.count > 1 {
            section("Sheets") {
                ForEach(sheets, id: \.name) { s in
                    Toggle(isOn: Binding(get: { !item.without.contains(s.name) }, set: { _ in store.toggle(sheet: s.name) })) {
                        HStack { Text(s.name).lineLimit(1).truncationMode(.middle); Spacer(minLength: 4.pt); Text(s.rows == 1 ? "1 row" : "\(s.rows) rows").foregroundStyle(.secondary).monospacedDigit().fixedSize() }
                            .font(.system(size: 13.pt)).frame(maxWidth: .infinity)
                    }
                    .toggleStyle(.checkbox)
                }
            }
        }
        if flags.contains("--text") {
            section("Numbers") {
                radio("As numbers", value(family, "--text") == nil) { store.set(family, "--text", nil) }
                radio("As they are written", value(family, "--text") != nil) { store.set(family, "--text", "on") }
            }
        }
        if flags.contains("--max-side"), !flags.contains("--max-bytes") {
            section("Longest side") {
                let now = value(family, "--max-side")
                if store.choices[family]?.to == "gif" {
                    ForEach(["1280", nil, "480", "320"], id: \.self) { n in radio(n.map { "\($0) px" } ?? "640 px, usual", now == n) { store.set(family, "--max-side", n) } }
                } else {
                    if !(store.offer(item)?.sameKind ?? false) { radio("As it is", now == nil) { store.set(family, "--max-side", nil) } }
                    ForEach(["1920", "1280", "720", "480"], id: \.self) { n in radio("\(n) px", now == n) { store.set(family, "--max-side", n) } }
                }
            }
        }
        if flags.contains("--page"), let pages = item.made?.report.info.pages ?? nil, pages > 1 {
            let page = value(family, "--page").flatMap(Int.init) ?? 1
            section("Page") {
                Stepper(value: Binding(get: { page }, set: { store.set(family, "--page", $0 == 1 ? nil : String($0)) }), in: 1...pages) { Text("\(page) of \(pages)").font(.system(size: 13.pt)).monospacedDigit() }
            }
        }
        // Where pictures go follows from where the file is saved.
        let shown: Set<String> = ["--media", "--max-bytes", "--sheet", "--all-sheets", "--text", "--max-side", "--page"]
        let more = all.filter { !shown.contains($0.flag) || $0.flag == "--max-side" && flags.contains("--max-bytes") }
        if !more.isEmpty { MoreSettings(store: store, family: family, settings: more).id("\(family)\(store.choices[family]?.to ?? "")") }
    }

    private func value(_ family: Family, _ flag: String) -> String? { store.choices[family]?.values[flag] }
    private func radio(_ title: String, _ on: Bool, _ act: @escaping () -> Void) -> some View { Radio(title: title, on: on, act: act).disabled(store.saving) }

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
        VStack(alignment: .leading, spacing: 6.pt) {
                if list.isEmpty {
                    mark("checkmark", Theme.green, item.family == .table || report.fidelity == "faithful" ? "Nothing changes" : "Nothing you would notice")
                }
                ForEach(list, id: \.text) { change in mark(Changed.loud(change) ? "exclamationmark.triangle.fill" : "exclamationmark.triangle", Changed.loud(change) ? Theme.red : Theme.amber, change.text) }
        }
    }
    private func mark(_ symbol: String, _ tint: Color, _ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7.pt) {
            Image(systemName: symbol).font(.system(size: 11.pt)).foregroundStyle(tint).frame(width: 14.pt)
            Text(words).font(.system(size: 13.pt)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ inside: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 7.pt) {
            Text(title).font(.system(size: 12.5.pt, weight: .semibold)).foregroundStyle(.secondary)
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

struct Radio: View {
    let title: String, on: Bool, act: () -> Void
    var body: some View {
        Button(action: act) {
            HStack(spacing: 8.pt) {
                ZStack {
                    Circle().strokeBorder(on ? Color.accentColor : Color.primary.opacity(0.3), lineWidth: (on ? 5 : 1.3).pt).frame(width: 15.pt, height: 15.pt)
                }
                Text(title).font(.system(size: 13.pt))
                Spacer(minLength: 0)
            }
            .frame(height: 22.pt).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// "The form says under 500 KB."
private struct SizeLimit: View {
    @ObservedObject var store: Store
    let family: Family
    let same: Bool
    @State private var own = ""
    @FocusState private var typing: Bool

    var body: some View {
        let now = store.choices[family]?.values["--max-bytes"].flatMap(Int.init), usual = [500_000, 1_000_000]
        VStack(alignment: .leading, spacing: 7.pt) {
            Text("Size").font(.system(size: 12.5.pt, weight: .semibold)).foregroundStyle(.secondary)
            if !same { Radio(title: "Full size", on: now == nil) { store.set(family, "--max-bytes", nil) } }
            ForEach(usual, id: \.self) { n in Radio(title: "Under \(Sizes.words(Int64(n)))", on: now == n) { store.set(family, "--max-bytes", String(n)) } }
            HStack(spacing: 6.pt) {
                Radio(title: "Under", on: now.map { !usual.contains($0) } ?? false) { typing = true; pass() }.fixedSize()
                TextField("200", text: $own).textFieldStyle(.roundedBorder).font(.system(size: 13.pt)).multilineTextAlignment(.trailing).frame(width: 66.pt).focused($typing)
                    .onSubmit { pass(); typing = false }
                    .onChange(of: own) { _, text in let digits = text.filter(\.isNumber); if digits != text || digits.count > 7 { own = String(digits.prefix(7)) }; if typing { store.typed = pass } }
                    .accessibilityLabel("Under, in KB")
                Text("KB").font(.system(size: 13.pt)).foregroundStyle(.secondary)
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
                HStack(spacing: 5.pt) {
                    Text("More").font(.system(size: 12.5.pt, weight: .semibold)).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.system(size: 9.pt, weight: .bold)).foregroundStyle(.secondary).rotationEffect(.degrees(open ? 90 : 0))
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityValue(open ? "Open" : "Closed")
            if open {
                ForEach(settings, id: \.flag) { s in
                    if s.type == "bool" {
                        Toggle(isOn: Binding(get: { value(s) != nil }, set: { store.set(family, s.flag, $0 ? "on" : nil) })) { Text(s.label).font(.system(size: 13.pt)) }
                            .toggleStyle(.checkbox).help(s.flag)
                    } else {
                        HStack(spacing: 6.pt) {
                            Text(s.label).font(.system(size: 13.pt)).help(s.flag)
                            Spacer(minLength: 4.pt)
                            TypedField(store: store, setting: s, start: value(s) ?? "") { store.set(family, s.flag, $0.isEmpty ? nil : $0) }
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
        TextField(setting.standard ?? "", text: $text)
            .textFieldStyle(.roundedBorder).font(.system(size: 13.pt)).frame(width: 84.pt)
            .onAppear { text = start }
            .onChange(of: start) { _, s in text = s }
            .onSubmit { pass() }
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
