import Foundation

/// The JSON the three commands speak. Its one definition is zcmd's
/// lib/convreport.py; these types only read it.

/// The answer shape this app was written for.
let knownShape = 1

/// One thing a command can turn into another, and what is lost on the way.
struct Pair: Decodable, Equatable, Sendable {
    var from: String, to: String
    var fidelity: String, lost: String
    var options: [String], requires: [String]
    var available: Bool
    var needs: String?
}

/// A setting a pair may take: a switch, a whole number or a word.
struct Setting: Decodable, Equatable, Sendable {
    var flag: String, type: String, label: String
    var standard: String?
    var min: Int?, max: Int?

    private enum Key: String, CodingKey { case flag, type, label, standard = "default", min, max }

    init(flag: String, type: String, label: String, standard: String? = nil, min: Int? = nil, max: Int? = nil) {
        (self.flag, self.type, self.label, self.standard, self.min, self.max) = (flag, type, label, standard, min, max)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        flag = try c.decode(String.self, forKey: .flag)
        type = try c.decode(String.self, forKey: .type)
        label = try c.decode(String.self, forKey: .label)
        min = try c.decodeIfPresent(Int.self, forKey: .min)
        max = try c.decodeIfPresent(Int.self, forKey: .max)
        standard = (try? c.decodeIfPresent(Int.self, forKey: .standard)).flatMap { $0.map(String.init) }
            ?? (try? c.decodeIfPresent(String.self, forKey: .standard)) ?? nil
    }
}

/// What one command says it can do.
struct Capabilities: Decodable, Equatable, Sendable {
    var tool: String, version: String
    var shape: Int
    var formats: [String]
    var extensions: [String: String]
    var pairs: [Pair]
    var options: [Setting]
    var flags: [String]
}

/// A button a refusal offers: its words, and the arguments to add to the command.
struct Fix: Decodable, Equatable, Sendable {
    var label: String
    var args: [String]
    /// Set by the command on a button whose run would go out to the network.
    var network: Bool?
}

struct Refusal: Decodable, Equatable, Sendable {
    var code: String, message: String
    var fixes: [Fix] = []
    var detail: String?
}

/// What a dry run or a conversion answered, when it went well.
struct Report: Decodable, Equatable, Sendable {
    struct Info: Decodable, Equatable, Sendable {
        var rows: Int?, cols: Int?, width: Int?, height: Int?, frames: Int?, pages: Int?
        var duration: Double?
        var sheets: [String]?
    }
    /// The size of what was made. `info` is about the source, never the result.
    struct Written: Decodable, Equatable, Sendable {
        var bytes: Int64?, width: Int?, height: Int?
    }
    /// One thing this file loses on the way, counted.
    struct Change: Decodable, Equatable, Sendable {
        var code: String, text: String
        var count: Int?
    }
    struct Sheet: Decodable, Equatable, Sendable {
        var name: String, rows: Int, cols: Int, included: Bool
        var output: String?
    }
    /// The first rows as they are and as they would be, a table for each sheet.
    struct Preview: Decodable, Equatable, Sendable {
        struct Table: Decodable, Equatable, Sendable {
            struct Columns: Decodable, Equatable, Sendable { var before: [String], after: [String] }
            enum Key: String, CodingKey { case name, included, columns, before, after, changed, total = "total_rows", renamed = "columns_changed" }
            var name: String?, included: Bool, total: Int
            var columns: Columns, renamed: [Int]
            var before: [[String]], after: [[String]]
            /// Row and column of each cell that differs.
            var changed: [[Int]]

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: Key.self)
                name = try c.decodeIfPresent(String.self, forKey: .name)
                included = try c.decode(Bool.self, forKey: .included)
                total = try c.decode(Int.self, forKey: .total)
                columns = try c.decode(Columns.self, forKey: .columns)
                renamed = try c.decode([Int].self, forKey: .renamed)
                before = try c.decode([[String]].self, forKey: .before)
                after = try c.decode([[String]].self, forKey: .after)
                changed = try c.decode([[Int]].self, forKey: .changed)
            }
        }
        var rows: Int, sheets: [Table]
    }
    var output: String?
    var outputs: [String]
    var written: Written?
    var fidelity: String?
    var lost: String
    var notes: [String]
    var command: String
    var info: Info
    var changes: [Change]?
    var sheets: [Sheet]?
    var preview: Preview?
}

/// Either of the two, from a command's standard output.
enum Answer: Equatable, Sendable {
    case done(Report)
    case refused(Refusal)

    static func read(_ data: Data) -> Answer? {
        struct Head: Decodable { var ok: Bool; var error: Refusal? }
        let json = JSONDecoder()
        guard let head = try? json.decode(Head.self, from: data) else { return nil }
        if head.ok { return (try? json.decode(Report.self, from: data)).map(Answer.done) }
        return head.error.map(Answer.refused)
    }
}
