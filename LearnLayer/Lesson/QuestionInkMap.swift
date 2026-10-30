//
//  QuestionInkMap.swift
//  LearnLayer
//

import AppKit

/// Where the question has ink: a coarse alpha map of its picture, so a box the model drew on empty
/// space is dropped and one that is a little off is snapped tight to what is there.
struct QuestionInkMap {
    private let width: Int
    private let height: Int
    private let alpha: [UInt8]

    /// A cell counts as ink above this alpha.
    static let threshold: UInt8 = 40

    init?(_ image: NSImage, columns: Int = 240) {
        let size = image.size
        guard size.width > 4, size.height > 4 else { return nil }
        let w = columns, h = max(8, Int((CGFloat(columns) * size.height / size.width).rounded()))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: w, height: h).fill(using: .copy)
        image.draw(in: NSRect(x: 0, y: 0, width: w, height: h), from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.bitmapData else { return nil }
        var map = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w { map[y * w + x] = data[y * rep.bytesPerRow + x * 4 + 3] }
        }
        width = w
        height = h
        alpha = map
    }

    /// Wholly for tests: a mask from a grid of alpha values, row by row from the top.
    init(width: Int, height: Int, alpha: [UInt8]) {
        self.width = width
        self.height = height
        self.alpha = alpha
    }

    /// How much of `box` (shares of the picture) has ink, 0...1; outside the picture there is none.
    func coverage(of box: CGRect) -> Double {
        let x0 = max(0, Int((box.minX * CGFloat(width)).rounded(.down))), x1 = min(width, Int((box.maxX * CGFloat(width)).rounded(.up)))
        let y0 = max(0, Int((box.minY * CGFloat(height)).rounded(.down))), y1 = min(height, Int((box.maxY * CGFloat(height)).rounded(.up)))
        guard x1 > x0, y1 > y0 else { return 0 }
        var inked = 0
        for y in y0..<y1 { for x in x0..<x1 where alpha[y * width + x] > Self.threshold { inked += 1 } }
        return Double(inked) / Double((x1 - x0) * (y1 - y0))
    }

    /// The smallest box (shares of the picture) around the ink inside `box`, or nil when the box
    /// holds next to none.
    func tightBounds(in box: CGRect) -> CGRect? {
        let x0 = max(0, Int((box.minX * CGFloat(width)).rounded(.down))), x1 = min(width, Int((box.maxX * CGFloat(width)).rounded(.up)))
        let y0 = max(0, Int((box.minY * CGFloat(height)).rounded(.down))), y1 = min(height, Int((box.maxY * CGFloat(height)).rounded(.up)))
        guard x1 > x0, y1 > y0 else { return nil }
        var minX = x1, maxX = x0 - 1, minY = y1, maxY = y0 - 1, count = 0
        for y in y0..<y1 {
            for x in x0..<x1 where alpha[y * width + x] > Self.threshold {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y); count += 1
            }
        }
        // A speck is not something to point at.
        guard count >= 4, maxX >= minX, maxY >= minY else { return nil }
        return CGRect(
            x: CGFloat(minX) / CGFloat(width), y: CGFloat(minY) / CGFloat(height),
            width: CGFloat(maxX - minX + 1) / CGFloat(width), height: CGFloat(maxY - minY + 1) / CGFloat(height)
        )
    }
}
