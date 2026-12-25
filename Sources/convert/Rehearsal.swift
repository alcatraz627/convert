import AppKit
import ClaudeMacKit
import SwiftUI

/// The app's window used by keys out of sight, with pictures. Files are real and
/// the commands are the installed ones; Finder, the file chooser and the
/// owner's clipboard are never touched.
///
/// Its own steps, beside the kit's: `load`, `add a|b`, `pick fmt`, `all fmt`,
/// `opt --flag=value`, `settle`, `go`, `done`, `fix`, `select n`, `page id`,
/// `look dark|light`, `textsize small|medium|large`, `board-png path`, `gone path`.
@MainActor
enum Rehearsal {
    static func run(into dir: String, steps: String) -> Int32 {
        setvbuf(stdout, nil, _IOLBF, 0)
        NSApplication.shared.setActivationPolicy(.prohibited)
        Dock.register()
        // What this run changes on screen is put back afterwards.
        let kept = ["look", "textSize", "settings.last", "settings.search", DockPresence.switcherKey]
        let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        let before = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        defer { for k in kept { UserDefaults.standard.set(before[k], forKey: k) } }

        let store = Store()
        store.remembers = false
        let board = NSPasteboard(name: .init("dev.convert.rehearsal"))
        board.clearContents()
        defer { board.releaseGlobally() }
        let pasted = URL(fileURLWithPath: dir).appendingPathComponent("pasted")
        try? FileManager.default.createDirectory(at: pasted, withIntermediateDirectories: true)
        let actions = Actions(
            board: board,
            reveal: { print("  -> Finder would show \($0.map(\.lastPathComponent).joined(separator: ", "))") },
            open: { print("  -> would open \($0.lastPathComponent)") },
            choose: { _ in print("  -> the file chooser would open") },
            pasteFolder: { pasted })

        let w = KitRehearsal.stage(Scaled { RootView(store: store, actions: actions) }, NSSize(width: 660, height: 700))
        let play = KitRehearsal(into: dir) { w }
        play.onKey = { Keys.handle($0, store: store, actions: actions) }
        func until(_ limit: Double, _ done: () -> Bool) {
            let end = Date().addingTimeInterval(limit)
            while !done() && Date() < end { play.wait(0.05) }
        }
        // What the window server shows, or, when the screen is locked and it shows
        // nothing, the window drawn by itself. The log says which.
        play.own["shot"] = { name in
            let file = URL(fileURLWithPath: dir).appendingPathComponent(name + ".png")
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = ["-x", "-o", "-l", "\(w.windowNumber)", file.path]
            p.standardError = FileHandle.nullDevice
            if !CommandLine.arguments.contains("--drawn") { try? p.run() }
            while p.isRunning { play.wait(0.02) }
            if FileManager.default.fileExists(atPath: file.path) { return }
            guard let view = w.contentView, let bits = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: bits)
            try? bits.representation(using: .png, properties: [:])?.write(to: file)
            print("  drawn off screen: \(name)")
        }
        play.own["load"] = { _ in
            let found = Tools.load()
            store.take(found.catalog, problems: found.problems)
        }
        play.own["add"] = { store.add($0.split(separator: "|").map { URL(fileURLWithPath: String($0)) }) }
        play.own["pick"] = { to in
            guard let g = store.focusedGroup, let o = g.offers.first(where: { $0.pair.to == to }) else { print("  -> nothing to pick"); return }
            store.pick(g.id, o.id)
        }
        play.own["all"] = { store.pickAll($0) }
        play.own["opt"] = { said in
            let parts = said.split(separator: "=", maxSplits: 1).map(String.init)
            guard let g = store.focusedGroup else { return }
            store.set(g.id, parts[0], parts.count > 1 ? parts[1] : "on")
        }
        play.own["settle"] = { _ in until(60) { !store.checking } }
        play.own["go"] = { _ in store.convert() }
        play.own["done"] = { _ in until(600) { !store.running && !store.checking } }
        play.own["fix"] = { _ in
            for item in store.items {
                switch item.state {
                case .refused(let why), .failed(let why):
                    if let fix = why.fixes.first { store.apply(fix, to: item.id); return }
                default: break
                }
            }
            print("  -> nothing offers a fix")
        }
        play.own["select"] = { n in
            let order = store.groups.flatMap(\.items)
            if let i = Int(n), order.indices.contains(i) { store.selected = order[i].id }
        }
        play.own["page"] = { WindowPlace.shared.id = $0 }
        play.own["look"] = { if let look = SettingsKit.Look(rawValue: $0) { LookStore.shared.look = look } }
        play.own["textsize"] = { if let size = SettingsKit.Size(rawValue: $0) { LookStore.shared.size = size } }
        play.own["window"] = { said in
            let n = said.split(separator: ",").compactMap { Double($0) }
            if n.count == 2 { w.setContentSize(NSSize(width: n[0], height: n[1])) }
        }
        // The file goes away after the command agreed to it, so one of many fails.
        play.own["gone"] = { try? FileManager.default.moveItem(atPath: $0, toPath: $0 + ".gone") }
        play.own["board-png"] = { path in
            board.clearContents()
            if let data = FileManager.default.contents(atPath: path) { board.setData(data, forType: .png) }
        }
        play.state = {
            let states = store.items.map { item -> String in
                switch item.state {
                case .idle: return "idle"
                case .checking: return "checking"
                case .ready: return "ready"
                case .refused(let why): return "refused(\(why.code))"
                case .running: return "running"
                case .done: return "done"
                case .failed(let why): return "failed(\(why.code))"
                case .stopped: return "stopped"
                }
            }
            return "\(store.stateLine) [\(states.joined(separator: " "))]"
        }
        play.wait(0.5)
        let code = play.run(steps)
        store.stop()
        return code
    }
}
