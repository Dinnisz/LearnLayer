//
//  QuestionRegion.swift
//  LearnLayer
//

import AppKit
import Vision

/// Where a question sits in its window, found on the Mac from a picture of
/// that window: free, local, nothing sent. Its numbering ("3.", "Questão 2")
/// bounds it above and below; blank space bounds it when there is none; ink
/// that isn't text (a circuit, a graph, a table's rules) is its figure.
nonisolated struct QuestionRegion: Sendable {
    /// Global points, top-left origin (as the Accessibility API gives them).
    let frame: CGRect
    /// The label it starts with ("3.", "Questão 2"), when it has one.
    let label: String?
    /// A figure, a graph or a table is drawn in it.
    let hasFigure: Bool
    /// Its text as read from the picture, line by line.
    let text: String
    /// The region alone as a JPEG: what the question needs, not the window.
    let picture: Data?
}

nonisolated enum QuestionLocator {
    /// A line of text read from the picture, in window points (top-left origin).
    struct Line {
        let text: String
        let rect: CGRect
    }

    /// The question around `point` in `image`, a picture of the window at
    /// `window` (global points; the picture can be at any scale).
    /// - known: where the Accessibility API found the question, if it did.
    /// - wantsFigure: its text talks about a figure: look above it too.
    /// - accurate: read the text carefully (it is the only text there is).
    static func locate(
        in picture: CGImage, window: CGRect, at point: CGPoint, known: CGRect?, wantsFigure: Bool, accurate: Bool
    ) -> QuestionRegion? {
        let image = opaque(picture)
        let size = window.size
        guard size.width > 40, size.height > 40, let ink = InkMap(image, size: size) else { return nil }
        let p = CGPoint(x: point.x - window.minX, y: point.y - window.minY)
        let bounds = CGRect(origin: .zero, size: size)
        let knownLocal = known.map { $0.offsetBy(dx: -window.minX, dy: -window.minY).intersection(bounds) }.flatMap { $0.isNull || $0.isEmpty ? nil : $0 }
        let lines = readLines(image, size: size, accurate: accurate)

        let heights = lines.map(\.rect.height).sorted()
        let lineHeight = heights.isEmpty ? 16 : max(8, heights[heights.count / 2])

        // The column's left edge: where the lines near the point start.
        let near = lines.filter { $0.rect.minX <= p.x && abs($0.rect.midY - p.y) < 500 }
        let left = max(0, near.map(\.rect.minX).min() ?? (knownLocal?.minX ?? p.x - 200))
        let pageRight = size.width - 14 // past the scroll bar

        // Question labels at the start of a line, at the column's edge (an
        // indented "1." inside a question is a list item, not a question).
        let labels = lines.filter {
            $0.rect.minX >= left - 2 * lineHeight && $0.rect.minX <= left + 3 * lineHeight && label(of: $0.text) != nil
        }.sorted { $0.rect.minY < $1.rect.minY }
        let sections = lines.filter { isSection($0.text) && $0.rect.minX <= left + 3 * lineHeight }

        let start = labels.last { $0.rect.minY <= p.y + lineHeight * 0.5 }
        var top: CGFloat
        if let start {
            top = start.rect.minY - lineHeight * 0.4
        } else {
            top = ink.blockTop(from: min(p.y, knownLocal?.minY ?? p.y), gap: 2.5 * lineHeight, x: left...pageRight)
        }

        // It ends at the next question (the next number when the numbering
        // can be followed), or at a new section, or at blank space.
        let after = labels.filter { $0.rect.minY > max(p.y, start?.rect.maxY ?? 0) }
        var endLabel = after.first
        if let start, let n = number(in: label(of: start.text)), let next = after.first(where: { number(in: label(of: $0.text)) == n + 1 }) {
            endLabel = next
        }
        let section = sections.first { $0.rect.minY > max(p.y, start?.rect.maxY ?? 0) }
        var bottom: CGFloat
        if let end = [endLabel?.rect.minY, section?.rect.minY].compactMap({ $0 }).min() {
            bottom = end - lineHeight * 0.3
        } else {
            let from = max(p.y, knownLocal?.maxY ?? p.y)
            bottom = ink.blockBottom(from: from, gap: (start == nil ? 2.5 : 4) * lineHeight, x: left...pageRight)
        }
        bottom = max(bottom, min(size.height, p.y + lineHeight))
        top = max(0, min(top, p.y - lineHeight))

        // The column's right edge: where its text ends. Lines starting far
        // to the right are a sidebar or an ad, not the question.
        let column = lines.filter {
            $0.rect.midY >= top && $0.rect.midY <= bottom && $0.rect.minX <= left + 0.6 * (size.width - left)
        }
        let textRight = column.map(\.rect.maxX).max() ?? pageRight
        let right = min(pageRight, textRight + 2 * lineHeight)

        // Figures: ink in the band that no text line explains. A filled
        // button or a highlighted row around text is not one.
        let textRects = lines.map { $0.rect.insetBy(dx: -2, dy: -lineHeight * 0.25) }
        let notButtons: ([CGRect]) -> [CGRect] = { found in
            found.filter { figure in !(figure.height <= 3 * lineHeight && lines.contains { $0.rect.intersects(figure) }) }
        }
        var figures = notButtons(ink.figures(in: CGRect(x: left - lineHeight, y: top, width: right - left + lineHeight, height: bottom - top), excluding: textRects))
        // "Considere a figura…" with no figure in it: the figure is shared,
        // above (a group's statement); reach up to the nearest one.
        if figures.isEmpty, wantsFigure {
            let previous = labels.last { $0.rect.minY < (start?.rect.minY ?? top) - 1 }
            let ceiling = max(previous?.rect.maxY ?? 0, top - size.height * 0.8)
            let above = notButtons(ink.figures(in: CGRect(x: left - lineHeight, y: ceiling, width: right - left + lineHeight, height: top - ceiling), excluding: textRects))
            if let nearest = above.max(by: { $0.maxY < $1.maxY }) {
                top = nearest.minY - 6
                figures = [nearest]
            }
        }

        // Its width: the ink in the band.
        var region = ink.inkBounds(in: CGRect(x: max(0, left - lineHeight), y: top, width: right - max(0, left - lineHeight), height: bottom - top)) ?? CGRect(x: left, y: top, width: right - left, height: bottom - top)
        if let figureRight = figures.map(\.maxX).max(), figureRight > region.maxX {
            region.size.width = figureRight - region.minX
        }
        region = CGRect(x: region.minX - 8, y: top, width: region.width + 16, height: bottom - top).intersection(bounds)
        guard region.width > 20, region.height > 10 else { return nil }

        let inside = lines.filter { region.contains(CGPoint(x: $0.rect.midX, y: $0.rect.midY)) }
        return QuestionRegion(
            frame: region.offsetBy(dx: window.minX, dy: window.minY),
            label: start.flatMap { label(of: $0.text) },
            hasFigure: !figures.isEmpty,
            text: readingOrder(inside, lineHeight: lineHeight),
            picture: jpeg(of: image, cropping: region, windowSize: size)
        )
    }

    // MARK: Text

    /// The lines of text in the picture, in window points.
    static func readLines(_ image: CGImage, size: CGSize, accurate: Bool) -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = accurate ? .accurate : .fast
        if accurate { request.recognitionLanguages = ["pt-PT", "en-US"] }
        request.usesLanguageCorrection = accurate
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox
            let rect = CGRect(
                x: box.minX * size.width, y: (1 - box.maxY) * size.height,
                width: box.width * size.width, height: box.height * size.height
            )
            return Line(text: text, rect: rect)
        }
    }

    /// Lines on the same row joined, rows top to bottom.
    private static func readingOrder(_ lines: [Line], lineHeight: CGFloat) -> String {
        var rows: [[Line]] = []
        for line in lines.sorted(by: { $0.rect.midY < $1.rect.midY }) {
            if let last = rows.last?.first, abs(last.rect.midY - line.rect.midY) < lineHeight * 0.5 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { $0.sorted { $0.rect.minX < $1.rect.minX }.map(\.text).joined(separator: " ") }.joined(separator: "\n")
    }

    /// The start of a whole question: "Pergunta 3", "Questão 2", "3.", "(2)", "I.2)".
    /// Unlike in a document's text, "2.5 m" must not count: a number needs a space after it.
    private static let labelPattern = try! NSRegularExpression(
        pattern: #"^\s*((?:Questão|Questao|Pergunta|Exercício|Exercicio|Problema|Question|Exercise|Problem)\s+\d{1,2}\b|(?:[IVX]+|[Il1]{1,3})\.\s?\d+\)|\(?\d{1,2}[\.\)](?=\s|$))"#
    )

    private static let sectionPattern = try! NSRegularExpression(
        pattern: #"^\s*(?:GRUPO|Grupo|Group|GROUP|Exam|EXAM|Questions|PARTE|Parte|Part|PART|Section|SECTION|Secção|Seccao)\s+(?:[IVX]+|[A-D]|\d{1,2})\b"#
    )

    static func label(of text: String) -> String? {
        guard let match = labelPattern.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) else { return nil }
        return (text as NSString).substring(with: match.range(at: 1))
    }

    private static func isSection(_ text: String) -> Bool {
        sectionPattern.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    /// The question's number in its label ("Questão 4" → 4, "I.2)" → 2).
    private static func number(in label: String?) -> Int? {
        guard let label else { return nil }
        return label.split(whereSeparator: { !$0.isNumber }).last.flatMap { Int($0) }
    }

    // MARK: Picture

    /// The picture on white: a transparent background would read as black.
    private static func opaque(_ image: CGImage) -> CGImage {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return image
        default: break
        }
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return image }
        let all = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(.white)
        context.fill(all)
        context.draw(image, in: all)
        return context.makeImage() ?? image
    }

    /// The region cropped from the picture, at most 1400 pixels wide or high.
    private static func jpeg(of image: CGImage, cropping region: CGRect, windowSize: CGSize) -> Data? {
        let scale = CGFloat(image.width) / windowSize.width
        let pixels = CGRect(x: region.minX * scale, y: region.minY * scale, width: region.width * scale, height: region.height * scale).integral
        guard let cropped = image.cropping(to: pixels) else { return nil }
        let shrink = min(1, 1400 / CGFloat(max(cropped.width, cropped.height)))
        var output = cropped
        if shrink < 1 {
            let width = Int(CGFloat(cropped.width) * shrink), height = Int(CGFloat(cropped.height) * shrink)
            guard let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return nil }
            context.interpolationQuality = .high
            context.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
            guard let smaller = context.makeImage() else { return nil }
            output = smaller
        }
        return NSBitmapImageRep(cgImage: output).representation(using: .jpeg, properties: [.compressionFactor: 0.75])
    }
}

/// The picture in grey, one value per point, and which points are ink
/// (anything clearly unlike the page's background, dark or light mode).
nonisolated struct InkMap {
    let width: Int
    let height: Int
    private let pixels: [UInt8]
    private let background: Int

    init?(_ image: CGImage, size: CGSize) {
        let width = Int(size.width), height = Int(size.height)
        guard width > 0, height > 0 else { return nil }
        self.width = width
        self.height = height
        var buffer = [UInt8](repeating: 0, count: width * height)
        let drawn = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        pixels = buffer
        // The background is the commonest grey.
        var counts = [Int](repeating: 0, count: 256)
        for index in stride(from: 0, to: buffer.count, by: 7) { counts[Int(buffer[index])] += 1 }
        background = counts.indices.max { counts[$0] < counts[$1] } ?? 255
    }

    func isInk(_ x: Int, _ y: Int) -> Bool {
        abs(Int(pixels[y * width + x]) - background) > 40
    }

    private func rowHasInk(_ y: Int, _ x: ClosedRange<CGFloat>) -> Bool {
        let from = max(0, Int(x.lowerBound)), to = min(width - 1, Int(x.upperBound))
        guard from < to else { return false }
        for column in from...to where isInk(column, y) { return true }
        return false
    }

    /// Walks up from `y` through ink until a blank strip `gap` high.
    func blockTop(from y: CGFloat, gap: CGFloat, x: ClosedRange<CGFloat>) -> CGFloat {
        var row = min(height - 1, max(0, Int(y))), blank = 0
        while row > 0 {
            if rowHasInk(row, x) { blank = 0 } else { blank += 1 }
            if CGFloat(blank) >= gap { return CGFloat(row + blank) }
            row -= 1
        }
        return 0
    }

    /// Walks down from `y` through ink until a blank strip `gap` high.
    func blockBottom(from y: CGFloat, gap: CGFloat, x: ClosedRange<CGFloat>) -> CGFloat {
        var row = min(height - 1, max(0, Int(y))), blank = 0
        while row < height - 1 {
            if rowHasInk(row, x) { blank = 0 } else { blank += 1 }
            if CGFloat(blank) >= gap { return CGFloat(row - blank + 1) }
            row += 1
        }
        return CGFloat(height)
    }

    /// The smallest rectangle around the ink in `rect`.
    func inkBounds(in rect: CGRect) -> CGRect? {
        let area = rect.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !area.isNull, area.width >= 1, area.height >= 1 else { return nil }
        var minX = Int.max, maxX = Int.min, minY = Int.max, maxY = Int.min
        for y in stride(from: Int(area.minY), to: Int(area.maxY), by: 2) {
            for x in Int(area.minX)..<Int(area.maxX) where isInk(x, y) {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard minX <= maxX else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 2)
    }

    /// Blocks of ink in `rect` that aren't text: on a grid of 4-point cells,
    /// the connected ink outside `excluding`, kept when it is figure-sized.
    func figures(in rect: CGRect, excluding text: [CGRect]) -> [CGRect] {
        let area = rect.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !area.isNull, area.width >= 8, area.height >= 8 else { return [] }
        let cell = 4
        let columns = Int(area.width) / cell, rows = Int(area.height) / cell
        guard columns > 0, rows > 0 else { return [] }
        let originX = Int(area.minX), originY = Int(area.minY)
        let nearbyText = text.filter { $0.intersects(area) }
        var inked = [Bool](repeating: false, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let x0 = originX + column * cell, y0 = originY + row * cell
                let box = CGRect(x: x0, y: y0, width: cell, height: cell)
                if nearbyText.contains(where: { $0.intersects(box) }) { continue }
                search: for y in y0..<(y0 + cell) {
                    for x in x0..<(x0 + cell) where isInk(x, y) {
                        inked[row * columns + column] = true
                        break search
                    }
                }
            }
        }
        // Connected cells (with diagonals), kept when at least ~40 × 28 points
        // and not a lone rule (an answer line, an underline).
        var seen = [Bool](repeating: false, count: inked.count)
        var found: [CGRect] = []
        for startIndex in inked.indices where inked[startIndex] && !seen[startIndex] {
            var stack = [startIndex], count = 0
            var minC = Int.max, maxC = Int.min, minR = Int.max, maxR = Int.min
            seen[startIndex] = true
            while let index = stack.popLast() {
                count += 1
                let r = index / columns, c = index % columns
                minC = min(minC, c); maxC = max(maxC, c); minR = min(minR, r); maxR = max(maxR, r)
                for dr in -1...1 {
                    for dc in -1...1 where dr != 0 || dc != 0 {
                        let nr = r + dr, nc = c + dc
                        guard nr >= 0, nr < rows, nc >= 0, nc < columns else { continue }
                        let next = nr * columns + nc
                        if inked[next], !seen[next] { seen[next] = true; stack.append(next) }
                    }
                }
            }
            let w = (maxC - minC + 1) * cell, h = (maxR - minR + 1) * cell
            if w >= 40, h >= 28, count >= 12 {
                found.append(CGRect(x: originX + minC * cell, y: originY + minR * cell, width: w, height: h))
            }
        }
        return found
    }
}
