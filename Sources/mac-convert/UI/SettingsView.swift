import ClaudeMacKit
import SwiftUI

/// Which page the Settings window is on.
@MainActor
final class WindowPlace: ObservableObject {
    static let shared = WindowPlace()
    @Published var id = "general"
    func openSettings() {
        if !SettingsView.settings.contains(where: { $0.id == id }) { id = SettingsKit.settingsPage(in: SettingsView.settings) }
    }
}

/// The Settings window: the banner, then General, Commands, Keys and About.
struct SettingsView: View {
    @ObservedObject var store: Store
    let actions: Actions
    @ObservedObject private var place = WindowPlace.shared
    @ObservedObject private var looks = LookStore.shared

    static let tabs: [SettingsKit.Page] = [
        .init("about", "About", "info.circle", Theme.indigo),
    ]
    static let settings: [SettingsKit.Page] = [
        .init("general", "General", "gearshape.fill", .gray),
        .init("commands", "Commands", "terminal.fill", Theme.teal),
        .init("keys", "Keys", "keyboard.fill", Theme.indigo),
    ]
    static let search = SettingsKit.Search([
        .init("dock", "Show in Dock and app switcher", page: "general", words: "cmd tab icon"),
        .init("theme", "Theme", page: "general", words: "dark light appearance"),
        .init("size", "Text size", page: "general", words: "larger smaller zoom"),
        .init("recent", "Recent", page: "general", words: "history forget clear jobs"),
        .init("commands", "Commands", page: "commands", words: "zconvert zdoconvert zmedia version path"),
        .init("keys", "Keys", page: "keys", words: "shortcut keyboard"),
    ], pages: settings, kept: "settings.search")

    static let facts = SettingsKit.Facts(
        name: "mac-convert", line: "A file in, the kind you need out",
        version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev",
        repo: URL(string: "https://github.com/alcatraz627/mac-convert")!,
        places: [.init("App", "app", Bundle.main.bundlePath),
                 .init("Commands", "terminal", "~/Code/Claude/its-my-config/shell/zcmd/tools"),
                 .init("Settings", "gearshape", "~/Library/Preferences/dev.mac-convert.window.plist")])

    var body: some View {
        VStack(spacing: 0) {
            SettingsKit.TopBar(Self.facts, state: store.stateLine, tone: tone, tabs: Self.tabs, settings: Self.settings,
                               place: $place.id, look: $looks.look, size: $looks.size, search: Self.search,
                               icon: { Image(nsImage: IconArt.image(128)).resizable().accessibilityHidden(true) },
                               back: { PressBanner(busy: store.working) })
            content.id(place.id).transition(.opacity).finds(Self.search)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .animation(KitMotion.fast, value: place.id)
        .ignoresSafeArea(.container, edges: .top)
        .background(VisualEffect(material: .underWindowBackground).ignoresSafeArea())
        .frame(minWidth: 580.pt, idealWidth: 660.pt, minHeight: 500.pt, idealHeight: 560.pt)
    }

    private var tone: Color? {
        if store.loaded, store.catalog.isEmpty { return Theme.red }
        if store.working { return Theme.teal }
        return store.finished ? Theme.green : nil
    }

    @ViewBuilder private var content: some View {
        switch place.id {
        case "commands": page { CommandsPage(store: store, actions: actions) }
        case "keys": page { KeysPage() }
        case "about":
            SettingsKit.About(Self.facts, icon: { Image(nsImage: IconArt.image(256)).resizable() }, back: { Color.clear }, checker: { EmptyView() })
        default: page { GeneralPage(looks: looks, store: store) }
        }
    }

    private func page<C: View>(@ViewBuilder _ inside: () -> C) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12.pt) { inside() }
                .padding(.horizontal, 20.pt).padding(.vertical, 12.pt)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

struct GeneralPage: View {
    @ObservedObject var looks: LookStore
    @ObservedObject var store: Store
    @AppStorage(DockPresence.switcherKey) private var inSwitcher = Dock.onByDefault

    var body: some View {
        VStack(alignment: .leading, spacing: 12.pt) {
            row("Theme") { SettingsKit.LookPicker($looks.look) }.setting("theme")
            row("Text size") { SettingsKit.SizePicker($looks.size) }.setting("size")
            row("Show in Dock and app switcher") {
                Toggle("Show in Dock and app switcher", isOn: Binding(get: { inSwitcher }, set: { inSwitcher = $0; DockPresence.apply() }))
                    .toggleStyle(.switch).labelsHidden().controlSize(.small)
            }
            .setting("dock")
            row("Recent") {
                Text(store.recent.isEmpty ? "None" : store.recent.count == 1 ? "1 job" : "\(store.recent.count) jobs").font(.system(size: 12.pt)).foregroundStyle(.secondary).monospacedDigit()
                Button { store.forgetAll() } label: { Text("Forget all") }.buttonStyle(FlatButton()).disabled(store.recent.isEmpty)
            }
            .setting("recent")
        }
        .padding(14.pt)
        .modifier(SettingsKit.Surface())
    }

    private func row<C: View>(_ title: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack {
            Text(title).font(.system(size: 13.pt))
            Spacer()
            control()
        }
    }
}

/// Where each command is, and what it says it can do.
struct CommandsPage: View {
    @ObservedObject var store: Store
    let actions: Actions

    var body: some View {
        ForEach(Tools.names, id: \.self) { name in
            let c = store.catalog.capabilities(name), path = Tools.path(name)
            HStack(alignment: .firstTextBaseline, spacing: 10.pt) {
                Circle().fill(c != nil ? Theme.green : store.loaded ? Theme.red : Color.secondary).frame(width: 7.pt, height: 7.pt)
                VStack(alignment: .leading, spacing: 2.pt) {
                    Text(name).font(.system(size: 13.pt, weight: .semibold, design: .monospaced))
                    Text(path.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "Not installed").font(.system(size: 11.pt)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 8.pt)
                if let c {
                    Text("\(c.version)  \u{00B7}  \(c.pairs.count) conversions").font(.system(size: 11.pt)).foregroundStyle(.secondary).monospacedDigit()
                } else {
                    Text(store.problems[name] ?? "Reading").font(.system(size: 11.pt)).foregroundStyle(store.loaded ? Theme.red : .secondary)
                }
                IconButton(symbol: "doc.on.doc", label: "Copy \(name) --help") { actions.copy("\(name) --help") }
            }
            .padding(12.pt)
            .modifier(SettingsKit.Surface())
        }
        .setting("commands")
    }
}

struct KeysPage: View {
    var body: some View {
        VStack(spacing: 7.pt) {
            ForEach(Keys.table, id: \.keys) { k in
                HStack {
                    Text(k.does).font(.system(size: 12.5.pt))
                    Spacer()
                    Text(k.keys).font(.system(size: 11.5.pt, weight: .medium, design: .rounded))
                        .padding(.horizontal, 7.pt).padding(.vertical, 2.pt)
                        .background(RoundedRectangle(cornerRadius: 5.pt).fill(Color.primary.opacity(0.08)))
                }
            }
        }
        .padding(14.pt)
        .modifier(SettingsKit.Surface())
        .setting("keys")
    }
}
