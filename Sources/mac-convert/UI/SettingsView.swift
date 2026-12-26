import ClaudeMacKit
import SwiftUI

/// Whether Settings is over the window, and on which page.
@MainActor
final class WindowPlace: ObservableObject {
    static let shared = WindowPlace()
    @Published var showing = false
    @Published var id = "general"
}

/// Settings, in the window's own place: the family's sidebar and banner, and a page for each part.
struct SettingsRoom: View {
    @ObservedObject var store: Store
    let actions: Actions
    @ObservedObject private var place = WindowPlace.shared
    @ObservedObject private var looks = LookStore.shared
    @AppStorage(DockPresence.switcherKey) private var inSwitcher = Dock.onByDefault

    static let pages: [SettingsKit.Page] = [
        .init("general", "General", "gearshape.fill", .gray),
        .init("commands", "Commands", "terminal.fill", Paint.solid(Paint.teal)),
        .init("keys", "Keys", "keyboard.fill", .indigo),
        .init("about", "About", "info.circle.fill", .blue),
    ]
    static let search = SettingsKit.Search([
        .init("dock", "Show in Dock and app switcher", page: "general", words: "cmd tab icon"),
        .init("recent", "Recent", page: "general", words: "history forget clear jobs"),
        .init("commands", "Commands", page: "commands", words: "zconvert zdoconvert zmedia version path"),
        .init("keys", "Keys", page: "keys", words: "shortcut keyboard"),
    ], pages: pages)

    static let facts = SettingsKit.Facts(
        name: "mac-convert", line: "A file in, the kind you need out",
        version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev",
        repo: URL(string: "https://github.com/alcatraz627/mac-convert")!,
        places: [.init("App", "app", Bundle.main.bundlePath),
                 .init("Commands", "terminal", "~/Code/Claude/its-my-config/shell/zcmd/tools"),
                 .init("Settings", "gearshape", "~/Library/Preferences/dev.mac-convert.window.plist")])

    var body: some View {
        SettingsKit.Shell(Self.facts, pages: Self.pages, chosen: $place.id, look: $looks.look, size: $looks.size, search: Self.search,
                          icon: { icon }, back: { PressBanner(busy: store.working) }) { id in
            switch id {
            case "about": SettingsKit.About(Self.facts, icon: { icon }, back: { PressBanner(busy: store.working) }, checker: { EmptyView() })
            case "commands": sheet { commands }
            case "keys": sheet { keys }
            default: sheet { general }
            }
        }
        .overlay(alignment: .topTrailing) {
            Button { place.showing = false } label: { Text("Done") }.buttonStyle(KitButton(.soft)).help("Esc").padding(.top, 13.pt).padding(.trailing, 16.pt)
        }
        .background(Paint.ground)
    }
    private var icon: some View { Image(nsImage: IconArt.image(256)).resizable().accessibilityHidden(true) }

    private func sheet<C: View>(@ViewBuilder _ inside: () -> C) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20.pt) { inside() }
                .padding(.horizontal, 20.pt).padding(.top, 14.pt).padding(.bottom, 24.pt)
                .frame(maxWidth: 680.pt, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    // MARK: General

    @ViewBuilder private var general: some View {
        KitSettings("The window") {
            KitSetting("Show in Dock and app switcher") {
                Toggle("Show in Dock and app switcher", isOn: Binding(get: { inSwitcher }, set: { inSwitcher = $0; DockPresence.apply() }))
                    .toggleStyle(.switch).labelsHidden().controlSize(.small)
            }
            .setting("dock")
        }
        VStack(alignment: .leading, spacing: 7.pt) {
            HStack {
                KitHead("Recent").padding(.leading, 2.pt)
                Spacer()
                Button { store.forgetAll() } label: { Text("Forget all") }.buttonStyle(KitButton(over: Paint.bad, small: true)).disabled(store.recent.isEmpty)
            }
            if store.recent.isEmpty {
                KitEmpty("clock", "Nothing converted yet").frame(maxWidth: .infinity).modifier(KitCard())
            } else {
                KitSettings {
                    ForEach(store.recent) { past in
                        HStack(spacing: 11.pt) {
                            FormatMark(id: Family.allCases.lazy.compactMap { past.choices[$0]?.to }.first ?? "", tall: 26)
                            VStack(alignment: .leading, spacing: 1.5.pt) {
                                Text(past.title).font(Paint.font(13, .medium)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle)
                                Text("\(Sizes.day(past.at)), \(past.place.said)").font(Paint.font(12)).foregroundStyle(Paint.ink3).lineLimit(1)
                            }
                            Spacer(minLength: 6.pt)
                            KitIconButton("xmark", "Forget this", over: Paint.bad) { store.forget(past) }
                        }
                        .padding(.leading, 13.pt).padding(.trailing, 8.pt).frame(height: 46.pt)
                    }
                }
            }
        }
        .setting("recent")
    }

    // MARK: Commands

    /// Where each command is, and what it says it can make.
    @ViewBuilder private var commands: some View {
        ForEach(Tools.names, id: \.self) { name in
            let c = store.catalog.capabilities(name), path = Tools.path(name)
            VStack(alignment: .leading, spacing: 12.pt) {
                HStack(spacing: 12.pt) {
                    KitTile("terminal", c != nil ? Paint.green : store.loaded ? Paint.bad : Paint.slate, side: 38)
                    VStack(alignment: .leading, spacing: 2.pt) {
                        Text(c.map { "\(name) \($0.version)" } ?? name).font(Paint.font(14.5, .semibold)).foregroundStyle(Paint.ink)
                        Text(path.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "Not installed").font(Paint.font(12)).foregroundStyle(path == nil ? Paint.bad : Paint.ink3).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    }
                    Spacer(minLength: 8.pt)
                    if let c { Text("\(c.pairs.filter(\.available).count) of \(c.pairs.count) conversions").font(Paint.font(12.5)).foregroundStyle(Paint.ink2).monospacedDigit() }
                    else { Text(store.problems[name] ?? "Reading").font(Paint.font(12.5)).foregroundStyle(store.loaded ? Paint.bad : Paint.ink2) }
                }
                if let c {
                    let made = c.pairs.filter(\.available).map(\.to).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                    HStack(spacing: 7.pt) { ForEach(made.prefix(12), id: \.self) { FormatMark(id: $0, tall: 36).help(Names.format($0)) } }
                }
                KitCommandBox("\(name) --help", copy: actions.copy)
            }
            .padding(14.pt).modifier(KitCard())
        }
        .setting("commands")
    }

    // MARK: Keys

    @ViewBuilder private var keys: some View {
        KitSettings {
            ForEach(Keys.table, id: \.keys) { k in
                HStack {
                    Text(k.does).font(Paint.font(13)).foregroundStyle(Paint.ink)
                    Spacer(minLength: 8.pt)
                    HStack(spacing: 5.pt) {
                        let parts = k.keys.components(separatedBy: " to "), many = k.keys.components(separatedBy: ", ")
                        if parts.count == 2 { KitKey(parts[0]); Text("to").font(Paint.font(12)).foregroundStyle(Paint.ink3); KitKey(parts[1]) }
                        else { ForEach(k.keys.hasSuffix(",") ? [k.keys] : many, id: \.self) { KitKey($0) } }
                    }
                }
                .padding(.horizontal, 14.pt).frame(height: 38.pt)
            }
        }
        .setting("keys")
    }
}
