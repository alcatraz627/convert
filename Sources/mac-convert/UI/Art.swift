import AppKit
import ClaudeMacKit
import SwiftUI

/// The app's icon, drawn: a table sheet becoming a picture sheet.
@MainActor
enum IconArt {
    static func image(_ side: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            draw(side)
            return true
        }
    }

    private static func draw(_ side: CGFloat) {
        let u = side / 1024
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect { NSRect(x: x * u, y: y * u, width: w * u, height: h * u) }
        func round(_ r: NSRect, _ radius: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: radius * u, yRadius: radius * u) }
        let teal = NSColor(Theme.teal), indigo = NSColor(Theme.indigo)

        let tile = round(rect(100, 100, 824, 824), 190)
        NSGradient(colors: [teal, indigo])?.draw(in: tile, angle: -55)

        func sheet(_ r: NSRect, _ inside: () -> Void) {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
            shadow.shadowBlurRadius = 34 * u
            shadow.shadowOffset = NSSize(width: 0, height: -14 * u)
            shadow.set()
            NSColor.white.setFill()
            round(r, 46).fill()
            NSGraphicsContext.restoreGraphicsState()
            inside()
        }
        // Behind, a table.
        sheet(rect(208, 372, 366, 440)) {
            teal.withAlphaComponent(0.85).setFill()
            round(rect(248, 718, 286, 52), 16).fill()
            teal.withAlphaComponent(0.28).setFill()
            for row in 0..<4 { for column in 0..<3 { round(rect(248 + CGFloat(column) * 101, 646 - CGFloat(row) * 68, 84, 44), 12).fill() } }
        }
        // In front, a picture.
        sheet(rect(450, 212, 366, 440)) {
            indigo.withAlphaComponent(0.25).setFill()
            round(rect(488, 326, 290, 288), 26).fill()
            NSColor(Theme.yellow).setFill()
            NSBezierPath(ovalIn: rect(668, 506, 72, 72)).fill()
            indigo.setFill()
            let hill = NSBezierPath()
            hill.move(to: NSPoint(x: 488 * u, y: 340 * u))
            hill.line(to: NSPoint(x: 590 * u, y: 488 * u))
            hill.line(to: NSPoint(x: 652 * u, y: 408 * u))
            hill.line(to: NSPoint(x: 694 * u, y: 450 * u))
            hill.line(to: NSPoint(x: 778 * u, y: 340 * u))
            hill.close()
            hill.fill()
            indigo.withAlphaComponent(0.3).setFill()
            round(rect(488, 260, 190, 30), 15).fill()
        }
        // From one to the other.
        NSColor.white.setStroke()
        let arc = NSBezierPath()
        arc.appendArc(withCenter: NSPoint(x: 560 * u, y: 600 * u), radius: 196 * u, startAngle: 100, endAngle: 24, clockwise: true)
        arc.lineWidth = 40 * u
        arc.lineCapStyle = .round
        arc.stroke()
        NSColor.white.setFill()
        let head = NSBezierPath()
        head.move(to: NSPoint(x: 782 * u, y: 628 * u))
        head.line(to: NSPoint(x: 684 * u, y: 690 * u))
        head.line(to: NSPoint(x: 800 * u, y: 730 * u))
        head.close()
        head.fill()
    }

    static func writeIconset(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for side in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = side * scale
                guard let bits = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                  bytesPerRow: 0, bitsPerPixel: 0) else { throw CocoaError(.fileWriteUnknown) }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bits)
                draw(CGFloat(pixels))
                NSGraphicsContext.restoreGraphicsState()
                guard let png = bits.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
                try png.write(to: folder.appendingPathComponent("icon_\(side)x\(side)\(scale == 2 ? "@2x" : "").png"))
            }
        }
    }
}

/// The picture behind the app's name: sheets drifting into a press at the
/// middle. They go in as lines of text and come out as grids, rounder and of the
/// other colour. They run while a file is being made, and step round the pointer.
struct PressBanner: NSViewRepresentable {
    let busy: Bool
    func makeNSView(context: Context) -> PressView { PressView() }
    func updateNSView(_ v: PressView, context: Context) { v.show(busy: busy) }
}

final class PressView: SettingsKit.BannerView {
    /// The outer layer gives way to the pointer, the inner one travels.
    private let sheets = (0..<9).map { _ in (holder: CALayer(), sheet: CALayer(), lines: CAShapeLayer(), grid: CAShapeLayer()) }
    private let seam = CAGradientLayer()
    private var busy = false

    override init() {
        super.init()
        stage.addSublayer(seam)
        for s in sheets {
            stage.addSublayer(s.holder)
            s.holder.addSublayer(s.sheet)
            s.sheet.addSublayer(s.lines)
            s.sheet.addSublayer(s.grid)
        }
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(busy b: Bool) {
        guard b != busy else { return }
        busy = b
        refresh(restart: true)
    }

    private var side: CGFloat { bounds.height * 0.30 }
    /// Three lanes, each sheet in its own place along the way.
    private func start(_ i: Int) -> (y: CGFloat, along: CGFloat) {
        let lane = CGFloat(i % 3)
        return (bounds.height * (0.20 + 0.30 * lane), (CGFloat(i) + 0.5) / CGFloat(sheets.count))
    }

    override func place() {
        let from = NSColor(Theme.teal), to = NSColor(Theme.indigo), w = bounds.width, h = bounds.height
        seam.frame = CGRect(x: w * 0.5 - 1, y: 0, width: 2, height: h)
        seam.colors = [to.withAlphaComponent(0).cgColor, from.withAlphaComponent(0.45).cgColor, to.withAlphaComponent(0).cgColor]
        for (i, s) in sheets.enumerated() {
            let p = start(i), x = p.along * w, past = x > w * 0.5
            s.holder.frame = bounds
            s.sheet.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            s.sheet.position = CGPoint(x: x, y: p.y)
            s.sheet.cornerRadius = past ? side * 0.36 : side * 0.16
            s.sheet.backgroundColor = (past ? to : from).withAlphaComponent(0.26).cgColor
            let lines = CGMutablePath(), grid = CGMutablePath()
            for n in 0..<3 {
                lines.move(to: CGPoint(x: side * 0.24, y: side * (0.32 + 0.18 * CGFloat(n))))
                lines.addLine(to: CGPoint(x: side * (n == 0 ? 0.56 : 0.76), y: side * (0.32 + 0.18 * CGFloat(n))))
            }
            for a in 0..<2 { for b in 0..<2 { grid.addRect(CGRect(x: side * (0.27 + 0.26 * CGFloat(a)), y: side * (0.27 + 0.26 * CGFloat(b)), width: side * 0.19, height: side * 0.19)) } }
            s.lines.path = lines
            s.lines.strokeColor = from.withAlphaComponent(0.6).cgColor
            s.lines.lineWidth = max(1, side * 0.07)
            s.lines.opacity = past ? 0 : 1
            s.grid.path = grid
            s.grid.fillColor = to.withAlphaComponent(0.55).cgColor
            s.grid.opacity = past ? 1 : 0
        }
    }

    override func move() {
        let w = bounds.width, pace = busy ? 3.5 : 18.0
        let turn: [NSNumber] = [0, 0.48, 0.52, 1]
        for (i, s) in sheets.enumerated() {
            let p = start(i)
            func along(_ path: String, _ values: [Any], _ times: [NSNumber]? = nil) -> CAKeyframeAnimation {
                let a = CAKeyframeAnimation(keyPath: path)
                (a.values, a.keyTimes) = (values, times)
                return a
            }
            var from = CGColor(gray: 0, alpha: 0), to = from
            effectiveAppearance.performAsCurrentDrawingAppearance {
                from = NSColor(Theme.teal).withAlphaComponent(0.26).cgColor
                to = NSColor(Theme.indigo).withAlphaComponent(0.26).cgColor
            }
            func run(_ layer: CALayer, _ parts: [CAAnimation]) {
                let all = CAAnimationGroup()
                (all.animations, all.duration, all.timeOffset) = (parts, pace, pace * Double(p.along))
                (all.repeatCount, all.isRemovedOnCompletion) = (.infinity, false)
                layer.add(all, forKey: "drift")
            }
            run(s.sheet, [along("position.x", [-side, w + side]),
                          along("cornerRadius", [side * 0.16, side * 0.16, side * 0.36, side * 0.36], turn),
                          along("backgroundColor", [from, from, to, to], turn)])
            run(s.lines, [along("opacity", [1, 1, 0, 0], turn)])
            run(s.grid, [along("opacity", [0, 0, 1, 1], turn)])
        }
    }

    override func pointer(at point: CGPoint?) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.35)
        for s in sheets {
            var away = CGPoint.zero
            if let point {
                let now = s.sheet.presentation()?.position ?? s.sheet.position
                let dx = now.x - point.x, dy = now.y - point.y, far = max(hypot(dx, dy), 1), reach = bounds.height * 0.9
                if far < reach { let push = (reach - far) * 0.4; away = CGPoint(x: dx / far * push, y: dy / far * push) }
            }
            s.holder.transform = CATransform3DMakeTranslation(away.x, away.y, 0)
        }
        CATransaction.commit()
    }
}
