import AppKit
import ClaudeMacKit

/// What reaches outside the window: Finder, the clipboard, the file chooser.
/// A rehearsal swaps them for ones that only write down what they were asked.
@MainActor
struct Actions {
    var board: NSPasteboard
    var reveal: ([URL]) -> Void
    var open: (URL) -> Void
    var choose: (Store) -> Void
    var pasteFolder: () -> URL

    static let live = Actions(
        board: .general,
        reveal: { NSWorkspace.shared.activateFileViewerSelecting($0) },
        open: { NSWorkspace.shared.open($0) },
        choose: { store in
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = false
            panel.message = "Files to convert"
            if panel.runModal() == .OK { store.add(panel.urls) }
        },
        pasteFolder: { URL.downloadsDirectory })

    func copy(_ text: String) {
        board.clearContents()
        board.setString(text, forType: .string)
    }

    /// The files themselves, so they paste into Finder, mail and chats.
    func copy(files: [URL]) {
        board.clearContents()
        board.writeObjects(files as [NSURL])
    }
}

/// A command as a person would paste it, quoted the way the commands quote
/// their own `command` line (Python's shlex).
enum Shell {
    static func line(_ words: [String]) -> String {
        words.map { w in
            w.range(of: "^[A-Za-z0-9_@%+=:,./-]+$", options: .regularExpression) != nil ? w
                : "'" + w.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
        }.joined(separator: " ")
    }
}

/// The keys of the Convert page. Settings lists them from the same table.
@MainActor
enum Keys {
    static let table: [(keys: String, does: String)] = [
        ("1 to 9", "Pick what the selected kind becomes"),
        ("Return", "Convert"),
        ("Up, Down", "Select a file"),
        ("Delete", "Take the selected file off the list"),
        ("Esc", "Stop, or clear the list"),
        ("\u{2318}O", "Choose files"),
        ("\u{2318}V", "Paste a file or a picture"),
        ("\u{2318}C", "Copy the result, or the command"),
        ("\u{2318}R", "Show the result in Finder"),
    ]

    static func results(_ store: Store) -> [URL] {
        guard let item = store.items.first(where: { $0.id == store.selected }), case .done(let r, _) = item.state else { return [] }
        return r.outputs.map { URL(fileURLWithPath: $0) }
    }

    /// The line for the selected file, or else for the first that has a pick:
    /// what would run, whatever came of it. None only when nothing is picked.
    static func command(_ store: Store) -> String? {
        let selected = store.items.first { $0.id == store.selected }
        for item in (selected.map { [$0] } ?? []) + store.items {
            guard let ask = store.arguments(item.id) else { continue }
            switch item.state {
            case .ready(let r), .done(let r, _): return r.command
            default: return Shell.line([ask.tool] + ask.args)
            }
        }
        return nil
    }

    static func handle(_ event: NSEvent, store: Store, actions: Actions) -> Bool {
        // A field being typed in keeps its keys.
        if event.window?.firstResponder is NSTextView { return false }
        guard WindowPlace.shared.id == "convert" else { return false }
        let command = event.modifierFlags.contains(.command)
        let plain = event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        let key = event.charactersIgnoringModifiers ?? ""
        if command {
            switch key {
            case "o": actions.choose(store)
            case "v": store.paste(actions.board, into: actions.pasteFolder())
            case "c":
                let out = results(store)
                if !out.isEmpty { actions.copy(files: out) } else if let c = Self.command(store) { actions.copy(c) } else { return false }
            case "r":
                let out = results(store)
                if out.isEmpty { return false }
                actions.reveal(out)
            default: return false
            }
            return true
        }
        guard plain else { return false }
        switch event.keyCode {
        case 36, 76: store.convert()
        case 53: if store.running { store.stop() } else { store.clear() }
        case 125: store.select(by: 1)
        case 126: store.select(by: -1)
        case 51, 117: if let id = store.selected { store.remove(id) }
        default:
            guard let n = Int(key), n >= 1, let group = store.focusedGroup, n <= group.offers.count else { return false }
            store.pick(group.id, group.offers[n - 1].id)
        }
        return true
    }
}
