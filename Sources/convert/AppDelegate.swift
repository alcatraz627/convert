import AppKit
import ClaudeMacKit
import SwiftUI

/// The app: one window while there is something to convert, and nothing once it
/// is closed.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = Store()
    private var window: NSWindow?
    private var first: [URL]
    private var keys: Any?
    /// `CONVERT_UNSEEN=<seconds>`: the real app for a test, its window under the
    /// desktop picture, closed again after that long. It never comes to the front.
    static let unseen = ProcessInfo.processInfo.environment["CONVERT_UNSEEN"].flatMap(Double.init)

    init(files: [URL]) {
        first = files
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppMenu.install(appName: "Convert", settings: (self, #selector(openSettings)))
        LookStore.shared.look.apply()
        store.load()
        show()
        if !first.isEmpty { store.add(first); first = [] }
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

    /// Files dropped on the icon, "Open With", and `open -b dev.convert.mac`.
    func application(_ application: NSApplication, open urls: [URL]) {
        if window == nil { first += urls; return }
        WindowPlace.shared.id = "convert"
        store.add(urls)
        show()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    @objc private func openSettings() {
        WindowPlace.shared.openSettings()
        show()
    }

    private func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: Scaled { [store] in RootView(store: store, actions: .live) }))
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.title = "Convert"
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setContentSize(NSSize(width: 660, height: 660))
            // The screen the pointer is on, which is where the person is looking.
            let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
            if let area = screen?.visibleFrame { w.setFrameOrigin(NSPoint(x: area.midX - w.frame.width / 2, y: area.midY - w.frame.height / 2)) }
            if Self.unseen == nil { w.setFrameAutosaveName("main") }
            DockPresence.decorate(w)
            window = w
        }
        if Self.unseen != nil, let window {
            KitRehearsal.hide(window)
            print("window \(window.windowNumber)")
            print("dock: \(DockPresence.showsInSwitcher)")
            return
        }
        DockPresence.windowOpened()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        !store.running || confirmStop()
    }

    private func confirmStop() -> Bool {
        let ask = NSAlert()
        ask.messageText = "Stop converting?"
        ask.informativeText = "The file being made is removed. Finished files stay."
        ask.addButton(withTitle: "Stop")
        ask.addButton(withTitle: "Keep Converting")
        guard ask.runModal() == .alertFirstButtonReturn else { return false }
        store.stop()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if store.running, window?.isVisible == true, !confirmStop() { return .terminateCancel }
        // Wait for the command to take its half-made file away.
        store.stop()
        guard store.running else { return .terminateNow }
        let until = Date().addingTimeInterval(8)
        func wait() {
            if store.running, Date() < until { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { wait() } }
            else { NSApp.reply(toApplicationShouldTerminate: true) }
        }
        DispatchQueue.main.async { wait() }
        return .terminateLater
    }
}
