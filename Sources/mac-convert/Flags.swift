/// The command line. Anything unknown is answered with the list, so a mistyped
/// flag never starts the app.
enum Flags: Equatable {
    case app(files: [String])
    case convert(to: String, files: [String])
    case targets(files: [String])
    case dump, selfTest, help
    case renderIcon(String)
    case rehearse(dir: String, steps: String)
    case wrong(String)

    static let usage = """
    usage: mac-convert [FILE...]           open the window with these files
           mac-convert --to FMT FILE...    convert without a window, one notification
           mac-convert --targets FILE...   print what all of the files can become
           mac-convert --dump              print what zconvert, zdoconvert and zmedia can do
           mac-convert --self-test         check the app against the installed commands
           mac-convert --rehearse DIR STEPS   drive the window out of sight, with pictures
           mac-convert --render-icon DIR   write the app icon as an .iconset
    A file whose name starts with a dash goes after --.
    """

    static func read(_ args: [String]) -> Flags {
        var files: [String] = [], to: String?, targets = false
        var i = 0, plain = false
        while i < args.count {
            let a = args[i]
            if plain { files.append(a); i += 1; continue }
            switch a {
            case "--": plain = true
            case "-h", "--help", "help": return .help
            case "--dump": return .dump
            case "--self-test": return .selfTest
            case "--render-icon": return i + 1 < args.count ? .renderIcon(args[i + 1]) : .wrong("--render-icon needs a folder")
            case "--rehearse": return i + 2 < args.count ? .rehearse(dir: args[i + 1], steps: args[i + 2]) : .wrong("--rehearse needs a folder and steps")
            case "--targets": targets = true
            case "--to":
                guard i + 1 < args.count, !args[i + 1].hasPrefix("-") else { return .wrong("--to needs a format") }
                to = args[i + 1].lowercased()
                i += 1
            // What macOS itself may add: `-AppleLanguages (en)` and the like.
            case let s where s.hasPrefix("-") && !s.hasPrefix("--") && i + 1 < args.count: i += 1
            case let s where s.hasPrefix("-"): return .wrong("unknown: \(s)")
            default: files.append(a)
            }
            i += 1
        }
        if let to { return files.isEmpty ? .wrong("--to needs at least one file") : .convert(to: to, files: files) }
        if targets { return files.isEmpty ? .wrong("--targets needs at least one file") : .targets(files: files) }
        return .app(files: files)
    }
}
