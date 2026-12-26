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
    /// A folder to save in, or nil when none was chosen.
    var folder: () -> URL?
    var settings: () -> Void

    static let live = Actions(
        board: .general,
        reveal: { NSWorkspace.shared.activateFileViewerSelecting($0) },
        open: { NSWorkspace.shared.open($0) },
        choose: { store in
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = true
            panel.message = "Files or a folder to convert"
            if panel.runModal() == .OK { store.add(panel.urls) }
        },
        pasteFolder: { URL.downloadsDirectory },
        folder: {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.message = "Save in"
            panel.prompt = "Choose"
            return panel.runModal() == .OK ? panel.url : nil
        },
        settings: { NSApp.sendAction(#selector(AppDelegate.openSettings), to: nil, from: nil) })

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

/// The keys of the window. Settings lists them from the same table.
@MainActor
enum Keys {
    static let table: [(keys: String, does: String)] = [
        ("1 to 9", "Pick what it becomes"),
        ("Return", "Save, then the next file"),
        ("Space", "Before and after"),
        ("Up, Down", "Select a file"),
        ("Delete", "Take the selected file off the list"),
        ("Esc", "Stop, or close the files"),
        ("\u{2318}O", "Choose files or a folder"),
        ("\u{2318}V", "Paste a file or a picture"),
        ("\u{2318}C", "Copy the saved file, or the command"),
        ("\u{2318}R", "Show it in Finder"),
        ("\u{2318},", "Settings"),
    ]

    static func handle(_ event: NSEvent, store: Store, actions: Actions) -> Bool {
        // A field being typed in keeps its keys.
        if event.window?.firstResponder is NSTextView { return false }
        let command = event.modifierFlags.contains(.command)
        // Under Settings the files keep still.
        if WindowPlace.shared.showing {
            if event.keyCode == 53 { WindowPlace.shared.showing = false; return true }
            return false
        }
        let plain = event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        let key = event.charactersIgnoringModifiers ?? "", saved = store.items.flatMap(\.saved)
        if command {
            switch key {
            case "o": actions.choose(store)
            case "v": store.paste(actions.board, into: actions.pasteFolder())
            case "s": store.save()
            case "c": if !saved.isEmpty { actions.copy(files: saved) } else if let line = store.command(store.selected) { actions.copy(line) } else { return false }
            case "r": if !saved.isEmpty { actions.reveal(saved) } else if let item = store.item { actions.reveal([item.url]) } else { return false }
            default: return false
            }
            return true
        }
        guard plain else { return false }
        switch event.keyCode {
        // A second Return in haste is not "next".
        case 36, 76: if store.finished { if !event.isARepeat, Date().timeIntervalSince(store.savedAt) > 1 { store.close() } } else { store.save() }
        case 49: if let item = store.item, store.offer(item) != nil { store.side = store.side == .after ? .before : .after }
        case 53: if store.saving { store.stop() } else { store.close() }
        case 125: store.select(by: 1)
        case 126: store.select(by: -1)
        case 51, 117: if let id = store.selected { store.remove(id) }
        default:
            guard let n = Int(key), n >= 1, let item = store.item else { return false }
            let all = store.targets(item.family)
            guard n <= all.count else { return false }
            store.pick(item.family, all[n - 1])
        }
        return true
    }
}
