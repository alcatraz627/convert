import AppKit
import ClaudeMacKit
import SwiftUI
import WebKit

/// A file of words: the page it makes, or what is written in it.
struct Reader: View {
    let url: URL
    @State private var text: String?
    @State private var blocks: [Markdown.Block] = []
    @State private var cut = false
    @State private var source = false
    static let most = 200_000

    private var ending: String { url.pathExtension.lowercased() }
    private var web: Bool { ["html", "htm"].contains(ending) }
    private var marked: Bool { ["md", "markdown"].contains(ending) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8.pt) {
                if let text {
                    Text(cut ? "The first \(Sizes.words(Int64(Self.most)))" : words(text)).font(Paint.font(12)).foregroundStyle(Paint.ink3).monospacedDigit()
                    if web, !source, !Self.styled(text) { KitChip("Page has no style of its own") }
                }
                Spacer()
                if web || marked { KitSegments([("Page", nil, false), ("Source", nil, true)], chosen: source) { source = $0 } }
            }
            .padding(.leading, 14.pt).padding(.trailing, 7.pt).frame(height: 40.pt)
            Rectangle().fill(Paint.line).frame(height: 1)
            if let text {
                if source || !(web || marked) && Self.columns(text) { SourceView(text: text, language: ending) }
                else if web { WebPage(url: url, plain: !Self.styled(text)) }
                else { page(marked ? blocks : [.words(AttributedString(text))]) }
            } else { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .background(Paint.ground)
        .task {
            let url = url, marked = marked
            let got = await Task.detached(priority: .userInitiated) { () -> (String, [Markdown.Block], Bool)? in
                guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
                let data = (try? file.read(upToCount: Self.most)) ?? Data(), text = String(decoding: data, as: UTF8.self)
                return (text, marked ? Markdown.read(text, beside: url.deletingLastPathComponent()) : [], data.count == Self.most)
            }.value
            (text, blocks, cut) = (got?.0 ?? "", got?.1 ?? [], got?.2 ?? false)
        }
    }

    private func page(_ all: [Markdown.Block]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(all.indices, id: \.self) { i in BlockView(block: all[i], first: i == 0) }
            }
            .frame(maxWidth: Paint.t(660), alignment: .leading)
            .padding(.horizontal, 36.pt).padding(.top, 30.pt).padding(.bottom, 44.pt)
            .frame(maxWidth: .infinity)
        }
    }
    private func words(_ text: String) -> String {
        let shown = web ? text.replacingOccurrences(of: "(?s)<(script|style)[^>]*>.*?</\\1>|<[^>]+>", with: " ", options: .regularExpression) : text
        let n = shown.split { $0.isWhitespace }.filter { $0.contains(where: \.isLetter) || $0.contains(where: \.isNumber) }.count
        return n == 1 ? "1 word" : "\(n.formatted()) words"
    }
    /// The same test the commands use to say a page's style is lost.
    static func styled(_ page: String) -> Bool { page.range(of: #"(?i)<style[\s>]|<link[^>]+stylesheet|\sstyle\s*="#, options: .regularExpression) != nil }
    /// Text lined up with spaces only reads right with letters of one width.
    static func columns(_ text: String) -> Bool { text.split(separator: "\n").prefix(200).filter { $0.range(of: #"\S {3,}\S|\t"#, options: .regularExpression) != nil }.count > 2 }
}

// MARK: The page

/// One block of a page, with the room above it that its kind asks for.
private struct BlockView: View {
    let block: Markdown.Block
    var first = false
    /// In a list or a quote things stand closer.
    var tight = false

    static let size: CGFloat = 14.5

    var body: some View {
        Group {
            switch block {
            case .heading(let level, let words): heading(level, words)
            case .words(let words): prose(words)
            case .code(let code, let language): CodeBlock(code: code, language: language).padding(.top, 2.pt)
            case .quote(let inside):
                HStack(spacing: 0) {
                    Capsule().fill(Paint.app.opacity(0.55)).frame(width: 3.pt)
                    VStack(alignment: .leading, spacing: 0) { ForEach(inside.indices, id: \.self) { BlockView(block: inside[$0], first: $0 == 0, tight: true) } }
                        .padding(.leading, 14.pt).padding(.vertical, 2.pt).opacity(0.86)
                }
                .fixedSize(horizontal: false, vertical: true)
            case .list(let all): list(all)
            case .table(let head, let rows, let right): TableBlock(head: head, rows: rows, right: right).padding(.top, 2.pt)
            case .picture(let at, let name): picture(at, name)
            case .facts(let all): facts(all)
            case .rule: Rectangle().fill(Paint.line).frame(height: 1).padding(.vertical, 8.pt)
            }
        }
        .padding(.top, first ? 0 : above)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var above: CGFloat {
        if case .heading(let level, _) = block { return [34, 30, 24][min(level, 3) - 1].pt }
        return (tight ? 7 : 14).pt
    }

    @ViewBuilder private func heading(_ level: Int, _ words: AttributedString) -> some View {
        let size: CGFloat = [26, 19.5, 16.5, 14.5, 14, 13.5][min(max(level, 1), 6) - 1]
        VStack(alignment: .leading, spacing: 7.pt) {
            Text(Self.dressed(words, size)).font(Paint.font(size, level == 1 ? .bold : .semibold)).tracking(level == 1 ? -0.3 : 0).foregroundStyle(level > 4 ? Paint.ink2 : Paint.ink)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if level == 2 { Rectangle().fill(Paint.line).frame(height: 1) }
        }
    }

    private func prose(_ words: AttributedString) -> some View {
        Text(Self.dressed(words, Self.size)).font(Paint.font(Self.size)).foregroundStyle(Paint.read).lineSpacing(Paint.t(5.4)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
    }

    private func list(_ all: [Markdown.Entry]) -> some View {
        let wide = all.contains { ($0.number ?? 0) > 9 }
        return VStack(alignment: .leading, spacing: 7.pt) {
            ForEach(all.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 9.pt) {
                    Group {
                        if let done = all[i].done { TaskBox(done: done).padding(.top, Paint.t(1.5)) }
                        else if let n = all[i].number { Text("\(n).").font(Paint.font(Self.size)).monospacedDigit().foregroundStyle(Paint.ink3) }
                        else { Circle().fill(Paint.app.opacity(0.8)).frame(width: 5.pt, height: 5.pt).padding(.top, Paint.t(6.5)) }
                    }
                    .frame(width: (wide ? 28 : 18).pt, alignment: .trailing)
                    VStack(alignment: .leading, spacing: 0) { ForEach(all[i].blocks.indices, id: \.self) { b in BlockView(block: all[i].blocks[b], first: b == 0, tight: true) } }
                        .opacity(all[i].done == true ? 0.62 : 1)
                }
            }
        }
    }

    @ViewBuilder private func picture(_ at: URL, _ name: String) -> some View {
        if at.isFileURL, let image = NSImage(contentsOf: at) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: image.size.width, maxHeight: 420.pt, alignment: .leading)
                .clipShape(RoundedRectangle(cornerRadius: 8.pt, style: .continuous)).accessibilityLabel(name)
        } else {
            // One on the web is named, never fetched.
            HStack(spacing: 8.pt) {
                Image(systemName: "photo").foregroundStyle(Paint.violet)
                Text(name.isEmpty ? at.lastPathComponent : name).foregroundStyle(Paint.ink2)
                if at.isFileURL { Text("Missing").foregroundStyle(Paint.amber) }
            }
            .font(Paint.font(13)).padding(.horizontal, 12.pt).frame(height: 34.pt).background(RoundedRectangle(cornerRadius: 8.pt, style: .continuous).fill(Paint.well)).help(at.absoluteString)
        }
    }

    private func facts(_ all: [Markdown.Fact]) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 18.pt, verticalSpacing: 7.pt) {
            ForEach(all.indices, id: \.self) { i in
                GridRow {
                    Text(all[i].name).foregroundStyle(Paint.ink3)
                    Text(all[i].value).foregroundStyle(Paint.ink2).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(Paint.font(12.5)).padding(.horizontal, 14.pt).padding(.vertical, 11.pt)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9.pt, style: .continuous).fill(Paint.side))
        .overlay(RoundedRectangle(cornerRadius: 9.pt, style: .continuous).strokeBorder(Paint.line, lineWidth: 1))
    }

    /// Code in a line of words sits on a shade, and a link has the app's colour.
    static func dressed(_ words: AttributedString, _ size: CGFloat) -> AttributedString {
        var out = words
        for run in words.runs {
            if run.inlinePresentationIntent?.contains(.code) == true {
                out[run.range].font = Paint.font(size * 0.9, mono: true)
                out[run.range].backgroundColor = Paint.track
            }
            if run.link != nil { out[run.range].foregroundColor = Paint.blue }
        }
        return out
    }
}

/// A task as it stands. It cannot be pressed: this is the file, not a list to work through.
private struct TaskBox: View {
    let done: Bool
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4.pt, style: .continuous)
        ZStack {
            if done { shape.fill(Paint.solid(Paint.app)); Image(systemName: "checkmark").font(Paint.font(8.5, .heavy)).foregroundStyle(.white) }
            else { shape.strokeBorder(Paint.ink3.opacity(0.8), lineWidth: 1.2) }
        }
        .frame(width: 15.pt, height: 15.pt)
        .accessibilityLabel(done ? "Done" : "Not done")
    }
}

private struct CodeBlock: View {
    let code: String, language: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(Self.coloured(code, language)).font(Paint.font(12.5, mono: true)).lineSpacing(Paint.t(4)).textSelection(.enabled).fixedSize()
                .padding(.horizontal, 14.pt).padding(.vertical, 12.pt)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9.pt, style: .continuous).fill(Paint.well))
        .overlay(RoundedRectangle(cornerRadius: 9.pt, style: .continuous).strokeBorder(Paint.line, lineWidth: 0.5))
        .overlay(alignment: .topTrailing) {
            if !language.isEmpty { Text(language).font(Paint.font(11)).foregroundStyle(Paint.ink3).padding(.horizontal, 7.pt).padding(.vertical, 2.pt).background(Capsule().fill(Paint.well)).padding(6.pt) }
        }
    }
    static func coloured(_ code: String, _ language: String) -> AttributedString {
        var out = AttributedString(code)
        out.foregroundColor = Paint.read
        for (r, part) in Syntax.parts(code, language) { if let span = Range(r, in: out) { out[span].foregroundColor = part.colour } }
        return out
    }
}

extension Syntax.Part {
    var colour: Color {
        switch self {
        case .comment: return Paint.ink3
        case .string: return Paint.green
        case .number: return Paint.amber
        case .word: return Paint.violet
        case .name: return Paint.blue
        case .mark: return Paint.rose
        case .quiet: return Paint.ink3.opacity(0.75)
        }
    }
}

private struct TableBlock: View {
    let head: [AttributedString], rows: [[AttributedString]], right: [Bool]
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9.pt, style: .continuous)
        Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            line(head, head: true)
            ForEach(rows.indices, id: \.self) { r in
                Rectangle().fill(Paint.line).frame(height: 1)
                line(rows[r], head: false)
            }
        }
        .background(shape.fill(Paint.ground)).clipShape(shape).overlay(shape.strokeBorder(Paint.line, lineWidth: 1))
    }
    private func line(_ cells: [AttributedString], head: Bool) -> some View {
        GridRow {
            ForEach(cells.indices, id: \.self) { c in
                Text(BlockView.dressed(cells[c], 13)).font(Paint.font(13, head ? .semibold : .regular)).foregroundStyle(head ? Paint.ink : Paint.read).lineSpacing(Paint.t(3)).monospacedDigit().textSelection(.enabled)
                    .multilineTextAlignment(right[c] ? .trailing : .leading)
                    .padding(.horizontal, 13.pt).padding(.vertical, 8.pt)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: right[c] ? .topTrailing : .topLeading)
                    .background(head ? Paint.side : .clear)
            }
        }
    }
}

// MARK: The source

/// What is written in the file, with its colours and its line numbers.
struct SourceView: NSViewRepresentable {
    let text: String, language: String

    func makeNSView(context: Context) -> NSScrollView {
        let store = NSTextStorage(), layout = NSLayoutManager(), box = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        box.widthTracksTextView = true
        store.addLayoutManager(layout)
        layout.addTextContainer(box)
        let v = NSTextView(frame: .zero, textContainer: box)
        (v.isEditable, v.isSelectable, v.isVerticallyResizable, v.autoresizingMask) = (false, true, true, [.width])
        v.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        v.textContainerInset = NSSize(width: 12.pt, height: 16.pt)
        v.usesFindBar = true
        v.drawsBackground = false
        let line = NSMutableParagraphStyle()
        line.lineSpacing = Paint.t(6)
        // A line that runs on is set in, so it is not read as a new one.
        line.headIndent = 16.pt
        let whole = NSMutableAttributedString(string: text, attributes: [.font: NSFont.monospacedSystemFont(ofSize: Paint.t(13.5), weight: .regular), .foregroundColor: NSColor(Paint.read), .paragraphStyle: line])
        let marked = ["md", "markdown"].contains(language)
        for (r, part) in Syntax.parts(text, language) {
            whole.addAttribute(.foregroundColor, value: NSColor(marked && part == .word ? Paint.ink : part.colour), range: r)
            // Markdown carries its weight in its own letters.
            if marked, part == .name || part == .word { whole.addAttribute(.font, value: NSFont.monospacedSystemFont(ofSize: Paint.t(13.5), weight: .semibold), range: r) }
        }
        for r in marked ? Syntax.marks(text) : [] { whole.addAttribute(.foregroundColor, value: NSColor(Paint.ink3), range: r) }
        store.setAttributedString(whole)
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = v
        scroll.verticalRulerView = LineNumbers(v, scroll)
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true
        return scroll
    }
    func updateNSView(_ v: NSScrollView, context: Context) {}
}

/// The numbers beside the lines. A line that runs on to the next row is counted once.
private final class LineNumbers: NSRulerView {
    private weak var words: NSTextView?
    /// Where each line starts.
    private let starts: [Int]

    init(_ v: NSTextView, _ scroll: NSScrollView) {
        words = v
        var at = 0, all = [0]
        let whole = v.string as NSString
        while at < whole.length { at = NSMaxRange(whole.lineRange(for: NSRange(location: at, length: 0))); if at < whole.length { all.append(at) } }
        starts = all
        super.init(scrollView: scroll, orientation: .verticalRuler)
        clientView = v
        clipsToBounds = true
        ruleThickness = (Paint.t(8) * CGFloat(max(String(all.count).count, 2)) + 24).rounded()
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(moved), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    }
    required init(coder: NSCoder) { fatalError("not used") }
    @objc private func moved() { needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) { drawHashMarksAndLabels(in: dirtyRect) }
    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let words, let layout = words.layoutManager, let box = words.textContainer else { return }
        let look: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: Paint.t(11), weight: .regular), .foregroundColor: NSColor(Paint.ink3).withAlphaComponent(0.75)]
        let top = words.textContainerInset.height + convert(NSPoint.zero, from: words).y
        let glyphs = layout.glyphRange(forBoundingRect: words.visibleRect, in: box), shown = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var n = (starts.lastIndex { $0 <= shown.location }) ?? 0
        while n < starts.count, starts[n] <= NSMaxRange(shown), starts[n] < (words.string as NSString).length {
            let y = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: starts[n]), effectiveRange: nil).minY + top
            let label = "\(n + 1)" as NSString, size = label.size(withAttributes: look)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 8, y: y + Paint.t(2.5)), withAttributes: look)
            n += 1
        }
    }
}

/// A web page from the disk. None of its scripts run and nothing is fetched. One with no style of
/// its own is given the reader's, and is said to have none.
struct WebPage: NSViewRepresentable {
    let url: URL
    let plain: Bool

    func makeNSView(context: Context) -> WKWebView {
        let setup = WKWebViewConfiguration()
        setup.defaultWebpagePreferences.allowsContentJavaScript = false
        setup.websiteDataStore = .nonPersistent()
        if plain, let css = try? JSONEncoder().encode(Self.style), let word = String(data: css, encoding: .utf8) {
            // In a world of its own, where the page's own code cannot reach.
            setup.userContentController.addUserScript(WKUserScript(source: "const s=document.createElement('style');s.textContent=\(word);document.head.appendChild(s)", injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        }
        let v = WKWebView(frame: .zero, configuration: setup), url = url
        let rule = "[" + ["http", "ws", "ftp"].map { #"{"trigger":{"url-filter":"^\#($0)"},"action":{"type":"block"}}"# }.joined(separator: ",") + "]"
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "offline", encodedContentRuleList: rule) { list, _ in
            // Without the rule the page is not shown at all.
            guard let list else { return }
            v.configuration.userContentController.add(list)
            v.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return v
    }
    func updateNSView(_ v: WKWebView, context: Context) {}

    /// The reader's own look, for a page that brings none.
    private static var style: String {
        """
        :root{color-scheme:light dark;--ink:#232832;--soft:#666e7d;--line:#1b24361c;--well:#edf0f5;--side:#f3f5f8;--ground:#fff;--link:#2563c9;--app:#0c7a72}
        @media(prefers-color-scheme:dark){:root{--ink:#cdd2db;--soft:#8d94a2;--line:#dce6ff1a;--well:#101216;--side:#15171b;--ground:#1b1d22;--link:#76a9f9;--app:#4fc4b7}}
        body{font:\(Paint.t(14.5))px/1.6 -apple-system,sans-serif;color:var(--ink);background:var(--ground);max-width:\(Paint.t(660))px;margin:0 auto;padding:30px 36px 44px}
        h1{font-size:1.8em;letter-spacing:-.3px;line-height:1.25;margin:1.2em 0 .5em}h2{font-size:1.35em;line-height:1.3;margin:1.5em 0 .6em;padding-bottom:.35em;border-bottom:1px solid var(--line)}h3{font-size:1.14em;margin:1.4em 0 .4em}
        body>:first-child{margin-top:0}p,ul,ol,pre,table,blockquote{margin:0 0 1em}li{margin:.35em 0}a{color:var(--link);text-decoration:none}
        code,pre{font:.88em/1.55 ui-monospace,Menlo,monospace}code{background:var(--well);padding:.1em .35em;border-radius:4px}pre{background:var(--well);padding:12px 14px;border-radius:9px;overflow-x:auto}pre code{background:none;padding:0}
        blockquote{border-left:3px solid var(--app);padding:.1em 0 .1em 14px;color:var(--soft)}hr{border:0;border-top:1px solid var(--line);margin:1.6em 0}
        table{border-collapse:collapse;font-size:.92em}th,td{border:1px solid var(--line);padding:7px 12px;text-align:left;vertical-align:top}th{background:var(--side);font-weight:600}img{max-width:100%;border-radius:8px}
        """
    }
}
