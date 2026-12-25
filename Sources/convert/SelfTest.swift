import AppKit
import ClaudeMacKit
import Foundation

/// `Convert --self-test`: the app's rules, and the app's own path through the
/// installed commands on made-up files in a temporary folder.
@MainActor
enum SelfTest {
    private static var passed = 0, failed = 0

    private static func check(_ name: String, _ good: Bool, _ detail: @autoclosure () -> String = "") {
        if good { passed += 1 } else { failed += 1; print("FAIL \(name)  \(detail())") }
    }

    static func run() -> Bool {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("convert-selftest-\(getpid())")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        madeUp()
        arguments()
        flags()
        summaries()
        let found = Tools.load()
        check("the three commands answer", found.catalog.tools.count == 3 && found.problems.isEmpty, "\(found.problems)")
        claimed(found.catalog)
        roundTrip(found.catalog, folder)
        refusals(found.catalog, folder)
        manyFiles(found.catalog, folder)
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
        check("a made-up pair is offered, in the command's order", targets("a.foo") == ["bar", "baz", "foo"], "\(targets("a.foo"))")
        check("through every ending the command gives, in any case", targets("a.FO") == ["bar", "baz", "foo"])
        check("and nothing for a kind it does not convert", targets("a.bar").isEmpty && targets("a.csv").isEmpty && targets("a").isEmpty)
        check("a number default is read", caps.options[0].standard == "5")
        check("its settings come from its own description",
              catalog.settings(catalog.offers(for: URL(fileURLWithPath: "/a.foo"))[0]).map(\.label) == ["Level"])
        check("shared targets leave out what is unavailable and the same kind",
              catalog.common([URL(fileURLWithPath: "/a.foo"), URL(fileURLWithPath: "/b.fo")]) == ["bar"])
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
        let one = Report(output: "/x/a.xlsx", outputs: ["/x/a.xlsx"], fidelity: "simplified", lost: "", notes: [], command: "", info: .init())
        check("one file made is named, with what it cost", Headless.summary(made: [one], failed: [], to: "xlsx") == "Made a.xlsx (simplified)")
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

    private static func pick(_ s: Store, _ to: String, group: Int = 0) {
        let g = s.groups[group]
        if let o = g.offers.first(where: { $0.pair.to == to }) { s.pick(g.id, o.id) }
        wait { !s.checking }
    }

    private static func convert(_ s: Store) {
        s.convert()
        wait { !s.running }
    }

    private static func result(_ item: Item) -> Report? {
        if case .done(let r, _) = item.state { return r }
        return nil
    }

    private static let long = "12345678901234567890"
    private static var table: String { "id,code,name\n\(long),000742,café\n98765432109876543210,007,two\n" }

    private static func roundTrip(_ catalog: Catalog, _ root: URL) {
        let folder = root.appendingPathComponent("round trip")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = folder.appendingPathComponent("ids é.csv")
        write(source, table)
        let there = store(catalog)
        there.add([source])
        pick(there, "xlsx")
        guard case .ready(let plan) = there.items[0].state else { return check("csv to xlsx is agreed", false, "\(there.items[0].state)") }
        check("asking first writes nothing", (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.count == 1)
        check("the command shown is the command's own line", plan.command.hasPrefix("zconvert ") && plan.command.hasSuffix(" --to xlsx"), plan.command)
        if let ask = there.arguments(there.items[0].id) {
            check("a line the app writes itself is quoted as the command quotes it", Shell.line([ask.tool] + ask.args) == plan.command,
                  Shell.line([ask.tool] + ask.args) + " | " + plan.command)
        }
        convert(there)
        guard let made = result(there.items[0])?.output else { return check("csv to xlsx is made", false, "\(there.items[0].state)") }
        check("beside the original, under its name", made == folder.appendingPathComponent("ids é.xlsx").path, made)
        let back = store(catalog)
        back.add([URL(fileURLWithPath: made)])
        pick(back, "csv")
        convert(back)
        guard let again = result(back.items[0])?.output else { return check("xlsx to csv is made", false, "\(back.items[0].state)") }
        check("never over the original: a free name", again == folder.appendingPathComponent("ids é 2.csv").path, again)
        check("20-digit ids and leading zeros come back unchanged", read(URL(fileURLWithPath: again)) == table, read(URL(fileURLWithPath: again)))
        check("the original is untouched", read(source) == table)
        check("the result's own size is read, not the source's", there.items[0].state != back.items[0].state
              && result(back.items[0])?.written?.bytes == Int64(read(URL(fileURLWithPath: again)).utf8.count))
    }

    private static func refusals(_ catalog: Catalog, _ root: URL) {
        let folder = root.appendingPathComponent("refused")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let ragged = folder.appendingPathComponent("rag.csv")
        write(ragged, "a,b,c\n1,2,3\n4,5\n")
        let s = store(catalog)
        s.add([ragged])
        pick(s, "json")
        guard case .refused(let why) = s.items[0].state else { return check("uneven rows are refused before converting", false, "\(s.items[0].state)") }
        check("in the command's words", why.message == "Row 3 has 2 columns, the header has 3", why.message)
        check("with its button", why.fixes.map(\.args) == [["--ragged"]], "\(why.fixes)")
        check("and Convert has nothing to do", s.convertible.isEmpty)
        check("while the line it would run is still shown", Keys.command(s)?.hasSuffix("rag.csv --to json") == true, Keys.command(s) ?? "none")
        if let fix = why.fixes.first { s.apply(fix, to: s.items[0].id) }
        wait { !s.checking }
        convert(s)
        check("the button's flag makes it work", result(s.items[0])?.command.hasSuffix("--ragged") == true, "\(s.items[0].state)")

        let unknown = folder.appendingPathComponent("a.zzz"), sub = folder.appendingPathComponent("dir")
        write(unknown, "x")
        try? FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        let none = store(catalog)
        none.add([unknown, sub])
        check("with nothing picked there is no line", Keys.command(none) == nil)
        check("an unknown kind and a folder have nothing to pick", none.groups.map(\.offers.count) == [0, 0], "\(none.groups.map(\.id))")
    }

    private static func manyFiles(_ catalog: Catalog, _ root: URL) {
        let folder = root.appendingPathComponent("many")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = ["a", "b", "c"].map { folder.appendingPathComponent($0 + ".csv") }
        files.forEach { write($0, "n\n1\n") }
        let page = folder.appendingPathComponent("p.md")
        write(page, "# P\n")
        let s = store(catalog)
        s.add(files)
        s.add([page, files[0]])
        check("a file added twice is listed once", s.items.count == 4)
        check("one kind, one group", s.groups.map(\.id) == ["csv", "md"], "\(s.groups.map(\.id))")
        check("tables and pages share no target", s.common.isEmpty, "\(s.common)")
        pick(s, "json", group: 0)
        check("one choice serves the kind", s.convertible.count == 3, "\(s.convertible.count)")
        try? FileManager.default.removeItem(at: files[1])
        convert(s)
        let states = s.items.prefix(3).map { result($0) != nil }
        check("one failure does not stop the rest", states == [true, false, true], "\(s.items.map(\.state))")
        if case .failed(let why) = s.items[1].state { check("and says why", why.code == "no_file", why.code) } else { check("and says why", false) }
    }

    /// Stop means stop: nothing is left, then or later.
    private static func stopping(_ catalog: Catalog, _ root: URL) {
        let folder = root.appendingPathComponent("stop")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let table = folder.appendingPathComponent("big.csv")
        write(table, "id,v\n" + (0..<500_000).map { "00\($0),\($0).5\n" }.joined())
        stop(catalog, table, to: "xlsx", after: 1.5)

        let films = root.appendingPathComponent("film")
        try? FileManager.default.createDirectory(at: films, withIntermediateDirectories: true)
        let film = films.appendingPathComponent("long.mp4")
        let made = KitCommand.run("/opt/homebrew/bin/ffmpeg", ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=1280x720:rate=30:duration=60",
                                                               "-c:v", "libx264", "-preset", "ultrafast", film.path], limit: 120)
        check("a long film is made for the test", made.ok, made.complaint)
        stop(catalog, film, to: "webm", after: 3)
    }

    private static func stop(_ catalog: Catalog, _ file: URL, to: String, after: TimeInterval) {
        let folder = file.deletingLastPathComponent(), name = "stop \(file.pathExtension) to \(to)"
        func listed() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }
        let s = store(catalog)
        s.add([file])
        pick(s, to)
        s.convert()
        wait(after) { !s.running }
        let midway = s.running
        s.stop()
        wait(30) { !s.running }
        check("\(name): stopped part way", midway && s.items[0].state == .stopped, "\(midway) \(s.items[0].state)")
        // Long enough for work that carried on to show itself.
        wait(8) { false }
        check("\(name): nothing is left, then or later", listed() == [file.lastPathComponent], "\(listed())")
        let running = KitCommand.run("/usr/bin/pgrep", ["-f", folder.path], limit: 10)
        check("\(name): nothing is still working on it", running.status == 1, running.text)
    }

    private static func pasting(_ catalog: Catalog, _ root: URL) {
        let folder = root.appendingPathComponent("paste")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A clipboard of its own, so the owner's is never read or written.
        let board = NSPasteboard(name: .init("dev.convert.selftest"))
        defer { board.releaseGlobally() }
        board.clearContents()
        let s = store(catalog)
        s.paste(board, into: folder)
        check("an empty clipboard says so", s.items.isEmpty && s.note == "No file or picture to paste", s.note ?? "")
        board.setData(IconArt.image(32).tiffRepresentation ?? Data(), forType: .tiff)
        s.paste(board, into: folder)
        check("a picture is saved, then listed", s.items.count == 1 && s.items.first?.url.pathExtension == "tiff" && (s.items.first?.bytes ?? 0) > 0)
        pick(s, "png")
        convert(s)
        check("and converts like any file", result(s.items[0]) != nil, "\(s.items.map(\.state))")
    }

    /// The pick made last time is made again, so a repeat is one press.
    private static func remembered(_ catalog: Catalog, _ root: URL) {
        let folder = root.appendingPathComponent("remembered")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let a = folder.appendingPathComponent("a.csv"), b = folder.appendingPathComponent("b.csv")
        write(a, "n\n1\n")
        write(b, "n\n2\n")
        let suite = "dev.convert.selftest.\(getpid())"
        guard let defaults = UserDefaults(suiteName: suite) else { return check("a settings store of its own", false) }
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = Store(defaults: defaults)
        first.take(catalog)
        first.add([a])
        pick(first, "json")
        let second = Store(defaults: defaults)
        second.take(catalog)
        second.add([b])
        wait { !second.checking }
        check("last time's pick is ready on a new file", second.offer(for: second.groups[0])?.pair.to == "json" && second.convertible.count == 1)

        let board = NSPasteboard(name: .init("dev.convert.selftest.files"))
        defer { board.releaseGlobally() }
        board.clearContents()
        board.writeObjects([a as NSURL])
        second.paste(board, into: folder)
        check("a copied file is pasted as itself", second.items.count == 2 && second.items[1].url.lastPathComponent == "a.csv")
    }

    private static func headless(_ root: URL) {
        let folder = root.appendingPathComponent("headless")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let a = folder.appendingPathComponent("a.csv")
        write(a, "n\n1\n")
        setenv("CONVERT_NOTIFY", "print", 1)
        defer { unsetenv("CONVERT_NOTIFY") }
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
        setenv("CONVERT_BIN", folder.path, 1)
        defer { unsetenv("CONVERT_BIN") }
        let found = Tools.load()
        check("a newer shape is not half read", found.catalog.isEmpty && found.problems["zconvert"] == "Newer than this app", "\(found.problems)")
        check("a missing command is named", found.problems["zmedia"] == "Not installed")
    }
}
