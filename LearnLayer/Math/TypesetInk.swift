//
//  TypesetInk.swift
//  LearnLayer
//

import AppKit

#if canImport(SwiftMath)
import SwiftMath
#endif

/// A formula as `MathView` typesets it, read back from its pixels: the ink of one
/// symbol and the ink of everything else. The LaTeX estimate in `FormulaTerms`
/// cannot know glyph widths, so a ring drawn from it lands on the neighbours.
enum TypesetInk {
    struct Glyph: Equatable {
        /// The symbol's ink, in points from the top left of the formula image.
        var ink: MarkRect
        /// Every other glyph, rule and script.
        var others: InkMask
        /// The formula image, in points.
        var size: CGSize
        /// The rect to give `HandDrawnCircle` so its loop keeps `PenRing.clearance` off the neighbours.
        var ring: MarkRect
    }

    /// Pixels per point when the formula is read back.
    static let scale: CGFloat = 3

    private static var sizes: [String: CGSize] = [:]
    private static var glyphs: [String: Glyph] = [:]
    private static var tints: [String: NSImage] = [:]
    private static let probe = "#FF0000"

    /// True when `MathView` draws `latex` as one typeset image, the only case measured here.
    static func drawsAsOneImage(_ latex: String) -> Bool {
        LatexText.tableRows(latex) == nil
            && !LatexText.isProse(latex)
            && LatexText.accentedTextPieces(MathView.withAccents(latex)) == nil
    }

    /// The image `MathView` shows, in points.
    static func size(of latex: String, fontSize: CGFloat) -> CGSize? {
        let key = "\(fontSize)|\(latex)"
        if let cached = sizes[key] { return cached }
        guard drawsAsOneImage(latex), let image = render(latex, fontSize: fontSize, base: .white) else { return nil }
        sizes[key] = image.size
        return image.size
    }

    /// Atom `atom` of `FormulaTerms.atoms(in: latex)`, measured. Nil when the formula
    /// is not one image, or marking the symbol would move the glyphs around it.
    static func glyph(atom: Int, in latex: String, fontSize: CGFloat) -> Glyph? {
        let key = "\(fontSize)|\(atom)|\(latex)"
        if let cached = glyphs[key] { return cached }
        guard let size = size(of: latex, fontSize: fontSize),
              let marked = marked(atom: atom, in: latex, color: probe),
              let image = render(marked, fontSize: fontSize, base: .white),
              abs(image.size.width - size.width) < 1.5, abs(image.size.height - size.height) < 1.5,
              let pixels = pixels(of: image) else { return nil }
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        var others = [Bool](repeating: false, count: pixels.width * pixels.height)
        var own = others
        for row in 0..<pixels.height {
            for column in 0..<pixels.width {
                let at = (row * pixels.width + column) * 4
                let alpha = Int(pixels.rgba[at + 3])
                guard alpha >= 40 else { continue }
                let red = Int(pixels.rgba[at]), green = Int(pixels.rgba[at + 1]), blue = Int(pixels.rgba[at + 2])
                if red * 10 > alpha * 6, green * 10 < alpha * 4, blue * 10 < alpha * 4 {
                    minX = min(minX, column); maxX = max(maxX, column)
                    minY = min(minY, row); maxY = max(maxY, row)
                    own[row * pixels.width + column] = true
                } else {
                    others[row * pixels.width + column] = true
                }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        let ink = MarkRect(
            x: Double(minX) / Double(scale),
            y: Double(minY) / Double(scale),
            width: Double(maxX - minX + 1) / Double(scale),
            height: Double(maxY - minY + 1) / Double(scale)
        )
        let mask = InkMask(width: pixels.width, height: pixels.height, scale: Double(scale), bits: others)
        let symbol = InkMask(width: pixels.width, height: pixels.height, scale: Double(scale), bits: own)
        let ring = PenRing.rect(around: ink, own: symbol, avoiding: mask)
        let glyph = Glyph(ink: ink, others: mask, size: size, ring: ring)
        glyphs[key] = glyph
        return glyph
    }

    /// Only that symbol, in `color`, where it sits in the formula. Laid over the
    /// white formula it lights the symbol without moving anything.
    static func tint(atom: Int, in latex: String, fontSize: CGFloat, color: String) -> NSImage? {
        let key = "\(fontSize)|\(atom)|\(color)|\(latex)"
        if let cached = tints[key] { return cached }
        guard glyph(atom: atom, in: latex, fontSize: fontSize) != nil,
              let marked = marked(atom: atom, in: latex, color: color),
              let image = render(marked, fontSize: fontSize, base: .clear) else { return nil }
        tints[key] = image
        return image
    }

    /// The LaTeX with that one atom coloured. `\textcolor` keeps the spacing before
    /// the atom, which `\color` drops.
    static func marked(atom: Int, in latex: String, color: String) -> String? {
        let atoms = FormulaTerms.atoms(in: latex)
        guard atoms.indices.contains(atom) else { return nil }
        let source = FormulaTerms.stripped(latex) as NSString
        let span = atoms[atom].source
        guard span.lowerBound >= 0, span.upperBound <= source.length, !span.isEmpty else { return nil }
        let range = NSRange(location: span.lowerBound, length: span.count)
        let symbol = source.substring(with: range)
        return source.replacingCharacters(in: range, with: "\\textcolor{\(color)}{\(symbol)}")
    }

    private static func render(_ latex: String, fontSize: CGFloat, base: NSColor) -> NSImage? {
        #if canImport(SwiftMath)
        let resolved = MathView.withAccents(MathView.resolvingColors(LatexText.normalized(latex)))
        let math = MTMathImage(latex: resolved, fontSize: fontSize, textColor: base, labelMode: .display, textAlignment: .center)
        let (error, image) = math.asImage()
        guard error == nil, let image, image.size.width > 0, image.size.height > 0 else { return nil }
        return image
        #else
        return nil
        #endif
    }

    /// RGBA, premultiplied, the top row first.
    private static func pixels(of image: NSImage) -> (width: Int, height: Int, rgba: [UInt8])? {
        let width = Int((image.size.width * scale).rounded(.up))
        let height = Int((image.size.height * scale).rounded(.up))
        guard width > 0, height > 0 else { return nil }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = rgba.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.scaleBy(x: scale, y: scale)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            image.draw(in: NSRect(origin: .zero, size: image.size))
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        return drawn ? (width, height, rgba) : nil
    }
}
