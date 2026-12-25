// swift-tools-version: 5.9
import PackageDescription

// mac-convert: a window that turns a file into the kind you need, by asking
// zconvert, zdoconvert and zmedia. SPM builds a bare executable and build.sh
// wraps it into mac-convert.app. No XCTest target, which would need full Xcode:
// `mac-convert --self-test` runs the checks and exits 0 or 1.
let package = Package(
    name: "mac-convert",
    platforms: [.macOS(.v14)],
    targets: [
        // A copy of claude-mac-kit, refreshed by its scripts/kit-sync.sh. Do not edit it here.
        .target(name: "ClaudeMacKit", path: "Vendor/ClaudeMacKit", exclude: ["VENDORED.md"]),
        .executableTarget(name: "mac-convert", dependencies: ["ClaudeMacKit"], path: "Sources/mac-convert"),
    ]
)
