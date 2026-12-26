import Foundation

/// A markdown file as the blocks a page is made of. macOS reads the markdown; this puts its
/// pieces back together, and reads the two things it leaves alone: the lines at the top
/// between dashes, and task boxes.
enum Markdown {
    indirect enum Block: Equatable, Sendable {
        case heading(Int, AttributedString)
        case words(AttributedString)
        case code(String, language: String)
        case quote([Block])
        case list([Entry])
        case table(head: [AttributedString], rows: [[AttributedString]], right: [Bool])
        case picture(URL, String)
        case facts([Fact])
        case rule
    }
    struct Entry: Equatable, Sendable {
        /// Its number, in a numbered list.
        var number: Int?
        /// Ticked or not, for a task.
        var done: Bool?
        var blocks: [Block]
    }
    struct Fact: Equatable, Sendable { var name: String, value: String }

    static func read(_ text: String, beside folder: URL? = nil) -> [Block] {
        let (facts, rest) = front(text)
        let options = AttributedString.MarkdownParsingOptions(allowsExtendedAttributes: false, interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
        guard let whole = try? AttributedString(markdown: rest, options: options, baseURL: folder) else { return [.words(AttributedString(rest))] }
        let root = Node(id: -1, kind: nil)
        for (intent, range) in whole.runs[\.presentationIntent] {
            var at = root
            // Listed from the innermost out.
            for part in (intent?.components ?? []).reversed() {
                if let last = at.kids.last, last.id == part.identity { at = last } else {
                    let next = Node(id: part.identity, kind: part.kind)
                    at.kids.append(next)
                    at = next
                }
            }
            at.text += AttributedString(whole[range])
        }
        return (facts.isEmpty ? [] : [.facts(facts)]) + root.kids.flatMap(blocks)
    }

    private final class Node {
        let id: Int, kind: PresentationIntent.Kind?
        var kids: [Node] = [], text = AttributedString()
        init(id: Int, kind: PresentationIntent.Kind?) { (self.id, self.kind) = (id, kind) }
    }

    private static func blocks(_ n: Node) -> [Block] {
        switch n.kind {
        case .header(let level): return [.heading(level, n.text)]
        case .codeBlock(let language): return [.code(String(n.text.characters).trimmingCharacters(in: .newlines), language: language ?? "")]
        case .blockQuote: return [.quote(n.kids.flatMap(blocks))]
        case .thematicBreak: return [.rule]
        case .orderedList, .unorderedList:
            var numbered = false
            if case .orderedList = n.kind { numbered = true }
            return [.list(n.kids.map { entry($0, numbered) })]
        case .table(let columns):
            let rows = n.kids.map { $0.kids.map(\.text) }
            let width = columns.count
            func full(_ r: [AttributedString]) -> [AttributedString] { Array((r + Array(repeating: AttributedString(), count: max(width - r.count, 0))).prefix(width)) }
            return [.table(head: full(rows.first ?? []), rows: rows.dropFirst().map(full), right: columns.map { $0.alignment == .right })]
        default:
            let loose = n.kids.flatMap(blocks)
            return (n.text.characters.isEmpty ? [] : pictures(n.text)) + loose
        }
    }
    private static func entry(_ n: Node, _ numbered: Bool) -> Entry {
        var inside = (n.text.characters.isEmpty ? [] : [Block.words(n.text)]) + n.kids.flatMap(blocks), number: Int?, done: Bool?
        if numbered, case .listItem(let at) = n.kind { number = at }
        if case .words(let first)? = inside.first {
            let start = String(first.characters.prefix(4)).lowercased()
            if ["[ ] ", "[x] "].contains(start) {
                done = start == "[x] "
                inside[0] = .words(AttributedString(first[first.index(first.startIndex, offsetByCharacters: 4)...]))
            }
        }
        return Entry(number: number, done: done, blocks: inside)
    }
    /// A picture stands on its own; words before and after it stay words.
    private static func pictures(_ text: AttributedString) -> [Block] {
        var out: [Block] = [], words = AttributedString()
        func flush() {
            if !String(words.characters).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.append(.words(words)) }
            words = AttributedString()
        }
        for (picture, range) in text.runs[\.imageURL] {
            guard let picture else { words += AttributedString(text[range]); continue }
            flush()
            out.append(.picture(picture, String(text[range].characters)))
        }
        flush()
        return out
    }

    /// "title: Notes" lines between two rows of dashes at the very top.
    static func front(_ text: String) -> ([Fact], String) {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---", let end = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }), end > 1, end < 60 else { return ([], text) }
        var facts: [Fact] = []
        for line in lines[1..<end] {
            if let colon = line.firstIndex(of: ":"), line.first?.isWhitespace == false, line.first != "-" {
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                facts.append(Fact(name: String(line[..<colon]), value: value.trimmingCharacters(in: CharacterSet(charactersIn: "\"'[]"))))
            } else if !facts.isEmpty {
                let more = line.trimmingCharacters(in: CharacterSet(charactersIn: " -\t"))
                if !more.isEmpty { facts[facts.count - 1].value += (facts[facts.count - 1].value.isEmpty ? "" : ", ") + more }
            }
        }
        return (facts, lines[(end + 1)...].joined(separator: "\n"))
    }
}

/// Which words of a source are what, for its colours.
enum Syntax {
    enum Part: Sendable { case comment, string, number, word, name, mark, quiet }

    /// Rules by language, the first to claim a stretch keeping it.
    private static func rules(_ language: String) -> [(Part, String)] {
        let number = #"(?<![\w.])-?\d[\d_]*(?:\.\d+)?(?:[eE][+-]?\d+)?\b"#
        let quoted = #""(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'"#
        switch language {
        case "json", "jsonl": return [(.name, #""(?:\\.|[^"\\\n])*"(?=\s*:)"#), (.string, #""(?:\\.|[^"\\\n])*""#), (.word, #"\b(?:true|false|null)\b"#), (.number, number)]
        case "yaml", "yml", "toml": return [(.comment, #"(?m)(?:^|\s)#.*$"#), (.name, #"(?m)^\s*(?:- )?[\w.-]+(?=\s*[:=])"#), (.string, quoted), (.word, #"\b(?:true|false|null|yes|no)\b"#), (.number, number)]
        case "html", "xml", "svg": return [(.comment, #"(?s)<!--.*?-->"#), (.string, #""[^"<>]*"(?=[^<>]*>)"#), (.name, #"</?[A-Za-z][\w:-]*|/?>"#), (.word, #"\b[\w:-]+(?==")"#), (.mark, #"&#?\w+;"#)]
        case "md", "markdown": return [(.string, #"(?s)```.*?```|`[^`\n]+`"#), (.name, #"(?m)^#{1,6} .*$"#), (.comment, #"(?m)^>.*$"#), (.word, #"\*\*[^*\n]+\*\*|__[^_\n]+__"#), (.number, #"\[[^\]\n]*\]\([^)\n]*\)"#), (.quiet, #"(?m)^\|?(?: *:?-{3,}:? *\|)+(?: *:?-{3,}:? *)?$|^-{3,}$|\|"#), (.mark, #"(?m)^\s*(?:[-*+]|\d+\.) (?:\[[ xX]\] )?"#)]
        case "": return []
        default:
            let hash = ["py", "python", "sh", "bash", "zsh", "shell", "ruby", "rb", "r", "perl", "make", "dockerfile"].contains(language), dash = ["sql", "lua", "haskell"].contains(language)
            let words = "import|from|as|def|class|struct|enum|func|function|return|if|elif|else|then|fi|for|in|while|do|done|case|esac|switch|break|continue|try|catch|except|finally|throw|throws|raise|with|let|var|const|static|public|private|final|new|self|this|nil|null|None|true|false|True|False|and|or|not|is|lambda|async|await|yield|guard|extension|protocol|interface|type|export|default|package|select|insert|update|delete|where|join|on|group|order|by|limit|create|table|into|values|set|echo|local"
            return [(.comment, hash ? #"(?m)(?:^|(?<=\s))#.*$"# : dash ? #"(?m)--.*$"# : #"(?s)/\*.*?\*/|(?m)(?<!:)//.*$"#), (.string, quoted + "|`[^`]*`"),
                    (.word, (dash ? "(?i)" : "") + #"\b(?:"# + words + #")\b"#), (.name, #"\b[A-Za-z_]\w*(?=\()"#), (.number, number)]
        }
    }

    /// The signs in markdown that are not words: hashes, stars, and what holds a link together.
    static func marks(_ text: String) -> [NSRange] {
        guard let look = try? NSRegularExpression(pattern: #"(?m)^#{1,6}(?= )|\*{1,2}(?=\S)|(?<=\S)\*{1,2}|(?<=\])\([^)\n]*\)"#) else { return [] }
        return look.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)).map(\.range)
    }

    static func parts(_ text: String, _ language: String) -> [(NSRange, Part)] {
        let all = NSRange(location: 0, length: (text as NSString).length)
        var taken = IndexSet(), out: [(NSRange, Part)] = []
        for (part, pattern) in rules(language.lowercased()) {
            guard let look = try? NSRegularExpression(pattern: pattern) else { continue }
            look.enumerateMatches(in: text, range: all) { found, _, _ in
                guard let r = found?.range, r.length > 0, let span = Range(r), !taken.intersects(integersIn: span) else { return }
                taken.insert(integersIn: span)
                out.append((r, part))
            }
        }
        return out
    }
}
