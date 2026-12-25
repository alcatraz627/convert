import AppKit
import ClaudeMacKit
import SwiftUI

/// Where one file is on its way.
enum FileState: Equatable {
    /// Nothing picked yet.
    case idle
    case checking
    /// The command said what it would do.
    case ready(Report)
    case refused(Refusal)
    case running(since: Date)
    case done(Report, bytes: Int64)
    case failed(Refusal)
    case stopped
}

struct Item: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let bytes: Int64
    let isFolder: Bool
    /// Arguments added by the buttons of refusals.
    var extra: [String] = []
    var state = FileState.idle
    /// Counts the questions asked, so an old answer is not shown for a new choice.
    var turn = 0

    var name: String { url.lastPathComponent }
}

/// What is picked for one kind of file: the command, the format and its settings.
struct Choice: Equatable {
    var offer: String
    var values: [String: String] = [:]
}

/// Files of one kind, which share one choice.
struct FileGroup: Identifiable {
    var id: String
    var title: String
    var items: [Item]
    var offers: [Offer]
}

/// The files on screen, what was picked for them, and what came of it.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var catalog = Catalog()
    @Published private(set) var problems: [String: String] = [:]
    @Published private(set) var loaded = false
    @Published private(set) var items: [Item] = []
    @Published private(set) var choices: [String: Choice] = [:]
    @Published var selected: UUID?
    /// One short line about the last thing that could not be done.
    @Published var note: String?
    @Published private(set) var running = false
    @Published private(set) var progress = (done: 0, of: 0)

    let defaults: UserDefaults
    /// Where "last picked" is kept. A rehearsal keeps nothing.
    var remembers = true
    private var job: Job?
    private var queue: [UUID] = []
    private let planning = DispatchQueue(label: "convert.plan", qos: .userInitiated)
    private let working = DispatchQueue(label: "convert.run", qos: .userInitiated)

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    // MARK: What the commands can do

    func load() {
        DispatchQueue.global(qos: .userInitiated).async {
            let found = Tools.load()
            DispatchQueue.main.async { MainActor.assumeIsolated { self.take(found.catalog, problems: found.problems) } }
        }
    }

    func take(_ catalog: Catalog, problems: [String: String] = [:]) {
        self.catalog = catalog
        self.problems = problems
        loaded = true
        groups.forEach { remember($0.id) }
    }

    // MARK: Files

    private func kind(_ item: Item) -> String {
        if item.isFolder { return "folder" }
        if let f = catalog.format(item.url) { return f }
        let e = Catalog.ending(item.url)
        return e.isEmpty ? "?" : "." + e
    }

    var groups: [FileGroup] {
        var order: [String] = [], by: [String: [Item]] = [:]
        for item in items {
            let k = kind(item)
            if by[k] == nil { order.append(k) }
            by[k, default: []].append(item)
        }
        return order.map { k in
            let list = by[k] ?? []
            let title = k == "folder" ? "Folders" : k == "?" ? "No ending" : k.hasPrefix(".") ? k : k.uppercased()
            return FileGroup(id: k, title: title, items: list, offers: k == "folder" ? [] : catalog.offers(for: list[0].url))
        }
    }

    /// Formats every file can take, when there is more than one kind.
    var common: [String] { groups.count > 1 ? catalog.common(items.map(\.url)) : [] }

    func add(_ urls: [URL]) {
        note = nil
        let fm = FileManager.default
        var seen = Set(items.map(\.url.path))
        var added: [Item] = []
        for url in urls.map(\.standardizedFileURL) where url.isFileURL && !seen.contains(url.path) {
            var folder: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &folder) else { note = "A file is no longer there"; continue }
            seen.insert(url.path)
            added.append(Item(url: url, bytes: folder.boolValue ? 0 : Self.size(url), isFolder: folder.boolValue))
        }
        guard !added.isEmpty else { return }
        items += added
        if selected == nil { selected = added.first?.id }
        if loaded {
            for group in groups {
                if choices[group.id] == nil { remember(group.id) }
                else { for item in group.items where added.contains(where: { $0.id == item.id }) { plan(item.id) } }
            }
        }
    }

    func remove(_ id: UUID) {
        guard !running, let at = items.firstIndex(where: { $0.id == id }) else { return }
        items.remove(at: at)
        if selected == id { selected = items.isEmpty ? nil : items[min(at, items.count - 1)].id }
        let kinds = Set(items.map(kind))
        choices = choices.filter { kinds.contains($0.key) }
    }

    func clear() {
        guard !running else { return }
        items = []
        choices = [:]
        selected = nil
        note = nil
    }

    func select(by step: Int) {
        let order = groups.flatMap(\.items).map(\.id)
        guard !order.isEmpty else { return }
        let at = order.firstIndex { $0 == selected } ?? 0
        selected = order[min(max(at + step, 0), order.count - 1)]
    }

    /// The group the number keys pick for.
    var focusedGroup: FileGroup? { groups.first { g in g.items.contains { $0.id == selected } } ?? groups.first }

    // MARK: Picking

    func offer(for group: FileGroup) -> Offer? {
        choices[group.id].flatMap { c in group.offers.first { $0.id == c.offer } }
    }

    /// Takes the format picked last time for this kind, when it can still be made.
    private func remember(_ group: String) {
        guard let g = groups.first(where: { $0.id == group }),
              let last = defaults.string(forKey: "last." + group), g.offers.contains(where: { $0.id == last && $0.pair.available }) else { return }
        pick(g.id, last, save: false)
    }

    func pick(_ group: String, _ offer: String, save: Bool = true) {
        guard !running, let g = groups.first(where: { $0.id == group }), let o = g.offers.first(where: { $0.id == offer }), o.pair.available else { return }
        guard choices[group]?.offer != offer else { return }
        choices[group] = Choice(offer: offer)
        if save, remembers { defaults.set(offer, forKey: "last." + group) }
        for item in g.items {
            update(item.id) { $0.extra = [] }
            plan(item.id)
        }
    }

    /// One format for every kind at once.
    func pickAll(_ to: String) {
        for g in groups {
            if let o = g.offers.first(where: { $0.pair.to == to && !$0.sameKind }) { pick(g.id, o.id) }
        }
    }

    func set(_ group: String, _ flag: String, _ value: String?) {
        guard !running, var c = choices[group], c.values[flag] != value else { return }
        c.values[flag] = value
        choices[group] = c
        groups.first { $0.id == group }?.items.forEach { plan($0.id) }
    }

    /// Adds what a refusal's button offers and asks again.
    func apply(_ fix: Fix, to id: UUID) {
        guard !running, let item = items.first(where: { $0.id == id }) else { return }
        let failedRunning: Bool = { if case .failed = item.state { return true }; return false }()
        update(id) { $0.extra += fix.args }
        if failedRunning { start([id]) } else { plan(id) }
    }

    /// The command's arguments for one file as things stand.
    func arguments(_ id: UUID) -> (tool: String, args: [String], input: URL)? {
        guard let item = items.first(where: { $0.id == id }), let g = groups.first(where: { g in g.items.contains { $0.id == id } }),
              let o = offer(for: g), let choice = choices[g.id] else { return nil }
        return (o.tool, Arguments.make(input: item.url.path, offer: o, catalog: catalog, values: choice.values, extra: item.extra), item.url)
    }

    private func update(_ id: UUID, _ change: (inout Item) -> Void) {
        guard let at = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[at])
    }

    // MARK: Asking first

    private func plan(_ id: UUID) {
        guard let ask = arguments(id) else { return }
        var turn = 0
        update(id) { $0.turn += 1; turn = $0.turn; $0.state = .checking }
        planning.async {
            // An answer nobody waits for any more is not asked for.
            let wanted = DispatchQueue.main.sync { MainActor.assumeIsolated { self.items.first { $0.id == id }?.turn == turn } }
            guard wanted else { return }
            let got = Run.once(tool: ask.tool, args: ask.args, input: ask.input, dry: true).answer
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.update(id) { item in
                        guard item.turn == turn else { return }
                        switch got {
                        case .done(let report): item.state = .ready(report)
                        case .refused(let why): item.state = .refused(why)
                        }
                    }
                }
            }
        }
    }

    // MARK: Converting

    /// Files the command agreed to, and those stopped before.
    var convertible: [UUID] {
        groups.flatMap(\.items).filter {
            switch $0.state {
            case .ready, .stopped: return true
            default: return false
            }
        }.map(\.id)
    }

    var checking: Bool { items.contains { $0.state == .checking } }

    func convert() { start(convertible) }

    private func start(_ ids: [UUID]) {
        guard !running, !ids.isEmpty else { return }
        running = true
        note = nil
        queue = ids
        progress = (0, ids.count)
        next()
    }

    private func next() {
        guard !queue.isEmpty else { running = false; return }
        let id = queue.removeFirst()
        guard let ask = arguments(id) else { next(); return }
        let job = Job()
        self.job = job
        update(id) { $0.turn += 1; $0.state = .running(since: Date()) }
        working.async {
            let got = Run.once(tool: ask.tool, args: ask.args, input: ask.input, dry: false, job: job)
            var bytes: Int64 = 0
            if case .done(let r) = got.answer { bytes = r.outputs.reduce(0) { $0 + Self.size(URL(fileURLWithPath: $1)) } }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    switch got.answer {
                    case .done(let r): self.update(id) { $0.state = .done(r, bytes: bytes) }
                    case .refused(let why): self.update(id) { $0.state = got.stopped ? .stopped : .failed(why) }
                    }
                    self.progress.done += 1
                    self.job = nil
                    self.next()
                }
            }
        }
    }

    /// Stops the one running and leaves the rest as they were.
    func stop() {
        queue = []
        job?.stop()
    }

    /// What came of the last batch, for the line under the name.
    var tally: (done: Int, failed: Int) {
        items.reduce(into: (0, 0)) { t, item in
            switch item.state {
            case .done: t.0 += 1
            case .failed, .refused: t.1 += 1
            default: break
            }
        }
    }

    var stateLine: String {
        if !loaded { return "Reading" }
        if catalog.isEmpty { return "No commands" }
        if running { return "Converting \(min(progress.done + 1, progress.of)) of \(progress.of)" }
        if items.isEmpty { return "Ready" }
        let t = tally
        if t.done > 0 { return "\(t.done) done" + (t.failed > 0 ? ", \(t.failed) not converted" : "") }
        return items.count == 1 ? "1 file" : "\(items.count) files"
    }

    // MARK: Paste

    /// Files from the clipboard, or the picture on it saved as a file first.
    func paste(_ board: NSPasteboard, into folder: URL) {
        note = nil
        let files = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        if !files.isEmpty { add(files); return }
        for (type, ending) in [(NSPasteboard.PasteboardType.png, "png"), (.tiff, "tiff")] {
            guard let data = board.data(forType: type) else { continue }
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            format.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
            let stem = "Pasted " + format.string(from: Date())
            var url = folder.appendingPathComponent(stem + "." + ending), n = 2
            while FileManager.default.fileExists(atPath: url.path) { url = folder.appendingPathComponent("\(stem) \(n).\(ending)"); n += 1 }
            do { try data.write(to: url, options: .withoutOverwriting) } catch { note = "The picture could not be saved"; return }
            add([url])
            return
        }
        note = "No file or picture to paste"
    }

    /// The size of a file, or of everything in a folder a conversion wrote.
    nonisolated static func size(_ url: URL) -> Int64 {
        let fm = FileManager.default
        var folder: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &folder) else { return 0 }
        if !folder.boolValue { return ((try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int64) ?? 0 }
        var sum: Int64 = 0
        for case let f as URL in fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) ?? .init() {
            sum += Int64((try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        return sum
    }
}
