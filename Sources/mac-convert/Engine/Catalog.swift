import Foundation
import UniformTypeIdentifiers

/// One thing a file can become: the command that does it and the pair it claims.
struct Offer: Identifiable, Equatable, Sendable {
    var tool: String
    var pair: Pair
    var id: String { tool + ":" + pair.to }
    /// The same kind again: a smaller or lighter copy.
    var sameKind: Bool { pair.from == pair.to }
}

/// The kinds a person sorts files by. One choice serves all files of a kind.
enum Family: String, Codable, CaseIterable, Sendable {
    case table, picture, video, sound, document, other
    func words(_ n: Int) -> String {
        let one = self == .sound ? "sound file" : self == .other ? "file" : rawValue
        return "\(n) \(one)\(n == 1 ? "" : "s")"
    }
}

/// Formats by the names people use for them. Any other is its own ending.
enum Names {
    static func format(_ id: String) -> String {
        ["xlsx": "Excel", "docx": "Word", "md": "Markdown", "html": "Web page", "epub": "E-book", "webp": "WebP", "webm": "WebM"][id] ?? id.uppercased()
    }
}

/// Everything the commands claim, together. The app holds no list of formats of
/// its own: every ending, target, loss and option here came from --capabilities.
struct Catalog: Equatable, Sendable {
    var tools: [Capabilities] = []

    var isEmpty: Bool { tools.isEmpty }
    /// Every ending some command reads.
    var endings: Set<String> {
        Set(tools.flatMap { c in c.extensions.filter { e in c.pairs.contains { $0.from == e.value } }.keys })
    }

    static func ending(_ url: URL) -> String { url.pathExtension.lowercased() }

    /// The format an ending means, as the command that knows it names it.
    func format(_ url: URL) -> String? {
        tools.lazy.compactMap { $0.extensions[Self.ending(url)] }.first
    }

    /// What this file can become, in the order the commands give.
    func offers(for url: URL) -> [Offer] {
        let ending = Self.ending(url)
        return tools.flatMap { c -> [Offer] in
            guard let from = c.extensions[ending] else { return [] }
            return c.pairs.filter { $0.from == from }.map { Offer(tool: c.tool, pair: $0) }
        }
    }

    /// Sorted by what the commands take it as, and macOS's own word for media.
    func family(_ url: URL) -> Family {
        let all = offers(for: url)
        if all.isEmpty { return .other }
        if all.contains(where: { $0.tool == "zdoconvert" }) { return .document }
        if all.contains(where: { $0.tool == "zconvert" }) { return .table }
        if all.contains(where: { $0.pair.options.contains("--fps") }) { return .video }
        return UTType(filenameExtension: Self.ending(url))?.conforms(to: .audio) == true ? .sound : .picture
    }

    /// What every one of these files can become.
    func common(_ urls: [URL]) -> [String] {
        guard let first = urls.first else { return [] }
        var shared = offers(for: first).filter { !$0.sameKind && $0.pair.available }.map(\.pair.to)
        for url in urls.dropFirst() {
            let these = Set(offers(for: url).filter { !$0.sameKind && $0.pair.available }.map(\.pair.to))
            shared = shared.filter(these.contains)
        }
        return shared
    }

    func capabilities(_ tool: String) -> Capabilities? { tools.first { $0.tool == tool } }

    /// The settings a pair takes, described by its own command.
    func settings(_ offer: Offer) -> [Setting] {
        let all = capabilities(offer.tool)?.options ?? []
        return offer.pair.options.compactMap { flag in all.first { $0.flag == flag } }
    }
}

/// The arguments the app adds to a command for one file. Everything comes from
/// the choice made on screen, so the command shown is the command run.
enum Arguments {
    /// `values` holds only what was set; an empty word and a switch left off add nothing.
    static func settings(_ values: [String: String], in order: [Setting]) -> [String] {
        order.flatMap { s -> [String] in
            guard let v = values[s.flag], !v.isEmpty else { return [] }
            return s.type == "bool" ? [s.flag] : [s.flag, v]
        }
    }

    /// With no `folder` the result goes beside the input. Either way it takes a free name.
    static func make(input: String, name: String? = nil, folder: String? = nil, offer: Offer, catalog: Catalog, values: [String: String], extra: [String]) -> [String] {
        var args = [input] + (name.map { [$0] } ?? []) + ["--to", offer.pair.to]
        if let folder { args += ["--out-dir", folder] }
        args += settings(values, in: catalog.settings(offer))
        args += extra
        // A command that can be told to fetch nothing is told so, and the line shown says it.
        if catalog.capabilities(offer.tool)?.flags.contains("--offline") == true { args.append("--offline") }
        return args
    }
}
