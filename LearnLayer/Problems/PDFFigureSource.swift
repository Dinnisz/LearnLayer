//
//  PDFFigureSource.swift
//  LearnLayer
//

import AppKit
import PDFKit

/// A figure read from the PDF, and how many points it takes on screen per point of the page.
nonisolated struct VectorPick {
    var figure: VectorFigure
    var scale: CGFloat
}

/// Asks for the figure in a part of the question's picture (a share of it, top-left origin).
typealias VectorFigureLookup = (CGRect) -> VectorPick?

/// The PDF behind a picture of a page on screen (Preview, or any viewer that tells Accessibility
/// which file it shows), and where the picture sits on its page. The question's lines are looked
/// up in the PDF's text; where they are on the page and on the screen gives the scale and the
/// offset, so a part of the picture is a rectangle of the page. All of it local.
nonisolated struct PDFFigureSource {
    let page: PDFPage
    /// Page points per screen point.
    let pageUnitsPerPoint: CGFloat
    /// Why the last attempt to place a region failed, for the debug checks.
    nonisolated(unsafe) static var diagnostic = ""

    /// Screen (global, top-left) → page (y up).
    let place: CGAffineTransform
    /// The region's frame on screen.
    let frame: CGRect
    /// How well the lines agreed: the RMS distance between where the lines are and where the fit puts them, in page points.
    let residual: CGFloat

    /// The lookup `RenderedQuestion.make` takes: a share of the region's picture → its figure.
    var lookup: VectorFigureLookup {
        { share in
            let screen = CGRect(
                x: frame.minX + share.minX * frame.width, y: frame.minY + share.minY * frame.height,
                width: share.width * frame.width, height: share.height * frame.height
            )
            let region = screen.applying(place)
            guard let figure = VectorPage.of(page)?.figure(in: region), figure.isDrawable else { return nil }
            return VectorPick(figure: figure, scale: 1 / pageUnitsPerPoint)
        }
    }

    // MARK: Which file

    /// The file a window shows, as Accessibility reports it (`AXDocument`, a file URL).
    static func documentURL(ofWindowAt point: CGPoint) -> URL? {
        let system = AXUIElementCreateSystemWide()
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success, var element = hit else { return nil }
        for _ in 0..<12 {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXDocumentAttribute as CFString, &value) == .success, let string = value as? String,
               let url = URL(string: string), url.isFileURL, url.pathExtension.lowercased() == "pdf" {
                return url
            }
            var window: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &window) == .success, let window,
               CFGetTypeID(window) == AXUIElementGetTypeID() {
                let target = window as! AXUIElement
                var document: CFTypeRef?
                if AXUIElementCopyAttributeValue(target, kAXDocumentAttribute as CFString, &document) == .success, let string = document as? String,
                   let url = URL(string: string), url.isFileURL, url.pathExtension.lowercased() == "pdf" {
                    return url
                }
            }
            var parent: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parent) == .success, let parent,
                  CFGetTypeID(parent) == AXUIElementGetTypeID() else { return nil }
            element = parent as! AXUIElement
        }
        return nil
    }

    // MARK: Where on the page

    /// The source for `region`, found in `document`, or nil when the lines can't be placed (too few of them
    /// found, or found where a straight scaling doesn't fit them: it is not the same page).
    static func resolve(region: QuestionRegion, in document: PDFDocument) -> PDFFigureSource? {
        guard region.displayFrame == nil, region.frame.width > 20, region.frame.height > 10 else { return nil }
        let wanted = region.lines.filter { normalized($0.text).count >= 10 }
        if let byText = resolveByText(region: region, wanted: wanted, in: document) { return byText }
        return resolveByGeometry(region: region, in: document)
    }

    private static func resolveByText(region: QuestionRegion, wanted: [QuestionLocator.Line], in document: PDFDocument) -> PDFFigureSource? {
        guard wanted.count >= 2 else { return nil }
        // The page that holds most of the lines.
        var best: (page: PDFPage, anchors: [(screen: CGPoint, page: CGPoint)])?
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let text = PageText.of(page)
            var anchors: [(CGPoint, CGPoint)] = []
            for line in wanted {
                guard let box = text.bounds(ofLine: line.text) else { continue }
                anchors.append((CGPoint(x: line.rect.midX, y: line.rect.midY), CGPoint(x: box.midX, y: box.midY)))
            }
            if anchors.count > (best?.anchors.count ?? 1) { best = (page, anchors) }
        }
        diagnostic = "lines \(wanted.count), best page anchors \(best?.anchors.count ?? 0)"
        guard let best, best.anchors.count >= 2 else { return nil }
        guard let fit = fit(best.anchors) else { diagnostic += ", no straight fit"; return nil }
        return PDFFigureSource(
            page: best.page, pageUnitsPerPoint: fit.scale,
            place: CGAffineTransform(a: fit.scale, b: 0, c: 0, d: -fit.scale, tx: fit.tx, ty: fit.ty),
            frame: region.frame, residual: fit.residual
        )
    }

    /// Where the glyphs are, when what they say can't be read: the lines the Mac saw (their boxes on screen) against
    /// the page's own line boxes. Every pairing of the first and last line with two page lines gives a scale and an
    /// offset; the one under which most lines land on a page line of about their width wins.
    static func resolveByGeometry(region: QuestionRegion, in document: PDFDocument) -> PDFFigureSource? {
        let seen = region.lines.map(\.rect).filter { $0.width > 30 && $0.height > 4 }.sorted { $0.midY < $1.midY }
        guard seen.count >= 2, let top = seen.first, let bottom = seen.last, bottom.midY - top.midY > 1.5 * top.height else { return nil }
        var best: (page: PDFPage, scale: CGFloat, tx: CGFloat, ty: CGFloat, hits: Int, error: CGFloat)?
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index), let vp = VectorPage.of(page), !vp.isRotated else { continue }
            let lines = vp.lineBoxes
            guard lines.count >= 2 else { continue }
            // top ↔ page line `u` (higher on the page), bottom ↔ page line `l` (lower).
            for u in lines.indices {
                for l in lines.indices where lines[u].midY - lines[l].midY > 5 {
                    let scale = (lines[u].midY - lines[l].midY) / (bottom.midY - top.midY)
                    guard scale > 0.4, scale < 3, abs(lines[u].width - top.width * scale) < 0.15 * lines[u].width + 3 else { continue }
                    let tx = lines[u].midX - scale * top.midX, ty = lines[u].midY + scale * top.midY
                    var hits = 0
                    var error: CGFloat = 0
                    for rect in seen {
                        let x = scale * rect.midX + tx, y = -scale * rect.midY + ty
                        if let match = lines.first(where: { abs($0.midY - y) < 0.45 * $0.height + 1.5 && abs($0.midX - x) < 0.08 * $0.width + 4 && abs($0.width - rect.width * scale) < 0.15 * $0.width + 4 }) {
                            hits += 1
                            error += hypot(match.midX - x, match.midY - y)
                        }
                    }
                    if hits > (best?.hits ?? 1) || (hits == best?.hits && hits >= 2 && error < (best?.error ?? .infinity)) {
                        best = (page, scale, tx, ty, hits, error)
                    }
                }
            }
        }
        diagnostic += "; geometry hits \(best?.hits ?? 0) of \(seen.count)"
        guard let best, best.hits == seen.count || (best.hits >= 3 && best.hits * 10 >= seen.count * 3) else { return nil }
        return PDFFigureSource(
            page: best.page, pageUnitsPerPoint: best.scale,
            place: CGAffineTransform(a: best.scale, b: 0, c: 0, d: -best.scale, tx: best.tx, ty: best.ty),
            frame: region.frame, residual: best.error / CGFloat(best.hits)
        )
    }

    /// Least squares for page = scale · (x, −y) + offset, dropping the worst line while it sits far off.
    static func fit(_ anchors: [(screen: CGPoint, page: CGPoint)]) -> (scale: CGFloat, tx: CGFloat, ty: CGFloat, residual: CGFloat)? {
        var set = anchors
        while set.count >= 2 {
            let n = CGFloat(set.count)
            let sx = set.map(\.screen.x).reduce(0, +) / n, sy = set.map(\.screen.y).reduce(0, +) / n
            let px = set.map(\.page.x).reduce(0, +) / n, py = set.map(\.page.y).reduce(0, +) / n
            var numerator: CGFloat = 0, denominator: CGFloat = 0
            for a in set {
                let dx = a.screen.x - sx, dy = a.screen.y - sy
                numerator += dx * (a.page.x - px) - dy * (a.page.y - py)
                denominator += dx * dx + dy * dy
            }
            guard denominator > 1 else { return nil }
            let scale = numerator / denominator
            guard scale > 0.2, scale < 5 else { return nil }
            let tx = px - scale * sx, ty = py + scale * sy
            let errors = set.map { a -> CGFloat in
                let x = scale * a.screen.x + tx, y = -scale * a.screen.y + ty
                return hypot(x - a.page.x, y - a.page.y)
            }
            let rms = sqrt(errors.map { $0 * $0 }.reduce(0, +) / n)
            if rms <= 4 { return (scale, tx, ty, rms) }
            guard set.count > 2, let worst = errors.enumerated().max(by: { $0.element < $1.element })?.offset else { return nil }
            set.remove(at: worst)
        }
        return nil
    }

    fileprivate static func normalized(_ text: String) -> String {
        String(text.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }
}

/// A page's characters reduced to letters and digits, with where each is, so a line the Mac read
/// (with different spacing, hyphens, ligatures) is found in it.
private nonisolated final class PageText: @unchecked Sendable {
    private let normalized: [Character]
    private let indices: [Int]
    private let page: PDFPage

    private nonisolated(unsafe) static let cache = NSMapTable<PDFPage, PageText>(keyOptions: .weakMemory, valueOptions: .strongMemory)

    static func of(_ page: PDFPage) -> PageText {
        if let cached = cache.object(forKey: page) { return cached }
        let made = PageText(page)
        cache.setObject(made, forKey: page)
        return made
    }

    private init(_ page: PDFPage) {
        self.page = page
        var characters: [Character] = [], map: [Int] = []
        let ns = (page.string ?? "") as NSString
        for index in 0..<ns.length {
            let scalar = ns.substring(with: NSRange(location: index, length: 1)).lowercased()
            for character in scalar where character.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) }) {
                characters.append(character)
                map.append(index)
            }
        }
        normalized = characters
        indices = map
    }

    /// The page box of `line`, when it is on the page exactly once.
    func bounds(ofLine line: String) -> CGRect? {
        let needle = Array(PDFFigureSource.normalizedForSearch(line))
        guard needle.count >= 8, normalized.count >= needle.count else { return nil }
        var found: [Int] = []
        var start = 0
        let last = normalized.count - needle.count
        while start <= last, found.count < 2 {
            if normalized[start] == needle[0], Array(normalized[start..<start + needle.count]) == needle { found.append(start); start += needle.count } else { start += 1 }
        }
        guard found.count == 1, let from = found.first else { return nil }
        let first = indices[from], final = indices[from + needle.count - 1]
        var box = CGRect.null
        for index in first...final {
            let rect = page.characterBounds(at: index)
            if rect.width > 0, rect.height > 0 { box = box.union(rect) }
        }
        // A line that wraps in the PDF is no anchor: it is taller than a line.
        return box.isNull || box.height > 40 ? nil : box
    }
}

extension PDFFigureSource {
    fileprivate static func normalizedForSearch(_ text: String) -> String { normalized(text) }
}
