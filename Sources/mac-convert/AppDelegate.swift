import AppKit
import ClaudeMacKit
import SwiftUI

/// The app: one window while there is something to convert, and nothing once it
/// is closed.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = Store()
    private var window: NSWindow?
    private var settings: NSWindow?
    private var first: [URL]
    private var keys: Any?
    /// `MAC_CONVERT_UNSEEN=<seconds>`: the real app for a test, its window under the
    /// desktop picture, closed again after that long. It never comes to the front.
    static let unseen = ProcessInfo.processInfo.environment["MAC_CONVERT_UNSEEN"].flatMap(Double.init)

    init(files: [URL]) {
        first = files
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppMenu.install(appName: "mac-convert", settings: (self, #selector(openSettings)))
        LookStore.shared.look.apply()
        if !first.isEmpty { store.add(first); first = [] }
        store.load()
        show()
        SingleInstance.whenAsked { [weak self] in self?.show() }
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window else { return event }
            return Keys.handle(event, store: self.store, actions: .live) ? nil : event
        }
        if let wait = Self.unseen {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                guard let self else { return }
                print("files: \(self.store.items.map(\.name).joined(separator: ", "))")
                print("state: \(self.store.stateLine)")
                print("closing")
                // Started by Finder's line a prohibited app counts as hidden, and a hidden window
                // ignores its close button. This shows nothing: the window stays under the desktop.
                NSApp.unhideWithoutActivation()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.window?.performClose(nil) }
            }
        }
    }

    /// Files dropped on the icon, "Open With", and `open -b dev.mac-convert.window`.
    func application(_ application: NSApplication, open urls: [URL]) {
        if window == nil { first += urls; return }
        store.add(urls)
        show()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    /// The Settings window, over the main one.
    @objc func openSettings() {
        WindowPlace.shared.openSettings()
        if settings == nil { settings = make(Scaled { [store] in SettingsView(store: store, actions: .live) }, "mac-convert Settings", NSSize(width: 660, height: 560), kept: "settings") }
        guard Self.unseen == nil else { return }
        settings?.makeKeyAndOrderFront(nil)
    }

    private func make<V: View>(_ view: V, _ title: String, _ size: NSSize, kept: String) -> NSWindow {
        let w = NSWindow(contentViewController: NSHostingController(rootView: view))
        w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.title = title
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.setContentSize(size)
        // The screen the pointer is on, which is where the person is looking.
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let area = screen?.visibleFrame { w.setFrameOrigin(NSPoint(x: area.midX - w.frame.width / 2, y: area.midY - w.frame.height / 2)) }
        if Self.unseen == nil { w.setFrameAutosaveName(kept) }
        DockPresence.decorate(w)
        return w
    }

    static let size = NSSize(width: 1060, height: 760), least = NSSize(width: 860, height: 560)

    private func show() {
        if window == nil {
            window = make(Scaled { [store] in MainView(store: store, actions: .live) }, "mac-convert", Self.size, kept: "file")
            window?.contentMinSize = Self.least
        }
        if Self.unseen != nil {
            if let window {
                KitRehearsal.hide(window)
                print("window \(window.windowNumber)")
                print("dock: \(DockPresence.showsInSwitcher)")
            }
            return
        }
        DockPresence.windowOpened()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { sender !== window || !store.saving || confirmStop() }
    func windowWillClose(_ notification: Notification) {
        // Settings alone is no reason to stay.
        if notification.object as? NSWindow === window { settings?.close() }
    }

    private func confirmStop() -> Bool {
        let ask = NSAlert()
        ask.messageText = "Stop saving?"
        ask.informativeText = "\(store.progress.done) of \(store.progress.of) are saved, and stay."
        ask.addButton(withTitle: "Stop")
        ask.addButton(withTitle: "Keep Saving")
        guard ask.runModal() == .alertFirstButtonReturn else { return false }
        store.stop()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if store.saving, window?.isVisible == true, !confirmStop() { return .terminateCancel }
        // Wait for the commands to take their half-made files away.
        store.stop()
        guard !store.still || store.saving else { store.tidy(); return .terminateNow }
        let until = Date().addingTimeInterval(12)
        func wait() {
            if !store.still || store.saving, Date() < until { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { wait() } }
            else { store.tidy(); NSApp.reply(toApplicationShouldTerminate: true) }
        }
        DispatchQueue.main.async { wait() }
        return .terminateLater
    }
}
