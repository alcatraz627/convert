import ClaudeMacKit
import SwiftUI

/// The files, what each kind can become, and what came of it.
struct ConvertPage: View {
    @ObservedObject var store: Store
    let actions: Actions
    @State private var over = false

    var body: some View {
        VStack(spacing: 0) {
            if store.loaded, store.catalog.isEmpty {
                NoCommands(store: store, actions: actions)
            } else if store.items.isEmpty {
                EmptyDrop(store: store, actions: actions, over: over)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12.pt) {
                            if !store.problems.isEmpty { Problems(store: store, actions: actions) }
                            if !store.common.isEmpty { AllKinds(store: store) }
                            ForEach(store.groups) { GroupCard(store: store, group: $0, actions: actions) }
                        }
                        .padding(.horizontal, 20.pt).padding(.vertical, 10.pt)
                        .animation(KitMotion.slow, value: store.items.map(\.id))
                    }
                    .onChange(of: store.selected) { _, id in if let id { scroll.scrollTo(id) } }
                }
                Footer(store: store, actions: actions)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            if over, !store.items.isEmpty {
                RoundedRectangle(cornerRadius: 12.pt).strokeBorder(Theme.teal, style: StrokeStyle(lineWidth: 2.pt, dash: [7, 5])).padding(8.pt)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in store.add(urls); return true } isTargeted: { over = $0 }
        .animation(KitMotion.fast, value: over)
    }
}

/// Before any file: where to put one, and which kinds are read.
struct EmptyDrop: View {
    @ObservedObject var store: Store
    let actions: Actions
    let over: Bool
    private static let groups = ["zconvert": "Tables", "zdoconvert": "Documents", "zmedia": "Pictures, sound, video"]

    var body: some View {
        VStack(spacing: 16.pt) {
            Spacer(minLength: 0)
            Fan(open: over)
            VStack(spacing: 4.pt) {
                Text(over ? "Let go" : "Drop files here").font(.system(size: 20.pt, weight: .semibold))
                Text("The originals stay as they are").font(.system(size: 12.pt)).foregroundStyle(.secondary)
            }
            HStack(spacing: 10.pt) {
                QuietButton(title: "Choose Files", symbol: "folder", tint: Theme.teal, help: "Choose files (\u{2318}O)") { actions.choose(store) }
                QuietButton(title: "Paste", symbol: "doc.on.clipboard", tint: Theme.indigo, help: "A file or a picture from the clipboard (\u{2318}V)") {
                    store.paste(actions.board, into: actions.pasteFolder())
                }
            }
            if let note = store.note { Text(note).font(.system(size: 12.pt)).foregroundStyle(Theme.amber) }
            Spacer(minLength: 0)
            if !store.problems.isEmpty { Problems(store: store, actions: actions) }
            VStack(alignment: .leading, spacing: 6.pt) {
                if !store.loaded {
                    HStack(spacing: 7.pt) { ProgressView().controlSize(.small); Text("Reading").font(.system(size: 11.5.pt)).foregroundStyle(.secondary) }
                }
                ForEach(store.catalog.tools, id: \.tool) { c in
                    HStack(alignment: .firstTextBaseline, spacing: 8.pt) {
                        Text(Self.groups[c.tool] ?? c.tool).font(.system(size: 11.pt, weight: .semibold)).frame(width: 130.pt, alignment: .leading)
                        Text(c.formats.joined(separator: "  ")).font(.system(size: 11.pt, design: .monospaced)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(12.pt)
            .modifier(SettingsKit.Surface())
        }
        .padding(.horizontal, 20.pt).padding(.bottom, 14.pt)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 14.pt)
                .strokeBorder(over ? Theme.teal : Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: over ? 2.pt : 1.pt, dash: [7, 6]))
                .padding(.horizontal, 10.pt).padding(.bottom, 6.pt)
                .allowsHitTesting(false)
        }
    }
}

/// Three sheets fanned out; they spread as a file is held over the window.
struct Fan: View {
    let open: Bool
    var body: some View {
        ZStack {
            sheet("tablecells", Theme.teal).rotationEffect(.degrees(open ? -22 : -13)).offset(x: (open ? -62 : -44).pt, y: 8.pt)
            sheet("photo", Theme.indigo).rotationEffect(.degrees(open ? 22 : 13)).offset(x: (open ? 62 : 44).pt, y: 8.pt)
            sheet("doc.text", Theme.teal).offset(y: (open ? -8 : 0).pt)
        }
        .frame(height: 96.pt)
        .animation(KitMotion.move, value: open)
        .accessibilityHidden(true)
    }

    private func sheet(_ symbol: String, _ tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 26.pt, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 62.pt, height: 78.pt)
            .background(RoundedRectangle(cornerRadius: 10.pt).fill(Color(nsColor: .controlBackgroundColor)))
            .background(RoundedRectangle(cornerRadius: 10.pt).fill(tint.opacity(0.18)).offset(y: 3.pt))
            .overlay(RoundedRectangle(cornerRadius: 10.pt).strokeBorder(tint.opacity(0.45)))
            .shadow(color: .black.opacity(0.18), radius: 6.pt, y: 3.pt)
    }
}

/// No command answered: what is wrong and the line that fixes it.
struct NoCommands: View {
    @ObservedObject var store: Store
    let actions: Actions
    var body: some View {
        VStack(spacing: 12.pt) {
            Image(systemName: "terminal").font(.system(size: 34.pt)).foregroundStyle(Theme.amber)
            Text("The converters are missing").font(.system(size: 17.pt, weight: .semibold))
            Problems(store: store, actions: actions)
            QuietButton(title: "Read Again", symbol: "arrow.clockwise") { store.load() }
        }
        .padding(24.pt)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Problems: View {
    @ObservedObject var store: Store
    let actions: Actions
    var body: some View {
        VStack(alignment: .leading, spacing: 6.pt) {
            ForEach(store.problems.sorted { $0.key < $1.key }, id: \.key) { tool, why in
                Label("\(tool): \(why)", systemImage: "exclamationmark.triangle.fill").font(.system(size: 12.pt)).foregroundStyle(Theme.amber)
            }
            HStack(spacing: 8.pt) {
                Text(Tools.installLine).font(.system(size: 11.pt, design: .monospaced)).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                IconButton(symbol: "doc.on.doc", label: "Copy the install line") { actions.copy(Tools.installLine) }
            }
        }
        .padding(10.pt)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsKit.Surface())
    }
}

/// With several kinds on the list, what all of them can become.
struct AllKinds: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: 8.pt) {
            Text("All \(store.items.count) files").font(.system(size: 12.pt, weight: .semibold))
            ForEach(store.common, id: \.self) { to in
                let all = store.groups.allSatisfy { store.offer(for: $0)?.pair.to == to }
                Button { store.pickAll(to) } label: {
                    Text(to.uppercased()).font(.system(size: 11.5.pt, weight: .semibold))
                        .padding(.horizontal, 10.pt).padding(.vertical, 4.pt)
                        .background(Capsule().fill(all ? Theme.teal : Color.primary.opacity(0.07)))
                        .foregroundStyle(all ? Color.white : Color.primary)
                        .contentShape(Capsule())
                }
                .buttonStyle(KitPressStyle())
                .disabled(store.running)
                .help("Make every file \(to)")
            }
            Spacer(minLength: 0)
        }
        .padding(10.pt)
        .modifier(SettingsKit.Surface())
    }
}

/// The command for the selected file, and the one main button.
struct Footer: View {
    @ObservedObject var store: Store
    let actions: Actions

    var body: some View {
        VStack(spacing: 8.pt) {
            if let note = store.note {
                Text(note).font(.system(size: 11.5.pt)).foregroundStyle(Theme.amber).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8.pt) {
                Image(systemName: "chevron.right").font(.system(size: 10.pt, weight: .bold)).foregroundStyle(Theme.teal)
                if let command = Keys.command(store) {
                    Text(command).font(.system(size: 11.pt, design: .monospaced)).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                        .help(command)
                    Spacer(minLength: 4.pt)
                    IconButton(symbol: "doc.on.doc", label: "Copy the command") { actions.copy(command) }
                } else {
                    Text(nothingPicked).font(.system(size: 11.pt)).foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 10.pt).frame(minHeight: 34.pt)
            .background(RoundedRectangle(cornerRadius: 8.pt).fill(Color.primary.opacity(0.06)))
            HStack(spacing: 10.pt) {
                QuietButton(title: "Add", symbol: "plus", help: "Choose more files (\u{2318}O)") { actions.choose(store) }
                QuietButton(title: "Clear", symbol: "xmark", help: "Take every file off the list (Esc)") { store.clear() }
                    .disabled(store.running)
                Spacer()
                if store.running {
                    ProgressView(value: Double(store.progress.done), total: Double(max(store.progress.of, 1))).frame(width: 110.pt)
                    Main(title: "Stop", symbol: "stop.fill", tint: Theme.red, on: true) { store.stop() }
                } else {
                    let n = store.convertible.count
                    Main(title: n > 1 ? "Convert \(n)" : "Convert", symbol: "arrow.right", tint: Theme.teal, on: n > 0 && !store.checking) {
                        store.convert()
                    }
                    .help(n > 0 ? "Convert (Return)" : whyNot)
                }
            }
        }
        .padding(.horizontal, 20.pt).padding(.vertical, 10.pt)
        .background(Color.primary.opacity(0.03))
        .overlay(alignment: .top) { Divider() }
    }

    private var nothingPicked: String {
        if !store.loaded { return "Reading" }
        return store.groups.allSatisfy(\.offers.isEmpty) ? "No conversion" : "Pick a format"
    }

    /// Why the button is grey.
    private var whyNot: String {
        if store.checking { return "Checking" }
        if Keys.command(store) == nil { return nothingPicked }
        return store.tally.failed > 0 ? "Refused, see the file" : "Already made"
    }

    /// The one solid button of the window.
    private struct Main: View {
        let title: String, symbol: String, tint: Color, on: Bool, act: () -> Void
        var body: some View {
            Button(action: act) {
                HStack(spacing: 6.pt) {
                    Text(title)
                    Image(systemName: symbol)
                }
                .font(.system(size: 13.pt, weight: .semibold))
                .foregroundStyle(on ? Color.white : Color.secondary)
                .padding(.horizontal, 18.pt).padding(.vertical, 7.pt)
                .background(RoundedRectangle(cornerRadius: 8.pt).fill(on ? tint : Color.primary.opacity(0.08)))
                .contentShape(Rectangle())
                .fixedSize()
            }
            .buttonStyle(KitPressStyle())
            .disabled(!on)
        }
    }
}
