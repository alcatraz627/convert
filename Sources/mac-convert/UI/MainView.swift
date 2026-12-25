import ClaudeMacKit
import SwiftUI

/// The one window: the file, what it becomes, and where it goes.
struct MainView: View {
    @ObservedObject var store: Store
    let actions: Actions
    @State private var over = false

    var body: some View {
        VStack(spacing: 0) {
            Bar(store: store, actions: actions)
            Divider()
            if store.loaded, store.catalog.isEmpty { NoCommands(store: store, actions: actions) }
            else if store.items.isEmpty { Start(store: store, actions: actions, over: over) }
            else {
                HStack(spacing: 0) {
                    if store.many {
                        FileList(store: store).frame(width: 270.pt).background(Theme.side)
                        Divider()
                    }
                    if store.finished, store.many, !store.browsing { Outcome(store: store, actions: actions) }
                    else {
                        Stage(store: store, actions: actions)
                        if let item = store.item, item.family != .other {
                            Divider()
                            SidePanel(store: store, actions: actions).frame(width: 248.pt).background(Theme.side)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
                if !store.unwanted.isEmpty { AlsoMade(store: store) }
                if store.many || store.item?.family != .other {
                    Divider()
                    Foot(store: store, actions: actions)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay {
            if over, !store.items.isEmpty {
                RoundedRectangle(cornerRadius: 10.pt).strokeBorder(Color.accentColor, lineWidth: 3.pt).allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in store.add(urls); return true } isTargeted: { over = $0 }
        .animation(KitMotion.fast, value: over)
        .ignoresSafeArea()
    }
}

private struct Bar: View {
    @ObservedObject var store: Store
    let actions: Actions
    var body: some View {
        HStack(spacing: 6.pt) {
            Text(store.many ? "\(store.items.count) files" : "mac-convert").font(.system(size: 13.pt, weight: .semibold)).monospacedDigit()
            if !store.problems.isEmpty, !store.catalog.isEmpty {
                Button { actions.settings() } label: { Label(store.problems.count == 1 ? "1 command missing" : "\(store.problems.count) commands missing", systemImage: "exclamationmark.triangle") }
                    .buttonStyle(FlatButton(tint: Theme.amber)).help(store.problems.map { "\($0.key): \($0.value)" }.sorted().joined(separator: "\n"))
            }
            Spacer()
            if !store.items.isEmpty {
                Button { store.close() } label: { Label(store.many ? "Close files" : "Close file", systemImage: "xmark") }
                    .buttonStyle(FlatButton()).disabled(store.saving).help("Esc")
                Button { actions.choose(store) } label: { Label("Add files", systemImage: "plus") }
                    .buttonStyle(FlatButton()).disabled(store.saving).help("\u{2318}O")
            }
            Button { actions.settings() } label: { Image(systemName: "gearshape") }
                .buttonStyle(FlatButton(tint: .secondary)).help("Settings (\u{2318},)").accessibilityLabel("Settings")
        }
        .padding(.leading, 84).padding(.trailing, 10.pt)    // clear of the three window buttons
        .frame(height: 44.pt)
    }
}

// MARK: Before any file

private struct Start: View {
    @ObservedObject var store: Store
    let actions: Actions
    let over: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 18.pt) {
            VStack(spacing: 14.pt) {
                Fan(open: over)
                VStack(spacing: 4.pt) {
                    Text(over ? "Let go" : "Drop files or a folder").font(.system(size: 20.pt, weight: .semibold))
                    Text("Tables, documents, pictures, sound, video").font(.system(size: 12.5.pt)).foregroundStyle(.secondary)
                }
                HStack(spacing: 4.pt) {
                    Button { actions.choose(store) } label: { Label("Choose", systemImage: "folder") }.buttonStyle(FlatButton(tint: .accentColor)).help("\u{2318}O")
                    Button { store.paste(actions.board, into: actions.pasteFolder()) } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                        .buttonStyle(FlatButton(tint: .accentColor)).help("A file or a picture (\u{2318}V)")
                }
                if let note = store.note { Text(note).font(.system(size: 12.pt)).foregroundStyle(Theme.amber) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 14.pt).fill(over ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.03)))
            .overlay(RoundedRectangle(cornerRadius: 14.pt).strokeBorder(over ? Color.accentColor : Color.primary.opacity(0.16), style: StrokeStyle(lineWidth: 1.5.pt, dash: [7, 6])))
            if !store.recent.isEmpty { recent.frame(width: 390.pt) }
        }
        .padding(20.pt)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(KitMotion.move, value: over)
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 4.pt) {
            Text("Recent").font(.system(size: 13.pt, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 10.pt).padding(.bottom, 4.pt)
            ForEach(store.recent) { RecentRow(store: store, past: $0) }
            Spacer(minLength: 0)
        }
        .padding(.top, 6.pt)
    }
}

private struct RecentRow: View {
    @ObservedObject var store: Store
    let past: Past
    @State private var over = false
    var body: some View {
        let there = past.files.contains { FileManager.default.fileExists(atPath: $0) }
        Button { store.again(past) } label: {
            HStack(spacing: 8.pt) {
                VStack(alignment: .leading, spacing: 1.pt) {
                    Text(past.title).font(.system(size: 13.pt)).lineLimit(1).truncationMode(.middle)
                    Text("\(Sizes.day(past.at)), \(past.place.said)").font(.system(size: 11.5.pt)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4.pt)
                Label(there ? "Same again" : "File gone", systemImage: there ? "arrow.clockwise" : "questionmark.folder")
                    .font(.system(size: 12.pt, weight: .medium)).foregroundStyle(there ? Color.accentColor : .secondary).fixedSize()
            }
            .padding(.horizontal, 10.pt).frame(height: 46.pt)
            .background(RoundedRectangle(cornerRadius: 8.pt).fill(Color.primary.opacity(over && there ? 0.07 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!there).onHover { over = $0 }
        .help(past.files.count == 1 ? past.files[0] : past.files.prefix(12).joined(separator: "\n"))
        .contextMenu { Button("Forget this") { store.forget(past) } }
    }
}

/// Three sheets fanned out; they spread as a file is held over the window.
struct Fan: View {
    let open: Bool
    var body: some View {
        ZStack {
            sheet("tablecells", Theme.teal).rotationEffect(.degrees(open ? -22 : -13)).offset(x: (open ? -62 : -44).pt, y: 8.pt)
            sheet("photo", Theme.indigo).rotationEffect(.degrees(open ? 22 : 13)).offset(x: (open ? 62 : 44).pt, y: 8.pt)
            sheet("doc.text", Theme.teal).offset(y: (open ? -8 : 0).pt)
        }
        .frame(height: 96.pt)
        .accessibilityHidden(true)
    }

    private func sheet(_ symbol: String, _ tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 26.pt, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 62.pt, height: 78.pt)
            .background(RoundedRectangle(cornerRadius: 10.pt).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 10.pt).strokeBorder(tint.opacity(0.45)))
            .shadow(color: .black.opacity(0.18), radius: 6.pt, y: 3.pt)
    }
}

/// No command answered: what is wrong and the line that fixes it.
private struct NoCommands: View {
    @ObservedObject var store: Store
    let actions: Actions
    var body: some View {
        VStack(spacing: 12.pt) {
            Image(systemName: "terminal").font(.system(size: 34.pt)).foregroundStyle(Theme.amber)
            Text("The converters are missing").font(.system(size: 17.pt, weight: .semibold))
            VStack(alignment: .leading, spacing: 5.pt) {
                ForEach(store.problems.sorted { $0.key < $1.key }, id: \.key) { tool, why in
                    HStack { Text(tool).font(.system(size: 12.pt, design: .monospaced)).frame(width: 100.pt, alignment: .leading); Text(why).font(.system(size: 12.pt)).foregroundStyle(.secondary) }
                }
            }
            HStack(spacing: 6.pt) {
                Text(Tools.installLine).font(.system(size: 11.pt, design: .monospaced)).lineLimit(1).truncationMode(.middle).frame(maxWidth: 380.pt)
                IconButton(symbol: "doc.on.doc", label: "Copy the install line") { actions.copy(Tools.installLine) }
            }
            .padding(8.pt).background(RoundedRectangle(cornerRadius: 8.pt).fill(Color.primary.opacity(0.06)))
            Button { store.load() } label: { Label("Look again", systemImage: "arrow.clockwise") }.buttonStyle(FlatButton(tint: .accentColor))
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
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(lines) { line in
                        switch line {
                        case .head(let title, let family): head(title, family)
                        case .file(let item): FileLine(store: store, item: item)
                        }
                    }
                }
                .padding(.horizontal, 8.pt).padding(.vertical, 10.pt)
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
        HStack {
            Text(title).font(.system(size: 13.pt, weight: .semibold))
            Spacer()
            if let family {
                Picker("Becomes", selection: Binding(get: { store.choices[family]?.to ?? "" }, set: { store.pick(family, $0.isEmpty ? nil : $0) })) {
                    Text(store.choices[family] == nil ? "Choose" : "Leave out").tag("")
                    Divider()
                    ForEach(store.targets(family), id: \.self) { Text(Names.format($0)).tag($0) }
                }
                .labelsHidden().fixedSize().disabled(store.saving)
            }
        }
        .padding(.horizontal, 10.pt).padding(.top, 12.pt).padding(.bottom, 5.pt)
    }
}

private struct FileLine: View {
    @ObservedObject var store: Store
    let item: Item
    @State private var over = false
    var body: some View {
        let on = store.selected == item.id
        let removes = over && !store.saving && !store.finished && item.saved.isEmpty
        Button { store.select(item.id) } label: { face(on, removes) }
            .buttonStyle(.plain)
            .overlay(alignment: .trailing) { if removes { IconButton(symbol: "xmark", label: "Take off the list") { store.remove(item.id) }.padding(.trailing, 6.pt) } }
            .onHover { over = $0 }
            .help(item.url.path)
            .accessibilityAddTraits(on ? .isSelected : [])
    }
    private func face(_ on: Bool, _ removes: Bool) -> some View {
        HStack(spacing: 8.pt) {
            VStack(alignment: .leading, spacing: 1.pt) {
                Text(item.name).font(.system(size: 13.pt)).lineLimit(1).truncationMode(.middle)
                if let why { Text(why.words).font(.system(size: 11.5.pt)).foregroundStyle(why.bad ? Theme.amber : .secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 2.pt)
            if removes { Color.clear.frame(width: 24.pt, height: 1) }
            else if !item.saved.isEmpty { Tick() }
            else if case .running = item.making { ProgressView().controlSize(.small) }
            else { Text(Sizes.words(item.made?.bytes ?? item.bytes)).font(.system(size: 12.pt)).foregroundStyle(.secondary).monospacedDigit().fixedSize() }
        }
        .padding(.horizontal, 10.pt).frame(minHeight: (why == nil ? 34 : 44).pt)
        .background(RoundedRectangle(cornerRadius: 7.pt).fill(on ? Color.accentColor.opacity(0.18) : Color.primary.opacity(over ? 0.05 : 0)))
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
        let passed = store.order.filter(passed)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 10.pt) {
                    Text("\(done.count) saved\(not.isEmpty ? "" : ", \(not.count) not")").font(.system(size: 18.pt, weight: .semibold))
                    if !passed.isEmpty { Text(passed.count == 1 ? "1 file had nothing picked" : "\(passed.count) files had nothing picked").font(.system(size: 13.pt)).foregroundStyle(.secondary) }
                }
                .padding(.bottom, 10.pt)
                ForEach(not) { item in
                    line { Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.amber).frame(width: 16.pt) } _: {
                        Text(item.name).font(.system(size: 13.pt, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        Text(reason(item)).font(.system(size: 12.pt)).foregroundStyle(.secondary).lineLimit(2)
                        Spacer(minLength: 4.pt)
                        Button { actions.reveal([item.url]) } label: { Label("Show", systemImage: "folder") }.buttonStyle(FlatButton())
                    }
                }
                ForEach(done) { item in
                    line { Tick().frame(width: 16.pt) } _: {
                        Text(item.saved.count == 1 ? item.saved[0].lastPathComponent : "\(item.stem), \(item.saved.count) files").font(.system(size: 13.pt, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        if let first = item.made?.report.changes?.first(where: Changed.loud) { Text(first.text).font(.system(size: 12.pt)).foregroundStyle(Theme.amber).lineLimit(1) }
                        Spacer(minLength: 4.pt)
                        Text(Sizes.words(item.made?.bytes ?? 0)).font(.system(size: 12.pt)).foregroundStyle(.secondary).monospacedDigit()
                        Button { if let f = item.saved.first { actions.open(f) } } label: { Label("Open", systemImage: "arrow.up.forward.square") }.buttonStyle(FlatButton())
                    }
                }
            }
            .padding(.horizontal, 20.pt).padding(.vertical, 16.pt)
        }
        .frame(maxWidth: .infinity)
    }
    /// Files of a kind left out on purpose are no failure.
    private func passed(_ item: Item) -> Bool {
        guard item.saved.isEmpty, item.trouble == nil, item.family != .other else { return false }
        if case .already = item.making { return true }
        return item.making == .idle
    }
    private func line<M: View, C: View>(@ViewBuilder _ mark: () -> M, @ViewBuilder _ rest: () -> C) -> some View {
        HStack(spacing: 9.pt) { mark(); rest() }.frame(minHeight: 34.pt)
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
        HStack(spacing: 6.pt) {
            Text("Also made").font(.system(size: 13.pt)).foregroundStyle(.secondary)
            Text(store.unwanted.count == 1 ? store.unwanted[0].lastPathComponent : "\(store.unwanted.count) files").font(.system(size: 13.pt, weight: .medium)).lineLimit(1).truncationMode(.middle)
                .help(store.unwanted.map(\.path).joined(separator: "\n"))
            Spacer()
            Button { store.putInTrash() } label: { Label("Move to Trash", systemImage: "trash") }.buttonStyle(FlatButton())
            Button { store.keepBoth() } label: { Text("Keep") }.buttonStyle(FlatButton())
        }
        .padding(.leading, 18.pt).padding(.trailing, 14.pt).frame(height: 40.pt)
        .background(Color.primary.opacity(0.05))
    }
}

private struct Foot: View {
    @ObservedObject var store: Store
    let actions: Actions
    @FocusState private var naming: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let note = store.note {
                Label(note, systemImage: "exclamationmark.triangle").font(.system(size: 12.5.pt)).foregroundStyle(Theme.amber).lineLimit(2).padding(.top, 10.pt)
            }
            HStack(spacing: 8.pt) {
                if store.finished { saved } else if store.saving, store.many || store.working { progress } else { form }
            }
            .frame(height: 58.pt)
        }
        .padding(.leading, 18.pt).padding(.trailing, 16.pt)
    }

    @ViewBuilder private var form: some View {
        if store.many { Text("Save in").font(.system(size: 13.pt)).foregroundStyle(.secondary) }
        else if let item = store.item {
            let to = store.offer(item)?.pair.to, n = item.made?.files.count ?? 1
            HStack(spacing: 2.pt) {
                TextField("Name", text: $store.name).textFieldStyle(.plain).font(.system(size: 13.pt)).frame(minWidth: 90.pt)
                    .focused($naming)
                    .onSubmit { store.save() }
                    // A first click is to write another name, as in Finder.
                    .onChange(of: naming) { _, on in
                        // After the click has put its own mark in the text.
                        if on { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { NSApp.windows.lazy.compactMap { $0.firstResponder as? NSTextView }.first(where: \.isFieldEditor)?.selectAll(nil) } }
                    }
                Text(to.map { n > 1 ? "\(n) .\($0) files" : "." + store.ending(item, $0) } ?? "").font(.system(size: 13.pt)).foregroundStyle(.secondary).fixedSize()
            }
            .padding(.horizontal, 10.pt).frame(width: 250.pt, height: 30.pt)
            .background(RoundedRectangle(cornerRadius: 7.pt).fill(Color.primary.opacity(0.07)))
            Text("in").font(.system(size: 13.pt)).foregroundStyle(.secondary)
        }
        PlacePicker(store: store, actions: actions)
        if let taken = store.takenName { Text("as \(taken)").font(.system(size: 12.5.pt)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
        Spacer()
        let n = store.ready.count
        if store.many, n > 0, !store.unpicked.isEmpty { Text("Nothing picked for \(store.unpicked.formatted(.list(type: .and)))").font(.system(size: 12.5.pt)).foregroundStyle(Theme.amber).lineLimit(1) }
        if n == 0, let why { Text(why).font(.system(size: 12.5.pt)).foregroundStyle(.secondary) }
        Button { store.save() } label: { Text(store.many && n > 0 ? "Save \(n == 1 ? "1 file" : "\(n) files")" : "Save") }
            .buttonStyle(MainButton()).disabled(n == 0).help("Return")
    }
    private var why: String? {
        if !store.loaded { return "Reading" }
        guard !store.many, let item = store.item else { return "Choose what they become" }
        if item.family == .other { return nil }
        return item.making == .idle ? "Pick what it becomes" : nil
    }

    @ViewBuilder private var progress: some View {
        let p = store.progress
        ProgressView(value: Double(p.done), total: Double(max(p.of, 1))).frame(width: 200.pt)
        Text("\(p.done) of \(p.of)").font(.system(size: 13.pt)).monospacedDigit()
        Spacer()
        Button { store.stop() } label: { Label("Stop", systemImage: "stop.circle") }.buttonStyle(FlatButton()).help("Esc")
    }

    @ViewBuilder private var saved: some View {
        let files = store.items.flatMap(\.saved), folder = files.first?.deletingLastPathComponent()
        Tick()
        // Several files can be dragged only as a folder that holds them and nothing else.
        let dragged = files.count == 1 ? files[0] : store.place == .fresh && store.many ? folder : nil
        let named = Group {
            if store.many { Text(store.place == .beside ? "\(files.count) files" : "\(folder?.lastPathComponent ?? ""), \(files.count) files") }
            else { Text(files.count == 1 ? files[0].lastPathComponent : "\(store.name), \(files.count) files") }
        }
        .font(.system(size: 13.pt, weight: .semibold)).lineLimit(1).truncationMode(.middle)
        .padding(.horizontal, 8.pt).frame(height: 28.pt)
        .background(RoundedRectangle(cornerRadius: 7.pt).fill(Color.primary.opacity(0.07)))
        if let dragged { named.draggable(dragged) { Label(dragged.lastPathComponent, systemImage: "doc") }.help("Drag it anywhere") } else { named }
        Text(store.many && store.place != .fresh ? "" : store.many ? "in Downloads" : store.place.said).font(.system(size: 12.5.pt)).foregroundStyle(.secondary).lineLimit(1)
        Spacer()
        if store.browsing { Button { store.browsing = false } label: { Label("Results", systemImage: "list.bullet") }.buttonStyle(FlatButton()) }
        Button { actions.reveal(files) } label: { Label("Show in Finder", systemImage: "folder") }.buttonStyle(FlatButton()).help("\u{2318}R")
        if files.count == 1 { Button { actions.open(files[0]) } label: { Label("Open", systemImage: "arrow.up.forward.square") }.buttonStyle(FlatButton()) }
        Button { actions.copy(files: files) } label: { Label(files.count == 1 ? "Copy file" : "Copy files", systemImage: "doc.on.doc") }.buttonStyle(FlatButton()).help("\u{2318}C")
        Button { store.close() } label: { Text(store.many ? "Next files" : "Next file") }.buttonStyle(MainButton()).help("Return")
    }
}

/// Where the result goes, by name; any folder through the chooser.
private struct PlacePicker: View {
    @ObservedObject var store: Store
    let actions: Actions
    var body: some View {
        Menu {
            ForEach(places, id: \.self) { place in
                Button { store.place = place } label: { if place == store.place { Label(place.words, systemImage: "checkmark") } else { Text(place.words) } }
            }
            Divider()
            Button("Choose a folder\u{2026}") { if let url = actions.folder() { store.place = .folder(url.path) } }
        } label: {
            Text(store.many && store.place == .beside ? "Beside the originals" : store.place.words).font(.system(size: 13.pt))
        }
        .menuStyle(.button).fixedSize()
        .help(store.item.flatMap { store.folder(for: $0, make: false)?.path } ?? "")
        .accessibilityLabel("Save in")
    }
    private var places: [Place] {
        var all: [Place] = store.many ? [.fresh, .beside, .downloads, .desktop] : [.beside, .downloads, .desktop]
        if case .folder = store.place { all.append(store.place) }
        return all
    }
}
