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

    /// Where a page sits on screen, from lines of text that were read on the screen (global points, top-left origin).
    struct Placement {
        let page: PDFPage
        let pageUnitsPerPoint: CGFloat
        /// Screen (global, top-left) → page (y up).
        let place: CGAffineTransform
        let residual: CGFloat
        let anchors: Int

        /// Page (y up) → screen.
        var toScreen: CGAffineTransform { place.inverted() }
    }

    /// The page of `document` that holds most of `lines`, and the straight scaling that puts them where they are in it.
    /// The Mac's reading of a screen is rough (accents dropped, a letter wrong, a line cut short), so a line is
    /// matched to the page's line it most resembles, and the pairs that don't agree on one scaling are dropped.
    /// `pages`: the only page indices tried (a spread's other page), in order; nil for every page.
    static func place(lines wanted: [QuestionLocator.Line], in document: PDFDocument, pages: [Int]? = nil) -> Placement? {
        let seen = wanted.map { (line: $0, key: fold($0.text)) }.filter { $0.key.count >= 10 }
        guard seen.count >= 3 else { diagnostic = "lines \(seen.count)"; return nil }
        var best: (page: PDFPage, anchors: [(screen: CGPoint, page: CGPoint)])?
        let seenKeys = seen.map { LineKey($0.key) }
        // The page placed last is tried first: a page most of whose lines are on the screen is the one, and the
        // others are not searched (a dense text page made this take 4 s with every page of a long exam compared).
        let hint = lastPlacedPage.flatMap { $0.document === document ? document.index(for: $0) : nil }
        let all = Array(0..<document.pageCount)
        let order = pages?.filter { all.contains($0) } ?? hint.map { first in [first] + all.filter { $0 != first } } ?? all
        let enough = max(4, Int((Double(seen.count) * 0.6).rounded(.up)))
        for index in order {
            guard let page = document.page(at: index) else { continue }
            let pageData = PageLines.of(page)
            let pageLines = pageData.lines
            guard pageLines.count >= 3 else { continue }
            var anchors: [(CGPoint, CGPoint)] = []
            for (offset, (line, _)) in seen.enumerated() {
                guard let match = lineMatch(seenKeys[offset], among: pageData.matchKeys) else { continue }
                let rect = pageLines[match.index].rect
                // A line read whole or as its start is pinned by its left edge; its end, by its right edge.
                anchors.append(match.edge == .end
                    ? (CGPoint(x: line.rect.maxX, y: line.rect.midY), CGPoint(x: rect.maxX, y: rect.midY))
                    : (CGPoint(x: line.rect.minX, y: line.rect.midY), CGPoint(x: rect.minX, y: rect.midY)))
            }
            if anchors.count > (best?.anchors.count ?? 2) { best = (page, anchors) }
            if anchors.count >= enough { break }
        }
        diagnostic = "lines \(seen.count), best page anchors \(best?.anchors.count ?? 0)"
        guard let best, best.anchors.count >= 3 else { return nil }
        guard let fit = fit(best.anchors), fit.used >= 3 else { diagnostic += ", no straight fit"; return nil }
        lastPlacedPage = best.page
        return Placement(
            page: best.page, pageUnitsPerPoint: fit.scale,
            place: CGAffineTransform(a: fit.scale, b: 0, c: 0, d: -fit.scale, tx: fit.tx, ty: fit.ty),
            residual: fit.residual, anchors: fit.used
        )
    }

    /// Which part of a page line a line read on the screen is.
    enum LineEdge: Equatable { case whole, start, end }

    /// The page line (by index in `keys`) that the folded line `key` read on the screen is, and which part of it.
    /// Alike enough, and clearly more than the next line (a repeated line is no anchor). A line the page has whole
    /// may come in pieces from the Mac's reading («6) (3.0) Seja A E M (R) … tr (A3» and «e tr (A3) = tr (A ).
    /// Mostre que», a page line apart, each too short for it): when nothing matches whole, a piece is matched to
    /// the start or the end of a page line, by the same measures. A sparse page (MAP2's last: two questions, four
    /// lines) has its third anchor so.
    static func lineMatch(_ key: String, among keys: [String]) -> (index: Int, edge: LineEdge)? {
        lineMatch(LineKey(key), among: keys.map(LineKey.init))
    }

    /// The page placed by the last click, searched first on the next.
    nonisolated(unsafe) private static var lastPlacedPage: PDFPage?

    /// Below this a line is nothing like another: never the best match (≥ 0.72) nor close enough to it (0.08) to
    /// make it ambiguous, so its exact score is not worked out.
    private static let scoreFloor = 0.64

    static func lineMatch(_ key: LineKey, among keys: [LineKey]) -> (index: Int, edge: LineEdge)? {
        func best(_ score: (LineKey) -> Double) -> (index: Int, score: Double, second: Double)? {
            var top: (index: Int, score: Double)?
            var second = 0.0
            for (index, candidate) in keys.enumerated() {
                let value = score(candidate)
                if value > (top?.score ?? 0) { second = top?.score ?? 0; top = (index, value) } else if value > second { second = value }
            }
            return top.map { ($0.index, $0.score, second) }
        }
        func accepted(_ found: (index: Int, score: Double, second: Double)?) -> Int? {
            guard let found, found.score >= 0.72, found.score - found.second >= 0.08 else { return nil }
            return found.index
        }
        if let index = accepted(best({ boundedSimilarity(key.bytes, $0.bytes, keyCounts: key.counts, otherCounts: $0.counts) })) {
            return (index, .whole)
        }
        guard key.bytes.count >= 12 else { return nil }
        func piece(_ candidate: LineKey, _ edge: LineEdge) -> Double {
            guard candidate.bytes.count > key.bytes.count else { return 0 }
            let part = edge == .start ? Array(candidate.bytes.prefix(key.bytes.count)) : Array(candidate.bytes.suffix(key.bytes.count))
            return boundedSimilarity(key.bytes, part, keyCounts: key.counts, otherCounts: nil)
        }
        let start = best { piece($0, .start) }, end = best { piece($0, .end) }
        if (start?.score ?? 0) >= (end?.score ?? 0) {
            return accepted(start).map { ($0, .start) }
        }
        return accepted(end).map { ($0, .end) }
    }

    /// A folded line ready to compare: its bytes, and how many of each letter and digit it has.
    struct LineKey {
        let bytes: [UInt8]
        let counts: [Int16]
        init(_ key: String) {
            bytes = Array(key.utf8)
            counts = LineKey.counts(of: bytes)
        }
        static func counts(of bytes: [UInt8]) -> [Int16] {
            var counts = [Int16](repeating: 0, count: 37)
            for byte in bytes {
                switch byte {
                case 48...57: counts[Int(byte) - 48] += 1
                case 97...122: counts[Int(byte) - 87] += 1
                case 65...90: counts[Int(byte) - 55] += 1
                default: counts[36] += 1
                }
            }
            return counts
        }
    }

    /// `similarity`, but 0 for anything under `scoreFloor`, found without the whole edit distance: lines whose
    /// letters alone differ by more than allowed are set aside at once, and the distance stops once it is too far.
    static func boundedSimilarity(_ x: [UInt8], _ y: [UInt8], keyCounts: [Int16], otherCounts: [Int16]?) -> Double {
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        let longer = max(x.count, y.count)
        guard Double(min(x.count, y.count)) / Double(longer) >= 0.6 else { return 0 }
        let allowed = Int((1 - scoreFloor) * Double(longer))
        // Each edit changes the letter counts by at most one up and one down: the larger side is a lower bound.
        let other = otherCounts ?? LineKey.counts(of: y)
        var more = 0, fewer = 0
        for index in 0..<37 {
            let difference = Int(keyCounts[index]) - Int(other[index])
            if difference > 0 { more += difference } else { fewer -= difference }
        }
        guard max(more, fewer) <= allowed else { return 0 }
        let distance = x.withUnsafeBufferPointer { a in
            y.withUnsafeBufferPointer { b in boundedDistance(a, b, limit: allowed) }
        }
        guard let distance else { return 0 }
        let score = 1 - Double(distance) / Double(longer)
        return score >= scoreFloor ? score : 0
    }

    /// The edit distance, or nil once every way through is past `limit`.
    private static func boundedDistance(_ a: UnsafeBufferPointer<UInt8>, _ b: UnsafeBufferPointer<UInt8>, limit: Int) -> Int? {
        let width = b.count + 1
        let previous = UnsafeMutablePointer<Int>.allocate(capacity: width), row = UnsafeMutablePointer<Int>.allocate(capacity: width)
        defer { previous.deallocate(); row.deallocate() }
        for j in 0..<width { previous[j] = j }
        var last = previous, current = row
        for i in 1...a.count {
            current[0] = i
            var smallest = i
            let ai = a[i - 1]
            for j in 1..<width {
                let substitution = last[j - 1] + (ai == b[j - 1] ? 0 : 1)
                let value = min(substitution, min(last[j], current[j - 1]) + 1)
                current[j] = value
                if value < smallest { smallest = value }
            }
            if smallest > limit { return nil }
            swap(&last, &current)
        }
        return last[b.count] <= limit ? last[b.count] : nil
    }

    /// Letters and digits only, accents and case gone: what a rough reading and the page's text have in common.
    static func fold(_ text: String) -> String {
        String(text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).unicodeScalars
            .filter { $0.isASCII && CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    /// 1 for equal strings, 0 for nothing alike: one minus the edit distance over the longer length.
    static func similarity(_ a: String, _ b: String) -> Double {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        // A line far shorter or longer than the other is not it.
        guard Double(min(x.count, y.count)) / Double(max(x.count, y.count)) >= 0.6 else { return 0 }
        var previous = Array(0...y.count)
        for i in 1...x.count {
            var row = [i] + [Int](repeating: 0, count: y.count)
            for j in 1...y.count {
                row[j] = min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            previous = row
        }
        return 1 - Double(previous[y.count]) / Double(max(x.count, y.count))
    }

    private static func resolveByText(region: QuestionRegion, wanted: [QuestionLocator.Line], in document: PDFDocument) -> PDFFigureSource? {
        guard let placement = place(lines: wanted, in: document) else { return nil }
        return PDFFigureSource(
            page: placement.page, pageUnitsPerPoint: placement.pageUnitsPerPoint, place: placement.place,
            frame: region.frame, residual: placement.residual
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
    static func fit(_ anchors: [(screen: CGPoint, page: CGPoint)]) -> (scale: CGFloat, tx: CGFloat, ty: CGFloat, residual: CGFloat, used: Int)? {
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
            if rms <= 4 { return (scale, tx, ty, rms, set.count) }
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


/// The text lines of a page, each with its box and its letters and digits alone, to match a rough reading against.
private nonisolated final class PageLines: @unchecked Sendable {
    let lines: [(key: String, rect: CGRect)]
    /// `lines`' keys, ready for `PDFFigureSource.lineMatch`.
    let matchKeys: [PDFFigureSource.LineKey]
    private nonisolated(unsafe) static let cache = NSMapTable<PDFPage, PageLines>(keyOptions: .weakMemory, valueOptions: .strongMemory)

    static func of(_ page: PDFPage) -> PageLines {
        if let cached = cache.object(forKey: page) { return cached }
        let made = PageLines(page)
        cache.setObject(made, forKey: page)
        return made
    }

    private init(_ page: PDFPage) {
        var found: [(String, CGRect)] = []
        if let whole = page.selection(for: page.bounds(for: .mediaBox)) {
            for line in whole.selectionsByLine() {
                let key = PDFFigureSource.fold(line.string ?? "")
                let rect = line.bounds(for: page)
                if key.count >= 10, rect.width > 8 { found.append((key, rect)) }
            }
        }
        lines = found
        matchKeys = found.map { PDFFigureSource.LineKey($0.0) }
    }
}

extension PDFFigureSource {
    /// `page` placed beside `placement`'s page from geometry alone: Preview shows a spread's two pages at one scale,
    /// side by side with their tops level. At a small zoom the Mac's reading of the other page is too rough to match
    /// by text (Português 639 at 9-point lines: «Rofrfa duas situaO85 obswvadas»), but each line still sits at its
    /// page line's height and starts at its left edge: the lines are paired by height, and the left edges that agree
    /// give where the page starts. Nil when fewer than three agree.
    static func placeBeside(lines: [QuestionLocator.Line], besides placement: Placement, page: PDFPage) -> Placement? {
        let scale = placement.pageUnitsPerPoint
        let placed = placement.page.bounds(for: .mediaBox), box = page.bounds(for: .mediaBox)
        let ty = placement.place.ty + (box.maxY - placed.maxY)
        let pageLines = PageLines.of(page).lines.map(\.rect)
        guard pageLines.count >= 3 else { return nil }
        var offsets: [CGFloat] = []
        for line in lines where line.rect.width > 20 {
            let y = -scale * line.rect.midY + ty
            let near = pageLines.filter { abs($0.midY - y) <= max(2, $0.height * 0.5) }
            guard near.count == 1, let rect = near.first else { continue }
            offsets.append(rect.minX - scale * line.rect.minX)
        }
        guard offsets.count >= 3 else { return nil }
        offsets.sort()
        // The largest group within 4 page units of each other: the lines read from their start.
        var group = ArraySlice<CGFloat>()
        var low = 0
        for high in offsets.indices {
            while offsets[high] - offsets[low] > 4 { low += 1 }
            if high - low + 1 > group.count { group = offsets[low...high] }
        }
        guard group.count >= 3, Double(group.count) >= Double(offsets.count) * 0.4 else { return nil }
        let tx = group[group.startIndex + group.count / 2]
        let residual = group.map { abs($0 - tx) }.reduce(0, +) / CGFloat(group.count)
        return Placement(
            page: page, pageUnitsPerPoint: scale,
            place: CGAffineTransform(a: scale, b: 0, c: 0, d: -scale, tx: tx, ty: ty),
            residual: residual, anchors: group.count
        )
    }
}
