// Crop evaluation without the app or any paid call: renders exam PDF pages (or takes screenshots),
// "⌥-clicks" every question and sub-item with the app's real QuestionLocator, and saves each crop.
// Build: see run.sh.   Use:
//   cropeval pdf <file.pdf> <tag> <outDir> [pages 1-16] [zoom 1.4]
//   cropeval image <file.png> <tag> <outDir> <scale> x,y[:name] ...
//   cropeval contact <outDir>
import AppKit
import PDFKit

struct Result: Codable { var name: String; var expected: String; var label: String; var frame: [Double]; var window: [Double]; var figure: Bool; var text: String }

func write(_ data: Data?, to url: URL) {
    guard let data, let rep = NSBitmapImageRep(data: data), let png = rep.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: url)
}

let args = CommandLine.arguments
guard args.count >= 3 else { print("see header"); exit(1) }

func run(image: CGImage, window: CGRect, clicks: [(String, CGPoint)], tag: String, out: URL, results: inout [Result]) {
    for (expected, point) in clicks {
        let name = "\(tag)_\(expected.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "/", with: "-"))"
        guard let region = QuestionLocator.locate(in: image, window: window, at: point, known: nil, wantsFigure: false, accurate: true) else {
            results.append(Result(name: name, expected: expected, label: "NONE", frame: [], window: [], figure: false, text: "")); continue
        }
        write(region.picture, to: out.appendingPathComponent(name + ".png"))
        let f = region.frame
        results.append(Result(name: name, expected: expected, label: region.label ?? "-", frame: [f.minX, f.minY, f.width, f.height], window: [window.width, window.height], figure: region.hasFigure, text: region.text))
    }
}

func save(_ results: [Result], to out: URL, tag: String) {
    let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    try? enc.encode(results).write(to: out.appendingPathComponent("\(tag).json"))
}

switch args[1] {
case "pdf":
    let url = URL(fileURLWithPath: args[2]), tag = args[3], out = URL(fileURLWithPath: args[4])
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let doc = PDFDocument(url: url)!
    var pages = Array(0..<doc.pageCount)
    if args.count > 5 {
        let p = args[5].split(separator: "-").compactMap { Int($0) }
        pages = Array((p[0] - 1)...((p.count > 1 ? p[1] : p[0]) - 1))
    }
    let zoom = args.count > 6 ? Double(args[6])! : 1.4
    var results: [Result] = []
    let subLabel = try! NSRegularExpression(pattern: #"^\s*(?:[*★✱•▪■]\s*)?\d{1,2}\.(?:\d{1,2}\.?|\(AE\d{4}\))(?:\s|$)"#)
    for index in pages {
        let page = doc.page(at: index)!
        let box = page.bounds(for: .mediaBox)
        let window = CGRect(x: 0, y: 0, width: box.width * zoom, height: box.height * zoom)
        let scale = 2.0
        guard let ctx = CGContext(data: nil, width: Int(window.width * scale), height: Int(window.height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { continue }
        ctx.setFillColor(.white); ctx.fill(CGRect(x: 0, y: 0, width: window.width * scale, height: window.height * scale))
        ctx.scaleBy(x: zoom * scale, y: zoom * scale)
        page.draw(with: .mediaBox, to: ctx)
        let image = ctx.makeImage()!
        // Ground truth from the PDF's own text: label lines.
        let lines = (page.selection(for: box)?.selectionsByLine() ?? []).compactMap { sel -> QuestionBand.Line? in
            guard let t = sel.string?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            let b = sel.bounds(for: page)
            return QuestionBand.Line(text: t, rect: CGRect(x: b.minX * zoom, y: (box.height - b.maxY) * zoom, width: b.width * zoom, height: b.height * zoom))
        }
        var clicks: [(String, CGPoint)] = []
        // Scoring tables and answer keys are not questions.
        let pageText = lines.map(\.text).joined(separator: " ").uppercased()
        if pageText.contains("COTAÇÕES") || pageText.contains("CRITÉRIOS DE") || pageText.contains("COTACOES") { continue }
        let isSub: (QuestionBand.Line) -> Bool = { subLabel.firstMatch(in: $0.text, range: NSRange(location: 0, length: ($0.text as NSString).length)) != nil }
        let mainX = lines.filter { QuestionBand.label(of: $0.text) != nil }.map { QuestionBand.labelX($0) }.min() ?? 0
        let labelled = lines.enumerated().filter { isSub($0.element) || (QuestionBand.label(of: $0.element.text) != nil && QuestionBand.labelX($0.element) <= mainX + 30) }
        var used: [String: Int] = [:]
        for (n, item) in labelled.enumerated() {
            let l = item.element
            var label = QuestionBand.label(of: l.text) ?? l.text.split(separator: " ").first.map(String.init) ?? "?"
            if QuestionBand.label(of: l.text) == nil || label.count <= 2 { label = l.text.split(separator: " ").first.map(String.init) ?? label }
            var tag2 = "p\(index + 1)_\(label.trimmingCharacters(in: CharacterSet(charactersIn: ".)(★*")))"
            used[tag2, default: 0] += 1
            if used[tag2]! > 1 { tag2 += "x\(used[tag2]!)" }
            // Head: on the text just after the label. Body: the last line before the next label.
            clicks.append((tag2, CGPoint(x: min(l.rect.maxX - 4, l.rect.minX + 80), y: l.rect.midY)))
            let nextY = n + 1 < labelled.count ? labelled[n + 1].element.rect.minY : window.height
            let body = lines.filter { $0.rect.midY > l.rect.maxY && $0.rect.maxY < nextY && !QuestionBand.isFooter($0.text) }
            if let last = body.max(by: { $0.rect.maxY < $1.rect.maxY }) {
                clicks.append((tag2 + "_tail", CGPoint(x: last.rect.minX + min(40, last.rect.width / 2), y: last.rect.midY)))
            }
        }
        run(image: image, window: window, clicks: clicks, tag: "\(tag)", out: out, results: &results)
    }
    save(results, to: out, tag: tag)
case "image":
    let url = URL(fileURLWithPath: args[2]), tag = args[3], out = URL(fileURLWithPath: args[4])
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let src = CGImageSourceCreateWithURL(url as CFURL, nil)!
    let image = CGImageSourceCreateImageAtIndex(src, 0, nil)!
    let scale = Double(args[5])!
    let window = CGRect(x: 0, y: 0, width: Double(image.width) / scale, height: Double(image.height) / scale)
    let clicks: [(String, CGPoint)] = args[6...].map { a in
        let parts = a.split(separator: ":"); let xy = parts[0].split(separator: ",").map { Double($0)! }
        return (parts.count > 1 ? String(parts[1]) : "\(Int(xy[0]))x\(Int(xy[1]))", CGPoint(x: xy[0], y: xy[1]))
    }
    var results: [Result] = []
    run(image: image, window: window, clicks: clicks, tag: tag, out: out, results: &results)
    save(results, to: out, tag: tag)
case "contact":
    let out = URL(fileURLWithPath: args[2])
    // contact <dir> [prefix start count cols cellW cellH [outFile]]: a sheet of the crops starting with prefix.
    let prefix = args.count > 3 ? args[3] : ""
    let start = args.count > 4 ? Int(args[4])! : 0, count = args.count > 5 ? Int(args[5])! : 1000
    let all = ((try? FileManager.default.contentsOfDirectory(atPath: out.path)) ?? []).filter { $0.hasSuffix(".png") && !$0.hasPrefix("contact") && !$0.hasPrefix("sheet") && $0.hasPrefix(prefix) && ($0.contains("_tail") == (args.count > 10)) }.sorted()
    let files = Array(all.dropFirst(start).prefix(count))
    let cols = args.count > 6 ? Int(args[6])! : 5
    let cellW: CGFloat = args.count > 7 ? CGFloat(Int(args[7])!) : 360, cellH: CGFloat = args.count > 8 ? CGFloat(Int(args[8])!) : 300
    let rows = (files.count + cols - 1) / cols
    let sheet = NSImage(size: CGSize(width: CGFloat(cols) * cellW, height: CGFloat(rows) * cellH))
    sheet.lockFocus()
    NSColor.white.setFill(); NSRect(origin: .zero, size: sheet.size).fill()
    for (i, f) in files.enumerated() {
        guard let img = NSImage(contentsOf: out.appendingPathComponent(f)) else { continue }
        let x = CGFloat(i % cols) * cellW, y = sheet.size.height - CGFloat(i / cols + 1) * cellH
        let fit = min((cellW - 12) / img.size.width, (cellH - 30) / img.size.height, 1)
        let size = CGSize(width: img.size.width * fit, height: img.size.height * fit)
        img.draw(in: CGRect(x: x + 6, y: y + cellH - 24 - size.height, width: size.width, height: size.height))
        NSColor.lightGray.setStroke(); NSBezierPath(rect: CGRect(x: x + 3, y: y + 3, width: cellW - 6, height: cellH - 6)).stroke()
        (f as NSString).draw(at: CGPoint(x: x + 8, y: y + cellH - 20), withAttributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.black])
    }
    sheet.unlockFocus()
    let rep = NSBitmapImageRep(data: sheet.tiffRepresentation!)!
    try? rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(args.count > 9 ? args[9] : "contact.png"))
default: print("see header")
}
