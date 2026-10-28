//
//  VectorCheck.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit

/// Debug-only: for exam PDFs, "⌥-clicks" every question that has a figure on a picture of its page (the
/// way the Anywhere flow sees a PDF in Preview), places that picture on the PDF's own page, and
/// redraws each figure from the PDF's paths. One PNG per question, the original crop beside the redrawn
/// question on the panel's dark ground. No network and no model: the transcription is the Mac's own reading.
/// Launch with `-vectorCheck -vectorCase "<pdf>::<first>-<last>"` (repeatable); `-vectorOut <dir>` (default ~/llxfer).
@MainActor
enum VectorCheck {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-vectorCheck") }

    struct Row: Codable {
        var name: String
        var pdf: String
        var page: Int
        var label: String
        var figures: Int
        var vector: Int
        var raster: Int
        var kinds: [String]
        var placed: Bool
        var residual: Double
        var locateMs: Double
        var placeMs: Double
        var redrawMs: Double
        var note: String
    }

    static func run() {
        let arguments = ProcessInfo.processInfo.arguments
        var cases: [(URL, ClosedRange<Int>?)] = []
        for (index, argument) in arguments.enumerated() where argument == "-vectorCase" && index + 1 < arguments.count {
            let parts = arguments[index + 1].components(separatedBy: "::")
            var range: ClosedRange<Int>?
            if parts.count > 1 {
                let numbers = parts[1].split(separator: "-").compactMap { Int($0) }
                if let first = numbers.first { range = first...(numbers.count > 1 ? numbers[1] : first) }
            }
            cases.append((URL(fileURLWithPath: (parts[0] as NSString).expandingTildeInPath), range))
        }
        let out = arguments.firstIndex(of: "-vectorOut").flatMap { $0 + 1 < arguments.count ? URL(fileURLWithPath: arguments[$0 + 1]) : nil }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("llxfer")
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var rows: [Row] = []
        for (url, range) in cases {
            guard let document = PDFDocument(url: url) else { print("cannot open \(url.lastPathComponent)"); continue }
            let pages = range.map { max(1, $0.lowerBound)...min(document.pageCount, $0.upperBound) } ?? 1...document.pageCount
            for number in pages {
                rows += check(page: number, of: document, file: url, out: out)
            }
        }
        if let data = try? JSONEncoder().encode(rows) { try? data.write(to: URL(fileURLWithPath: "/tmp/vecfig-rows.json")) }
        for row in rows {
            print(String(format: "%@ p%d %@ figures=%d vector=%d raster=%d placed=%@ residual=%.2f locate=%.0fms place=%.0fms redraw=%.0fms %@",
                         row.pdf, row.page, row.label, row.figures, row.vector, row.raster, row.placed ? "y" : "n", row.residual,
                         row.locateMs, row.placeMs, row.redrawMs, row.kinds.joined(separator: ",") + " " + row.note))
        }
        DebugExit.finish("VectorCheck: \(rows.count) figure questions → \(out.path)")
    }

    private static func check(page number: Int, of document: PDFDocument, file: URL, out: URL) -> [Row] {
        guard let page = document.page(at: number - 1) else { return [] }
        let box = page.bounds(for: .mediaBox)
        // A window a little bigger than the page, as Preview shows it, offset on the screen.
        let zoom: CGFloat = 1.3, offset = CGPoint(x: 120, y: 60)
        let window = CGRect(x: offset.x, y: offset.y, width: box.width * zoom, height: box.height * zoom)
        let scale: CGFloat = 2
        guard let context = CGContext(
            data: nil, width: Int(window.width * scale), height: Int(window.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return [] }
        context.setFillColor(.white)
        context.fill(CGRect(origin: .zero, size: CGSize(width: window.width * scale, height: window.height * scale)))
        context.scaleBy(x: zoom * scale, y: zoom * scale)
        page.draw(with: .mediaBox, to: context)
        guard let image = context.makeImage() else { return [] }

        var rows: [Row] = []
        let stem = file.deletingPathExtension().lastPathComponent.replacingOccurrences(of: " ", with: "_").prefix(28)
        for question in QuestionDetector.questions(on: page) {
            let label = question.labelBounds
            let click = CGPoint(x: offset.x + (min(label.maxX + 30, label.minX + 90) - box.minX) * zoom, y: offset.y + (box.maxY - label.midY) * zoom)
            let start = Date()
            guard let region = QuestionLocator.locate(in: image, window: window, at: click, known: nil, wantsFigure: false, accurate: true),
                  region.hasFigure, region.displayFrame == nil, let data = region.picture else { continue }
            let locateMs = Date().timeIntervalSince(start) * 1000
            if ProcessInfo.processInfo.arguments.contains("-vectorBoxes") { print("BOXES \(question.label) frame=\(region.frame) boxes=\(region.figureBoxes)") }

            let placeStart = Date()
            let source = PDFFigureSource.resolve(region: region, in: document)
            let placeMs = Date().timeIntervalSince(placeStart) * 1000

            // The Mac's own reading as the transcription, a figure block per figure it found.
            var blocks = QuestionTranscription.fromPlainText(region.text).blocks
            let optionLetters = region.text.contains("(A)") || region.text.range(of: #"(?m)^\s*A\)"#, options: .regularExpression) != nil
            let ordered = region.figureBoxes.sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
            for (index, figure) in ordered.enumerated() {
                let caption = optionLetters && ordered.count >= 2 && ordered.count <= 5 ? String(UnicodeScalar(65 + UInt8(index))) : nil
                blocks.append(.init(type: "figure", text: nil, box: [figure.minX, figure.minY, figure.width, figure.height].map(Double.init), caption: caption))
            }
            let transcription = QuestionTranscription(blocks: blocks)
            let redrawStart = Date()
            let width = min(max(region.frame.width, 380), 720)
            guard let drawn = RenderedQuestion.make(
                transcription, picture: data, detected: region.figureBoxes, width: width, pictureWidth: region.frame.width,
                fontSize: 18, vector: source?.lookup
            ) else { continue }
            let redrawMs = Date().timeIntervalSince(redrawStart) * 1000

            var name = "vecfig-\(stem)-p\(number)-\(question.label.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "/", with: "-"))"
            if rows.contains(where: { $0.name == name }) { name += "-\(rows.count + 1)" }
            comparison(original: data, redrawn: drawn.image, to: out.appendingPathComponent(name + ".png"))
            rows.append(Row(
                name: name, pdf: file.lastPathComponent, page: number, label: question.label, figures: region.figureBoxes.count,
                vector: drawn.vectorFigureCount, raster: drawn.croppedFigureCount, kinds: drawn.figureKinds, placed: source != nil,
                residual: Double(source?.residual ?? -1), locateMs: locateMs, placeMs: placeMs, redrawMs: redrawMs,
                note: source == nil ? "lines not placed on the PDF (\(PDFFigureSource.diagnostic))" : ""
            ))
        }
        return rows
    }

    /// The original crop (left, on white as it is on the page) and the redrawn question (right, on the panel's ground).
    private static func comparison(original: Data, redrawn: NSImage, to url: URL) {
        guard let left = NSImage(data: original) else { return }
        let pad: CGFloat = 20, gap: CGFloat = 30, scale: CGFloat = 2
        let height = max(left.size.height, redrawn.size.height) + 2 * pad
        let size = CGSize(width: left.size.width + redrawn.size.width + gap + 2 * pad, height: height)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let graphics = NSGraphicsContext(bitmapImageRep: rep) else { return }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        graphics.cgContext.scaleBy(x: scale, y: scale)
        NSColor(white: 0.12, alpha: 1).setFill()
        CGRect(origin: .zero, size: size).fill()
        NSColor.white.setFill()
        CGRect(x: pad - 4, y: height - pad - left.size.height - 4, width: left.size.width + 8, height: left.size.height + 8).fill()
        left.draw(in: CGRect(x: pad, y: height - pad - left.size.height, width: left.size.width, height: left.size.height))
        redrawn.draw(in: CGRect(x: pad + left.size.width + gap, y: height - pad - redrawn.size.height, width: redrawn.size.width, height: redrawn.size.height))
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
