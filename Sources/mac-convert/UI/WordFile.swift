import AppKit
import Foundation

/// A Word file as styled text. macOS reads the words, lists and tables and leaves out what the
/// file's named styles say: how a heading, a quote or a line of code looks. This puts that back.
enum WordFile {
    /// Nil when it holds pictures, which macOS leaves out, or cannot be read.
    static func read(_ url: URL) -> NSAttributedString? {
        guard let bytes = try? Data(contentsOf: url, options: .mappedIfSafe), bytes.range(of: Data("word/media/".utf8)) == nil,
              let words = try? NSAttributedString(url: url, options: [.documentType: NSAttributedString.DocumentType.officeOpenXML], documentAttributes: nil), words.length > 0 else { return nil }
        guard let document = part("word/document.xml", of: url), let styles = part("word/styles.xml", of: url) else { return words }
        return dressed(words, document: document, styles: styles, theme: part("word/theme/theme1.xml", of: url))
    }

    private static func part(_ name: String, of url: URL) -> XMLDocument? {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        p.arguments = ["-p", url.path, name]
        (p.standardOutput, p.standardError) = (pipe, FileHandle.nullDevice)
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return tree(String(decoding: data, as: UTF8.self))
    }

    /// Spaces alone are words too, like the indent of a line of code, and macOS's reader drops
    /// them whatever it is asked. They are held by a character no file uses.
    private static let held = "\u{E000}"
    static func tree(_ text: String) -> XMLDocument? {
        var out = text
        for found in text.ranges(of: try! Regex(#"<(?:\w+:)?t(?: [^>]*)?> +</"#)).reversed() {
            let open = text[found].firstIndex(of: ">")!, spaces = text.index(after: open)..<text.index(found.upperBound, offsetBy: -2)
            out.replaceSubrange(spaces, with: String(repeating: held, count: text[spaces].count))
        }
        return try? XMLDocument(xmlString: out)
    }

    /// What a style, or a stretch of words by itself, says. Nil is not said.
    private struct Look {
        var size: CGFloat?, bold: Bool?, italic: Bool?, line: Bool?, colour: NSColor?, family: String?
        var before: CGFloat?, after: CGFloat?, left: CGFloat?, right: CGFloat?, tall: CGFloat?, side: NSTextAlignment?

        init() {}
        init(words r: XMLElement?, block p: XMLElement?, fonts: [String: String]) {
            func on(_ name: String) -> Bool? { r?.child(name).map { !["0", "false", "off", "none"].contains($0.value("val") ?? "1") } }
            func points(_ e: XMLElement?, _ name: String) -> CGFloat? { e?.value(name).flatMap(Double.init).map { CGFloat($0 / 20) } }
            size = r?.child("sz")?.value("val").flatMap(Double.init).map { CGFloat($0 / 2) }
            (bold, italic, line) = (on("b"), on("i"), on("u"))
            if let hex = r?.child("color")?.value("val"), hex.count == 6, let n = UInt32(hex, radix: 16) {
                colour = NSColor(srgbRed: CGFloat(n >> 16 & 255) / 255, green: CGFloat(n >> 8 & 255) / 255, blue: CGFloat(n & 255) / 255, alpha: 1)
            }
            if let f = r?.child("rFonts") { family = f.value("ascii") ?? f.value("asciiTheme").flatMap { fonts[String($0.prefix(5))] } }
            let gap = p?.child("spacing"), ind = p?.child("ind")
            (before, after) = (points(gap, "before"), points(gap, "after"))
            (left, right) = (points(ind, "left") ?? points(ind, "start"), points(ind, "right") ?? points(ind, "end"))
            if let gap, gap.value("lineRule") ?? "auto" == "auto" { tall = gap.value("line").flatMap(Double.init).map { CGFloat($0 / 240) } }
            side = p?.child("jc")?.value("val").map { ["center": .center, "right": .right, "end": .right, "both": .justified][$0] ?? .left }
        }
        /// This, with what the other says laid over it.
        func under(_ o: Look) -> Look {
            var out = self
            (out.size, out.bold, out.italic, out.line, out.colour, out.family) = (o.size ?? size, o.bold ?? bold, o.italic ?? italic, o.line ?? line, o.colour ?? colour, o.family ?? family)
            (out.before, out.after, out.left, out.right, out.tall, out.side) = (o.before ?? before, o.after ?? after, o.left ?? left, o.right ?? right, o.tall ?? tall, o.side ?? side)
            return out
        }
        var font: NSFont {
            let mono = ["mono", "consolas", "courier", "menlo"].contains { family?.lowercased().contains($0) == true }
            var traits: NSFontDescriptor.SymbolicTraits = []
            if bold == true { traits.insert(.bold) }
            if italic == true { traits.insert(.italic) }
            // A font this Mac does not have is stood in for by a plain one, not by Times.
            for name in [family, mono ? "Menlo" : "Helvetica Neue"].compactMap({ $0 }) {
                if let font = NSFont(descriptor: NSFontDescriptor(fontAttributes: [.family: name]).withSymbolicTraits(traits), size: size ?? 12), font.familyName == name { return font }
            }
            return .systemFont(ofSize: size ?? 12)
        }
    }

    static func dressed(_ words: NSAttributedString, document: XMLDocument, styles: XMLDocument, theme: XMLDocument?) -> NSAttributedString {
        let out = NSMutableAttributedString(attributedString: words), text = out.string as NSString
        var fonts: [String: String] = [:]
        for (key, name) in [("major", "majorFont"), ("minor", "minorFont")] { fonts[key] = theme?.rootElement()?.all(name).first?.child("latin")?.value("typeface") }

        var said: [String: (base: String?, look: Look)] = [:], usual: String?
        for s in styles.rootElement()?.all("style") ?? [] {
            guard let id = s.value("styleId") else { continue }
            said[id] = (s.child("basedOn")?.value("val"), Look(words: s.child("rPr"), block: s.child("pPr"), fonts: fonts))
            if s.value("type") == "paragraph", s.value("default") == "1" { usual = id }
        }
        let base = styles.rootElement()?.child("docDefaults"), plain = Look(words: base?.child("rPrDefault")?.child("rPr"), block: base?.child("pPrDefault")?.child("pPr"), fonts: fonts)
        func named(_ id: String?) -> Look {
            var chain: [Look] = [], at = id
            while let id = at, let s = said[id], chain.count < 12 { chain.append(s.look); at = s.base }
            return chain.reversed().reduce(Look()) { $0.under($1) }
        }

        // The words come in the same order in both, so each stretch is looked for after the last.
        var at = 0
        for p in document.rootElement()?.all("p") ?? [] {
            let own = p.child("pPr"), block = plain.under(named(own?.child("pStyle")?.value("val") ?? usual)).under(Look(words: nil, block: own, fonts: fonts)), listed = own?.child("numPr") != nil
            var first: Int?
            for r in p.all("r") {
                let props = r.child("rPr"), look = block.under(named(props?.child("rStyle")?.value("val"))).under(Look(words: props, block: nil, fonts: fonts))
                for t in r.all("t") {
                    guard let piece = t.stringValue?.replacingOccurrences(of: held, with: " "), !piece.isEmpty else { continue }
                    let span = text.range(of: piece, range: NSRange(location: at, length: min(text.length - at, (piece as NSString).length + 200)))
                    guard span.location != NSNotFound else { continue }
                    at = NSMaxRange(span)
                    first = first ?? span.location
                    out.addAttributes([.font: look.font, .foregroundColor: look.colour ?? .black], range: span)
                    if look.line == true { out.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: span) }
                }
            }
            guard let first else { continue }
            let whole = text.paragraphRange(for: NSRange(location: first, length: 0))
            let shape = ((out.attribute(.paragraphStyle, at: first, effectiveRange: nil) as? NSParagraphStyle) ?? .default).mutableCopy() as! NSMutableParagraphStyle
            (shape.paragraphSpacingBefore, shape.paragraphSpacing) = (block.before ?? 0, block.after ?? 0)
            shape.lineHeightMultiple = block.tall ?? 1
            if let side = block.side { shape.alignment = side }
            // A list keeps the places macOS worked out for its marks.
            if !listed { (shape.firstLineHeadIndent, shape.headIndent, shape.tailIndent) = (block.left ?? 0, block.left ?? 0, -(block.right ?? 0)) }
            else { out.addAttribute(.font, value: block.font, range: NSRange(location: whole.location, length: first - whole.location)) }
            // macOS rules every cell heavily. The file's own grid is drawn thin; without one, only its first row is ruled.
            let grid = document.rootElement()?.all("insideH").isEmpty == false || styles.rootElement()?.all("insideH").isEmpty == false
            for cell in shape.textBlocks.compactMap({ $0 as? NSTextTableBlock }) {
                cell.setWidth(0, type: .absoluteValueType, for: .border)
                cell.setWidth(5, type: .absoluteValueType, for: .padding)
                cell.setBorderColor(NSColor(white: 0.72, alpha: 1))
                if grid { cell.setWidth(0.5, type: .absoluteValueType, for: .border) }
                else if cell.startingRow == 0 { cell.setWidth(0.75, type: .absoluteValueType, for: .border, edge: .maxY) }
            }
            out.addAttribute(.paragraphStyle, value: shape, range: whole)
        }
        return out
    }
}

private extension XMLElement {
    /// By its name without the "w:" before it, which a file is free to call something else.
    func child(_ name: String) -> XMLElement? { children?.lazy.compactMap { $0 as? XMLElement }.first { $0.localName == name } }
    func all(_ name: String) -> [XMLElement] {
        (children ?? []).compactMap { $0 as? XMLElement }.flatMap { ($0.localName == name ? [$0] : []) + $0.all(name) }
    }
    func value(_ name: String) -> String? { attributes?.first { $0.localName == name }?.stringValue }
}
