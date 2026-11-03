//
//  Equation.swift
//  LearnLayer
//

import CoreImage
import PDFKit

/// An equation the student clicked, cut out of the page.
struct Equation {
    let page: PDFPage
    let pageIndex: Int
    /// Bounds on the page, in PDF points (origin bottom-left).
    let boundsOnPage: CGRect
    /// The equation as PDFKit reads it from the page's text.
    let text: String
    /// Text around the equation on the page, to give the tutor context.
    let context: String
    /// The equation's ink only, in white on a transparent background, so it
    /// can sit straight on the darkened page.
    let image: NSImage
    /// The size of its body text, in PDF points: the most common font size
    /// of the letters inside it (11 when none can be read).
    let bodyFontSize: CGFloat

    init(page: PDFPage, pageIndex: Int, bounds: CGRect, text: String, context: String) {
        self.page = page
        self.pageIndex = pageIndex
        self.boundsOnPage = bounds
        self.text = text
        self.context = context
        self.image = Self.whiteInk(of: page, in: bounds)
        self.bodyFontSize = Self.bodyFontSize(of: page, in: bounds)
    }

    /// The font size most of the letters in `bounds` are set in.
    private static func bodyFontSize(of page: PDFPage, in bounds: CGRect) -> CGFloat {
        guard let text = page.selection(for: bounds)?.attributedString else { return 11 }
        var letters: [Int: Int] = [:]
        text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            guard let font = value as? NSFont, font.pointSize >= 5, font.pointSize <= 40 else { return }
            letters[Int((font.pointSize * 2).rounded()), default: 0] += range.length
        }
        guard let common = letters.max(by: { $0.value < $1.value })?.key else { return 11 }
        return CGFloat(common) / 2
    }

    /// Renders the page area at high resolution, then turns dark ink into
    /// opaque white and the paper into transparency.
    private static func whiteInk(of page: PDFPage, in bounds: CGRect) -> NSImage {
        guard let cg = whiteInkImage(of: page, in: bounds, scale: 4) else { return NSImage(size: bounds.size) }
        return NSImage(cgImage: cg, size: bounds.size)
    }

    nonisolated(unsafe) private static let sharpCache = NSCache<NSString, CGImage>()

    /// The ink of `area` of the question's picture (in the picture's own units, `frame` its size) drawn
    /// again from the page at `pixelsPerUnit`, so an enlarged part stays crisp. Nil when nothing is there.
    func sharpInk(area: CGRect, frame: CGSize, pixelsPerUnit: CGFloat) -> CGImage? {
        guard frame.width > 1, frame.height > 1 else { return nil }
        let b = boundsOnPage
        let page = CGRect(
            x: b.minX + area.minX / frame.width * b.width, y: b.maxY - area.maxY / frame.height * b.height,
            width: area.width / frame.width * b.width, height: area.height / frame.height * b.height
        ).intersection(b)
        guard !page.isNull, page.width > 0.5, page.height > 0.5 else { return nil }
        let scale = min(16, max(4, pixelsPerUnit * frame.width / b.width))
        let key = "\(pageIndex)|\(Int(page.minX * 10))|\(Int(page.minY * 10))|\(Int(page.width * 10))|\(Int(page.height * 10))|\(Int(scale))|\(ObjectIdentifier(self.page).hashValue)" as NSString
        if let hit = Self.sharpCache.object(forKey: key) { return hit }
        guard let image = Self.whiteInkImage(of: self.page, in: page, scale: scale) else { return nil }
        Self.sharpCache.setObject(image, forKey: key)
        return image
    }

    private static func whiteInkImage(of page: PDFPage, in bounds: CGRect, scale: CGFloat) -> CGImage? {
        let width = Int((bounds.width * scale).rounded(.up))
        let height = Int((bounds.height * scale).rounded(.up))
        guard let bitmap = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        bitmap.setFillColor(.white)
        bitmap.fill(CGRect(x: 0, y: 0, width: width, height: height))
        bitmap.scaleBy(x: scale, y: scale)
        bitmap.translateBy(x: -bounds.minX, y: -bounds.minY)
        page.draw(with: .mediaBox, to: bitmap)

        guard let rendered = bitmap.makeImage() else { return nil }
        let ink = CIImage(cgImage: rendered)
            .applyingFilter("CIColorInvert")
            .applyingFilter("CIMaskToAlpha")
        guard let output = CIContext().createCGImage(ink, from: ink.extent) else { return nil }
        return output
    }

    /// Where `target` sits on the page: the first occurrence of the exact text
    /// inside the equation's bounds, trimmed to roughly the glyphs' height.
    func rectOnPage(of target: String) -> CGRect? {
        guard !target.isEmpty, let pageText = page.string.map({ $0 as NSString }) else { return nil }
        var searchRange = NSRange(location: 0, length: pageText.length)
        while true {
            let found = pageText.range(of: target, options: [.literal], range: searchRange)
            guard found.location != NSNotFound else { return nil }
            if let selection = page.selection(for: found) {
                let line = selection.bounds(for: page)
                if boundsOnPage.intersects(line) {
                    // Selection boxes span the whole line height; keep the part
                    // between the baseline and the top of the letters.
                    return CGRect(x: line.minX, y: line.minY + line.height * 0.2, width: line.width, height: line.height * 0.62)
                        .intersection(boundsOnPage)
                }
            }
            let next = found.location + max(found.length, 1)
            guard next < pageText.length else { return nil }
            searchRange = NSRange(location: next, length: pageText.length - next)
        }
    }

    /// The line pieces of `quote` inside the equation, one rect per line,
    /// trimmed like `rectOnPage`. Spaces and line breaks in the quote match
    /// any run of them on the page. Empty when the page doesn't hold it here.
    func lineRectsOnPage(ofQuote quote: String) -> [CGRect] {
        guard let pageText = page.string else { return [] }
        let characters = page.numberOfCharacters
        for match in StatementQuotes.ranges(of: quote, in: pageText) {
            let found = StatementQuotes.aligned(match, quote: quote) { range in
                NSMaxRange(range) <= characters ? page.selection(for: range)?.string : nil
            }
            guard let selection = page.selection(for: found) else { continue }
            let rects = selection.selectionsByLine().map { $0.bounds(for: page) }
                .filter { !$0.isEmpty && boundsOnPage.intersects($0) }
                .map { line in
                    CGRect(x: line.minX, y: line.minY + line.height * 0.2, width: line.width, height: line.height * 0.62)
                        .intersection(boundsOnPage)
                }
                .filter { !$0.isNull && !$0.isEmpty }
            if !rects.isEmpty { return rects }
        }
        return []
    }

    /// The line of an option written "(B) …" or "B. …", from its letter to the next option's letter or the end of
    /// the line, for options whose formulas the page's text spells differently from the question's (a PDF that
    /// sets "x + 3y − 33 = 0" in a math font gives out "x  3 y  33  0"), so no quote of them is found.
    func lineRectsOnPage(ofOptionLabel letter: String) -> [CGRect] {
        guard let pageText = page.string, letter.count == 1 else { return [] }
        let ns = pageText as NSString
        let patterns = ["\\(\(letter)\\)", "(?m)^\\s*\(letter)\\.\\s"]
        let next = try? NSRegularExpression(pattern: #"\([A-Ea-e]\)|(?m)^\s*[A-Ea-e]\.\s"#)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for match in regex.matches(in: pageText, range: NSRange(location: 0, length: ns.length)) {
                let lineEnd = NSMaxRange(ns.lineRange(for: match.range)) - 1
                guard lineEnd > NSMaxRange(match.range) else { continue }
                var end = lineEnd
                let after = NSRange(location: NSMaxRange(match.range), length: lineEnd - NSMaxRange(match.range))
                if let other = next?.firstMatch(in: pageText, range: after) { end = other.range.location }
                guard let selection = page.selection(for: NSRange(location: match.range.location, length: end - match.range.location)) else { continue }
                let rects = selection.selectionsByLine().map { $0.bounds(for: page) }
                    .filter { !$0.isEmpty && boundsOnPage.intersects($0) }
                    .map { line in
                        CGRect(x: line.minX, y: line.minY + line.height * 0.2, width: line.width, height: line.height * 0.62)
                            .intersection(boundsOnPage)
                    }
                    .filter { !$0.isNull && !$0.isEmpty }
                if !rects.isEmpty { return rects }
            }
        }
        return []
    }

    func lineRects(ofOptionLabel letter: String, in size: CGSize) -> [CGRect] {
        guard boundsOnPage.width > 0, boundsOnPage.height > 0 else { return [] }
        let scaleX = size.width / boundsOnPage.width
        let scaleY = size.height / boundsOnPage.height
        return lineRectsOnPage(ofOptionLabel: letter).map { onPage in
            CGRect(
                x: (onPage.minX - boundsOnPage.minX) * scaleX, y: (boundsOnPage.maxY - onPage.maxY) * scaleY,
                width: onPage.width * scaleX, height: onPage.height * scaleY
            )
        }
    }

    /// `lineRectsOnPage(ofQuote:)` where the equation is drawn at `size` (origin top-left).
    func lineRects(ofQuote quote: String, in size: CGSize) -> [CGRect] {
        guard boundsOnPage.width > 0, boundsOnPage.height > 0 else { return [] }
        let scaleX = size.width / boundsOnPage.width
        let scaleY = size.height / boundsOnPage.height
        return lineRectsOnPage(ofQuote: quote).map { onPage in
            CGRect(
                x: (onPage.minX - boundsOnPage.minX) * scaleX,
                y: (boundsOnPage.maxY - onPage.maxY) * scaleY,
                width: onPage.width * scaleX,
                height: onPage.height * scaleY
            )
        }
    }

    /// Where `target` sits inside the equation when it is drawn at `size`
    /// (origin top-left), or nil if the equation has no such piece.
    func rect(of target: String, in size: CGSize) -> CGRect? {
        guard let onPage = rectOnPage(of: target) else { return nil }
        let scaleX = size.width / boundsOnPage.width
        let scaleY = size.height / boundsOnPage.height
        return CGRect(
            x: (onPage.minX - boundsOnPage.minX) * scaleX,
            y: (boundsOnPage.maxY - onPage.maxY) * scaleY,
            width: onPage.width * scaleX,
            height: onPage.height * scaleY
        )
    }
}
