import AppKit
import ClaudeMacKit
import SwiftUI

/// One file: what will happen to it, what happened, and what can be done next.
struct FileRow: View {
    @ObservedObject var store: Store
    let item: Item
    let actions: Actions
    @State private var over = false

    var body: some View {
        HStack(alignment: .top, spacing: 10.pt) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable().frame(width: 24.pt, height: 24.pt)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4.pt) {
                HStack(spacing: 8.pt) {
                    Text(item.name).font(.system(size: 12.5.pt, weight: .medium)).lineLimit(1).truncationMode(.middle).help(item.url.path)
                    if item.bytes > 0 { Text(Sizes.words(item.bytes)).font(.system(size: 11.pt)).foregroundStyle(.secondary).monospacedDigit().fixedSize() }
                    // What the source is, beside the source: a result's size is said by the result.
                    if let shape = source.flatMap(shape) { Text(shape).font(.system(size: 11.pt)).foregroundStyle(.tertiary).fixedSize() }
                    Spacer(minLength: 0)
                }
                state
            }
            trailing
        }
        .padding(.vertical, 8.pt).padding(.horizontal, 6.pt)
        .background(RoundedRectangle(cornerRadius: 7.pt).fill(store.selected == item.id ? Color.primary.opacity(0.07) : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture { store.selected = item.id }
        .onHover { over = $0 }
    }

    private var source: Report.Info? {
        switch item.state {
        case .ready(let r), .done(let r, _): return r.info
        default: return nil
        }
    }

    /// What this file loses when it is more than the pair's card says, such as
    /// all but the first page.
    private func more(_ r: Report) -> String? {
        let pair = store.groups.first { g in g.items.contains { $0.id == item.id } }.flatMap { store.offer(for: $0)?.pair }
        return r.lost.isEmpty || r.lost == pair?.lost ? nil : r.lost
    }

    @ViewBuilder private func losses(_ r: Report) -> some View {
        if let lost = more(r) {
            Label("Loses: \(lost)", systemImage: "minus.circle").font(.system(size: 11.pt)).foregroundStyle(Theme.tint(r.fidelity ?? ""))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var trailing: some View {
        if case .done(let r, _) = item.state {
            let files = r.outputs.map { URL(fileURLWithPath: $0) }
            HStack(spacing: 2.pt) {
                IconButton(symbol: "magnifyingglass", label: "Show in Finder (\u{2318}R)") { store.selected = item.id; actions.reveal(files) }
                IconButton(symbol: "doc.on.doc", label: "Copy the file (\u{2318}C)") { store.selected = item.id; actions.copy(files: files) }
                IconButton(symbol: "arrow.up.forward.square", label: "Open") { if let f = files.first { actions.open(f) } }
                removeButton
            }
        } else {
            removeButton
        }
    }

    private var removeButton: some View {
        IconButton(symbol: "xmark", label: "Take off the list") { store.remove(item.id) }
            .opacity(!store.running && (over || store.selected == item.id) ? 1 : 0)
            .disabled(store.running)
    }

    @ViewBuilder private var state: some View {
        switch item.state {
        case .idle:
            EmptyView()
        case .checking:
            line { ProgressView().controlSize(.mini); Text("Checking").foregroundStyle(.secondary) }
        case .ready(let r):
            line {
                Image(systemName: "arrow.turn.down.right").foregroundStyle(Theme.teal)
                Text(outName(r)).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary).help(r.output ?? "")
                if let f = r.fidelity { Chip(text: f, tint: Theme.tint(f)).help(r.lost.isEmpty ? "Nothing lost" : "Loses: \(r.lost)") }
            }
            losses(r)
            notes(r.notes)
        case .refused(let why), .failed(let why):
            Problem(store: store, id: item.id, why: why, actions: actions)
        case .running(let since):
            line {
                ProgressView().controlSize(.mini)
                TimelineView(.periodic(from: since, by: 1)) { t in
                    let s = Int(t.date.timeIntervalSince(since))
                    Text(s < 3 ? "Converting" : "Converting  \(s / 60):\(String(format: "%02d", s % 60))").monospacedDigit()
                }
            }
        case .done(let r, let bytes):
            line {
                Tick()
                Text(outName(r)).fontWeight(.semibold).lineLimit(1).truncationMode(.middle).help(r.output ?? "")
                Text(Sizes.words(bytes)).foregroundStyle(.secondary).monospacedDigit().fixedSize()
                if let w = r.written?.width, let h = r.written?.height { Text("\(w) \u{00D7} \(h)").foregroundStyle(.tertiary).fixedSize() }
                if let f = r.fidelity { Chip(text: f, tint: Theme.tint(f)).help(r.lost.isEmpty ? "Nothing lost" : "Lost: \(r.lost)") }
            }
            if item.bytes > 0, bytes > 0 { SizeBars(before: item.bytes, after: bytes) }
            losses(r)
            notes(r.notes)
        case .stopped:
            line { Image(systemName: "stop.circle").foregroundStyle(Theme.amber); Text("Stopped").foregroundStyle(.secondary) }
        }
    }

    private func line<C: View>(@ViewBuilder _ inside: () -> C) -> some View {
        HStack(spacing: 6.pt) { inside() }.font(.system(size: 11.5.pt))
    }

    private func notes(_ all: [String]) -> some View {
        ForEach(all, id: \.self) { n in
            Label(n, systemImage: "info.circle").font(.system(size: 11.pt)).foregroundStyle(Theme.amber)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func outName(_ r: Report) -> String {
        let first = r.output.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        return r.outputs.count > 1 ? "\(first) and \(r.outputs.count - 1) more" : first
    }

    private func shape(_ i: Report.Info) -> String? {
        if let rows = i.rows { return "\(rows) rows" }
        if let d = i.duration, d > 0 { return String(format: "%d:%02d", Int(d) / 60, Int(d) % 60) }
        if let w = i.width, let h = i.height { return "\(w) \u{00D7} \(h)" }
        if let p = i.pages { return p == 1 ? "1 page" : "\(p) pages" }
        return nil
    }
}

/// A refusal in the command's words, with the buttons the command offers.
struct Problem: View {
    @ObservedObject var store: Store
    let id: UUID
    let why: Refusal
    let actions: Actions

    /// A fix that would go out to the network is never a button here: nothing
    /// in this app leaves the Mac. Its command can be copied and run by hand.
    static let networkFlags: Set<String> = ["--fetch"]

    var body: some View {
        VStack(alignment: .leading, spacing: 5.pt) {
            Label(why.message, systemImage: "exclamationmark.circle.fill").font(.system(size: 11.5.pt, weight: .medium)).foregroundStyle(Theme.red)
                .fixedSize(horizontal: false, vertical: true)
                .help(why.detail ?? why.message)
            HStack(spacing: 6.pt) {
                ForEach(why.fixes.filter { Self.networkFlags.isDisjoint(with: $0.args) }, id: \.label) { fix in
                    QuietButton(title: fix.label, symbol: "wand.and.stars", tint: Theme.teal, help: "Adds \(fix.args.joined(separator: " "))") {
                        store.apply(fix, to: id)
                    }
                    .disabled(store.running)
                }
                ForEach(why.fixes.filter { !Self.networkFlags.isDisjoint(with: $0.args) }, id: \.label) { fix in
                    QuietButton(title: "Copy the download command", symbol: "doc.on.doc", help: "Needs the network, so run it in a terminal") {
                        if let ask = store.arguments(id) { actions.copy(([ask.tool] + (ask.args + fix.args).map(Self.quoted)).joined(separator: " ")) }
                    }
                }
            }
        }
    }

    static func quoted(_ s: String) -> String {
        s.range(of: "^[A-Za-z0-9_./=:-]+$", options: .regularExpression) != nil ? s : "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

/// A tick that draws itself once when a file is made.
struct Tick: View {
    @State private var drawn: CGFloat = 0
    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 2.pt, y: 7.pt))
            p.addLine(to: CGPoint(x: 5.5.pt, y: 10.5.pt))
            p.addLine(to: CGPoint(x: 12.pt, y: 3.pt))
        }
        .trim(from: 0, to: KitMotion.still ? 1 : drawn)
        .stroke(Theme.green, style: StrokeStyle(lineWidth: 2.pt, lineCap: .round, lineJoin: .round))
        .frame(width: 14.pt, height: 13.pt)
        .onAppear { withAnimation(.easeOut(duration: 0.4)) { drawn = 1 } }
        .accessibilityLabel("Done")
    }
}

/// How large the file was and how large the result is, one bar each.
struct SizeBars: View {
    let before: Int64, after: Int64
    var body: some View {
        let top = Double(max(before, after))
        VStack(alignment: .leading, spacing: 2.pt) {
            bar(Double(before) / top, Color.primary.opacity(0.22))
            bar(Double(after) / top, after <= before ? Theme.teal : Theme.indigo)
        }
        .help("Was \(Sizes.words(before)), now \(Sizes.words(after))")
        .accessibilityLabel("Was \(Sizes.words(before)), now \(Sizes.words(after))")
    }

    private func bar(_ part: Double, _ tint: Color) -> some View {
        RoundedRectangle(cornerRadius: 1.5.pt).fill(tint).frame(width: max(3, 140 * part).pt, height: 3.pt)
    }
}
