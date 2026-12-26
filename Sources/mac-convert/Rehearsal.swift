import AppKit
import ClaudeMacKit
import SwiftUI
import WebKit

/// The app's window used by keys out of sight, with pictures. Files are real and
/// the commands are the installed ones; Finder, the file chooser and the
/// owner's clipboard are never touched.
///
/// Its own steps, beside the kit's: `load`, `add a|b`, `pick fmt`, `opt --flag=value`,
/// `settle`, `save`, `saved`, `close`, `fix`, `select n`, `side before|after`, `place downloads|beside|fresh`,
/// `sheet name`, `without sheet`, `settings page`, `window w,h`, `look dark|light`,
/// `textsize small|medium|large`, `board-png path`, `gone path`, `past`,
/// `web` (the words of the web page on show, which is not drawn while the window is covered),
/// `webshot name` (that page alone, drawn by itself).
@MainActor
enum Rehearsal {
    static func run(into dir: String, steps: String) -> Int32 {
        setvbuf(stdout, nil, _IOLBF, 0)
        NSApplication.shared.setActivationPolicy(.prohibited)
        Dock.register()
        Theme.start()
        // What this run changes on screen is put back afterwards.
        let kept = ["look", "textSize", "settings.last", "settings.search", DockPresence.switcherKey]
        let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        let before = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        defer { for k in kept { UserDefaults.standard.set(before[k], forKey: k) } }

        let store = Store()
        store.remembers = false
        let board = NSPasteboard(name: .init("dev.mac-convert.rehearsal"))
        board.clearContents()
        defer { board.releaseGlobally() }
        let pasted = URL(fileURLWithPath: dir).appendingPathComponent("pasted")
        try? FileManager.default.createDirectory(at: pasted, withIntermediateDirectories: true)
        let actions = Actions(
            board: board,
            reveal: { print("  -> Finder would show \($0.map(\.lastPathComponent).joined(separator: ", "))") },
            open: { print("  -> would open \($0.lastPathComponent)") },
            choose: { _ in print("  -> the file chooser would open") },
            pasteFolder: { pasted },
            folder: { print("  -> the folder chooser would open"); return pasted },
            settings: { WindowPlace.shared.showing = true })
        // Downloads and the Trash of a rehearsal are folders of its own.
        store.downloads = URL(fileURLWithPath: dir).appendingPathComponent("Downloads")
        store.desktop = URL(fileURLWithPath: dir).appendingPathComponent("Desktop")
        let trash = URL(fileURLWithPath: dir).appendingPathComponent("Trash")
        for folder in [store.downloads, store.desktop, trash] { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        store.toTrash = { try FileManager.default.moveItem(at: $0, to: trash.appendingPathComponent($0.lastPathComponent)); print("  -> \($0.lastPathComponent) to the Trash") }
        store.forgetAll()

        let w = KitRehearsal.stage(Scaled { MainView(store: store, actions: actions) }, AppDelegate.size)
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
            guard let item = store.item, store.targets(item.family).contains(to) else { print("  -> nothing to pick"); return }
            store.pick(item.family, to)
        }
        play.own["opt"] = { said in
            let parts = said.split(separator: "=", maxSplits: 1).map(String.init)
            guard let item = store.item else { return }
            store.set(item.family, parts[0], parts.count > 1 ? parts[1] : "on")
        }
        play.own["settle"] = { _ in until(300) { !store.working }; play.wait(0.6) }
        play.own["save"] = { _ in store.save() }
        play.own["saved"] = { _ in until(600) { !store.saving && !store.working }; play.wait(0.5) }
        play.own["close"] = { _ in store.close() }
        play.own["fix"] = { _ in
            for item in store.items {
                if case .refused(let why) = item.making, let fix = why.fixes.first(where: { $0.network != true }) { store.apply(fix, to: item.id); return }
            }
            print("  -> nothing offers a fix")
        }
        play.own["select"] = { n in if let i = Int(n), store.order.indices.contains(i) { store.select(store.order[i].id) } }
        play.own["side"] = { store.side = $0 == "after" ? .after : .before }
        play.own["place"] = { store.place = $0 == "downloads" ? .downloads : $0 == "fresh" ? .fresh : .beside }
        play.own["sheet"] = { store.sheet = $0 }
        play.own["without"] = { store.toggle(sheet: $0) }
        play.own["web"] = { _ in
            func find(_ v: NSView) -> WKWebView? { (v as? WKWebView) ?? v.subviews.lazy.compactMap(find).first }
            guard let page = w.contentView.flatMap(find) else { print("  -> no web page"); return }
            var said: String?
            page.evaluateJavaScript("document.body.innerText + ' | pictures: ' + [...document.images].map(i => i.naturalWidth).join()") { got, error in said = "\(got ?? error ?? "nothing")" }
            until(10) { said != nil }
            print("  -> \((said ?? "no answer").replacingOccurrences(of: "\n", with: " "))")
        }
        // A web page draws itself for this, covered window or not.
        play.own["webshot"] = { name in
            func find(_ v: NSView) -> WKWebView? { (v as? WKWebView) ?? v.subviews.lazy.compactMap(find).first }
            guard let page = w.contentView.flatMap(find) else { print("  -> no web page"); return }
            var done = false
            page.takeSnapshot(with: nil) { image, _ in
                if let bits = image?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)) { try? bits.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png")) }
                done = true
            }
            until(10) { done }
        }
        play.own["past"] = { _ in if let past = store.recent.first { store.again(past) } else { print("  -> nothing was done before") } }
        play.own["settings"] = { page in
            if !page.isEmpty { WindowPlace.shared.id = page }
            WindowPlace.shared.showing = page != "off"
        }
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
                if !item.saved.isEmpty { return "saved(\(item.saved.map(\.lastPathComponent).joined(separator: ",")))" }
                if let trouble = item.trouble { return "trouble(\(trouble))" }
                switch item.making {
                case .idle: return "idle"
                case .waiting: return "waiting"
                case .running: return "making"
                case .made: return "made"
                case .refused(let why): return "refused(\(why.code))"
                case .already(let words), .left(let words): return "left(\(words))"
                case .stopped: return "stopped"
                }
            }
            return "\(store.stateLine) [\(states.joined(separator: " "))]"
        }
        play.wait(0.5)
        let code = play.run(steps)
        store.stop()
        store.tidy()
        return code
    }
}
