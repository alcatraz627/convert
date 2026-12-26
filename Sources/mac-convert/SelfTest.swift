import AppKit
import ClaudeMacKit
import Foundation

/// `mac-convert --self-test`: the app's rules, and the app's own path through the
/// installed commands on made-up files in a temporary folder.
@MainActor
enum SelfTest {
    private static var passed = 0, failed = 0

    /// A Word file's named styles reach its page, which macOS's own reader leaves out.
    private static func word() {
        func xml(_ s: String) -> XMLDocument { WordFile.tree("<x xmlns:w=\"w\">\(s)</x>")! }
        let styles = xml("<w:docDefaults><w:rPrDefault><w:rPr><w:sz w:val=\"24\"/></w:rPr></w:rPrDefault></w:docDefaults><w:style w:type=\"paragraph\" w:styleId=\"Big\"><w:rPr><w:sz w:val=\"40\"/><w:color w:val=\"FF0000\"/></w:rPr></w:style><w:style w:type=\"paragraph\" w:styleId=\"Head\"><w:basedOn w:val=\"Big\"/><w:rPr><w:b/></w:rPr></w:style>")
        let document = xml("<w:p><w:pPr><w:pStyle w:val=\"Head\"/></w:pPr><w:r><w:t>Same</w:t></w:r></w:p><w:p><w:r><w:t>    </w:t></w:r><w:r><w:t>Same</w:t></w:r></w:p>")
        let out = WordFile.dressed(NSAttributedString(string: "Same\n    Same"), document: document, styles: styles, theme: nil)
        func font(_ at: Int) -> NSFont? { out.attribute(.font, at: at, effectiveRange: nil) as? NSFont }
        check("a Word heading has its style's size and weight, and the one under that its colour",
              font(0)?.pointSize == 20 && font(0)?.fontDescriptor.symbolicTraits.contains(.bold) == true && (out.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)?.redComponent == 1)
        check("the same word in plain text has neither, and its indent is dressed with it", font(9)?.pointSize == 12 && font(6)?.pointSize == 12 && font(9)?.fontDescriptor.symbolicTraits.contains(.bold) == false)
    }

    private static func check(_ name: String, _ good: Bool, _ detail: @autoclosure () -> String = "") {
        if good { passed += 1 } else { failed += 1; print("FAIL \(name)  \(detail())") }
    }

    static func run() -> Bool {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("convert-selftest-\(getpid())")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: Store.workshop.appendingPathComponent("\(getpid())"))
        }

        madeUp()
        arguments()
        flags()
        summaries()
        let found = Tools.load()
        check("the three commands answer", found.catalog.tools.count == 3 && found.problems.isEmpty, "\(found.problems)")
        claimed(found.catalog)
        roundTrip(found.catalog, folder)
        workbooks(found.catalog, folder)
        smaller(found.catalog, folder)
        documents(found.catalog, folder)
        refusals(found.catalog, folder)
        manyFiles(found.catalog, folder)
        changedMind(found.catalog, folder)
        whole(found.catalog, folder)
        stopping(found.catalog, folder)
        pasting(found.catalog, folder)
        remembered(found.catalog, folder)
        headless(folder)
        network(folder)
        broken(folder)

        print(failed == 0 ? "ALL PASS (\(passed) checks passed)" : "\(failed) FAILED, \(passed) checks passed")
        return failed == 0
    }

    // MARK: The list of what is possible

    /// A command nobody wrote: whatever it claims is offered, and nothing else.
    private static func madeUp() {
        let json = """
        {"tool":"zmadeup","version":"9.9","shape":1,"formats":["foo","bar","baz"],
         "extensions":{"foo":"foo","fo":"foo","bar":"bar","baz":"baz"},
         "pairs":[
          {"from":"foo","to":"bar","route":[],"fidelity":"lossy","lost":"some","options":["--level"],"requires":[],"available":true,"needs":null},
          {"from":"foo","to":"baz","route":[],"fidelity":"faithful","lost":"","options":[],"requires":[],"available":false,"needs":"brew install baz"},
          {"from":"foo","to":"foo","route":[],"fidelity":"lossy","lost":"some","options":["--level"],"requires":["--level"],"available":true,"needs":null}],
         "options":[{"flag":"--level","type":"int","label":"Level","default":5,"min":1,"max":9}],"flags":[],"guarantees":[]}
        """
        guard let caps = try? JSONDecoder().decode(Capabilities.self, from: Data(json.utf8)) else { return check("a made-up answer is read", false) }
        let catalog = Catalog(tools: [caps])
        func targets(_ name: String) -> [String] { catalog.offers(for: URL(fileURLWithPath: "/x/" + name)).map(\.pair.to) }
        word()
        check("a made-up pair is offered, in the command's order", targets("a.foo") == ["bar", "baz", "foo"], "\(targets("a.foo"))")
        check("through every ending the command gives, in any case", targets("a.FO") == ["bar", "baz", "foo"])
        check("and nothing for a kind it does not convert", targets("a.bar").isEmpty && targets("a.csv").isEmpty && targets("a").isEmpty)
        check("a number default is read", caps.options[0].standard == "5")
        check("its settings come from its own description",
              catalog.settings(catalog.offers(for: URL(fileURLWithPath: "/a.foo"))[0]).map(\.label) == ["Level"])
        check("the endings read are the ones with a pair", catalog.endings == ["foo", "fo"])
    }

    /// Against the installed commands: every claimed pair is offered and no other.
    private static func claimed(_ catalog: Catalog) {
        var endings = Set<String>()
        catalog.tools.forEach { endings.formUnion($0.extensions.keys) }
        var wrong: [String] = [], offered = 0
        for ending in endings.sorted() {
            var want = Set<String>()
            for c in catalog.tools {
                for p in c.pairs where p.from == c.extensions[ending] { want.insert("\(c.tool):\(p.to)") }
            }
            let got = catalog.offers(for: URL(fileURLWithPath: "/x/a.\(ending)")).map(\.id)
            offered += got.count
            if Set(got) != want || got.count != want.count { wrong.append("\(ending): \(got) wants \(want.sorted())") }
        }
        check("the app offers exactly the pairs the commands claim", wrong.isEmpty, wrong.joined(separator: "; "))
        check("there are pairs to offer", offered > 100, "\(offered)")
        let missing = catalog.tools.flatMap { c in c.pairs.flatMap(\.options).filter { f in !c.options.contains { $0.flag == f } } }
        check("every option a pair names is described", missing.isEmpty, "\(missing)")
    }

    private static func arguments() {
        let settings = [Setting(flag: "--a", type: "bool", label: "A"), Setting(flag: "--n", type: "int", label: "N"),
                        Setting(flag: "--t", type: "text", label: "T")]
        check("set options become flags in the command's order",
              Arguments.settings(["--t": "x y", "--n": "7", "--a": "on"], in: settings) == ["--a", "--n", "7", "--t", "x y"])
        check("an empty one adds nothing", Arguments.settings(["--n": "", "--zz": "1"], in: settings).isEmpty)
    }

    private static func flags() {
        check("files alone open the window", Flags.read(["a.csv", "b.csv"]) == .app(files: ["a.csv", "b.csv"]))
        check("--to converts", Flags.read(["--to", "JSON", "a.csv"]) == .convert(to: "json", files: ["a.csv"]))
        check("a name starting with a dash goes after --", Flags.read(["--to", "json", "--", "-a.csv"]) == .convert(to: "json", files: ["-a.csv"]))
        check("a mistyped flag does not start the app", Flags.read(["--frob"]) == .wrong("unknown: --frob"))
        check("--to with no file is wrong", Flags.read(["--to", "json"]) == .wrong("--to needs at least one file"))
        check("a macOS setting is passed over", Flags.read(["-AppleLanguages", "(en)"]) == .app(files: []))
    }

    private static func summaries() {
        var one = Report(output: "/x/a.xlsx", outputs: ["/x/a.xlsx"], fidelity: "simplified", lost: "", notes: [], command: "", info: .init())
        check("one file made is named", Headless.summary(made: [one], failed: [], to: "xlsx") == "Made a.xlsx", Headless.summary(made: [one], failed: [], to: "xlsx"))
        one.changes = [.init(code: "formulas_to_values", text: "Formulas became their values")]
        let said = Headless.summary(made: [one], failed: [], to: "xlsx")
        check("with what changed in it", said.contains("a.xlsx") && said.contains("Formulas became their values"), said)
        check("a failure is in the same notification",
              Headless.summary(made: [one, one], failed: [("b.csv", "The file is empty")], to: "xlsx")
              == "Made 2 XLSX files. Not converted: b.csv, The file is empty")
    }

    // MARK: Through the app's own path

    /// Lets the main queue run until something is so.
    private static func wait(_ limit: Double = 120, _ done: () -> Bool) {
        let end = Date().addingTimeInterval(limit)
        while !done() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    }

    private static func write(_ url: URL, _ text: String) { try? Data(text.utf8).write(to: url) }
    private static func read(_ url: URL) -> String { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }

    private static func store(_ catalog: Catalog) -> Store {
        let s = Store()
        s.remembers = false
        s.take(catalog)
        return s
    }

    /// Picks for the file on screen, or for the first of a kind, and waits for the result.
    private static func pick(_ s: Store, _ to: String, _ family: Family? = nil) {
        s.pick(family ?? s.item?.family ?? .other, to)
        wait { !s.working }
    }
    private static func save(_ s: Store) {
        s.save()
        wait { !s.saving }
    }
    private static func listed(_ folder: URL) -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }
    private static func room(_ root: URL, _ name: String) -> URL {
        let folder = root.appendingPathComponent(name)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static let long = "12345678901234567890"
    private static var table: String { "id,code,name\n\(long),000742,café\n98765432109876543210,007,two\n" }

    private static func roundTrip(_ catalog: Catalog, _ root: URL) {
        let folder = room(root, "round trip"), source = folder.appendingPathComponent("ids é.csv")
        write(source, table)
        let there = store(catalog)
        there.add([source])
        check("a new file has nothing picked, and is shown as it is", there.item?.making == .idle && there.side == .before && there.ready.isEmpty)
        wait { there.tables[there.items[0].id] != nil }
        check("its rows can be read before anything is picked", there.tables[there.items[0].id]?.preview?.sheets.first?.before.first?.first == long,
              "\(String(describing: there.tables[there.items[0].id]?.preview))")
        pick(there, "xlsx")
        guard there.items[0].made != nil else { return check("csv to xlsx is made", false, "\(there.items[0].making)") }
        check("a pick makes the result and turns to it", there.side == .after)
        check("nothing is beside the original until it is saved", listed(folder) == [source.lastPathComponent], "\(listed(folder))")
        check("the line is the command's own", there.command(there.selected)?.hasPrefix("zconvert ") == true && there.command(there.selected)?.hasSuffix(" --to xlsx") == true, there.command(there.selected) ?? "none")
        save(there)
        guard let made = there.items[0].saved.first else { return check("csv to xlsx is saved", false, "\(there.items[0].making) \(there.note ?? "")") }
        check("beside the original, under its name", made.path == folder.appendingPathComponent("ids é.xlsx").path, made.path)
        let back = store(catalog)
        back.add([made])
        pick(back, "csv")
        check("a taken name is said before saving", back.takenName == "ids é 2.csv", back.takenName ?? "none")
        save(back)
        guard let again = back.items[0].saved.first else { return check("xlsx to csv is saved", false, "\(back.items[0].making)") }
        check("never over the original: a free name", again.path == folder.appendingPathComponent("ids é 2.csv").path, again.path)
        check("20-digit ids and leading zeros come back unchanged", read(again) == table, read(again))
        check("the original is untouched", read(source) == table)
        check("the size shown is the result's", back.items[0].made?.bytes == Int64(read(again).utf8.count))

        let named = store(catalog)
        named.add([source])
        pick(named, "tsv")
        named.name = "a/b: c"
        named.downloads = room(root, "downloads")
        named.place = .downloads
        save(named)
        check("under a typed name, in the chosen place", listed(named.downloads) == ["a-b- c.tsv"], "\(listed(named.downloads))")
        named.close()
        wait(2) { false }
        check("closing leaves what was saved", listed(named.downloads) == ["a-b- c.tsv"] && FileManager.default.fileExists(atPath: source.path))
    }

    /// Every sheet comes out, or the app says which did not.
    private static func workbooks(_ catalog: Catalog, _ root: URL) {
        let folder = room(root, "sheets"), book = folder.appendingPathComponent("two.xlsx")
        let script = "import sys, openpyxl; b = openpyxl.Workbook(); s = b.active; s.title = 'People'; [s.append(r) for r in (['id', 'n'], ['007', 1], ['008', 2])]; p = b.create_sheet('Places'); [p.append(r) for r in (['city'], ['Oslo'])]; b.save(sys.argv[1])"
        let made = KitCommand.run("/usr/bin/env", ["uv", "run", "--quiet", "--offline", "--with", "openpyxl", "python3", "-c", script, book.path], limit: 60, environment: Tools.environment)
        guard FileManager.default.fileExists(atPath: book.path) else { return check("a workbook of two sheets is made for the test", false, made.text + made.complaint) }
        let s = store(catalog)
        s.add([book])
        pick(s, "csv")
        check("a workbook becomes a file for each sheet", s.items[0].made?.files.count == 2, "\(s.items[0].making)")
        wait { s.tables[s.items[0].id]?.sheets != nil }
        check("its sheets are listed with their rows", s.sheets(s.items[0])?.map(\.rows) == [2, 1], "\(String(describing: s.sheets(s.items[0])))")
        s.toggle(sheet: "Places")
        wait { !s.working }
        check("one unticked is left out, and said", s.items[0].made?.files.count == 1 && s.items[0].made?.report.changes?.contains(where: Changed.loud) == true,
              "\(s.items[0].made?.files.count ?? 0) \(String(describing: s.items[0].made?.report.changes))")
        s.toggle(sheet: "People")
        check("the last one stays ticked", s.items[0].without == ["Places"])
        save(s)
        check("the saved file holds that sheet", s.items[0].saved.first.map(read) == "id,n\n007,1\n008,2\n", s.items[0].saved.first.map(read) ?? "none")
        check("a line for a terminal names the sheet", s.command(s.selected)?.contains("--sheet People") == true, s.command(s.selected) ?? "none")
        if let past = s.recent.first { s.again(past) } else { check("the job is remembered", false) }
        wait { !s.working && s.still }
        check("done again, the sheet is left out again", s.items.first?.made?.files.count == 1 && s.items.first?.without == ["Places"], "\(s.items)")
        s.toggle(sheet: "Places")
        check("with every sheet, the line says it", s.command(s.selected)?.contains("--all-sheets") == true, s.command(s.selected) ?? "none")
    }

    /// "The form says under 20 KB."
    private static func smaller(_ catalog: Catalog, _ root: URL) {
        let folder = room(root, "smaller"), picture = folder.appendingPathComponent("noise.png")
        var noise = SystemRandomNumberGenerator()
        guard let bits = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 400, pixelsHigh: 300, bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 1200, bitsPerPixel: 24),
              let data = bits.bitmapData else { return check("a picture is made for the test", false) }
        for i in 0..<360_000 { data[i] = UInt8.random(in: 0...255, using: &noise) }
        try? bits.representation(using: .png, properties: [:])?.write(to: picture)
        let s = store(catalog)
        s.add([picture])
        pick(s, "jpg")
        let full = s.items[0].made?.bytes ?? 0
        s.set(.picture, "--max-bytes", "20000")
        wait { !s.working }
        let small = s.items[0].made?.bytes ?? 0
        check("a limit on the size is kept", full > 20_000 && small > 0 && small <= 20_000, "\(full) \(small) \(s.items[0].making)")
        check("nothing is written while trying sizes", listed(folder) == ["noise.png"])
        pick(s, "png")
        check("the same kind again starts with a limit", s.choices[.picture]?.values["--max-bytes"] != nil && s.items[0].made != nil, "\(s.choices) \(s.items[0].making)")
    }

    /// A page's pictures sit in a folder the text links to by name.
    private static func documents(_ catalog: Catalog, _ root: URL) {
        let folder = room(root, "documents"), page = folder.appendingPathComponent("p.md")
        try? IconArt.image(32).tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }?.write(to: folder.appendingPathComponent("dot.png"))
        write(page, "# P\n\n![dot](dot.png)\n")
        let first = store(catalog)
        first.add([page])
        pick(first, "docx")
        save(first)
        guard let word = first.items[0].saved.first else { return check("md to docx is saved", false, "\(first.items[0].making)") }
        let s = store(catalog)
        s.add([word])
        pick(s, "md")
        s.name = "renamed"
        save(s)
        let text = s.items[0].saved.first.map(read) ?? ""
        let link = text.range(of: #"renamed[^)"\s]*\.png"#, options: .regularExpression).map { String(text[$0]) } ?? ""
        check("a page saved under a new name still finds its pictures", !link.isEmpty && FileManager.default.fileExists(atPath: folder.appendingPathComponent(link).path), "\(link) \(listed(folder)) \(text)")
    }

    private static func refusals(_ catalog: Catalog, _ root: URL) {
        let folder = room(root, "refused"), ragged = folder.appendingPathComponent("rag.csv")
        write(ragged, "a,b,c\n1,2,3\n4,5\n")
        let s = store(catalog)
        s.add([ragged])
        wait { s.unread[s.items[0].id] != nil }
        check("a table that cannot be read says why before anything is picked", s.unread[s.items[0].id]?.message == "Row 3 has 2 columns, the header has 3")
        pick(s, "json")
        guard case .refused(let why) = s.items[0].making else { return check("uneven rows are refused", false, "\(s.items[0].making)") }
        check("in the command's words", why.message == "Row 3 has 2 columns, the header has 3", why.message)
        check("with its button", why.fixes.map(\.args) == [["--ragged"]], "\(why.fixes)")
        s.save()
        check("and Save has nothing to do", s.ready.isEmpty && !s.saving && listed(folder) == ["rag.csv"])
        check("while the line it would run is still shown", s.command(s.selected)?.hasSuffix("rag.csv --to json") == true, s.command(s.selected) ?? "none")
        if let fix = why.fixes.first { s.apply(fix, to: s.items[0].id) }
        wait { !s.working }
        check("the button's flag makes it work", s.items[0].made?.report.command.contains("--ragged") == true, "\(s.items[0].making)")

        let unknown = folder.appendingPathComponent("a.zzz"), sub = room(folder, "dir")
        write(unknown, "x")
        write(sub.appendingPathComponent("in.csv"), "n\n1\n")
        let none = store(catalog)
        none.add([unknown])
        check("an unknown kind has nothing to pick, and no line", none.cannot(none.items[0]) && none.targets(.other).isEmpty && none.command(none.selected) == nil)
        none.add([sub])
        check("a folder is the files in it", none.items.map(\.name) == ["a.zzz", "in.csv"], "\(none.items.map(\.name))")
        check("what cannot be converted is listed first", none.order.first?.name == "a.zzz")
    }

    private static func manyFiles(_ catalog: Catalog, _ root: URL) {
        let folder = room(root, "many"), files = ["a", "b", "c", "d", "e"].map { folder.appendingPathComponent($0 + ".csv") }
        files.forEach { write($0, "n\n1\n") }
        let page = folder.appendingPathComponent("p.md")
        write(page, "# P\n")
        let s = store(catalog)
        s.downloads = room(root, "many out")
        s.add(files)
        s.add([page, files[0]])
        check("a file added twice is listed once", s.items.count == 6)
        check("many go to a folder of their own", s.place == .fresh, "\(s.place)")
        try? FileManager.default.removeItem(at: files[1])
        pick(s, "json", .table)
        check("one pick serves the kind, and only that kind", s.items.map { $0.made != nil } == [true, false, true, true, true, false], "\(s.items.map(\.making))")
        if case .refused(let why) = s.items[1].making { check("one failure says why", why.code == "no_file", why.code) } else { check("one failure says why", false) }
        save(s)
        check("the rest are saved together", listed(s.downloads.appendingPathComponent("Converted")) == ["a.json", "c.json", "d.json", "e.json"], "\(listed(s.downloads))")
        check("and the ones that were not are counted", s.finished && s.items.filter { $0.saved.isEmpty }.map(\.name) == ["b.csv", "p.md"])

        check("and what is left is named", s.unpicked == ["1 document"], "\(s.unpicked)")
        pick(s, "html", .document)
        check("picking for the rest later keeps what is saved", s.ready.map(\.name) == ["p.md"] && s.items[0].saved.count == 1 && s.unwanted.isEmpty, "\(s.ready.map(\.name))")
        save(s)
        check("and adds to the same folder, once each", listed(s.downloads.appendingPathComponent("Converted")) == ["a.json", "c.json", "d.json", "e.json", "p.html"], "\(listed(s.downloads.appendingPathComponent("Converted")))")

        // Two of the same name in different folders, into one.
        let twins = [room(folder, "x"), room(folder, "y")].map { $0.appendingPathComponent("t.csv") }
        write(twins[0], "n\n1\n")
        write(twins[1], "n\n2\n")
        let two = store(catalog)
        two.downloads = room(root, "twins out")
        two.add(twins)
        pick(two, "tsv")
        save(two)
        check("files of one name do not replace each other", listed(two.downloads.appendingPathComponent("Converted")) == ["t 2.tsv", "t.tsv"], "\(listed(two.downloads.appendingPathComponent("Converted")))")
    }

    /// Another pick after a save keeps the first file until told otherwise.
    private static func changedMind(_ catalog: Catalog, _ root: URL) {
        let folder = room(root, "mind"), trash = room(root, "trash"), source = folder.appendingPathComponent("m.csv")
        write(source, "n\n1\n")
        let s = store(catalog)
        s.toTrash = { try FileManager.default.moveItem(at: $0, to: trash.appendingPathComponent($0.lastPathComponent)) }
        s.add([source])
        pick(s, "json")
        save(s)
        pick(s, "tsv")
        check("the file saved before is named and still there", s.unwanted.map(\.lastPathComponent) == ["m.json"] && listed(folder) == ["m.csv", "m.json"], "\(s.unwanted)")
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("m.json"))
        write(folder.appendingPathComponent("m.json"), "mine")
        s.putInTrash()
        check("another file with its name is left alone", listed(trash).isEmpty && read(folder.appendingPathComponent("m.json")) == "mine" && s.note != nil, "\(listed(trash))")
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("m.json"))
        pick(s, "json")
        save(s)
        pick(s, "tsv")
        s.putInTrash()
        check("it goes to the Trash, and only it", listed(trash) == ["m.json"] && listed(folder) == ["m.csv"] && s.unwanted.isEmpty, "\(listed(folder))")
    }

    /// A save is whole or not at all, and is of what was seen.
    private static func whole(_ catalog: Catalog, _ root: URL) {
        let folder = room(root, "whole"), out = room(root, "whole out"), a = folder.appendingPathComponent("a.csv")
        write(a, "n\n1\n")
        let missing = folder.appendingPathComponent("gone.csv")
        check("a save that breaks half way takes back what it put out", (try? Store.put([a, missing], stem: "a", as: "x", in: out)) == nil && listed(out).isEmpty, "\(listed(out))")
        var asked = 0
        check("one that is stopped leaves nothing", (try? Store.put([a, a], stem: "a", as: "x", in: out) { asked += 1; return asked > 1 }) == nil && listed(out).isEmpty, "\(listed(out))")

        let s = store(catalog)
        s.downloads = out
        s.add([a])
        s.place = .downloads
        pick(s, "tsv")
        write(a, "n\n22\n")
        s.save()
        check("a file changed since it was read is not saved unseen", !s.saving && !s.finished && s.note != nil && listed(out).isEmpty, s.note ?? "")
        wait { !s.working }
        s.typed = { s.pick(.table, "json") }
        save(s)
        check("what was typed last is what is saved", listed(out) == ["a.json"], "\(listed(out))")

        s.close()
        s.add([a])
        s.place = .downloads
        s.pick(.table, "xlsx")
        s.save()
        s.add([folder.appendingPathComponent("b.csv")])
        check("files that come while saving do not join it", s.items.count == 1 && s.note == "Not added while saving", s.note ?? "")
        s.stop()
        wait { s.still && !s.saving }
        check("nothing is saved after a stop", s.items[0].making == .stopped && !s.finished && listed(out) == ["a.json"], "\(s.items[0].making) \(listed(out))")
        check("what a button set gives way to a setting", Store.without("--max-bytes", ["--ragged", "--max-bytes", "5", "--fill"]) == ["--ragged", "--fill"])
    }

    /// Stop means stop: nothing is left, then or later.
    private static func stopping(_ catalog: Catalog, _ root: URL) {
        let table = room(root, "stop").appendingPathComponent("big.csv")
        write(table, "id,v\n" + (0..<500_000).map { "00\($0),\($0).5\n" }.joined())

        let film = room(root, "film").appendingPathComponent("long.mp4")
        let made = KitCommand.run("/opt/homebrew/bin/ffmpeg", ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=1280x720:rate=30:duration=60",
                                                               "-c:v", "libx264", "-preset", "ultrafast", film.path], limit: 120)
        check("a long film is made for the test", made.ok, made.complaint)
        stop(catalog, [(table, "xlsx"), (film, "webm")])
    }

    private static func stop(_ catalog: Catalog, _ jobs: [(file: URL, to: String)]) {
        let stores = jobs.map { job in
            let s = store(catalog)
            s.add([job.file])
            s.pick(s.items[0].family, job.to)
            s.save()
            return s
        }
        wait(1.5) { false }
        let midway = stores.map(\.working)
        stores.forEach { $0.stop() }
        wait(30) { stores.allSatisfy { $0.still && !$0.saving } }
        // Long enough for work that carried on to show itself.
        wait(8) { false }
        for (n, job) in jobs.enumerated() {
            let folder = job.file.deletingLastPathComponent(), name = "stop \(job.file.pathExtension) to \(job.to)", s = stores[n]
            check("\(name): stopped part way", midway[n] && s.items[0].making == .stopped && !s.finished, "\(midway[n]) \(s.items[0].making)")
            check("\(name): nothing is left, then or later", listed(folder) == [job.file.lastPathComponent], "\(listed(folder))")
            let running = KitCommand.run("/usr/bin/pgrep", ["-f", folder.path], limit: 10)
            check("\(name): nothing is still working on it", running.status == 1, running.text)
        }
    }

    private static func pasting(_ catalog: Catalog, _ root: URL) {
        let folder = room(root, "paste")
        // A clipboard of its own, so the owner's is never read or written.
        let board = NSPasteboard(name: .init("dev.mac-convert.selftest"))
        defer { board.releaseGlobally() }
        board.clearContents()
        let s = store(catalog)
        s.paste(board, into: folder)
        check("an empty clipboard says so", s.items.isEmpty && s.note == "No file or picture to paste", s.note ?? "")
        board.setData(IconArt.image(32).tiffRepresentation ?? Data(), forType: .tiff)
        s.paste(board, into: folder)
        check("a picture is saved, then listed", s.items.count == 1 && s.items.first?.url.pathExtension == "tiff" && (s.items.first?.bytes ?? 0) > 0)
        pick(s, "png")
        check("and converts like any file", s.items[0].made != nil, "\(s.items.map(\.making))")
    }

    /// What a kind was last saved as is ready on the next file, and a whole job repeats in one press.
    private static func remembered(_ catalog: Catalog, _ root: URL) {
        let folder = room(root, "remembered"), a = folder.appendingPathComponent("a.csv"), b = folder.appendingPathComponent("b.csv")
        write(a, "n\n1\n")
        write(b, "n\n2\n")
        let suite = "dev.mac-convert.selftest.\(getpid())"
        guard let defaults = UserDefaults(suiteName: suite) else { return check("a settings store of its own", false) }
        defer {
            defaults.removePersistentDomain(forName: suite)
            // macOS writes the emptied store back a moment later, a file for every run of this test.
            CFPreferencesAppSynchronize(suite as CFString)
            try? FileManager.default.removeItem(at: URL.libraryDirectory.appendingPathComponent("Preferences/\(suite).plist"))
        }
        let first = Store(defaults: defaults)
        first.take(catalog)
        first.add([a])
        pick(first, "json")
        let early = Store(defaults: defaults)
        early.take(catalog)
        early.add([b])
        check("a pick that was only looked at is not kept", early.items[0].making == .idle)
        save(first)
        let second = Store(defaults: defaults)
        second.take(catalog)
        second.add([b])
        wait { !second.working }
        check("what it was last saved as is ready on a new file", second.choices[.table]?.to == "json" && second.items[0].made != nil)
        check("the job is under Recent", second.recent.map(\.title) == ["a.csv to JSON"], "\(second.recent.map(\.title))")
        if let past = second.recent.first { second.again(past) }
        wait { !second.working }
        check("and comes back whole", second.items.map(\.name) == ["a.csv"] && second.items[0].made != nil && second.name == "a")
        try? FileManager.default.removeItem(at: a)
        if let past = second.recent.first { second.again(past) }
        check("unless its file is gone", second.items.isEmpty && second.recent.isEmpty)

        let board = NSPasteboard(name: .init("dev.mac-convert.selftest.files"))
        defer { board.releaseGlobally() }
        board.clearContents()
        board.writeObjects([b as NSURL])
        second.paste(board, into: folder)
        check("a copied file is pasted as itself", second.items.map(\.name) == ["b.csv"])

        // Files opened before the commands have answered.
        let quick = Store(defaults: defaults)
        quick.remembers = false
        quick.add([b])
        quick.take(catalog)
        wait { !quick.working }
        check("a file that came first is read once the commands answer", quick.items.count == 1 && quick.items[0].family == .table && quick.selected == quick.items[0].id && quick.name == "b", "\(quick.items)")
    }

    private static func headless(_ root: URL) {
        let folder = root.appendingPathComponent("headless")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let a = folder.appendingPathComponent("a.csv")
        write(a, "n\n1\n")
        setenv("MAC_CONVERT_NOTIFY", "print", 1)
        defer { unsetenv("MAC_CONVERT_NOTIFY") }
        check("--to makes the file without a window", Headless.convert([a.path], to: "json") == 0
              && FileManager.default.fileExists(atPath: folder.appendingPathComponent("a.json").path))
        check("and a format it cannot make is a failure", Headless.convert([a.path], to: "mp3") == 1)
    }

    /// The installed command marks its download button. A stand-in `uv` that has
    /// nothing makes it ask, and nothing is fetched.
    private static func network(_ root: URL) {
        let folder = root.appendingPathComponent("offline")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let uv = folder.appendingPathComponent("uv"), table = folder.appendingPathComponent("t.csv")
        write(uv, "#!/bin/sh\nexit 1\n")
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: uv.path)
        write(table, "a\n1\n")
        guard let exe = Tools.path("zconvert") else { return check("zconvert is there", false) }
        var env = Tools.environment
        env["PATH"] = folder.path + ":" + (env["PATH"] ?? "")
        env["ZCONVERT_PY"] = nil
        let got = KitCommand.run(exe, [table.path, "--to", "xlsx", "--dry-run", "--json"], limit: 60, environment: env)
        guard case .refused(let why)? = Answer.read(got.out) else { return check("a missing download is refused", false, got.text + got.complaint) }
        check("a fix that would use the network says so", why.code == "needs_download" && why.fixes.map(\.network) == [true], "\(why)")
    }

    /// A command that is missing, or answers in a shape this app does not know.
    private static func broken(_ root: URL) {
        let folder = root.appendingPathComponent("bin")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fake = folder.appendingPathComponent("zconvert")
        write(fake, "#!/bin/sh\necho '{\"tool\":\"zconvert\",\"version\":\"9\",\"shape\":2,\"formats\":[],\"extensions\":{},\"pairs\":[],\"options\":[],\"flags\":[]}'\n")
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
        setenv("MAC_CONVERT_BIN", folder.path, 1)
        defer { unsetenv("MAC_CONVERT_BIN") }
        let found = Tools.load()
        check("a newer shape is not half read", found.catalog.isEmpty && found.problems["zconvert"] == "Newer than this app", "\(found.problems)")
        check("a missing command is named", found.problems["zmedia"] == "Not installed")
    }
}
