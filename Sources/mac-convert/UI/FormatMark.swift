import ClaudeMacKit
import SwiftUI

/// How a format is drawn and what a person would want it for. Only words and
/// colours: which formats there are is the commands' to say, and one missing here is still shown.
enum Formats {
    static func tint(_ id: String) -> Color {
        switch id {
        case "csv", "tsv", "xlsx", "xls", "ods", "parquet": return Paint.green
        case "json", "jsonl", "ndjson", "yaml", "yml", "toml", "xml": return Paint.amber
        case "docx", "doc", "rtf", "odt": return Paint.blue
        case "pdf": return Paint.coral
        case "html", "htm": return Paint.violet
        case "epub": return Paint.rose
        case "png", "jpeg", "jpg", "webp", "heic", "avif", "tiff", "tif", "bmp", "svg", "ico": return Paint.violet
        case "gif", "mp4", "mov", "webm", "mkv", "m4v", "avi": return Paint.rose
        case "mp3", "m4a", "wav", "aac", "flac", "aiff", "ogg", "opus": return Paint.teal
        default: return Paint.slate
        }
    }
    static func symbol(_ id: String) -> String {
        switch id {
        case "csv", "tsv", "xlsx", "xls", "ods", "parquet": return "tablecells"
        case "json", "jsonl", "ndjson", "yaml", "yml", "toml", "xml": return "curlybraces"
        case "html", "htm": return "globe"
        case "epub": return "book"
        case "pdf": return "doc.richtext"
        case "png", "jpeg", "jpg", "webp", "heic", "avif", "tiff", "tif", "bmp", "svg", "ico": return "photo"
        case "gif", "mp4", "mov", "webm", "mkv", "m4v", "avi": return "film"
        case "mp3", "m4a", "wav", "aac", "flac", "aiff", "ogg", "opus": return "waveform"
        case "md", "markdown", "txt", "docx", "doc", "rtf", "odt": return "text.alignleft"
        default: return "doc"
        }
    }
    /// Two words at most, under its name.
    static func purpose(_ id: String) -> String? {
        ["csv": "Any app", "tsv": "With tabs", "xlsx": "Spreadsheet", "json": "For code", "md": "Plain text", "html": "Any browser", "pdf": "To print", "docx": "To edit",
         "epub": "For readers", "png": "Exact", "jpeg": "Small photo", "jpg": "Small photo", "tiff": "For print", "mkv": "Many tracks", "webp": "For the web", "heic": "Apple photo", "gif": "No sound", "mp4": "Any player", "mov": "Apple video",
         "webm": "For the web", "mp3": "Any player", "m4a": "Smaller", "wav": "Full quality", "txt": "Words only"][id]
    }
}

/// A file of a format: a page with its corner turned, the kind of thing in it, and its ending.
struct FormatMark: View {
    let id: String
    var tall: CGFloat = 40
    /// Nothing picked yet: the outline of a page.
    var empty = false

    var body: some View {
        let h = Paint.s(tall), w = h * 0.8, tint = empty ? Paint.ink3 : Formats.tint(id), named = tall >= 34 && !empty
        ZStack {
            Sheet().fill(Paint.raised)
            Sheet().fill(LinearGradient(colors: [tint.opacity(0.10), tint.opacity(0.20)], startPoint: .top, endPoint: .bottom)).opacity(empty ? 0 : 1)
            Sheet().stroke(tint.opacity(empty ? 0.8 : 0.55), lineWidth: 1)
            Fold().fill(tint.opacity(empty ? 0.4 : 0.45))
            VStack(spacing: h * 0.05) {
                if empty { Image(systemName: "questionmark").font(.system(size: h * 0.32, weight: .medium)).foregroundStyle(tint) }
                else {
                    Image(systemName: Formats.symbol(id)).font(.system(size: h * (named ? 0.30 : 0.40), weight: .semibold)).foregroundStyle(tint)
                        .frame(height: h * (named ? 0.34 : 0.5))
                }
                if named {
                    Text(short).font(.system(size: h * (short.count > 4 ? 0.17 : 0.205), weight: .bold, design: .rounded)).foregroundStyle(tint).lineLimit(1).fixedSize()
                }
            }
            .padding(.top, h * (named ? 0.14 : 0.1))
        }
        .frame(width: w, height: h)
        .accessibilityHidden(true)
    }
    private var short: String { id == "jpeg" ? "JPG" : id.uppercased() }

    /// The page with its top right corner cut.
    private struct Sheet: Shape {
        func path(in r: CGRect) -> Path {
            let c = r.width * 0.14, cut = r.width * 0.30
            var p = Path()
            p.move(to: CGPoint(x: r.minX + c, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - cut, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + cut))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
            p.addQuadCurve(to: CGPoint(x: r.maxX - c, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - c), control: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
            p.addQuadCurve(to: CGPoint(x: r.minX + c, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
            p.closeSubpath()
            return p
        }
    }
    /// The corner, turned over.
    private struct Fold: Shape {
        func path(in r: CGRect) -> Path {
            let cut = r.width * 0.30, c = r.width * 0.08
            var p = Path()
            p.move(to: CGPoint(x: r.maxX - cut, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + cut))
            p.addLine(to: CGPoint(x: r.maxX - cut + c, y: r.minY + cut))
            p.addQuadCurve(to: CGPoint(x: r.maxX - cut, y: r.minY + cut - c), control: CGPoint(x: r.maxX - cut, y: r.minY + cut))
            p.closeSubpath()
            return p
        }
    }
}
