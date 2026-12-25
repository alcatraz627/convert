import AppKit
import ClaudeMacKit
import SwiftUI

/// A finished result, waiting in a folder of the app's own until it is saved.
struct Made: Equatable {
    var report: Report
    var files: [URL]
    var bytes: Int64
}

/// Where one file is on its way.
enum Making: Equatable {
    /// Nothing picked yet.
    case idle
    case waiting
    case running(since: Date)
    case made(Made)
    case refused(Refusal)
    /// It takes no part in what was picked, and why.
    case left(String)
    case stopped
}

struct Item: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let bytes: Int64
    let family: Family
    /// Arguments added by the buttons of refusals.
    var extra: [String] = []
    /// Sheets of a workbook that are not wanted.
    var without: Set<String> = []
    var making = Making.idle
    /// Counts what was asked, so an old answer is not shown for a new choice.
    var turn = 0
    /// Where its result was put.
    var saved: [URL] = []
    /// Why it could not be put there.
    var trouble: String?

    var name: String { url.lastPathComponent }
    var stem: String { url.deletingPathExtension().lastPathComponent }
    var made: Made? { if case .made(let m) = making { return m }; return nil }
    var busy: Bool { if case .running = making { return true }; return making == .waiting }
}

/// What the files of one kind become, and the settings for it.
struct Choice: Codable, Equatable {
    var to: String
    var values: [String: String] = [:]
}

/// Where results go.
enum Place: Codable, Equatable, Hashable {
    case beside, downloads, desktop
    /// A folder of its own in Downloads, for many files.
    case fresh
    case folder(String)

    var words: String {
        switch self {
        case .beside: return "Beside the original"
        case .downloads: return "Downloads"
        case .desktop: return "Desktop"
        case .fresh: return "New folder, Converted"
        case .folder(let path): return (path as NSString).lastPathComponent
        }
    }
    /// After "saved": "in Downloads".
    var said: String { self == .beside ? "beside the original" : self == .fresh ? "in Converted, in Downloads" : "in " + words }
}

/// A job done before, kept so it can be done again in one press.
struct Past: Codable, Equatable, Identifiable {
    var id = UUID()
    var files: [String]
    var title: String
    var place: Place
    var choices: [Family: Choice]
    var at: Date
}

/// The files, what they become, and where the results go. A result is made as soon as it is
/// picked, in a folder of the app's own; saving only puts it somewhere.
@MainActor
final class Store: ObservableObject {
    enum Side { case before, after }

    @Published private(set) var catalog = Catalog()
    @Published private(set) var problems: [String: String] = [:]
    @Published private(set) var loaded = false
    @Published private(set) var items: [Item] = []
    @Published private(set) var choices: [Family: Choice] = [:]
    @Published private(set) var selected: UUID?
    /// The first rows of the tables looked at, by file.
    @Published private(set) var tables: [UUID: Report] = [:]
    @Published var side = Side.before
    @Published var sheet: String?
    @Published var name = ""
    @Published var place = Place.beside { didSet { if place != oldValue { freshFolder = nil } } }
    /// Saving, until every file is made and put in its place.
    @Published private(set) var saving = false
    /// What the last save put out, until the next change.
    @Published private(set) var finished = false
    /// Saved before the choice was changed, so it may be the wrong one.
    @Published private(set) var unwanted: [URL] = []
    @Published private(set) var recent: [Past] = []
    /// One short line about the last thing that could not be done.
    @Published var note: String?

    let defaults: UserDefaults
    /// Whether picks, places and past jobs are kept. A rehearsal keeps nothing.
    var remembers = true
    var toTrash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    var downloads = URL.downloadsDirectory
    var desktop = URL.desktopDirectory

    private let scratch: URL
    private var jobs: [UUID: Job] = [:]
    private var looks: [UUID: (key: [String], job: Job)] = [:]
    private var freshFolder: URL?
    private var placing: Set<UUID> = []
    private let disk = DispatchQueue(label: "convert.place", qos: .userInitiated)

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        scratch = Self.workshop.appendingPathComponent("\(getpid())/\(UUID().uuidString.prefix(8))")
        if let data = defaults.data(forKey: "recent"), let list = try? JSONDecoder().decode([Past].self, from: data) { recent = list }
    }

    // MARK: What the commands can do

    func load() {
        DispatchQueue.global(qos: .userInitiated).async {
            Self.sweep()
            let found = Tools.load()
            DispatchQueue.main.async { MainActor.assumeIsolated { self.take(found.catalog, problems: found.problems) } }
        }
    }

    func take(_ catalog: Catalog, problems: [String: String] = [:]) {
        self.catalog = catalog
        self.problems = problems
        loaded = true
        let waiting = items.map(\.url)
        // Read again now that their kinds are known.
        if !waiting.isEmpty { close(); add(waiting) }
    }

    // MARK: Files

    var many: Bool { items.count > 1 }
    var item: Item? { items.first { $0.id == selected } }
    func items(_ family: Family) -> [Item] { items.filter { $0.family == family } }
    /// Files that cannot be converted come first; the rest by kind.
    var order: [Item] { items.filter(cannot) + Family.allCases.flatMap { f in items(f).filter { !cannot($0) } } }
    func cannot(_ item: Item) -> Bool {
        if case .refused = item.making { return true }
        return item.family == .other && loaded
    }

    /// Files as they are, a folder as the files in it.
    func add(_ urls: [URL]) {
        note = nil
        if finished { close() }
        var found: [URL] = []
        for url in urls.map(\.standardizedFileURL) where url.isFileURL {
            var folder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &folder) else { note = "\(url.lastPathComponent) is no longer there"; continue }
            if !folder.boolValue { found.append(url); continue }
            let inside = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
            var here: [URL] = []
            while let next = inside?.nextObject() as? URL, here.count < Self.most { if (try? next.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { here.append(next.standardizedFileURL) } }
            if here.count == Self.most { note = "The first \(Self.most) files of \(url.lastPathComponent)" }
            if here.isEmpty { note = "\(url.lastPathComponent) holds no files" }
            found += here.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        }
        var seen = Set(items.map(\.url.path))
        let added = found.filter { seen.insert($0.path).inserted }.map { Item(url: $0, bytes: Self.size($0), family: loaded ? catalog.family($0) : .other) }
        guard !added.isEmpty else { return }
        let alone = items.count == 1
        items += added
        if items.count > 1, alone || added.count == items.count { place = kept("place.many") ?? .fresh }
        if items.count == 1 { name = added[0].stem; place = kept("place") ?? .beside }
        for family in Set(added.map(\.family)) where family != .other {
            if choices[family] == nil, let to = lastPick(family) { choices[family] = Choice(to: to) }
            for item in added where item.family == family { make(item.id) }
        }
        if selected == nil { select((order.first { !cannot($0) } ?? order.first)?.id) }
    }
    static let most = 500

    func remove(_ id: UUID) {
        guard !saving, let at = order.firstIndex(where: { $0.id == id }) else { return }
        let left = order.filter { $0.id != id }
        drop(id)
        items.removeAll { $0.id == id }
        choices = choices.filter { f, _ in items.contains { $0.family == f } }
        if items.isEmpty { close(); return }
        if items.count == 1 { name = items[0].stem; place = kept("place") ?? .beside }
        if selected == id { select(left[min(at, left.count - 1)].id) }
    }

    /// Lets go of every file. Nothing saved is touched.
    func close() {
        items.forEach { drop($0.id) }
        (items, choices, tables, selected, sheet, unwanted, note) = ([], [:], [:], nil, nil, [], nil)
        (finished, saving, side, name, freshFolder) = (false, false, .before, "", nil)
    }

    private func drop(_ id: UUID) {
        jobs.removeValue(forKey: id)?.stop()
        looks.removeValue(forKey: id)?.job.stop()
        tables[id] = nil
        let folder = scratch.appendingPathComponent(id.uuidString)
        disk.async { try? FileManager.default.removeItem(at: folder) }
    }

    func select(_ id: UUID?) {
        selected = id
        sheet = nil
        side = item.map { if case .left = $0.making { return true }; return $0.making == .idle } == false ? .after : .before
        lookAtTable()
    }
    func select(by step: Int) {
        let ids = order.map(\.id)
        guard !ids.isEmpty else { return }
        let at = ids.firstIndex { $0 == selected } ?? 0
        select(ids[min(max(at + step, 0), ids.count - 1)])
    }

    // MARK: Picking

    /// What the files of a kind can become, in the commands' order.
    func targets(_ family: Family) -> [String] {
        var out: [String] = []
        for item in items(family) { for offer in catalog.offers(for: item.url) where offer.pair.available && !out.contains(offer.pair.to) { out.append(offer.pair.to) } }
        return out
    }
    func offer(_ item: Item) -> Offer? {
        choices[item.family].flatMap { c in catalog.offers(for: item.url).first { $0.pair.to == c.to && $0.pair.available } }
    }
    /// The settings of the pick, from the first file that takes them.
    func settings(_ family: Family) -> [Setting] { items(family).lazy.compactMap(self.offer).first.map(catalog.settings) ?? [] }

    /// Picked again, a kind is left out.
    func pick(_ family: Family, _ to: String?) {
        guard !saving, choices[family]?.to != to else { return }
        change()
        if let to {
            var choice = Choice(to: to, values: choices[family]?.values ?? [:])
            choices[family] = choice
            let known = Set(settings(family).map(\.flag))
            choice.values = choice.values.filter { known.contains($0.key) }
            // The same kind again only means something with a limit on it.
            if let first = items(family).first, items(family).allSatisfy({ offer($0)?.sameKind == true }), let needs = offer(first)?.pair.requires, !needs.contains(where: { choice.values[$0] != nil }) {
                if needs.contains("--max-bytes") {
                    let most = [1_000_000, 500_000, 200_000].first { Double($0) < Double(first.bytes) * 0.9 } ?? max(Int(first.bytes / 2), 1)
                    choice.values["--max-bytes"] = String(most)
                } else if needs.contains("--max-side") { choice.values["--max-side"] = "1280" }
                else if needs.contains("--quality") { choice.values["--quality"] = "50" }
            }
            choices[family] = choice
        } else {
            choices[family] = nil
        }
        for item in items(family) { update(item.id) { $0.extra = [] }; make(item.id) }
        side = item.flatMap(offer) == nil ? .before : .after
        lookAtTable()
    }

    func set(_ family: Family, _ flag: String, _ value: String?) {
        guard !saving, choices[family] != nil, choices[family]?.values[flag] != value else { return }
        change()
        choices[family]?.values[flag] = value
        items(family).forEach { make($0.id) }
        side = .after
        lookAtTable()
    }

    /// Wants or does not want one sheet. The last one stays.
    func toggle(sheet name: String) {
        guard !saving, let item, let all = sheets(item)?.filter({ $0.rows > 0 }).map(\.name) else { return }
        var without = item.without
        if without.contains(name) { without.remove(name) } else { without.insert(name) }
        guard all.contains(where: { !without.contains($0) }) else { return }
        change()
        update(item.id) { $0.without = without }
        make(item.id)
        lookAtTable()
    }
    func sheets(_ item: Item) -> [Report.Sheet]? {
        let all = tables[item.id]?.sheets ?? item.made?.report.sheets
        return all.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Adds what a refusal's button offers and tries again.
    func apply(_ fix: Fix, to id: UUID) {
        guard !saving else { return }
        change()
        update(id) { $0.extra += fix.args }
        make(id)
        if id == selected { side = .after; lookAtTable() }
    }

    /// A new choice after a save: what was saved may be the wrong one.
    private func change() {
        note = nil
        guard finished else { return }
        if !many { unwanted += items.flatMap(\.saved) }
        for i in items.indices { items[i].saved = []; items[i].trouble = nil }
        finished = false
    }

    // MARK: Making

    private func arguments(_ item: Item, folder: String?, name: String? = nil) -> (tool: String, args: [String])? {
        guard let offer = offer(item), let choice = choices[item.family] else { return nil }
        var extra = item.extra
        if !item.without.isEmpty, offer.pair.options.contains("--sheet") {
            for s in sheets(item) ?? [] where s.rows > 0 && !item.without.contains(s.name) { extra += ["--sheet", s.name] }
        }
        return (offer.tool, Arguments.make(input: item.url.path, name: name, folder: folder, offer: offer, catalog: catalog, values: choice.values, extra: extra))
    }

    /// The line that would do the same from a terminal.
    func command(_ id: UUID?) -> String? {
        guard let item = items.first(where: { $0.id == id }), let to = offer(item)?.pair.to else { return nil }
        let own = !many && !name.isEmpty && name != item.stem ? name + "." + ending(item, to) : nil
        let folder = place == .beside ? own.map { _ in item.url.deletingLastPathComponent().path } : folder(for: item, make: false)?.path
        return arguments(item, folder: folder, name: own).map { Shell.line([$0.tool] + $0.args) }
    }
    func ending(_ item: Item, _ to: String) -> String { item.made?.files.first?.pathExtension ?? to }

    func make(_ id: UUID) {
        jobs.removeValue(forKey: id)?.stop()
        update(id) { item in
            item.turn += 1
            item.saved = []
            item.trouble = nil
            guard let choice = choices[item.family] else { item.making = .idle; return }
            guard let offer = offer(item) else {
                item.making = .left(catalog.format(item.url) == choice.to ? "Already \(Names.format(choice.to))" : "Cannot become \(Names.format(choice.to))")
                return
            }
            if offer.sameKind, many, !offer.pair.requires.isEmpty, !offer.pair.requires.contains(where: { choice.values[$0] != nil }), item.extra.isEmpty {
                item.making = .left("Already \(Names.format(choice.to))")
                return
            }
            item.making = .waiting
        }
        pump()
    }

    /// Three at a time, the one on screen first; films one by one, since each takes the whole Mac.
    private func pump() {
        while jobs.count < 3 {
            let waiting = order.filter { $0.making == .waiting && jobs[$0.id] == nil }
            let filming = items.contains { $0.family == .video && jobs[$0.id] != nil }
            guard let next = waiting.first(where: { $0.id == selected && !(filming && $0.family == .video) }) ?? waiting.first(where: { !(filming && $0.family == .video) }) else { return }
            start(next)
        }
    }

    private func start(_ item: Item) {
        let id = item.id, turn = item.turn, mine = scratch.appendingPathComponent("\(id.uuidString)/\(turn)")
        guard let ask = arguments(item, folder: mine.path) else { update(id) { $0.making = .idle }; return }
        let job = Job()
        jobs[id] = job
        update(id) { $0.making = .running(since: Date()) }
        DispatchQueue.global(qos: .userInitiated).async {
            try? FileManager.default.createDirectory(at: mine, withIntermediateDirectories: true)
            let got = Run.once(tool: ask.tool, args: ask.args, input: item.url, job: job)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if self.jobs[id] === job { self.jobs[id] = nil }
                    let wanted = self.items.first { $0.id == id }?.turn == turn
                    self.update(id) { now in
                        guard wanted else { return }
                        switch got.answer {
                        case .done(let r):
                            let files = r.outputs.map { URL(fileURLWithPath: $0) }
                            now.making = .made(Made(report: r, files: files, bytes: r.written?.bytes ?? files.reduce(0) { $0 + Self.size($1) }))
                        case .refused(let why): now.making = got.stopped ? .stopped : .refused(why)
                        }
                    }
                    // Results of an earlier choice are no use to anyone.
                    self.disk.async {
                        let all = (try? FileManager.default.contentsOfDirectory(at: mine.deletingLastPathComponent(), includingPropertiesForKeys: nil)) ?? []
                        for old in all where Int(old.lastPathComponent).map({ $0 < turn || !wanted && $0 == turn }) == true { try? FileManager.default.removeItem(at: old) }
                    }
                    self.pump()
                    self.settle()
                }
            }
        }
    }

    var working: Bool { items.contains(where: \.busy) }
    /// Files that will have a result, made or on the way.
    var ready: [Item] { items.filter { $0.busy || $0.made != nil } }
    /// Files looked at and not made, for the count above the list.
    var leftOut: [Item] { items.filter { $0.saved.isEmpty } }

    /// Stops what is being made. While saving, what is already in its place stays there.
    func stop() {
        for item in items where item.busy {
            jobs[item.id]?.stop()
            if item.making == .waiting { update(item.id) { $0.making = .stopped } }
        }
        settle()
    }

    /// The first rows of the table on screen, as they are and as they would be.
    private func lookAtTable() {
        guard let item, item.family == .table, let offer = offer(item) ?? catalog.offers(for: item.url).first else { return }
        var args = arguments(item, folder: nil)?.args ?? Arguments.make(input: item.url.path, offer: offer, catalog: catalog, values: [:], extra: [])
        args += ["--preview", "\(Self.rowsShown)"]
        if looks[item.id]?.key == args { return }
        looks[item.id]?.job.stop()
        let job = Job(), id = item.id, url = item.url
        looks[id] = (args, job)
        DispatchQueue.global(qos: .userInitiated).async {
            let got = Run.once(tool: offer.tool, args: args, input: url, job: job).answer
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard self.looks[id]?.job === job else { return }
                    if case .done(let report) = got { self.tables[id] = report } else { self.tables[id] = nil }
                }
            }
        }
    }
    static let rowsShown = 100

    // MARK: Saving

    func folder(for item: Item, make: Bool) -> URL? {
        switch place {
        case .beside: return item.url.deletingLastPathComponent()
        case .downloads: return downloads
        case .desktop: return desktop
        case .folder(let path): return URL(fileURLWithPath: path)
        case .fresh:
            if let freshFolder { return freshFolder }
            var url = downloads.appendingPathComponent("Converted"), n = 2
            while FileManager.default.fileExists(atPath: url.path) { url = downloads.appendingPathComponent("Converted \(n)"); n += 1 }
            guard make else { return url }
            do { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) } catch { note = error.localizedDescription; return nil }
            freshFolder = url
            return url
        }
    }

    /// Puts every result in its place, as each one is ready.
    func save() {
        guard !saving, !finished, !ready.isEmpty, many || !cleanName.isEmpty else { return }
        note = nil
        for i in items.indices { items[i].trouble = nil }
        saving = true
        settle()
    }
    /// A slash is a folder and a colon is Finder's slash; neither belongs in a name.
    private var cleanName: String {
        let plain = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        return plain.hasPrefix(".") ? String(plain.drop { $0 == "." }) : plain
    }
    var progress: (done: Int, of: Int) { (items.filter { !$0.saved.isEmpty || $0.trouble != nil }.count, items.filter { $0.busy || $0.made != nil || $0.trouble != nil }.count) }

    private func settle() {
        guard saving else { return }
        for item in items where item.saved.isEmpty && item.trouble == nil && !placing.contains(item.id) {
            guard let made = item.made else { continue }
            guard let folder = folder(for: item, make: true) else { saving = false; return }
            put(item, made, in: folder)
        }
        if placing.isEmpty, !working { end() }
    }

    private func put(_ item: Item, _ made: Made, in folder: URL) {
        let id = item.id, name = many ? item.stem : cleanName
        placing.insert(id)
        // A document's pictures sit in a folder it links to by name, so it is made where it will stay.
        let again = made.files.contains { var d: ObjCBool = false; return FileManager.default.fileExists(atPath: $0.path, isDirectory: &d) && d.boolValue }
            ? arguments(item, folder: folder.path, name: name + "." + (made.files.first?.pathExtension ?? "")) : nil
        disk.async {
            let result: Result<[URL], Error>
            if let again {
                switch Run.once(tool: again.tool, args: again.args, input: item.url).answer {
                case .done(let r): result = .success(r.outputs.map { URL(fileURLWithPath: $0) })
                case .refused(let why): result = .failure(NSError(domain: "convert", code: 1, userInfo: [NSLocalizedDescriptionKey: why.message]))
                }
            } else {
                result = Result { try Self.put(made.files, stem: item.stem, as: name, in: folder) }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.placing.remove(id)
                    self.update(id) { now in
                        switch result {
                        case .success(let urls): now.saved = urls
                        case .failure(let error): now.trouble = error.localizedDescription
                        }
                    }
                    self.settle()
                }
            }
        }
    }

    /// Copies files into a folder under free names. Nothing there is ever replaced, and a copy
    /// that breaks half way leaves nothing behind.
    nonisolated static func put(_ files: [URL], stem: String, as name: String, in folder: URL) throws -> [URL] {
        let fm = FileManager.default
        return try files.map { file in
            let half = folder.appendingPathComponent(".convert-\(UUID().uuidString)")
            defer { try? fm.removeItem(at: half) }
            try fm.copyItem(at: file, to: half)
            var base = file.deletingPathExtension().lastPathComponent
            if base.hasPrefix(stem) { base = name + base.dropFirst(stem.count) }
            for n in 1...9999 {
                let to = folder.appendingPathComponent(base + (n == 1 ? "" : " \(n)")).appendingPathExtension(file.pathExtension)
                if fm.fileExists(atPath: to.path) { continue }
                do { try fm.moveItem(at: half, to: to); return to } catch CocoaError.fileWriteFileExists { continue }
            }
            throw CocoaError(.fileWriteFileExists)
        }
    }

    private func end() {
        saving = false
        let done = items.filter { !$0.saved.isEmpty }
        if let why = items.first(where: { $0.trouble != nil })?.trouble, done.isEmpty { note = why; return }
        guard !done.isEmpty else { return }
        finished = true
        if remembers { keepPicks(done) }
        let kinds = done.compactMap { choices[$0.family]?.to }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.map(Names.format)
        let limit = done.count == 1 || kinds.count == 1 ? choices[done[0].family]?.values["--max-bytes"].flatMap(Int64.init) : nil
        let title = (done.count == 1 ? done[0].name : "\(done.count) files") + " to " + kinds.joined(separator: " and ") + (limit.map { ", under " + Sizes.words($0) } ?? "")
        let job = Past(files: items.map(\.url.path), title: title, place: place, choices: choices, at: Date())
        recent = Array(([job] + recent.filter { $0.files != job.files || $0.choices != job.choices }).prefix(8))
        keepRecent()
    }

    /// The next file of the same kind starts with what this one was saved as, and where.
    private func keepPicks(_ done: [Item]) {
        for item in done { if let to = choices[item.family]?.to, let from = catalog.format(item.url) { defaults.set(to, forKey: "made." + from) } }
        if let data = try? JSONEncoder().encode(place) { defaults.set(data, forKey: many ? "place.many" : "place") }
    }

    func putInTrash() {
        var left: [URL] = []
        for url in unwanted { do { try toTrash(url) } catch { left.append(url); note = error.localizedDescription } }
        unwanted = left
    }
    func keepBoth() { unwanted = [] }

    // MARK: What was done before

    private func kept(_ key: String) -> Place? {
        guard let place = defaults.data(forKey: key).flatMap({ try? JSONDecoder().decode(Place.self, from: $0) }) else { return nil }
        if case .folder(let path) = place, !FileManager.default.fileExists(atPath: path) { return nil }
        return place
    }
    /// What this kind was last saved as. A kind never saved before has nothing picked for it.
    func lastPick(_ family: Family) -> String? {
        items(family).lazy.compactMap { item in
            self.catalog.format(item.url).flatMap { self.defaults.string(forKey: "made." + $0) }.flatMap { to in self.catalog.offers(for: item.url).contains { $0.pair.to == to && $0.pair.available && !$0.sameKind } ? to : nil }
        }.first
    }

    func again(_ past: Past) {
        close()
        add(past.files.map { URL(fileURLWithPath: $0) })
        guard !items.isEmpty else { forget(past); return }
        choices = past.choices
        place = past.place
        items.forEach { make($0.id) }
        select(selected)
    }
    func forget(_ past: Past) { recent.removeAll { $0.id == past.id }; keepRecent() }
    func forgetAll() { recent = []; keepRecent() }
    private func keepRecent() { if remembers { defaults.set(try? JSONEncoder().encode(recent), forKey: "recent") } }

    // MARK: The line under the name in Settings

    var stateLine: String {
        if !loaded { return "Reading" }
        if catalog.isEmpty { return "No commands" }
        if saving { return "Saving \(progress.done) of \(progress.of)" }
        if items.isEmpty { return "Ready" }
        if finished { return "\(items.filter { !$0.saved.isEmpty }.count) saved" }
        return items.count == 1 ? "1 file" : "\(items.count) files"
    }

    private func update(_ id: UUID, _ change: (inout Item) -> Void) {
        guard let at = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items[at]
        change(&item)
        items[at] = item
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

    // MARK: The app's own folder

    /// One folder for each running copy, by its process number.
    nonisolated static var workshop: URL { FileManager.default.temporaryDirectory.appendingPathComponent("dev.convert.results") }
    /// Takes away what a copy that crashed left behind.
    nonisolated static func sweep() {
        for folder in (try? FileManager.default.contentsOfDirectory(at: workshop, includingPropertiesForKeys: nil)) ?? [] {
            if let pid = Int32(folder.lastPathComponent), kill(pid, 0) != 0 { try? FileManager.default.removeItem(at: folder) }
        }
    }
    /// Takes away every result not saved. Called as the app leaves.
    func tidy() { try? FileManager.default.removeItem(at: scratch) }

    nonisolated static func size(_ url: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int64) ?? 0
    }
}
