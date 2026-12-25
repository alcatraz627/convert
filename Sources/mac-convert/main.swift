import AppKit
import ClaudeMacKit
import Foundation

// mac-convert's entry point. With files or nothing it shows the window; the flags
// in Flags.swift are the ways in without one.

let arguments = Array(CommandLine.arguments.dropFirst())

switch Flags.read(arguments) {
case .help:
    print(Flags.usage)
    exit(0)
case .wrong(let what):
    FileHandle.standardError.write(Data("mac-convert: \(what)\n\n\(Flags.usage)\n".utf8))
    exit(64)
case .dump: exit(Headless.dump())
case .targets(let files): exit(Headless.targets(files))
case .convert(let to, let files): exit(Headless.convert(files, to: to))
case .selfTest: exit(MainActor.assumeIsolated { SelfTest.run() } ? 0 : 1)
case .renderIcon(let dir):
    do {
        try MainActor.assumeIsolated { try IconArt.writeIconset(to: URL(fileURLWithPath: dir)) }
        exit(0)
    } catch {
        print("render-icon failed: \(error)")
        exit(1)
    }
case .rehearse(let dir, let steps): exit(MainActor.assumeIsolated { Rehearsal.run(into: dir, steps: steps) })
case .app(let files):
    let support = URL.applicationSupportDirectory.appendingPathComponent("mac-convert")
    if !MainActor.assumeIsolated({ SingleInstance.claim(in: support) }) {
        // The running copy is shown; files named here go to it the way Finder sends them.
        if !files.isEmpty {
            let open = Process()
            open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            open.arguments = ["-b", Bundle.main.bundleIdentifier ?? "dev.mac-convert.window"] + Headless.urls(files).map(\.path)
            try? open.run()
            open.waitUntilExit()
        }
        exit(0)
    }
    Dock.register()
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let delegate = AppDelegate(files: Headless.urls(files))
        app.delegate = delegate
        app.setActivationPolicy(AppDelegate.unseen == nil ? .accessory : .prohibited)
        setvbuf(stdout, nil, _IOLBF, 0)
        withExtendedLifetime(delegate) { app.run() }
    }
}
