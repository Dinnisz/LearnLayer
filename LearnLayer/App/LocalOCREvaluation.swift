//
//  LocalOCREvaluation.swift
//  LearnLayer
//

import AppKit

/// Typesets transcriptions the way the question panel draws them, for a look at what a local
/// reading (Tools/LocalOCR) would show. Free: no model is called. Launch with `-evalLocalOCR`:
///   -blocksJSON <file>   {"<crop name>": {"blocks": [...]}} as written by Tools/LocalOCR
///   -cropsDir <folder>   the crops, "<crop name>.png" or ".jpg"
///   -outDir <folder>     "<crop name>-typeset.png" goes here
enum LocalOCREvaluation {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-evalLocalOCR") }

    private static func argument(_ name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    @MainActor
    static func run() {
        guard let blocksPath = argument("-blocksJSON"), let cropsPath = argument("-cropsDir"), let outPath = argument("-outDir"),
              let data = try? Data(contentsOf: URL(fileURLWithPath: blocksPath)),
              let all = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]]
        else {
            print("-evalLocalOCR: pass -blocksJSON <file> -cropsDir <folder> -outDir <folder>")
            NSApp.terminate(nil)
            return
        }
        let out = URL(fileURLWithPath: outPath, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for (name, entry) in all.sorted(by: { $0.key < $1.key }) {
            guard let raw = entry["blocks"], let blocksData = try? JSONSerialization.data(withJSONObject: raw),
                  let blocks = try? JSONDecoder().decode([QuestionTranscription.Block].self, from: blocksData),
                  let cropURL = ["png", "jpg"].map({ URL(fileURLWithPath: cropsPath).appendingPathComponent("\(name).\($0)") }).first(where: { FileManager.default.fileExists(atPath: $0.path) }),
                  let picture = try? Data(contentsOf: cropURL), let rep = NSBitmapImageRep(data: picture)
            else { print("\(name): skipped"); continue }
            let pictureWidth = CGFloat(rep.pixelsWide) / 2
            guard let typeset = RenderedQuestion.make(
                QuestionTranscription(blocks: blocks), picture: picture, detected: [], width: min(max(pictureWidth, 380), 720),
                pictureWidth: pictureWidth, fontSize: 18
            ) else { print("\(name): renderer returned nil"); continue }
            write(typeset.image, to: out.appendingPathComponent("\(name)-typeset.png"))
            print("\(name): typeset \(Int(typeset.image.size.width))×\(Int(typeset.image.size.height))")
        }
        NSApp.terminate(nil)
    }

    @MainActor
    private static func write(_ typeset: NSImage, to url: URL) {
        let pad: CGFloat = 24, scale: CGFloat = 2
        let size = CGSize(width: typeset.size.width + 2 * pad, height: typeset.size.height + 2 * pad)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor(white: 0.12, alpha: 1).setFill()
            rect.fill()
            typeset.draw(in: CGRect(x: pad, y: pad, width: typeset.size.width, height: typeset.size.height))
            return true
        }
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let graphics = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        image.draw(in: CGRect(origin: .zero, size: CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)))
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
