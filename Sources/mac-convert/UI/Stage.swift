import AVKit
import ClaudeMacKit
import PDFKit
import Quartz
import SwiftUI
import UniformTypeIdentifiers

/// The middle: from which file to which, and under it the one that is lit.
struct Stage: View {
    @ObservedObject var store: Store
    let actions: Actions
    @State private var room: CGFloat = 900

    var body: some View {
        VStack(spacing: 0) {
            if let item = store.item {
                route(item)
                let shape = RoundedRectangle(cornerRadius: 11.pt, style: .continuous)
                view(item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Paint.ground)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Paint.line, lineWidth: 1).allowsHitTesting(false))
                    .padding(.horizontal, 14.pt).padding(.bottom, 14.pt)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Paint.side)
    }

    private func after(_ item: Item) -> Bool { store.side == .after && store.offer(item) != nil }

    // MARK: From and to

    /// The two files and the way between them. A press on either shows it.
    private func route(_ item: Item) -> some View {
        let offer = store.offer(item), shown = after(item)
        let tight = room < 470.pt
        return HStack(spacing: 4.pt) {
            End(id: Catalog.ending(item.url), name: item.name, facts: facts(item), on: !shown && offer != nil, small: tight && shown) { store.side = .before }
            if item.family != .other {
                Way(busy: item.busy, done: item.made != nil)
                if let to = offer?.pair.to {
                    End(id: to, name: result(item, to), facts: made(item), chip: saving(item), on: shown, small: tight && !shown) { store.side = .after }
                } else {
                    End(id: "", name: left(item) ?? "Nothing picked", facts: "", on: false, small: tight, act: nil)
                }
            } else { Spacer(minLength: 0) }
        }
        .padding(.horizontal, 14.pt).padding(.vertical, 10.pt)
        .background(GeometryReader { space in Color.clear.onChange(of: space.size.width, initial: true) { room = $1 } })
        .help(offer == nil ? "" : "Space")
    }
    private func left(_ item: Item) -> String? {
        switch item.making {
        case .already(let words), .left(let words): return words
        default: return nil
        }
    }

    private struct End: View {
        let id: String, name: String, facts: String
        var chip: String?
        let on: Bool, small: Bool
        let act: (() -> Void)?
        @State private var over = false
        init(id: String, name: String, facts: String, chip: String? = nil, on: Bool, small: Bool, act: (() -> Void)?) {
            (self.id, self.name, self.facts, self.chip, self.on, self.small, self.act) = (id, name, facts, chip, on, small, act)
        }
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 10.pt, style: .continuous)
            Button { act?() } label: {
                HStack(spacing: 11.pt) {
                    FormatMark(id: id, tall: 40, empty: id.isEmpty)
                    if !small { VStack(alignment: .leading, spacing: 3.pt) {
                        Text(name).font(Paint.font(14, id.isEmpty ? .medium : .semibold)).foregroundStyle(id.isEmpty ? Paint.ink2 : Paint.ink).lineLimit(1).truncationMode(.middle)
                        if !facts.isEmpty || chip != nil {
                            let said = Text(facts).font(Paint.font(12)).foregroundStyle(Paint.ink2).monospacedDigit().lineLimit(1)
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 7.pt) { said.fixedSize(); if let chip { KitChip(chip, tint: Paint.green) } }
                                HStack(spacing: 7.pt) { Text(facts.components(separatedBy: ", ")[0]).font(Paint.font(12)).foregroundStyle(Paint.ink2).monospacedDigit().fixedSize(); if let chip { KitChip(chip, tint: Paint.green) } }
                                said
                            }
                        }
                    }
                    Spacer(minLength: 0) }
                }
                .padding(.horizontal, 10.pt).frame(maxWidth: small ? nil : .infinity).frame(height: 58.pt)
                .background(shape.fill(on ? Paint.raised : over && act != nil ? Paint.hover : .clear).shadow(color: .black.opacity(on ? 0.10 : 0), radius: 1.5, y: 1))
                .overlay(shape.strokeBorder(on ? Paint.app.opacity(0.65) : id.isEmpty ? Paint.edge : .clear, lineWidth: on ? 1.5 : 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).allowsHitTesting(act != nil)
            .onHover { over = $0 }
            .animation(KitMotion.fast, value: on).animation(KitMotion.fast, value: over)
            .help(small ? name : "").accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    /// The line from one to the other: a light runs along it while the result is being made.
    private struct Way: View {
        let busy: Bool, done: Bool
        @State private var far = false
        var body: some View {
            ZStack(alignment: .leading) {
                Arrow().stroke(done ? Paint.app : Paint.ink3.opacity(0.55), style: StrokeStyle(lineWidth: 2.pt, lineCap: .round, lineJoin: .round))
                if busy {
                    Capsule().fill(Paint.app).frame(width: 12.pt, height: 2.pt).offset(x: far && !KitMotion.still ? 18.pt : 0)
                        .onAppear { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { far = true } }
                        .onDisappear { far = false }
                }
            }
            .frame(width: 32.pt, height: 11.pt).padding(.horizontal, 5.pt)
            .animation(KitMotion.fast, value: done)
            .accessibilityHidden(true)
        }
    }

    private struct Arrow: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
                p.move(to: CGPoint(x: r.maxX - r.height / 2, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX - r.height / 2, y: r.maxY))
            }
        }
    }

    /// The name the result has, or will have.
    private func result(_ item: Item, _ to: String) -> String {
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
        let info = item.made?.report.info ?? store.tables[item.id]?.info
        var out = [Sizes.words(item.bytes)]
        if let rows = info?.rows, item.family == .table, (store.sheets(item)?.count ?? 0) < 2 { out.append(rows == 1 ? "1 row" : "\(rows.formatted()) rows") }
        if let size = info?.width.flatMap({ w in info?.height.map { (w, $0) } }) ?? Sizes.pixels(item) { out.append("\(size.0) \u{00D7} \(size.1)") }
        if let pages = info?.pages { out.append(pages == 1 ? "1 page" : "\(pages) pages") }
        return (out + length(info)).joined(separator: ", ")
    }
    private func made(_ item: Item) -> String {
        switch item.making {
        case .made(let made):
            var out = [Sizes.words(made.bytes)]
            if let w = made.report.written?.width, let h = made.report.written?.height { out.append("\(w) \u{00D7} \(h)") }
            if made.files.count > 1 { out.append("\(made.files.count) files") }
            return (out + length(item.family == .video || item.family == .sound ? made.report.info : nil)).joined(separator: ", ")
        case .running, .waiting: return "Making"
        case .stopped: return "Stopped"
        case .refused: return "Not made"
        default: return ""
        }
    }
    private func length(_ info: Report.Info?) -> [String] {
        guard let d = info?.duration, d > 0 else { return [] }
        return [d < 60 ? "\(Int(d.rounded())) s" : String(format: "%d:%02d", Int(d) / 60, Int(d) % 60)]
    }
    /// How much smaller, where being smaller is the point.
    private func saving(_ item: Item) -> String? {
        guard [.picture, .video, .sound].contains(item.family), let made = item.made, item.bytes > 0 else { return nil }
        let less = 1 - Double(made.bytes) / Double(item.bytes)
        return less < 0.03 ? nil : "\(Int((less * 100).rounded()))% smaller"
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
        else if item.family == .other { Plain(symbol: store.loaded ? "nosign" : "hourglass", words: !store.loaded ? "Reading" : item.url.pathExtension.isEmpty ? "No conversion for a file with no ending" : "No conversion for .\(Catalog.ending(item.url))", url: item.url, actions: actions) }
        else if after(item), item.making == .stopped {
            KitEmpty("stop.circle", "Stopped") { Button { store.make(item.id) } label: { Label("Make it", systemImage: "arrow.clockwise") }.buttonStyle(KitButton(.soft, tint: Paint.app)) }
        }
        else if item.family == .table, let why = store.unread[item.id] { Refused(store: store, item: item, why: why, actions: actions) }
        else if item.family == .table { TableStage(store: store, item: item, after: after(item), open: open(item)) }
        else if after(item) {
            switch item.making {
            case .made(let made): if let file = made.files.first { Look(url: file, actions: actions).id(file) }
            case .running(let since): Working(to: store.offer(item)?.pair.to ?? "", since: since) { store.stop() }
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
    let to: String, since: Date
    let stop: () -> Void
    var body: some View {
        VStack(spacing: 14.pt) {
            FormatMark(id: to, tall: 72)
            TimelineView(.periodic(from: since, by: 1)) { t in
                let s = max(Int(t.date.timeIntervalSince(since)), 0)
                HStack(spacing: 8.pt) {
                    ProgressView().controlSize(.small)
                    Text(String(format: "%d:%02d", s / 60, s % 60)).font(Paint.font(15, .medium)).foregroundStyle(Paint.ink).monospacedDigit()
                }
            }
            Button(action: stop) { Label("Stop", systemImage: "stop.circle") }.buttonStyle(KitButton(.soft)).help("Esc")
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
        KitEmpty("exclamationmark.triangle", why.message, tint: Paint.amber) {
            HStack(spacing: 7.pt) {
                // A fix that would use the network is never a button that runs: nothing here leaves the Mac.
                ForEach(why.fixes, id: \.label) { fix in
                    if fix.network == true {
                        Button { if let line = store.command(item.id) { actions.copy(line + " " + Shell.line(fix.args)) } } label: { Label("Copy the download command", systemImage: "doc.on.doc") }
                            .buttonStyle(KitButton(.soft, tint: Paint.app)).help("Needs the network, so it runs in a terminal")
                    } else {
                        Button { store.apply(fix, to: item.id) } label: { Text(fix.label) }.buttonStyle(KitButton(.soft, tint: Paint.app)).help(fix.args.joined(separator: " "))
                    }
                }
                Button { actions.reveal([item.url]) } label: { Label("Show in Finder", systemImage: "folder") }.buttonStyle(KitButton())
            }
        }
        .help(why.detail ?? "")
    }
}

/// A file this app cannot draw.
private struct Plain: View {
    let symbol: String, words: String, url: URL, actions: Actions
    var body: some View {
        KitEmpty(symbol, words) {
            HStack(spacing: 7.pt) {
                Button { actions.open(url) } label: { Label("Open", systemImage: "arrow.up.forward.square") }.buttonStyle(KitButton(.soft))
                Button { actions.reveal([url]) } label: { Label("Show in Finder", systemImage: "folder") }.buttonStyle(KitButton())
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
            let table = all.first { $0.name == open } ?? all[0], differ = after && !left(table) ? table.changed.count + table.renamed.count : 0
            VStack(spacing: 0) {
                TableView(table: table, after: after && !left(table))
                    // The rows of the choice before, until the new ones are read.
                    .opacity(after && store.looking.contains(item.id) ? 0.35 : 1)
                if all.count > 1 || table.total > table.before.count || left(table) && after || differ > 0 {
                    Rectangle().fill(Paint.line).frame(height: 1)
                    HStack(spacing: 8.pt) {
                        if all.count > 1 { tabs(all, table.name) } else { Spacer(minLength: 0) }
                        if left(table), after { KitChip("Not in the result", tint: Paint.bad, symbol: "exclamationmark.triangle.fill") }
                        if differ > 0 { KitChip(differ == 1 ? "1 cell differs" : "\(differ) cells differ", tint: Paint.amber) }
                        if table.total > table.before.count { Text("First \(table.before.count) of \(table.total.formatted()) rows").font(Paint.font(12)).foregroundStyle(Paint.ink3).monospacedDigit().fixedSize() }
                    }
                    .padding(.leading, 7.pt).padding(.trailing, 12.pt).frame(height: 40.pt).background(Paint.side)
                }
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
                    let on = t.name == chosen, shape = RoundedRectangle(cornerRadius: 6.pt, style: .continuous)
                    Button { store.sheet = t.name } label: {
                        HStack(spacing: 6.pt) {
                            Text(t.name ?? "").foregroundStyle(on ? Paint.ink : Paint.ink2).strikethrough(after && left(t))
                            Text(t.total.formatted()).foregroundStyle(Paint.ink3).monospacedDigit()
                        }
                        .font(Paint.font(12.5, .medium)).opacity(t.total == 0 || after && left(t) ? 0.5 : 1)
                        .padding(.horizontal, 10.pt).frame(height: 26.pt)
                        .background(shape.fill(on ? Paint.lit : .clear).shadow(color: .black.opacity(on ? 0.16 : 0), radius: 1.5, y: 0.5))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.vertical, 4.pt)
        }
    }
}

/// Rows and columns, numbered, with the cells that come out different marked.
struct TableView: View {
    let table: Report.Preview.Table
    let after: Bool
    /// More columns than this are counted, not drawn.
    private static let widest = 40

    var body: some View {
        let head = after ? table.columns.after : table.columns.before, rows = after ? table.after : table.before
        let changed = Set(after ? table.changed.map { $0[0] * 10_000 + $0[1] } : [])
        let marked = Set(after ? table.changed.map { $0[1] } + table.renamed : [])
        let shown = min(head.count, Self.widest)
        let widths = (0..<shown).map { c in width(c, head, rows) }, right = (0..<shown).map { c in number(c, rows) }
        GeometryReader { space in ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                Section {
                    ForEach(rows.indices, id: \.self) { r in
                        Row {
                            ordinal("\(r + 1)")
                            ForEach(0..<shown, id: \.self) { c in
                                let hit = changed.contains(r * 10_000 + c)
                                cell(rows[r].indices.contains(c) ? rows[r][c] : "", widths[c], right[c], hit: hit).help(hit ? "Was \(table.before[r][c])" : "")
                            }
                        }
                    }
                } header: {
                    HStack(spacing: 0) {
                        ordinal("")
                        ForEach(0..<shown, id: \.self) { c in
                            let hit = after && table.renamed.contains(c)
                            cell(head[c], widths[c], right[c], hit: hit, head: true)
                                .overlay(alignment: .bottom) { if marked.contains(c) { Rectangle().fill(Theme.differs).frame(height: 2) } }
                                .help(hit ? "Was \(table.columns.before.indices.contains(c) ? table.columns.before[c] : "")" : head[c])
                        }
                        if head.count > shown { Text("\(head.count - shown) more columns").foregroundStyle(Paint.ink3).font(Paint.font(12)).padding(.horizontal, 12.pt) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(alignment: .bottom) { Rectangle().fill(Paint.line).frame(height: 1) }
                    .background(Paint.side)
                }
            }
            .frame(minWidth: space.size.width, minHeight: space.size.height, alignment: .topLeading)
        }
        .defaultScrollAnchor(.topLeading) }
    }

    /// A row under the pointer is lit across, so a long one can be followed.
    private struct Row<C: View>: View {
        @ViewBuilder let cells: () -> C
        @State private var over = false
        var body: some View {
            HStack(spacing: 0, content: cells).frame(maxWidth: .infinity, alignment: .leading)
                .background(over ? Paint.hover : .clear)
                .overlay(alignment: .bottom) { Rectangle().fill(Paint.line.opacity(0.7)).frame(height: 1) }
                .onHover { over = $0 }
        }
    }

    private func ordinal(_ n: String) -> some View {
        Text(n).font(Paint.font(11.5)).foregroundStyle(Paint.ink3.opacity(0.8)).monospacedDigit().frame(width: 36.pt, height: 32.pt, alignment: .trailing).padding(.trailing, 6.pt)
    }
    private func cell(_ text: String, _ width: CGFloat, _ right: Bool, hit: Bool, head: Bool = false) -> some View {
        Text(text).font(Paint.font(head ? 12.5 : 13, head ? .semibold : .regular)).foregroundStyle(head ? Paint.ink2 : Paint.ink).monospacedDigit().lineLimit(1)
            .padding(.horizontal, 12.pt).frame(width: width, height: 32.pt, alignment: right ? .trailing : .leading)
            .background(hit ? Theme.differs.opacity(0.16) : .clear)
    }
    private func width(_ c: Int, _ head: [String], _ rows: [[String]]) -> CGFloat {
        let most = max(head[c].count, rows.lazy.map { $0.indices.contains(c) ? $0[c].count : 0 }.max() ?? 0)
        return Paint.t(min(max(CGFloat(most) * 7.9 + 28, 68), 320))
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
        let ending = url.pathExtension.lowercased(), type = UTType(filenameExtension: ending) ?? .data
        if type.conforms(to: .gif) { MovingPicture(url: url).padding(18.pt).frame(maxWidth: .infinity, maxHeight: .infinity).background(Paint.well) }
        else if type.conforms(to: .image) { StillPicture(url: url) }
        else if type.conforms(to: .pdf) { Pages(url: url).background(Paint.well) }
        else if type.conforms(to: .audio) { Sound(url: url) }
        else if type.conforms(to: .mpeg4Movie) || type.conforms(to: .quickTimeMovie) { Film(url: url).background(.black) }
        else if type.conforms(to: .html) || ["md", "markdown", "txt"].contains(ending) { Reader(url: url) }
        else if ending == "docx" { WordPage(url: url) }
        else { Plain(symbol: Formats.symbol(ending), words: "\(Names.format(ending)) is not shown here", url: url, actions: actions) }
    }
}

/// Fitted to the space; a press shows it at its real size, where what a small file cost can be seen.
private struct StillPicture: View {
    let url: URL
    @State private var image: NSImage?
    @State private var pixels = CGSize.zero
    @State private var clear = false
    @State private var failed = false
    @State private var real = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        Button { real.toggle() } label: { face.frame(maxWidth: .infinity, maxHeight: .infinity).background(Paint.well).contentShape(Rectangle()) }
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
            if let got { pixels = got.1; clear = ![.none, .noneSkipFirst, .noneSkipLast].contains(got.0.alphaInfo); image = NSImage(cgImage: got.0, size: got.1) }
            else if let drawing = NSImage(contentsOf: url), drawing.isValid { pixels = CGSize(width: drawing.size.width * scale, height: drawing.size.height * scale); clear = true; image = drawing }
            else { failed = true }
        }
    }

    private var face: some View {
        Group {
            if let image {
                if real {
                    ScrollView([.horizontal, .vertical]) { Image(nsImage: image).resizable().frame(width: pixels.width / scale, height: pixels.height / scale).background { if clear { Squares() } } }
                } else {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).background { if clear { Squares() } }
                        .clipShape(RoundedRectangle(cornerRadius: 4.pt)).shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                        .frame(maxWidth: pixels.width / scale, maxHeight: pixels.height / scale).padding(20.pt)
                }
            } else if failed { KitEmpty("photo", "This picture cannot be drawn") }
            else { ProgressView().controlSize(.small) }
        }
    }
    /// Behind what is see-through.
    private struct Squares: View {
        var body: some View {
            Canvas { g, size in
                g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.96)))
                var dark = Path()
                for y in 0...Int(size.height / 9) { for x in 0...Int(size.width / 9) where (x + y) % 2 == 0 { dark.addRect(CGRect(x: x * 9, y: y * 9, width: 9, height: 9)) } }
                g.fill(dark, with: .color(Color(white: 0.86)))
            }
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

/// A sound as its own shape, loud and quiet, over the player.
private struct Sound: View {
    let url: URL
    @State private var loud: [CGFloat] = []
    private static let bars = 110
    var body: some View {
        VStack(spacing: 26.pt) {
            GeometryReader { space in
                HStack(alignment: .center, spacing: 2) {
                    ForEach(0..<Self.bars, id: \.self) { i in
                        Capsule().fill(Paint.app.opacity(loud.isEmpty ? 0.25 : 0.85)).frame(height: max(3, (loud.indices.contains(i) ? loud[i] : 0) * space.size.height))
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: 560.pt).frame(height: 120.pt)
            .accessibilityHidden(true)
            Film(url: url).frame(maxWidth: 560.pt).frame(height: 42.pt).clipShape(RoundedRectangle(cornerRadius: 9.pt, style: .continuous))
        }
        .padding(30.pt)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(KitMotion.slow, value: loud)
        .task {
            let url = url
            loud = await Task.detached(priority: .userInitiated) { Self.shape(url) }.value
        }
    }
    /// The loudest moment of each stretch, read in small pieces so a long file costs little.
    nonisolated private static func shape(_ url: URL) -> [CGFloat] {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0, let piece = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 2048) else { return [] }
        var out: [CGFloat] = []
        for i in 0..<bars {
            file.framePosition = file.length * Int64(i) / Int64(bars)
            guard (try? file.read(into: piece, frameCount: 2048)) != nil, let samples = piece.floatChannelData?[0] else { out.append(0); continue }
            out.append(CGFloat((0..<Int(piece.frameLength)).reduce(Float(0)) { max($0, abs(samples[$1])) }))
        }
        let top = max(out.max() ?? 1, 0.01)
        return out.map { $0 / top }
    }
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
        v.pageBreakMargins = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        v.backgroundColor = .clear
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) {}
}

/// A Word file on its sheet, as wide as the space and as long as its words. One with pictures is
/// shown by Quick Look: smaller, but whole.
private struct WordPage: View {
    let url: URL
    @State private var words: NSAttributedString?
    @State private var plain = true
    var body: some View {
        Group {
            if !plain { QuickLook(url: url) }
            else if let words { Paper(words: words) }
            else { ProgressView().controlSize(.small) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Paint.well)
        .task {
            let url = url
            let got = await Task.detached(priority: .userInitiated) { Page(words: WordFile.read(url)) }.value
            if let read = got.words { words = read } else { plain = false }
        }
    }
}

/// Read once away from the screen and never changed after.
private struct Page: @unchecked Sendable { let words: NSAttributedString? }

/// A white sheet of letter width, enlarged to fill the space it has.
private struct Paper: NSViewRepresentable {
    let words: NSAttributedString
    static let wide: CGFloat = 612, margin: CGFloat = 64

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = Fitted(), sheet = NSTextView(frame: NSRect(x: 0, y: 0, width: Self.wide, height: 792))
        sheet.appearance = NSAppearance(named: .aqua)    // paper is white in the dark too
        (sheet.isEditable, sheet.isSelectable, sheet.isVerticallyResizable, sheet.isHorizontallyResizable) = (false, true, true, false)
        sheet.minSize = NSSize(width: Self.wide, height: 792)
        sheet.maxSize = NSSize(width: Self.wide, height: .greatestFiniteMagnitude)
        (sheet.drawsBackground, sheet.backgroundColor) = (true, .white)
        sheet.textContainerInset = NSSize(width: Self.margin, height: 56)
        sheet.textContainer?.lineFragmentPadding = 0
        sheet.textStorage?.setAttributedString(words)
        sheet.usesFindBar = true
        sheet.sizeToFit()
        let table = Table()
        table.addSubview(sheet)
        table.sheet = sheet
        (scroll.drawsBackground, scroll.hasVerticalScroller, scroll.autohidesScrollers, scroll.allowsMagnification) = (false, true, true, true)
        scroll.documentView = table
        return scroll
    }
    func updateNSView(_ v: NSScrollView, context: Context) {}

    /// What the sheet lies on, with room round it.
    private final class Table: NSView {
        weak var sheet: NSTextView?
        override var isFlipped: Bool { true }
    }
    private final class Fitted: NSScrollView {
        private var last: CGFloat = 0
        override func layout() {
            super.layout()
            guard let table = documentView as? Table, let sheet = table.sheet, bounds.width != last, bounds.width > 80 else { return }
            last = bounds.width
            let near = min(max((bounds.width - 44) / Paper.wide, 0.7), 1.5), gap: CGFloat = 20 / near
            magnification = near
            let across = bounds.width / near
            table.frame = NSRect(x: 0, y: 0, width: across, height: max(sheet.frame.height + 2 * gap, bounds.height / near))
            sheet.setFrameOrigin(NSPoint(x: ((across - Paper.wide) / 2).rounded(), y: gap))
            table.scroll(.zero)
        }
    }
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
