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
        /// The symbol's ink pixels.
        var own: InkMask
        /// Every other glyph, rule and script.
        var others: InkMask
        /// `others` split into whole glyphs left of the symbol, ink that straddles it, and
        /// glyphs right of it, with where to cut the image between them.
        var parts: PenRing.Parts
        var left: InkMask { parts.left }
        var middle: InkMask { parts.middle }
        var right: InkMask { parts.right }
        /// The formula image, in points.
        var size: CGSize
        /// The rect to give `HandDrawnCircle`: a round loop around all of the symbol's ink.
        var ring: MarkRect
        /// How far the neighbours move aside while the ring is drawn, so it keeps `PenRing.clearance` off them.
        var spread: PenRing.Spread
        /// False when no ring goes round the symbol `PenRing.clearance` clear of all other
        /// ink, for instance a fraction bar just over it. The symbol is then only tinted.
        var ringed: Bool
        /// How far the symbol itself moves down (up when negative), in points, off a bar
        /// that straddles it, so its ring has room. 0 when it stays.
        var lift: Double = 0
        /// The colour `\textcolor` was given the symbol with: around the whole atom, or
        /// around its base with the superscript left outside.
        var keepsScript = true

        /// The ring around the symbol where it is drawn, moved with it.
        var liftedRing: MarkRect { MarkRect(x: ring.x, y: ring.y + lift, width: ring.width, height: ring.height) }

        /// The ring to draw, or nil for a tint alone.
        var drawnRing: MarkRect? { ringed ? liftedRing : nil }

        /// True when drawing the ring moves ink: the neighbours aside, or the symbol off a bar.
        var moves: Bool { !spread.isNone || lift != 0 }

        /// The least gap from the ring to other ink, with the neighbours moved aside.
        /// `-PenRing.lineWidth / 2` when the stroke crosses ink.
        var gap: Double {
            PenRing.gap(of: liftedRing, left: left, middle: middle, right: right, spread: spread)
        }

        /// The part of the other ink nearest the ring: "left", "middle" (ink over,
        /// under or round the symbol, which stays put), or "right".
        var nearest: String {
            let gaps = [
                ("left", PenRing.gap(of: liftedRing, to: left, offsetX: -spread.left)),
                ("middle", PenRing.gap(of: liftedRing, to: middle)),
                ("right", PenRing.gap(of: liftedRing, to: right, offsetX: spread.right)),
            ]
            return gaps.min { $0.1 < $1.1 }?.0 ?? "middle"
        }
    }

    /// What the formula is drawn as while a ring needs room: three masks over the
    /// typeset image, the left neighbours, the symbol with anything over it, and
    /// the right neighbours, and the symbol alone when it moves off a bar. Together
    /// they cover every pixel once, and each cuts the image only through the blank
    /// between glyphs.
    struct Layers {
        var left: NSImage
        var middle: NSImage
        var right: NSImage
        /// The symbol alone, when it moves off a bar.
        var own: NSImage?
    }

    /// Pixels per point when the formula is read back.
    static let scale: CGFloat = 3

    private static var sizes: [String: CGSize] = [:]
    private static var glyphs: [String: Glyph] = [:]
    private static var failures: [String: String] = [:]

    /// Why `glyph(atom:in:fontSize:)` is nil, once it has been asked for.
    static func failure(atom: Int, in latex: String, fontSize: CGFloat) -> String? {
        failure(atoms: [atom], in: latex, fontSize: fontSize)
    }

    static func failure(atoms: [Int], in latex: String, fontSize: CGFloat) -> String? {
        failures[cacheKey(atoms, latex, fontSize)]
    }

    private static func cacheKey(_ atoms: [Int], _ latex: String, _ fontSize: CGFloat, _ extra: String? = nil) -> String {
        let group = atoms.map(String.init).joined(separator: ",")
        return [String(describing: fontSize), group, extra, latex].compactMap { $0 }.joined(separator: "|")
    }

    /// Ink at least this opaque, of 255, is a glyph's: its soft edge included, so a
    /// ring's gap is measured to where the glyph visibly ends.
    private static let inkAlpha = 10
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
        glyph(atoms: [atom], in: latex, fontSize: fontSize)
    }

    /// Consecutive atoms that are one symbol, such as the Δ and the t of `Δt`,
    /// measured as one: one ink, one ring round both.
    static func glyph(atoms group: [Int], in latex: String, fontSize: CGFloat) -> Glyph? {
        let key = cacheKey(group, latex, fontSize)
        if let cached = glyphs[key] { return cached }
        if failures[key] != nil { return nil }
        guard let size = size(of: latex, fontSize: fontSize) else {
            failures[key] = drawsAsOneImage(latex) ? "not typeset" : "not one image"
            return nil
        }
        // `\textcolor` sets its contents uncramped, so a superscript inside a radical
        // rises and can call for a taller radical sign. Then the base and the
        // superscript are coloured apart.
        var found: (image: NSImage, marked: String, keepsScript: Bool)?
        var reasons: [String] = []
        for keepsScript in [true, false] {
            guard let marked = marked(atoms: group, in: latex, color: probe, keepingScript: keepsScript) else { continue }
            guard let image = render(marked, fontSize: fontSize, base: .white) else {
                reasons.append("marked not typeset: \(marked)")
                continue
            }
            guard abs(image.size.width - size.width) < 1.5, abs(image.size.height - size.height) < 1.5 else {
                reasons.append(String(
                    format: "marking moves the glyphs: %.1fx%.1f, not %.1fx%.1f",
                    image.size.width, image.size.height, size.width, size.height
                ))
                continue
            }
            found = (image, marked, keepsScript)
            break
        }
        guard let found else {
            failures[key] = reasons.isEmpty ? "no such atom" : reasons.joined(separator: "; ")
            return nil
        }
        let (image, marked, keepsScript) = found
        guard let pixels = pixels(of: image) else {
            failures[key] = "no pixels"
            return nil
        }
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        var others = [Bool](repeating: false, count: pixels.width * pixels.height)
        var own = others
        for row in 0..<pixels.height {
            for column in 0..<pixels.width {
                let at = (row * pixels.width + column) * 4
                let alpha = Int(pixels.rgba[at + 3])
                guard alpha >= inkAlpha else { continue }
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
        guard maxX >= minX, maxY >= minY else {
            failures[key] = "no ink in the probe colour: \(marked)"
            return nil
        }
        let ink = MarkRect(
            x: Double(minX) / Double(scale),
            y: Double(minY) / Double(scale),
            width: Double(maxX - minX + 1) / Double(scale),
            height: Double(maxY - minY + 1) / Double(scale)
        )
        let mask = InkMask(width: pixels.width, height: pixels.height, scale: Double(scale), bits: others)
        let symbol = InkMask(width: pixels.width, height: pixels.height, scale: Double(scale), bits: own)
        let baseRing = PenRing.ring(around: ink, own: symbol)
        var parts = PenRing.peelThinMiddle(PenRing.split(mask, own: symbol, around: ink), around: ink)
        func settle(lift: Double) -> (ring: MarkRect, spread: PenRing.Spread, clear: Double) {
            let drawn = MarkRect(x: baseRing.x, y: baseRing.y + lift, width: baseRing.width, height: baseRing.height)
            let moved = lift == 0 ? symbol : PenRing.shifted(symbol, rows: Int((lift * symbol.scale).rounded()))
            let fixed = InkMask(
                width: pixels.width, height: pixels.height, scale: Double(scale),
                bits: zip(moved.bits, parts.middle.bits).map { $0 || $1 }
            )
            var spread = PenRing.spread(
                ring: drawn, left: parts.left, right: parts.right, fixed: fixed, clearance: PenRing.ringGap
            )
            spread = PenRing.refineSpread(
                ring: drawn, left: parts.left, middle: parts.middle, right: parts.right, fixed: fixed, spread: spread,
                minimumClearance: PenRing.ringGap
            )
            let placed = PenRing.nudgeRing(
                ring: drawn, left: parts.left, middle: parts.middle, right: parts.right, fixed: fixed, spread: spread,
                minimumClearance: PenRing.ringGap
            )
            let ring = MarkRect(x: placed.ring.x, y: baseRing.y, width: baseRing.width, height: baseRing.height)
            return (ring, placed.spread, placed.clear)
        }
        func inkEnclosed(ring: MarkRect, own: InkMask) -> Bool {
            PenRing.encloses(ring, ink: own, margin: PenRing.margin)
        }
        var (ring, spread, clear) = settle(lift: 0)
        let encloses = inkEnclosed(ring: baseRing, own: symbol)
        var ringed = clear >= PenRing.ringGap && encloses
        var lift = 0.0
        if !ringed, encloses, let lifted = PenRing.lift(ring: baseRing, own: symbol, parts: parts) {
            lift = lifted.lift
            let rows = Int((lift * symbol.scale).rounded())
            let movedOwn = PenRing.shifted(symbol, rows: rows)
            let movedInk = MarkRect(x: ink.x, y: ink.y + lift, width: ink.width, height: ink.height)
            parts = PenRing.peelThinMiddle(PenRing.split(mask, own: movedOwn, around: movedInk), around: movedInk)
            let settled = settle(lift: lift)
            ring = settled.ring
            spread = settled.spread
            clear = settled.clear
            let drawn = MarkRect(x: ring.x, y: ring.y + lift, width: ring.width, height: ring.height)
            ringed = clear >= PenRing.ringGap && inkEnclosed(ring: drawn, own: movedOwn)
        }
        if !ringed { spread = .none }
        let glyph = Glyph(
            ink: ink, own: symbol, others: mask, parts: parts, size: size, ring: ring, spread: spread, ringed: ringed,
            lift: lift, keepsScript: keepsScript
        )
        glyphs[key] = glyph
        return glyph
    }

    /// The masks that move the neighbours of atom `atom` aside. Nil when its ring
    /// already has room.
    static func layers(atom: Int, in latex: String, fontSize: CGFloat) -> Layers? {
        layers(atoms: [atom], in: latex, fontSize: fontSize)
    }

    static func layers(atoms group: [Int], in latex: String, fontSize: CGFloat) -> Layers? {
        let key = cacheKey(group, latex, fontSize)
        if let cached = layerCache[key] { return cached }
        guard let glyph = glyph(atoms: group, in: latex, fontSize: fontSize), glyph.ringed, glyph.moves else { return nil }
        let width = glyph.own.width, height = glyph.own.height
        let ownBits = glyph.lift == 0 ? nil : ownRegion(glyph)
        var leftBits = [Bool](repeating: false, count: width * height)
        var rightBits = leftBits
        var middleBits = leftBits
        for row in 0..<height {
            for column in 0..<width {
                let index = row * width + column
                if ownBits?[index] == true { continue }
                switch glyph.parts.side(row: row, column: column) {
                case -1 where glyph.spread.left > 0: leftBits[index] = true
                case 1 where glyph.spread.right > 0: rightBits[index] = true
                default: middleBits[index] = true
                }
            }
        }
        guard let leftImage = maskImage(leftBits, width: width, height: height, size: glyph.size),
              let middleImage = maskImage(middleBits, width: width, height: height, size: glyph.size),
              let rightImage = maskImage(rightBits, width: width, height: height, size: glyph.size) else { return nil }
        let ownImage = ownBits.flatMap { maskImage($0, width: width, height: height, size: glyph.size) }
        guard ownBits == nil || ownImage != nil else { return nil }
        let layers = Layers(left: leftImage, middle: middleImage, right: rightImage, own: ownImage)
        layerCache[key] = layers
        return layers
    }

    private static var layerCache: [String: Layers] = [:]

    /// The pixels that move with a lifted symbol: its ink and the soft edge round it,
    /// up to two pixels out, but never within a pixel of other ink.
    private static func ownRegion(_ glyph: Glyph) -> [Bool] {
        let width = glyph.own.width, height = glyph.own.height
        func near(_ bits: [Bool], _ row: Int, _ column: Int, within reach: Int) -> Bool {
            for dy in -reach...reach {
                for dx in -reach...reach {
                    let r = row + dy, c = column + dx
                    if r >= 0, c >= 0, r < height, c < width, bits[r * width + c] { return true }
                }
            }
            return false
        }
        var region = [Bool](repeating: false, count: width * height)
        for row in 0..<height {
            for column in 0..<width where near(glyph.own.bits, row, column, within: 2) {
                region[row * width + column] = !near(glyph.others.bits, row, column, within: 1)
            }
        }
        return region
    }

    private static func maskImage(_ bits: [Bool], width: Int, height: Int, size: CGSize) -> NSImage? {
        guard width > 0, height > 0, bits.count == width * height else { return nil }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for index in bits.indices where bits[index] {
            rgba[index * 4] = 255
            rgba[index * 4 + 1] = 255
            rgba[index * 4 + 2] = 255
            rgba[index * 4 + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else { return nil }
        return NSImage(cgImage: image, size: size)
    }

    /// Only that symbol, in `color`, where it sits in the formula. Laid over the
    /// white formula it lights the symbol without moving anything.
    static func tint(atom: Int, in latex: String, fontSize: CGFloat, color: String) -> NSImage? {
        tint(atoms: [atom], in: latex, fontSize: fontSize, color: color)
    }

    static func tint(atoms group: [Int], in latex: String, fontSize: CGFloat, color: String) -> NSImage? {
        let key = cacheKey(group, latex, fontSize, color)
        if let cached = tints[key] { return cached }
        guard let glyph = glyph(atoms: group, in: latex, fontSize: fontSize),
              let marked = marked(atoms: group, in: latex, color: color, keepingScript: glyph.keepsScript),
              let image = render(marked, fontSize: fontSize, base: .clear) else { return nil }
        tints[key] = image
        return image
    }

    /// The LaTeX with consecutive atoms coloured as one, from the first one's source
    /// to the last one's. Nil when that span is not whole groups, or for several atoms
    /// with `keepingScript` false.
    static func marked(atoms group: [Int], in latex: String, color: String, keepingScript: Bool = true) -> String? {
        if group.count == 1 { return marked(atom: group[0], in: latex, color: color, keepingScript: keepingScript) }
        let atoms = FormulaTerms.atoms(in: latex)
        guard keepingScript, let first = group.first, let last = group.last, first <= last,
              group == Array(first...last), atoms.indices.contains(first), atoms.indices.contains(last) else { return nil }
        let source = FormulaTerms.stripped(latex) as NSString
        let start = atoms[first].source.lowerBound, end = atoms[last].source.upperBound
        guard start >= 0, end <= source.length, start < end else { return nil }
        let range = NSRange(location: start, length: end - start)
        let symbol = source.substring(with: range)
        guard balanced(symbol) else { return nil }
        return source.replacingCharacters(in: range, with: "\\textcolor{\(color)}{\(symbol)}")
    }

    private static func balanced(_ text: String) -> Bool {
        var depth = 0
        for character in text {
            if character == "{" { depth += 1 }
            if character == "}" { depth -= 1 }
            if depth < 0 { return false }
        }
        return depth == 0
    }

    /// The LaTeX with that one atom coloured. `\textcolor` keeps the spacing before
    /// the atom, which `\color` drops. With `keepingScript` false the base and the
    /// superscript are coloured apart, so neither is typeset uncramped round the
    /// other; nil when the atom has no superscript.
    static func marked(atom: Int, in latex: String, color: String, keepingScript: Bool = true) -> String? {
        let atoms = FormulaTerms.atoms(in: latex)
        guard atoms.indices.contains(atom) else { return nil }
        let source = FormulaTerms.stripped(latex) as NSString
        let span = atoms[atom].source
        guard span.lowerBound >= 0, span.upperBound <= source.length, !span.isEmpty else { return nil }
        let range = NSRange(location: span.lowerBound, length: span.count)
        let symbol = source.substring(with: range)
        if keepingScript {
            return source.replacingCharacters(in: range, with: "\\textcolor{\(color)}{\(symbol)}")
        }
        guard let caret = topLevelCaret(in: symbol) else { return nil }
        let base = String(symbol[..<caret])
        var script = String(symbol[symbol.index(after: caret)...])
        if script.hasPrefix("{"), script.hasSuffix("}"), balanced(String(script.dropFirst().dropLast())) {
            script = String(script.dropFirst().dropLast())
        }
        return source.replacingCharacters(in: range, with: "\\textcolor{\(color)}{\(base)}^{\\textcolor{\(color)}{\(script)}}")
    }

    /// Where the superscript of one atom starts, outside any braces.
    private static func topLevelCaret(in symbol: String) -> String.Index? {
        var depth = 0
        for index in symbol.indices {
            switch symbol[index] {
            case "{": depth += 1
            case "}": depth -= 1
            case "^" where depth == 0 && index > symbol.startIndex: return index
            default: break
            }
        }
        return nil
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
