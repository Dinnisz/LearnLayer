//
//  VectorBoxes.swift
//  LearnLayer
//

import CoreGraphics

extension VectorPage {
    /// Where the page draws something that is not text inside `region` (page points, y up): the drawn paths
    /// that touch one another, and the pictures. Rules and underlines (flat), a frame around the whole region
    /// and specks are not figures. Top to bottom, then left to right.
    func drawnBoxes(in region: CGRect) -> [CGRect] {
        guard !isRotated, !region.isNull, region.width > 4, region.height > 4 else { return [] }
        // Each box, and whether it is more than a flat rule (a fraction bar, an overline, an underline).
        var boxes: [(box: CGRect, drawn: Bool)] = []
        for shape in shapes where shape.run == nil && !shape.isInvisible {
            let box = shape.bounds
            guard region.contains(CGPoint(x: box.midX, y: box.midY)) else { continue }
            // The region's own border, or the paper.
            if box.width > 0.95 * region.width && box.height > 0.5 * region.height { continue }
            boxes.append((box, !Self.isFlatRule(box)))
        }
        for image in images where image.intersects(region) { boxes.append((image.intersection(region), true)) }
        // Touching paths are one drawing (a wire, a resistor, its terminal).
        var clusters: [(box: CGRect, drawn: Bool)] = []
        for item in boxes {
            var merged = item
            var rest: [(box: CGRect, drawn: Bool)] = []
            for other in clusters {
                if other.box.insetBy(dx: -6, dy: -6).intersects(merged.box.insetBy(dx: -6, dy: -6)) {
                    merged = (merged.box.union(other.box), merged.drawn || other.drawn)
                } else {
                    rest.append(other)
                }
            }
            clusters = rest + [merged]
        }
        // Merging can make two clusters touch after the fact.
        var changed = true
        while changed {
            changed = false
            outer: for i in clusters.indices {
                for j in clusters.indices where j > i && clusters[i].box.insetBy(dx: -6, dy: -6).intersects(clusters[j].box.insetBy(dx: -6, dy: -6)) {
                    clusters[i] = (clusters[i].box.union(clusters[j].box), clusters[i].drawn || clusters[j].drawn)
                    clusters.remove(at: j)
                    changed = true
                    break outer
                }
            }
        }
        // Rules alone are typesetting, however many: the fraction bars and overlines of options A–C stacked
        // under one another (Eletrotecnia, question 4) are formulas, and the words under them are the options.
        return clusters
            .filter { $0.drawn && $0.box.width >= 24 && $0.box.height >= 16 }
            .map(\.box)
            .sorted { a, b in abs(a.maxY - b.maxY) > 12 ? a.maxY > b.maxY : a.minX < b.minX }
    }

    /// A horizontal stroke no thicker than a rule: a fraction bar, an overline, an underline, a table's line.
    static func isFlatRule(_ box: CGRect) -> Bool {
        box.height <= 1.6 && box.width >= 2
    }

    /// How many glyphs drawn in `region` the text layer has no character for (a Symbol-font µ, its comma; a T1
    /// ligature in a font with no ToUnicode map): «C = 100 µF» reads as «C = 100 F», «superfícies» as
    /// «superciais», so the question has to be read from its picture.
    func lostCharacterCount(in region: CGRect) -> Int {
        let unmapped = runs.filter { $0.unmapped > 0 && region.contains(CGPoint(x: $0.rect.midX, y: $0.rect.midY)) }.reduce(0) { $0 + $1.unmapped }
        return unmapped + lostGlyphs.filter(region.contains).count
    }

    /// The fraction bars and overlines the page draws inside `region`'s lines of text: rules with a glyph right
    /// under them (an overline, the bar over a phasor «V̄a»), or with a short run of glyphs both just above and
    /// just under them (a fraction). The text layer keeps the glyphs but not the rule, so «R/(R + jωC)» reads as
    /// «R R + jωC»: the question has to be read from its picture. An underline (glyphs only above) is not one.
    func mathRuleCount(in region: CGRect) -> Int {
        guard !isRotated, !region.isNull, region.width > 4, region.height > 4 else { return 0 }
        let glyphs = runs.filter { $0.glyphs > 0 && region.intersects($0.rect) }
        guard !glyphs.isEmpty else { return 0 }
        var count = 0
        for shape in shapes where shape.run == nil && !shape.isInvisible {
            let rule = shape.bounds
            guard Self.isFlatRule(rule), rule.width <= 220, region.contains(CGPoint(x: rule.midX, y: rule.midY)) else { continue }
            func overlapsInX(_ rect: CGRect) -> Bool { min(rect.maxX, rule.maxX) - max(rect.minX, rule.minX) > min(2, rect.width / 2) }
            // A glyph's box ends at its top; the run's box may start a little above it (ascender room).
            let under = glyphs.filter { overlapsInX($0.rect) && $0.rect.maxY <= rule.maxY + 1.5 && rule.minY - $0.rect.maxY < 4.5 }
            let above = glyphs.filter { overlapsInX($0.rect) && $0.rect.minY >= rule.minY - 1.5 && $0.rect.minY - rule.maxY < 4.5 }
            // Over a phasor or a mean: something just under it, about as wide as it, and nothing sitting on it
            // (a table's border is wider than the word in its cell).
            let underWidth = under.reduce(CGRect.null) { $0.union($1.rect) }.width
            let overline = !under.isEmpty && above.isEmpty && rule.width <= 60 && rule.width <= underWidth + 6
                && under.contains { rule.minY - $0.rect.maxY < 3 }
            // A fraction: numerator and denominator each within the bar's width (the next line of prose under
            // an underline runs past it).
            func within(_ rect: CGRect) -> Bool { rect.minX >= rule.minX - 3 && rect.maxX <= rule.maxX + 3 }
            let fraction = !under.isEmpty && !above.isEmpty && under.allSatisfy { within($0.rect) } && above.allSatisfy { within($0.rect) }
            if overline || fraction { count += 1 }
        }
        return count
    }
}
