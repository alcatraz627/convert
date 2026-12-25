import AVKit
import ClaudeMacKit
import PDFKit
import Quartz
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// The middle: the file as it is, or the result as it will be.
struct Stage: View {
    @ObservedObject var store: Store
    let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            if let item = store.item {
                head(item)
                view(item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.primary.opacity(0.045))
                    .clipShape(RoundedRectangle(cornerRadius: 9.pt))
                    .padding(.horizontal, 16.pt).padding(.bottom, 14.pt)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func after(_ item: Item) -> Bool { store.side == .after && store.offer(item) != nil }

    // MARK: Its name and size

    private func head(_ item: Item) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10.pt) {
            Text(title(item)).font(.system(size: 17.pt, weight: .semibold)).lineLimit(1).truncationMode(.middle)
            Text(facts(item)).font(.system(size: 13.pt)).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            Spacer(minLength: 8.pt)
            if store.offer(item) != nil, item.making != .idle {
                Segments(options: [("Before", Store.Side.before), ("After", .after)], chosen: store.side) { store.side = $0 }.help("Space")
            }
        }
        .padding(.horizontal, 18.pt).frame(height: 50.pt)
    }
    private func title(_ item: Item) -> String {
        guard after(item), let to = store.offer(item)?.pair.to else { return item.name }
        if let last = item.saved.first, item.saved.count == 1 { return last.lastPathComponent }
        if let taken = store.takenName { return taken }
        let stem = store.many ? item.stem : store.cleanName
        if let made = item.made, made.files.count > 1, let file = file(item) {
            let base = file.lastPathComponent
            return base.hasPrefix(item.stem) ? stem + base.dropFirst(item.stem.count) : base
        }
        return stem + "." + store.ending(item, to)
    }
    private func facts(_ item: Item) -> String {
        var out: [String] = []
        let info = item.made?.report.info ?? store.tables[item.id]?.info
        if after(item) {
            guard let made = item.made else { return "" }
            out.append(Sizes.words(made.bytes))
            if let w = made.report.written?.width, let h = made.report.written?.height { out.append("\(w) \u{00D7} \(h)") }
        } else {
            out.append(Sizes.words(item.bytes))
            if let rows = info?.rows, item.family == .table, (store.sheets(item)?.count ?? 0) < 2 { out.append(rows == 1 ? "1 row" : "\(rows) rows") }
            if let size = info?.width.flatMap({ w in info?.height.map { (w, $0) } }) ?? Sizes.pixels(item) { out.append("\(size.0) \u{00D7} \(size.1)") }
            if let pages = info?.pages { out.append(pages == 1 ? "1 page" : "\(pages) pages") }
        }
        if let d = info?.duration, d > 0 { out.append(d < 60 ? "\(Int(d.rounded())) s" : String(format: "%d:%02d", Int(d) / 60, Int(d) % 60)) }
        return out.joined(separator: ", ")
    }
    /// The file on show after: the one for the sheet that is open, else the first.
    private func file(_ item: Item) -> URL? {
        guard let made = item.made else { return nil }
        if made.files.count > 1, let sheets = made.report.sheets, let path = sheets.first(where: { $0.name == open(item) })?.output { return URL(fileURLWithPath: path) }
        return made.files.first
    }
    private func open(_ item: Item) -> String? { store.sheet ?? store.tables[item.id]?.preview?.sheets.first { $0.total > 0 && !item.without.contains($0.name ?? "") }?.name }

    // MARK: What it looks like

    @ViewBuilder private func view(_ item: Item) -> some View {
        if case .refused(let why) = item.making { Refused(store: store, item: item, why: why, actions: actions) }
        else if item.family == .other { Plain(symbol: "nosign", words: !store.loaded ? "Reading" : item.url.pathExtension.isEmpty ? "No conversion for a file with no ending" : "No conversion for .\(Catalog.ending(item.url))", url: item.url, actions: actions) }
        else if after(item), item.making == .stopped { Again(words: "Stopped") { store.make(item.id) } }
        else if item.family == .table, let why = store.unread[item.id] { Refused(store: store, item: item, why: why, actions: actions) }
        else if item.family == .table { TableStage(store: store, item: item, after: after(item), open: open(item)) }
        else if after(item) {
            switch item.making {
            case .made(let made): if let file = made.files.first { Look(url: file, actions: actions).id(file) }
            case .running(let since): Working(since: since) { store.stop() }
            case .waiting: ProgressView().controlSize(.small)
            case .already(let words): Plain(symbol: "checkmark", words: words, url: item.url, actions: actions)
            case .left(let words): Plain(symbol: "nosign", words: words, url: item.url, actions: actions)
            default: EmptyView()
            }
        }
        else { Look(url: item.url, actions: actions).id(item.url) }
    }
}

private struct Working: View {
    let since: Date
    let stop: () -> Void
    var body: some View {
        VStack(spacing: 10.pt) {
            ProgressView().controlSize(.regular)
            TimelineView(.periodic(from: since, by: 1)) { t in
                let s = max(Int(t.date.timeIntervalSince(since)), 0)
                Text(String(format: "%d:%02d", s / 60, s % 60)).font(.system(size: 13.pt)).foregroundStyle(.secondary).monospacedDigit()
            }
            Button(action: stop) { Label("Stop", systemImage: "stop.circle") }.buttonStyle(FlatButton())
        }
    }
}

private struct Again: View {
    let words: String, act: () -> Void
    var body: some View {
        VStack(spacing: 8.pt) {
            Text(words).font(.system(size: 13.pt)).foregroundStyle(.secondary)
            Button(action: act) { Label("Make it", systemImage: "arrow.clockwise") }.buttonStyle(FlatButton(tint: .accentColor))
        }
    }
}

/// A refusal in the command's words, with the buttons the command offers.
private struct Refused: View {
    @ObservedObject var store: Store
    let item: Item
    let why: Refusal
    let actions: Actions
    var body: some View {
        VStack(spacing: 10.pt) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 26.pt)).foregroundStyle(Theme.amber)
            Text(why.message).font(.system(size: 15.pt, weight: .medium)).multilineTextAlignment(.center).frame(maxWidth: 420.pt).textSelection(.enabled).help(why.detail ?? "")
            HStack(spacing: 4.pt) {
                // A fix that would use the network is never a button that runs: nothing here leaves the Mac.
                ForEach(why.fixes, id: \.label) { fix in
                    if fix.network == true {
                        Button { if let line = store.command(item.id) { actions.copy(line + " " + Shell.line(fix.args)) } } label: { Label("Copy the download command", systemImage: "doc.on.doc") }
                            .buttonStyle(FlatButton(tint: .accentColor)).help("Needs the network, so it runs in a terminal")
                    } else {
                        Button { store.apply(fix, to: item.id) } label: { Text(fix.label) }.buttonStyle(FlatButton(tint: .accentColor, rest: 0.12)).help(fix.args.joined(separator: " "))
                    }
                }
                Button { actions.reveal([item.url]) } label: { Label("Show in Finder", systemImage: "folder") }.buttonStyle(FlatButton())
            }
        }
        .padding(20.pt)
    }
}

/// A file this app cannot draw.
private struct Plain: View {
    let symbol: String, words: String, url: URL, actions: Actions
    var body: some View {
        VStack(spacing: 10.pt) {
            Image(systemName: symbol).font(.system(size: 26.pt)).foregroundStyle(.secondary)
            Text(words).font(.system(size: 14.pt)).foregroundStyle(.secondary)
            HStack(spacing: 4.pt) {
                Button { actions.open(url) } label: { Label("Open", systemImage: "arrow.up.forward.square") }.buttonStyle(FlatButton())
                Button { actions.reveal([url]) } label: { Label("Show in Finder", systemImage: "folder") }.buttonStyle(FlatButton())
            }
        }
    }
}

// MARK: Tables

private struct TableStage: View {
    @ObservedObject var store: Store
    let item: Item
    let after: Bool
    let open: String?

    var body: some View {
        if let all = store.tables[item.id]?.preview?.sheets, !all.isEmpty {
            let table = all.first { $0.name == open } ?? all[0]
            VStack(spacing: 0) {
                TableView(table: table, after: after && !left(table))
                    // The rows of the choice before, until the new ones are read.
                    .opacity(after && store.looking.contains(item.id) ? 0.35 : 1)
                if table.total > table.before.count || left(table) && after {
                    HStack {
                        if left(table), after { Label("Not in the result", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.red) }
                        if table.total > table.before.count { Text("First \(table.before.count) of \(table.total) rows").foregroundStyle(.secondary) }
                        Spacer()
                    }
                    .font(.system(size: 12.pt)).padding(.horizontal, 12.pt).frame(height: 28.pt)
                }
                if all.count > 1 { tabs(all, table.name) }
            }
        } else {
            ProgressView().controlSize(.small)
        }
    }
    private func left(_ table: Report.Preview.Table) -> Bool { table.name.map(item.without.contains) ?? false }

    private func tabs(_ all: [Report.Preview.Table], _ chosen: String?) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2.pt) {
                ForEach(all, id: \.name) { t in
                    let on = t.name == chosen
                    Button { store.sheet = t.name } label: {
                        HStack(spacing: 5.pt) {
                            Text(t.name ?? "").strikethrough(after && left(t))
                            Text("\(t.total)").foregroundStyle(.secondary).monospacedDigit()
                        }
                        .font(.system(size: 12.5.pt, weight: on ? .semibold : .regular)).opacity(t.total == 0 || after && left(t) ? 0.5 : 1)
                        .padding(.horizontal, 10.pt).frame(height: 26.pt)
                        .background(RoundedRectangle(cornerRadius: 6.pt).fill(on ? Theme.lit : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(5.pt)
        }
        .overlay(alignment: .top) { Divider() }
    }
}

/// Rows and columns, with the cells that come out different marked.
struct TableView: View {
    let table: Report.Preview.Table
    let after: Bool
    /// More columns than this are counted, not drawn.
    private static let widest = 40

    var body: some View {
        let head = after ? table.columns.after : table.columns.before, rows = after ? table.after : table.before
        let changed = Set(after ? table.changed.map { $0[0] * 10_000 + $0[1] } : [])
        let shown = min(head.count, Self.widest)
        let widths = (0..<shown).map { c in width(c, head, rows) }, right = (0..<shown).map { c in number(c, rows) }
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                Section {
                    ForEach(rows.indices, id: \.self) { r in
                        HStack(spacing: 0) {
                            ForEach(0..<shown, id: \.self) { c in
                                let hit = changed.contains(r * 10_000 + c)
                                cell(rows[r].indices.contains(c) ? rows[r][c] : "", widths[c], right[c])
                                    .background(hit ? Theme.amber.opacity(0.22) : .clear)
                                    .help(hit ? "Was \(table.before[r][c])" : "")
                            }
                        }
                        .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1) }
                    }
                } header: {
                    HStack(spacing: 0) {
                        ForEach(0..<shown, id: \.self) { c in
                            let hit = after && table.renamed.contains(c)
                            cell(head[c], widths[c], right[c]).fontWeight(.semibold)
                                .background(hit ? Theme.amber.opacity(0.22) : .clear)
                                .help(hit ? "Was \(table.columns.before.indices.contains(c) ? table.columns.before[c] : "")" : head[c])
                        }
                        if head.count > shown { Text("\(head.count - shown) more columns").foregroundStyle(.secondary).font(.system(size: 12.pt)).padding(.horizontal, 10.pt) }
                    }
                    .background(Theme.head)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 1) }
                }
            }
        }
        .defaultScrollAnchor(.topLeading)
    }

    private func cell(_ text: String, _ width: CGFloat, _ right: Bool) -> some View {
        Text(text).font(.system(size: 13.pt)).monospacedDigit().lineLimit(1)
            .padding(.horizontal, 10.pt).frame(width: width, height: 28.pt, alignment: right ? .trailing : .leading)
            .overlay(alignment: .trailing) { Rectangle().fill(Color.primary.opacity(0.07)).frame(width: 1) }
    }
    private func width(_ c: Int, _ head: [String], _ rows: [[String]]) -> CGFloat {
        let most = max(head[c].count, rows.lazy.map { $0.indices.contains(c) ? $0[c].count : 0 }.max() ?? 0)
        return min(max(CGFloat(most) * 8.4 + 24, 60), 300).pt
    }
    /// A column of numbers lines up on the right. Long ids and leading zeros are names, not numbers.
    private func number(_ c: Int, _ rows: [[String]]) -> Bool {
        let all = rows.compactMap { $0.indices.contains(c) && !$0[c].isEmpty ? $0[c] : nil }
        return !all.isEmpty && all.allSatisfy { Double($0) != nil && !($0.hasPrefix("0") && $0.count > 1 && !$0.hasPrefix("0.")) && $0.count < 16 }
    }
}

// MARK: Everything else

/// A picture, a page, a film or a sound, by what macOS says the file is.
private struct Look: View {
    let url: URL
    let actions: Actions
    var body: some View {
        let type = UTType(filenameExtension: url.pathExtension.lowercased()) ?? .data
        if type.conforms(to: .gif) { MovingPicture(url: url).padding(14.pt) }
        else if type.conforms(to: .image) { StillPicture(url: url) }
        else if type.conforms(to: .pdf) { Pages(url: url) }
        else if type.conforms(to: .mpeg4Movie) || type.conforms(to: .quickTimeMovie) || type.conforms(to: .audio) {
            if type.conforms(to: .audio) {
                VStack(spacing: 18.pt) {
                    Image(systemName: "waveform").font(.system(size: 54.pt)).foregroundStyle(Theme.teal)
                    Film(url: url).frame(maxWidth: 460.pt).frame(height: 40.pt).clipShape(RoundedRectangle(cornerRadius: 8.pt))
                }
            } else { Film(url: url) }
        }
        else if type.conforms(to: .html) { WebPage(url: url) }
        else if ["md", "markdown", "txt"].contains(url.pathExtension.lowercased()) { Words(url: url) }
        else if url.pathExtension.lowercased() == "docx" { QuickLook(url: url) }
        else { Plain(symbol: type.conforms(to: .movie) || ["mkv", "webm"].contains(url.pathExtension.lowercased()) ? "film" : "doc", words: "\(Names.format(url.pathExtension.lowercased())) is not shown here", url: url, actions: actions) }
    }
}

/// Fitted to the space; a press shows it at its real size, where what a small file cost can be seen.
private struct StillPicture: View {
    let url: URL
    @State private var image: NSImage?
    @State private var pixels = CGSize.zero
    @State private var failed = false
    @State private var real = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        Button { real.toggle() } label: { face.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle()) }
        .buttonStyle(.plain)
        .help(real ? "Fit" : "Real size")
        .accessibilityLabel(real ? "Fit" : "Real size")
        .task {
            let url = url
            let got = await Task.detached(priority: .userInitiated) { () -> (CGImage, CGSize)? in
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 6000] as CFDictionary
                guard let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
                return (picture, CGSize(width: picture.width, height: picture.height))
            }.value
            if let got { pixels = got.1; image = NSImage(cgImage: got.0, size: got.1) }
            else if let drawing = NSImage(contentsOf: url), drawing.isValid { pixels = CGSize(width: drawing.size.width * scale, height: drawing.size.height * scale); image = drawing }
            else { failed = true }
        }
    }

    private var face: some View {
        Group {
            if let image {
                if real {
                    ScrollView([.horizontal, .vertical]) { Image(nsImage: image).resizable().frame(width: pixels.width / scale, height: pixels.height / scale) }
                } else {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: pixels.width / scale, maxHeight: pixels.height / scale).padding(14.pt)
                }
            } else if failed { Text("This picture cannot be drawn").foregroundStyle(.secondary) }
            else { ProgressView().controlSize(.small) }
        }
    }
}

private struct MovingPicture: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> NSImageView {
        let v = NSImageView()
        v.image = NSImage(contentsOf: url)
        v.animates = true
        v.imageScaling = .scaleProportionallyDown
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }
    func updateNSView(_ v: NSImageView, context: Context) {}
}

/// Never plays by itself, and starts silent.
private struct Film: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> AVPlayerView {
        let v = AVPlayerView()
        let player = AVPlayer(url: url)
        player.isMuted = UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true
        v.player = player
        v.controlsStyle = .inline
        return v
    }
    func updateNSView(_ v: AVPlayerView, context: Context) {}
    static func dismantleNSView(_ v: AVPlayerView, coordinator: ()) { v.player?.pause(); v.player = nil }
}

private struct Pages: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.document = PDFDocument(url: url)
        v.autoScales = true
        v.backgroundColor = .clear
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) {}
}

private struct Words: View {
    let url: URL
    @State private var text = ""
    var body: some View {
        ScrollView { Text(text).font(.system(size: 12.5.pt, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(16.pt) }
            .task {
                guard let file = try? FileHandle(forReadingFrom: url) else { return }
                text = String(decoding: (try? file.read(upToCount: 200_000)) ?? Data(), as: UTF8.self)
            }
    }
}

/// A web page from the disk. No script runs and nothing is fetched.
private struct WebPage: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> WKWebView {
        let setup = WKWebViewConfiguration()
        setup.defaultWebpagePreferences.allowsContentJavaScript = false
        setup.websiteDataStore = .nonPersistent()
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
}

private struct QuickLook: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> QLPreviewView {
        let v = QLPreviewView(frame: .zero, style: .compact)!
        v.previewItem = url as NSURL
        return v
    }
    func updateNSView(_ v: QLPreviewView, context: Context) {}
    static func dismantleNSView(_ v: QLPreviewView, coordinator: ()) { v.close() }
}
