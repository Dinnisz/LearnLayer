//
//  EquationDetector.swift
//  LearnLayer
//

import PDFKit

/// Finds the equation under a point using the PDF's own text (no OCR): the
/// line under the pointer counts as an equation when it reads like maths
/// rather than prose. Lines just above and below that also read like maths
/// (fractions, stacked terms) are included.
enum EquationDetector {
    struct Match {
        let bounds: CGRect
        let text: String
    }

    /// The first maths line on the page, preferring one whose text contains
    /// `needle` (the sample equation's "x(t)"). Nil when the page has none.
    static func firstEquation(on page: PDFPage, containing needle: String? = nil) -> Match? {
        let media = page.bounds(for: .mediaBox)
        var y = media.maxY - 8
        var steps = 0
        var fallback: Match?
        while y > media.minY, steps < 500 {
            steps += 1
            var advanced = false
            for x in [media.minX + 24, media.midX, media.maxX - 24] {
                let probe = CGPoint(x: x, y: y)
                guard let line = page.selectionForLine(at: probe) else { continue }
                let bounds = line.bounds(for: page)
                guard bounds.height > 0.4, bounds.minY < y else { continue }
                let center = CGPoint(x: bounds.midX, y: bounds.midY)
                if let match = equation(at: center, on: page) {
                    let text = match.text
                    if let needle, text.contains(needle) { return match }
                    if fallback == nil { fallback = match }
                }
                y = bounds.minY - 2
                advanced = true
                break
            }
            if !advanced { y -= 12 }
        }
        return fallback
    }

    static func equation(at point: CGPoint, on page: PDFPage) -> Match? {
        guard let line = mathLine(at: point, on: page) else { return nil }
        var bounds = line.bounds(for: page)
        var text = clean(line.string)

        // Grow into neighbouring maths lines that sit close by.
        for direction in [1.0, -1.0] {
            var edge = bounds
            for _ in 0..<2 {
                let probe = CGPoint(x: point.x, y: direction > 0 ? edge.maxY + edge.height * 0.5 : edge.minY - edge.height * 0.5)
                guard let neighbour = mathLine(at: probe, on: page) else { break }
                let neighbourBounds = neighbour.bounds(for: page)
                let gap = direction > 0 ? neighbourBounds.minY - edge.maxY : edge.minY - neighbourBounds.maxY
                guard gap < edge.height * 0.6, !neighbourBounds.intersects(bounds) else { break }
                bounds = bounds.union(neighbourBounds)
                let neighbourText = clean(neighbour.string)
                text = direction > 0 ? neighbourText + "\n" + text : text + "\n" + neighbourText
                edge = neighbourBounds
            }
        }
        return Match(bounds: bounds.insetBy(dx: -6, dy: -4).intersection(page.bounds(for: .mediaBox)), text: text)
    }

    /// About a paragraph of text around the equation, for context.
    static func context(around bounds: CGRect, on page: PDFPage) -> String {
        let media = page.bounds(for: .mediaBox)
        let area = CGRect(x: media.minX, y: bounds.minY - 140, width: media.width, height: bounds.height + 280)
        let text = page.selection(for: area)?.string ?? ""
        return String(TextNormalizer.normalize(text).prefix(1200))
    }

    private static func mathLine(at point: CGPoint, on page: PDFPage) -> PDFSelection? {
        guard let line = page.selectionForLine(at: point) else { return nil }
        let bounds = line.bounds(for: page)
        guard bounds.insetBy(dx: -4, dy: -4).contains(point) else { return nil }
        // A symbol from another font (∫, Σ) can start a separate run that
        // selectionForLine leaves out, so take the whole line nearby.
        let widened = page.selection(for: bounds.insetBy(dx: -80, dy: 1)) ?? line
        let candidate = (widened.string?.count ?? 0) > (line.string?.count ?? 0) ? widened : line
        guard let string = candidate.string, looksLikeMath(string, attributed: candidate.attributedString) else { return nil }
        return candidate
    }

    static func looksLikeMath(_ string: String, attributed: NSAttributedString?) -> Bool {
        let text = clean(string)
        guard text.count >= 3 else { return false }

        // Prose has several real words; a displayed equation has almost none.
        let words = text.split { !$0.isLetter }.filter { $0.count >= 4 }
        let mathSymbols = text.unicodeScalars.filter { mathCharacters.contains($0) }.count
        let hasRelation = text.unicodeScalars.contains { relationCharacters.contains($0) }
        let usesMathFont = attributed.map(usesMathFont) ?? false

        if words.count > 3 { return false }
        if hasRelation && (mathSymbols >= 2 || words.isEmpty) { return true }
        return usesMathFont && mathSymbols >= 1 && words.count <= 1
    }

    nonisolated private static func usesMathFont(_ attributed: NSAttributedString) -> Bool {
        var found = false
        attributed.enumerateAttribute(.font, in: NSRange(location: 0, length: attributed.length)) { value, _, stop in
            guard let font = value as? NSFont else { return }
            let name = font.fontName.uppercased()
            if mathFontMarkers.contains(where: name.contains) {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    private static func clean(_ string: String?) -> String {
        TextNormalizer.normalize(string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let relationCharacters = CharacterSet(charactersIn: "=<>≤≥≈≠∝→⇒⇔≡∼")
    private static let mathCharacters = CharacterSet(charactersIn: "=<>≤≥≈≠∝→⇒⇔≡∼+−-×·÷/^√∑∏∫∂∆∇∞±()[]{}|′″½⅓¼²³⁴⁵⁶⁷⁸⁹⁰¹₀₁₂₃₄₅₆₇₈₉")
        .union(CharacterSet(charactersIn: "αβγδεζηθικλμνξπρστυφχψωΓΔΘΛΞΠΣΦΨΩ"))
    private static let mathFontMarkers = ["CMMI", "CMSY", "CMEX", "MSBM", "MATH", "STIX", "SYMBOL", "EUCLID", "MTPRO", "LMMATH"]
}
