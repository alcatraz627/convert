import Foundation

/// The entry points without a window: what a Finder quick action calls.
enum Headless {
    static func say(_ message: String) {
        // Tests read the line instead of putting a notification on the screen.
        if ProcessInfo.processInfo.environment["MAC_CONVERT_NOTIFY"] == "print" { print("notify: \(message)"); return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "on run argv", "-e", "display notification (item 1 of argv) with title \"mac-convert\"", "-e", "end run", "--", message]
        try? p.run()
        p.waitUntilExit()
    }

    static func urls(_ files: [String]) -> [URL] {
        files.map { URL(fileURLWithPath: $0).standardizedFileURL }
    }

    /// Converts each file to `to` with the command that claims the pair, then
    /// says what happened in one notification. 0 when every file was made.
    static func convert(_ files: [String], to: String) -> Int32 {
        let (catalog, problems) = Tools.load()
        if catalog.isEmpty {
            say("The converters could not be asked: \(problems.map { "\($0.key) \($0.value.lowercased())" }.sorted().joined(separator: ", "))")
            return 1
        }
        var made: [Report] = [], failed: [(String, String)] = []
        for url in urls(files) {
            guard let offer = catalog.offers(for: url).first(where: { $0.pair.to == to && $0.pair.available }) else {
                failed.append((url.lastPathComponent, "cannot become \(to)"))
                continue
            }
            let args = Arguments.make(input: url.path, offer: offer, catalog: catalog, values: [:], extra: [])
            switch Run.once(tool: offer.tool, args: args, input: url, dry: false).answer {
            case .done(let report):
                made.append(report)
                print(report.command)
                print(report.output ?? "")
            case .refused(let why):
                failed.append((url.lastPathComponent, why.message))
                FileHandle.standardError.write(Data("\(url.lastPathComponent): \(why.message)\n".utf8))
            }
        }
        say(summary(made: made, failed: failed, to: to))
        return failed.isEmpty && !made.isEmpty ? 0 : 1
    }

    static func summary(made: [Report], failed: [(String, String)], to: String) -> String {
        let kind = to.uppercased()
        var line = ""
        if made.count == 1, let out = made[0].output {
            let n = made[0].outputs.count
            line = n > 1 ? "Made \(n) \(kind) files" : "Made \(URL(fileURLWithPath: out).lastPathComponent)"
            if let changes = made[0].changes, let first = changes.first { line += ". " + first.text + (changes.count > 1 ? ", and \(changes.count - 1) more" : "") }
        } else if !made.isEmpty {
            line = "Made \(made.reduce(0) { $0 + max($1.outputs.count, 1) }) \(kind) files"
        }
        if let first = failed.first {
            if !line.isEmpty { line += ". " }
            line += failed.count == 1 ? "Not converted: \(first.0), \(first.1)" : "\(failed.count) not converted, first: \(first.0), \(first.1)"
        }
        return line.isEmpty ? "Nothing to convert" : line
    }

    /// What all these files can become, one a line, for a menu built elsewhere.
    static func targets(_ files: [String]) -> Int32 {
        let shared = Tools.load().catalog.common(urls(files))
        shared.forEach { print($0) }
        return shared.isEmpty ? 1 : 0
    }

    /// Every command, its version and its pairs.
    static func dump() -> Int32 {
        let (catalog, problems) = Tools.load()
        for c in catalog.tools {
            print("\(c.tool) \(c.version) at \(Tools.path(c.tool) ?? "?"): \(c.pairs.count) pairs")
            for from in c.formats {
                let to = c.pairs.filter { $0.from == from }.map { $0.to + ($0.available ? "" : " (needs \($0.needs ?? "?"))") }
                if !to.isEmpty { print("  \(from) -> \(to.joined(separator: " "))") }
            }
        }
        for (tool, why) in problems.sorted(by: { $0.key < $1.key }) { print("\(tool): \(why)") }
        return problems.isEmpty ? 0 : 1
    }
}
