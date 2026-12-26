import ClaudeMacKit
import SwiftUI

/// The one window: the file, what it becomes, and where it goes. Settings takes the whole of it, and gives it back.
struct MainView: View {
    @ObservedObject var store: Store
    let actions: Actions
    @ObservedObject private var place = WindowPlace.shared
    @State private var over = false

    var body: some View {
        ZStack {
            if place.showing { SettingsRoom(store: store, actions: actions).transition(.opacity) }
            else { front.transition(.opacity) }
        }
        .animation(KitMotion.fast, value: place.showing)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Paint.side)
        .overlay {
            if over, !store.items.isEmpty {
                RoundedRectangle(cornerRadius: 12.pt, style: .continuous).strokeBorder(Paint.app, lineWidth: 3.pt).background(Paint.app.opacity(0.06)).allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in place.showing = false; store.add(urls); return true } isTargeted: { over = $0 }
        .animation(KitMotion.fast, value: over)
        .ignoresSafeArea()
    }

    private var front: some View {
        VStack(spacing: 0) {
            Bar(store: store, actions: actions)
            Rectangle().fill(Paint.line).frame(height: 1)
            if store.loaded, store.catalog.isEmpty { NoCommands(store: store, actions: actions) }
            else if store.items.isEmpty { Start(store: store, actions: actions, over: over) }
            else {
                HStack(spacing: 0) {
                    if store.many {
                        FileList(store: store).frame(width: 286.pt).background(Paint.ground)
                        Rectangle().fill(Paint.line).frame(width: 1)
                    }
                    if store.finished, store.many, !store.browsing { Outcome(store: store, actions: actions) }
                    else {
                        Stage(store: store, actions: actions)
                        if let item = store.item, item.family != .other {
                            Rectangle().fill(Paint.line).frame(width: 1)
                            SidePanel(store: store, actions: actions).frame(width: 288.pt).background(Paint.ground)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
                if !store.unwanted.isEmpty { AlsoMade(store: store) }
                if store.many || store.item?.family != .other {
                    Rectangle().fill(Paint.line).frame(height: 1)
                    Foot(store: store, actions: actions)
                }
            }
        }
    }
}

private struct Bar: View {
    @ObservedObject var store: Store
    let actions: Actions
    var body: some View {
        HStack(spacing: 4.pt) {
            Text(store.many ? "\(store.items.count) files" : "mac-convert").font(Paint.font(13.5, .semibold)).foregroundStyle(Paint.ink).monospacedDigit().padding(.trailing, 6.pt)
            if !store.problems.isEmpty, !store.catalog.isEmpty {
                Button { actions.settings() } label: { Label(store.problems.count == 1 ? "1 command missing" : "\(store.problems.count) commands missing", systemImage: "exclamationmark.triangle") }
                    .buttonStyle(KitButton(.soft, tint: Paint.amber)).help(store.problems.map { "\($0.key): \($0.value)" }.sorted().joined(separator: "\n"))
            }
            Spacer()
            if !store.items.isEmpty {
                Button { store.close() } label: { Label(store.many ? "Close files" : "Close file", systemImage: "xmark") }
                    .buttonStyle(KitButton()).disabled(store.saving).help("Esc")
                Button { actions.choose(store) } label: { Label("Add files", systemImage: "plus") }
                    .buttonStyle(KitButton()).disabled(store.saving).help("\u{2318}O")
            }
            KitIconButton("gearshape", "Settings (\u{2318},)") { actions.settings() }
        }
        .padding(.leading, 86).padding(.trailing, 12.pt)    // clear of the three window buttons
        .frame(height: 46.pt)
    }
}

// MARK: Before any file

private struct Start: View {
    @ObservedObject var store: Store
    let actions: Actions
    let over: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16.pt, style: .continuous)
        HStack(alignment: .top, spacing: 24.pt) {
            VStack(spacing: 22.pt) {
                Fan(open: over)
                VStack(spacing: 6.pt) {
                    Text(over ? "Let go" : "Drop files or a folder").font(Paint.font(22, .semibold)).tracking(-0.2).foregroundStyle(Paint.ink)
                    Text("Tables, documents, pictures, sound, video").font(Paint.font(13.5)).foregroundStyle(Paint.ink2)
                }
                HStack(spacing: 8.pt) {
                    Button { actions.choose(store) } label: { Label("Choose files", systemImage: "folder") }.buttonStyle(KitButton(.main)).help("\u{2318}O")
                    Button { store.paste(actions.board, into: actions.pasteFolder()) } label: { Label("Paste", systemImage: "doc.on.clipboard").frame(minHeight: 32.pt) }
                        .buttonStyle(KitButton(.soft)).help("A file or a picture (\u{2318}V)")
                }
                if let note = store.note { KitChip(note, tint: Paint.amber, symbol: "exclamationmark.triangle") }
            }
            .padding(.bottom, 14.pt)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(shape.fill(Paint.ground)).background(shape.fill(Paint.app.opacity(over ? 0.10 : 0)))
            .overlay(shape.strokeBorder(over ? Paint.app : Paint.ink3.opacity(0.42), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
            if !store.recent.isEmpty { recent.frame(width: 372.pt) }
        }
        .frame(maxWidth: 1080.pt, maxHeight: 560.pt)
        .padding(20.pt)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(KitMotion.move, value: over)
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 9.pt) {
            KitHead("Recent").padding(.leading, 4.pt)
            VStack(spacing: 0) {
                ForEach(store.recent) { past in
                    RecentRow(store: store, past: past)
                    if past.id != store.recent.last?.id { Rectangle().fill(Paint.line).frame(height: 1).padding(.leading, 76.pt) }
                }
            }
            .modifier(KitCard(radius: 12))
            Spacer(minLength: 0)
        }
    }
}

private struct RecentRow: View {
    @ObservedObject var store: Store
    let past: Past
    @State private var over = false
    var body: some View {
        let there = past.files.contains { FileManager.default.fileExists(atPath: $0) }
        let from = past.files.first.map { Catalog.ending(URL(fileURLWithPath: $0)) } ?? "", to = Family.allCases.lazy.compactMap { past.choices[$0]?.to }.first ?? ""
        Button { store.again(past) } label: {
            HStack(spacing: 12.pt) {
                // What it was, half under what it became.
                ZStack(alignment: .leading) {
                    FormatMark(id: from, tall: 34).opacity(0.75)
                    FormatMark(id: to, tall: 34).background(Rectangle().fill(Paint.raised).padding(1)).offset(x: 20.pt, y: 4.pt)
                }
                .frame(width: 50.pt, alignment: .leading).padding(.bottom, 4.pt)
                VStack(alignment: .leading, spacing: 2.pt) {
                    Text(past.title).font(Paint.font(13, .medium)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle)
                    Text(there ? "\(Sizes.day(past.at)), \(past.place.said)" : "File gone").font(Paint.font(12)).foregroundStyle(there ? Paint.ink3 : Paint.amber).lineLimit(1)
                }
                Spacer(minLength: 4.pt)
                if there { Label("Again", systemImage: "arrow.clockwise").font(Paint.font(12.5, .medium)).foregroundStyle(over ? Paint.app : Paint.ink3).fixedSize() }
            }
            .padding(.horizontal, 13.pt).frame(height: 58.pt)
            .background(over && there ? Paint.hover : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!there).onHover { over = $0 }
        .animation(KitMotion.fast, value: over)
        .help(past.files.count == 1 ? past.files[0] : past.files.prefix(12).joined(separator: "\n"))
        .contextMenu { Button("Forget this") { store.forget(past) } }
    }
}

/// Three files fanned out; they spread as one is held over the window.
struct Fan: View {
    let open: Bool
    var body: some View {
        ZStack {
            page("xlsx").rotationEffect(.degrees(open ? -16 : -10)).offset(x: (open ? -98 : -78).pt, y: 11.pt)
            page("png").rotationEffect(.degrees(open ? 16 : 10)).offset(x: (open ? 98 : 78).pt, y: 11.pt)
            page("pdf").offset(y: (open ? -12 : -2).pt)
        }
        .frame(height: 122.pt)
        .accessibilityHidden(true)
    }
    private func page(_ id: String) -> some View { FormatMark(id: id, tall: 104).shadow(color: Paint.both(0x000000, 0x000000, 0.10, 0.28), radius: 6.pt, y: 4.pt) }
}

/// No command answered: what is wrong and the line that fixes it.
private struct NoCommands: View {
    @ObservedObject var store: Store
    let actions: Actions
    var body: some View {
        KitEmpty("terminal", "The converters are missing", tint: Paint.amber) {
            VStack(spacing: 14.pt) {
                VStack(spacing: 0) {
                    let all = store.problems.sorted { $0.key < $1.key }
                    ForEach(all, id: \.key) { tool, why in
                        HStack { Text(tool).font(Paint.font(12.5, .medium, mono: true)).foregroundStyle(Paint.ink); Spacer(); Text(why).font(Paint.font(12.5)).foregroundStyle(Paint.ink2) }
                            .padding(.horizontal, 14.pt).frame(height: 36.pt)
                        if tool != all.last?.key { Rectangle().fill(Paint.line).frame(height: 1).padding(.leading, 14.pt) }
                    }
                }
                .modifier(KitCard())
                KitCommandBox(Tools.installLine, lines: 2, copy: actions.copy)
                Button { store.load() } label: { Label("Look again", systemImage: "arrow.clockwise") }.buttonStyle(KitButton(.main))
            }
            .frame(width: 420.pt)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: Many files

/// The files by kind, those that cannot be converted first, one pick a kind.
struct FileList: View {
    @ObservedObject var store: Store
    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1.pt) {
                    ForEach(lines) { line in
                        switch line {
                        case .head(let title, let family): head(title, family)
                        case .file(let item): FileLine(store: store, item: item)
                        }
                    }
                }
                .padding(.horizontal, 8.pt).padding(.bottom, 12.pt)
            }
            .onChange(of: store.selected) { _, id in if let id { scroll.scrollTo(id.uuidString) } }
        }
    }

    /// One list, so a file that moves to another group is the same row and not a stale copy of it.
    private enum Line: Identifiable {
        case head(String, Family?), file(Item)
        var id: String {
            switch self {
            case .head(_, let family): return family.map { "\($0)" } ?? "cannot"
            case .file(let item): return item.id.uuidString
            }
        }
    }
    private var lines: [Line] {
        let bad = store.items.filter(store.cannot)
        var out: [Line] = bad.isEmpty ? [] : [.head(bad.count == 1 ? "1 cannot be converted" : "\(bad.count) cannot be converted", nil)] + bad.map { .file($0) }
        for family in Family.allCases {
            let good = store.items(family).filter { !store.cannot($0) }
            if !good.isEmpty { out += [.head(family.words(good.count), family)] + good.map { .file($0) } }
        }
        return out
    }

    private func head(_ title: String, _ family: Family?) -> some View {
        HStack(spacing: 8.pt) {
            KitHead(title)
            Spacer(minLength: 4.pt)
            if let family {
                let to = store.choices[family]?.to
                Image(systemName: "arrow.right").font(Paint.font(10.5, .semibold)).foregroundStyle(Paint.ink3)
                KitPop(to.map(Names.format) ?? "Choose", symbol: to.map(Formats.symbol), tint: to.map(Formats.tint)) {
                    ForEach(store.targets(family), id: \.self) { id in
                        Button { store.pick(family, id) } label: { if id == to { Label(Names.format(id), systemImage: "checkmark") } else { Text(Names.format(id)) } }
                    }
                    if to != nil { Divider(); Button("Leave out") { store.pick(family, nil) } }
                }
                .fixedSize().disabled(store.saving).accessibilityLabel("Becomes")
            }
        }
        .padding(.leading, 8.pt).padding(.trailing, 4.pt).padding(.top, 14.pt).padding(.bottom, 6.pt)
    }
}

private struct FileLine: View {
    @ObservedObject var store: Store
    let item: Item
    @State private var over = false
    var body: some View {
        // Over the results no one file is on show.
        let on = store.selected == item.id && !(store.finished && !store.browsing)
        let removes = over && !store.saving && !store.finished && item.saved.isEmpty
        Button { store.select(item.id) } label: { face(on, removes) }
            .buttonStyle(.plain)
            .overlay(alignment: .trailing) { if removes { KitIconButton("xmark", "Take off the list") { store.remove(item.id) }.padding(.trailing, 5.pt) } }
            .onHover { over = $0 }
            .help(item.url.path)
            .accessibilityAddTraits(on ? .isSelected : [])
    }
    private func face(_ on: Bool, _ removes: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8.pt, style: .continuous)
        return HStack(spacing: 9.pt) {
            FormatMark(id: Catalog.ending(item.url), tall: 26)
            VStack(alignment: .leading, spacing: 1.5.pt) {
                Text(item.name).font(Paint.font(13, on ? .medium : .regular)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle)
                if let why { Text(why.words).font(Paint.font(11.5)).foregroundStyle(why.bad ? Paint.amber : Paint.ink3).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 2.pt)
            if removes { Color.clear.frame(width: 24.pt, height: 1) }
            else if !item.saved.isEmpty { Tick() }
            else if case .running = item.making { ProgressView().controlSize(.small) }
            else { Text(Sizes.words(item.made?.bytes ?? item.bytes)).font(Paint.font(12)).foregroundStyle(Paint.ink3).monospacedDigit().fixedSize() }
        }
        .padding(.leading, 8.pt).padding(.trailing, 10.pt).padding(.vertical, 5.pt).frame(minHeight: 38.pt)
        .background(shape.fill(on ? Paint.app.opacity(0.15) : over ? Paint.hover : .clear).overlay(shape.strokeBorder(Paint.app.opacity(on ? 0.35 : 0), lineWidth: 1)))
        .contentShape(Rectangle())
    }
    private var why: (words: String, bad: Bool)? {
        if let trouble = item.trouble { return (trouble, true) }
        switch item.making {
        case .refused(let r): return (r.message, true)
        case .already(let words): return (words, false)
        case .left(let words): return (words, true)
        case .stopped: return ("Stopped", false)
        default: return item.family == .other && store.loaded ? ("No conversion for \(item.url.pathExtension.isEmpty ? "a file with no ending" : "." + Catalog.ending(item.url))", true) : nil
        }
    }
}

/// After many: what was not saved first, then what was.
private struct Outcome: View {
    @ObservedObject var store: Store
    let actions: Actions
    var body: some View {
        let done = store.order.filter { !$0.saved.isEmpty }, not = store.order.filter { $0.saved.isEmpty && !passed($0) }
        let passed = store.order.filter(passed).count
        let under = (not.isEmpty ? [] : ["\(not.count) not saved"]) + (passed == 0 ? [] : [passed == 1 ? "1 file had nothing picked" : "\(passed) files had nothing picked"])
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14.pt) {
                HStack(spacing: 13.pt) {
                    KitTile(done.isEmpty ? "exclamationmark.triangle" : "checkmark", done.isEmpty ? Paint.amber : Paint.green, side: 46)
                    VStack(alignment: .leading, spacing: 3.pt) {
                        Text("\(done.count) saved").font(Paint.font(20, .semibold)).foregroundStyle(Paint.ink)
                        Text(under.isEmpty ? Sizes.words(done.reduce(0) { $0 + ($1.made?.bytes ?? 0) }) : under.joined(separator: ", ")).font(Paint.font(13)).foregroundStyle(Paint.ink2)
                    }
                    .monospacedDigit()
                }
                .padding(.bottom, 2.pt)
                if !not.isEmpty {
                    KitSettings("Not saved") {
                        ForEach(not) { item in
                            line(Catalog.ending(item.url), item.name, reason(item), Paint.amber) {
                                Button { actions.reveal([item.url]) } label: { Label("Show", systemImage: "folder") }.buttonStyle(KitButton())
                            }
                        }
                    }
                }
                if !done.isEmpty {
                    KitSettings(not.isEmpty ? nil : "Saved") {
                        ForEach(done) { item in
                            let loss = item.made?.report.changes?.first(where: Changed.loud)?.text
                            line(item.saved[0].pathExtension.lowercased(), item.saved.count == 1 ? item.saved[0].lastPathComponent : "\(item.stem), \(item.saved.count) files", loss, Paint.amber) {
                                Text(Sizes.words(item.made?.bytes ?? 0)).font(Paint.font(12.5)).foregroundStyle(Paint.ink2).monospacedDigit()
                                Button { if let f = item.saved.first { actions.open(f) } } label: { Label("Open", systemImage: "arrow.up.forward.square") }.buttonStyle(KitButton())
                            }
                        }
                    }
                }
            }
            .padding(20.pt).frame(maxWidth: 760.pt).frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
    }
    /// Files of a kind left out on purpose are no failure.
    private func passed(_ item: Item) -> Bool {
        guard item.saved.isEmpty, item.trouble == nil, item.family != .other else { return false }
        if case .already = item.making { return true }
        return item.making == .idle
    }
    private func line<C: View>(_ id: String, _ name: String, _ under: String?, _ tint: Color, @ViewBuilder _ rest: () -> C) -> some View {
        HStack(spacing: 11.pt) {
            FormatMark(id: id, tall: 28)
            VStack(alignment: .leading, spacing: 2.pt) {
                Text(name).font(Paint.font(13, .medium)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle)
                if let under { Text(under).font(Paint.font(12)).foregroundStyle(tint).lineLimit(2) }
            }
            Spacer(minLength: 6.pt)
            rest()
        }
        .padding(.leading, 12.pt).padding(.trailing, 8.pt).padding(.vertical, 7.pt).frame(minHeight: 46.pt)
    }
    private func reason(_ item: Item) -> String {
        if let trouble = item.trouble { return trouble }
        switch item.making {
        case .refused(let r): return r.message
        case .left(let words): return words
        case .stopped: return "Stopped"
        case .made: return "Not saved"
        default: return "No conversion"
        }
    }
}

// MARK: The foot

/// A result saved before the choice changed. Kept unless told otherwise.
private struct AlsoMade: View {
    @ObservedObject var store: Store
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Paint.line).frame(height: 1)
            HStack(spacing: 9.pt) {
                if store.unwanted.count == 1 { FormatMark(id: store.unwanted[0].pathExtension.lowercased(), tall: 24) }
                Text("Also made").font(Paint.font(13)).foregroundStyle(Paint.ink2)
                Text(store.unwanted.count == 1 ? store.unwanted[0].lastPathComponent : "\(store.unwanted.count) files").font(Paint.font(13, .medium)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle)
                    .help(store.unwanted.map(\.path).joined(separator: "\n"))
                Spacer()
                Button { store.putInTrash() } label: { Label("Move to Trash", systemImage: "trash") }.buttonStyle(KitButton(over: Paint.bad))
                Button { store.keepBoth() } label: { Text("Keep") }.buttonStyle(KitButton(.soft))
            }
            .padding(.horizontal, 16.pt).frame(height: 44.pt)
            .background(Paint.amber.opacity(0.10))
        }
    }
}

private struct Foot: View {
    @ObservedObject var store: Store
    let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let note = store.note {
                Label(note, systemImage: "exclamationmark.triangle").font(Paint.font(12.5)).foregroundStyle(Paint.amber).lineLimit(2).padding(.top, 11.pt)
            }
            HStack(spacing: 9.pt) {
                if store.finished { saved } else if store.saving, store.many || store.working { progress } else { form }
            }
            .frame(height: 62.pt)
        }
        .padding(.horizontal, 16.pt)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Paint.ground)
    }

    @ViewBuilder private var form: some View {
        if store.many { Text("Save in").font(Paint.font(13)).foregroundStyle(Paint.ink2) }
        else if let item = store.item {
            let to = store.offer(item)?.pair.to, n = item.made?.files.count ?? 1
            KitField("Name", text: $store.name, height: 32, joined: true, typing: { on in
                // A first click is to write another name, as in Finder. After the click has put its own mark in the text.
                if on { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { NSApp.windows.lazy.compactMap { $0.firstResponder as? NSTextView }.first(where: \.isFieldEditor)?.selectAll(nil) } }
            }, send: store.save) {
                if let to { Text(n > 1 ? "\(n) .\(to) files" : "." + store.ending(item, to)).font(Paint.font(13)).foregroundStyle(Paint.ink3).fixedSize() }
            }
            .frame(width: 250.pt)
        }
        PlacePicker(store: store, actions: actions)
        if let taken = store.takenName { KitChip("As \(taken)", tint: Paint.slate).help("The name is taken there") }
        Spacer()
        let n = store.ready.count
        if store.many, n > 0, !store.unpicked.isEmpty { KitChip("Nothing picked for \(store.unpicked.formatted(.list(type: .and)))", tint: Paint.amber) }
        if n == 0, let why { Text(why).font(Paint.font(13)).foregroundStyle(Paint.ink3) }
        Button { store.save() } label: { Text(store.many && n > 0 ? "Save \(n == 1 ? "1 file" : "\(n) files")" : "Save") }
            .buttonStyle(KitButton(.main)).disabled(n == 0).help("Return")
    }
    private var why: String? {
        if !store.loaded { return "Reading" }
        guard !store.many, let item = store.item else { return "Choose what they become" }
        if item.family == .other { return nil }
        return item.making == .idle ? "Pick what it becomes" : nil
    }

    @ViewBuilder private var progress: some View {
        let p = store.progress
        KitBar(Double(p.done) / Double(max(p.of, 1)), Paint.app, height: 6).frame(width: 260.pt)
        Text("\(p.done) of \(p.of)").font(Paint.font(13, .semibold)).foregroundStyle(Paint.ink).monospacedDigit()
        Spacer()
        Button { store.stop() } label: { Label("Stop", systemImage: "stop.circle") }.buttonStyle(KitButton(.soft)).help("Esc")
    }

    @ViewBuilder private var saved: some View {
        let files = store.items.flatMap(\.saved), folder = files.first?.deletingLastPathComponent()
        // Several files can be dragged only as a folder that holds them and nothing else.
        let dragged = files.count == 1 ? files[0] : store.place == .fresh && store.many ? folder : nil
        let title = store.many ? (store.place == .beside ? "\(files.count) files" : "\(folder?.lastPathComponent ?? ""), \(files.count) files") : files.count == 1 ? files[0].lastPathComponent : "\(store.name), \(files.count) files"
        let under = store.many ? (store.place == .fresh ? "In Downloads" : "") : store.place.said.prefix(1).uppercased() + store.place.said.dropFirst()
        let named = HStack(spacing: 10.pt) {
            FormatMark(id: files.first?.pathExtension.lowercased() ?? "", tall: 34)
            VStack(alignment: .leading, spacing: 2.pt) {
                HStack(spacing: 6.pt) { Text(title).font(Paint.font(13.5, .semibold)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle); Tick() }
                Text(under.isEmpty ? "Saved" : "Saved \(under.prefix(1).lowercased() + under.dropFirst())").font(Paint.font(12)).foregroundStyle(Paint.ink2).lineLimit(1)
            }
        }
        if let dragged { named.contentShape(Rectangle()).draggable(dragged) { Label(dragged.lastPathComponent, systemImage: "doc") }.help("Drag it anywhere") } else { named }
        Spacer()
        if store.browsing { Button { store.browsing = false } label: { Label("Results", systemImage: "list.bullet") }.buttonStyle(KitButton()) }
        Button { actions.reveal(files) } label: { Label("Show in Finder", systemImage: "folder") }.buttonStyle(KitButton()).help("\u{2318}R")
        if files.count == 1 { Button { actions.open(files[0]) } label: { Label("Open", systemImage: "arrow.up.forward.square") }.buttonStyle(KitButton()) }
        Button { actions.copy(files: files) } label: { Label(files.count == 1 ? "Copy file" : "Copy files", systemImage: "doc.on.doc") }.buttonStyle(KitButton()).help("\u{2318}C")
        Button { store.close() } label: { Text(store.many ? "Next files" : "Next file") }.buttonStyle(KitButton(.main)).help("Return")
    }
}

/// Where the result goes, by name; any folder through the chooser.
private struct PlacePicker: View {
    @ObservedObject var store: Store
    let actions: Actions
    var body: some View {
        KitPop(store.many && store.place == .beside ? "Beside the originals" : store.place.words, symbol: "folder", height: 32) {
            ForEach(places, id: \.self) { place in
                Button { store.place = place } label: { if place == store.place { Label(place.words, systemImage: "checkmark") } else { Text(place.words) } }
            }
            Divider()
            Button("Choose a folder\u{2026}") { if let url = actions.folder() { store.place = .folder(url.path) } }
        }
        .fixedSize()
        .help(store.item.flatMap { store.folder(for: $0, make: false)?.path } ?? "")
        .accessibilityLabel("Save in")
    }
    private var places: [Place] {
        var all: [Place] = store.many ? [.fresh, .beside, .downloads, .desktop] : [.beside, .downloads, .desktop]
        if case .folder = store.place { all.append(store.place) }
        return all
    }
}
