//
//  MathLabelTests.swift
//  LearnLayerTests
//

import AppKit
import Testing
@testable import LearnLayer

/// A typeset formula's image holds all of it, on the baseline it reports,
/// however short it is: "x." at the end of a note kept its foot.
@Suite @MainActor struct MathLabelTests {
    /// The lowest row with ink, in points from the top.
    private func lowestInk(of image: NSImage) -> CGFloat? {
        let scale: CGFloat = 4
        let size = image.size
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int((size.width * scale).rounded(.up)), pixelsHigh: Int((size.height * scale).rounded(.up)),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: CGRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        for row in stride(from: rep.pixelsHigh - 1, through: 0, by: -1) {
            for column in 0..<rep.pixelsWide where (rep.colorAt(x: column, y: row)?.alphaComponent ?? 0) > 0.25 {
                return CGFloat(row + 1) / scale
            }
        }
        return nil
    }

    @Test func aShortFormulaSitsOnItsBaselineInsideItsImage() throws {
        // Glyphs whose foot reaches the baseline (a plus goes a little below it),
        // then a comma below it and signs above it.
        let onTheBaseline = ["x.", "x", "x - 1", "x + 1", "1"]
        for latex in onTheBaseline + ["a,", "-", "=", "x < 3,"] {
            for fontSize: CGFloat in [13, 15, 23] {
                let typeset = try #require(MathLabel.render(latex, fontSize: fontSize), "\(latex) does not typeset")
                #expect(typeset.baseline <= typeset.image.size.height + 1e-6, "\(latex) at \(fontSize): its baseline is below its image")
                guard onTheBaseline.contains(latex) else { continue }
                let ink = try #require(lowestInk(of: typeset.image), "\(latex) draws nothing")
                #expect(ink >= typeset.baseline - 0.35, "\(latex) at \(fontSize): its foot is cut, ink ends at \(ink), baseline \(typeset.baseline)")
            }
        }
    }
}
