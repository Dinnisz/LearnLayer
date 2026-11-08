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
    /// The numbered part tapped ("2.1") when the question has parts: the
    /// region and picture are that part, under the statement it shares.
    var part: String? = nil
    /// Where the picture is shown: the region's, or for a part under its
    /// statement the stacked pictures' size (nil when it is the region's).
    var displayFrame: CGRect? = nil
    /// A figure, a graph or a table is drawn in it.
    let hasFigure: Bool
    /// Its text as read from the picture, line by line.
    let text: String
    /// The region alone as a JPEG: what the question needs, not the window.
    let picture: Data?
    /// Where its figures are in the picture, as shares of its width and height (top-left origin).
    var figureBoxes: [CGRect] = []
    /// The text lines inside the region, in global points (top-left origin): fixed points to
    /// find the same lines in the PDF it comes from.
    var lines: [QuestionLocator.Line] = []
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
        let p = CGPoint(x: point.x - window.minX, y: point.y - window.minY)
        guard size.width > 40, size.height > 40, let ink = InkMap(image, size: size, around: p.x) else { return nil }
        let bounds = CGRect(origin: .zero, size: size)
        let knownLocal = known.map { $0.offsetBy(dx: -window.minX, dy: -window.minY).intersection(bounds) }.flatMap { $0.isNull || $0.isEmpty ? nil : $0 }
        let lines = withGutterLabels(readLines(image, size: size, accurate: accurate), in: image, size: size)

        let heights = lines.map(\.rect.height).sorted()
        let lineHeight = heights.isEmpty ? 16 : max(8, heights[heights.count / 2])

        // The question's lines: from its label to the next question's or a
        // new section, in its column; never the exam's header or the footer.
        let band = QuestionBand.select(lines.map { QuestionBand.Line(text: $0.text, rect: $0.rect) }, at: p)
        // Above the first of several numbered questions is the exam's header
        // (title, course, date, instructions, answer table): not a question.
        if band == nil {
            let labelled = lines.filter { QuestionBand.label(of: $0.text) != nil }
            if labelled.count >= 2, labelled.allSatisfy({ $0.rect.minY > p.y }) { return nil }
        }

        // The column's left edge: where the lines near the point start.
        let near = lines.filter { $0.rect.minX <= p.x && abs($0.rect.midY - p.y) < 500 }
        // The page's own edges: the window around it (Preview's dark canvas) is ink to the
        // map, and a crop that reaches it would make the whole crop one "figure".
        let edges = ink.pageEdges(around: p.x)
        let left = max(edges.left ?? 0, band.map { max(0, $0.columnLeft) } ?? max(0, near.map(\.rect.minX).min() ?? (knownLocal?.minX ?? p.x - 200)))
        // past the scroll bar, or the next column; never left of the column's own start
        let pageRight = max(left + 40, min(size.width - 14, band?.columnRight ?? .infinity, edges.right ?? .infinity))

        // A footer (page number) is never part of it.
        let footerTop = band?.footer ?? lines.filter { QuestionBand.isFooter($0.text) && $0.rect.minY > p.y }.map(\.rect.minY).min()

        let start = band.flatMap { b in lines.first { $0.rect.minY == b.top } }
        var top: CGFloat
        if let band {
            top = band.top - lineHeight * 0.4
        } else {
            top = ink.blockTop(from: min(p.y, knownLocal?.minY ?? p.y), gap: 2.5 * lineHeight, x: left...pageRight)
        }

        var bottom: CGFloat
        if let end = band?.end {
            bottom = end - lineHeight * 0.3
        } else {
            let from = max(p.y, knownLocal?.maxY ?? p.y)
            // The last question of a page runs to its last ink: a wide gap (a figure's rows) does not end it.
            bottom = ink.blockBottom(from: from, gap: (band == nil ? 2.5 : 6) * lineHeight, x: left...pageRight)
        }
        if let footerTop, footerTop > p.y { bottom = min(bottom, footerTop - lineHeight * 0.3) }
        bottom = max(bottom, min(size.height, p.y + lineHeight))
        top = max(0, min(top, p.y - lineHeight))

        // A span that is most of the page (a missed label, ink that never
        // breaks) or a sliver (a line cut off): look at the text's own blocks
        // around the click instead, bridging the figures in between.
        if QuestionBand.isSuspect(top: top, bottom: bottom, pageHeight: size.height, lineHeight: lineHeight) {
            let plain = lines.map { QuestionBand.Line(text: $0.text, rect: $0.rect) }
            let columnBox = CGRect(x: left - lineHeight, y: 0, width: pageRight - left + lineHeight, height: size.height)
            let wide = ink.figures(in: columnBox, excluding: lines.map { $0.rect.insetBy(dx: -2, dy: -lineHeight * 0.25) })
            if let block = QuestionBand.segment(plain, at: p, pageHeight: size.height, figures: wide) {
                let tooBig = bottom - top > size.height * QuestionBand.maxPageShare
                let blockHeight = block.bottom - block.top
                if tooBig ? blockHeight < bottom - top : blockHeight > bottom - top {
                    top = max(0, block.top - lineHeight * 0.4)
                    bottom = max(min(size.height, block.bottom + lineHeight * 0.3), min(size.height, p.y + lineHeight))
                    if let footerTop, footerTop > p.y { bottom = min(bottom, footerTop - lineHeight * 0.3) }
                    top = max(0, min(top, p.y - lineHeight))
                }
            }
        }

        // The column's right edge: where its text ends. Lines starting far
        // to the right are a sidebar or an ad, not the question.
        // A line far to the right on the row of one in the column (the last
        // option of "(A) … (B) … (C) … (D) …") is still the question's.
        let nearLeft = lines.filter { $0.rect.minX <= left + 0.6 * (size.width - left) }
        let column = lines.filter { line in
            line.rect.midY >= top && line.rect.midY <= bottom
                && (line.rect.minX <= left + 0.6 * (size.width - left) || QuestionBand.isOption(line.text)
                    || nearLeft.contains { abs($0.rect.midY - line.rect.midY) < lineHeight * 0.6 && $0.rect.maxX < line.rect.minX })
        }
        let textRight = column.map(\.rect.maxX).max() ?? pageRight
        let right = min(pageRight, textRight + 2 * lineHeight)

        // Figures: ink in the band that no text line explains. A filled
        // button or a highlighted row around text is not one.
        let textRects = lines.map { $0.rect.insetBy(dx: -2, dy: -lineHeight * 0.25) }
        let notButtons: ([CGRect]) -> [CGRect] = { found in
            found.filter { figure in !(figure.height <= 3 * lineHeight && lines.contains { $0.rect.intersects(figure) }) }
        }
        // Searched to the column's edge: a figure often reaches past the text.
        var figures = notButtons(ink.figures(in: CGRect(x: left - lineHeight, y: top, width: pageRight - left + lineHeight, height: bottom - top), excluding: textRects))
        // "Considere a figura…" with no figure in it: the figure is shared,
        // above (a group's statement); reach up to the nearest one.
        if figures.isEmpty, wantsFigure {
            let previous = lines.filter { QuestionBand.label(of: $0.text) != nil && $0.rect.minX <= left + 3 * lineHeight }
                .last { $0.rect.minY < (start?.rect.minY ?? top) - 1 }
            let ceiling = max(previous?.rect.maxY ?? 0, top - size.height * 0.8)
            let above = notButtons(ink.figures(in: CGRect(x: left - lineHeight, y: ceiling, width: right - left + lineHeight, height: top - ceiling), excluding: textRects))
            if let nearest = above.max(by: { $0.maxY < $1.maxY }) {
                top = nearest.minY - 6
                figures = [nearest]
            }
        }

        figures = Self.consolidated(figures, lines: lines.map { ($0.text, $0.rect) }, lineHeight: lineHeight)

        // Its width: the ink in the band.
        var region = ink.inkBounds(in: CGRect(x: max(0, left - lineHeight), y: top, width: right - max(0, left - lineHeight), height: bottom - top)) ?? CGRect(x: left, y: top, width: right - left, height: bottom - top)
        if let figureRight = figures.map(\.maxX).max(), figureRight > region.maxX {
            region.size.width = figureRight - region.minX
        }
        // Labels drawn beside a figure ("a", "1 kΩ") sit just past it.
        let besideFigures = lines.filter { line in figures.contains { $0.insetBy(dx: -2 * lineHeight, dy: -4).intersects(line.rect) } }
        if let labelRight = besideFigures.map(\.rect.maxX).max(), labelRight > region.maxX, labelRight <= pageRight {
            region.size.width = labelRight - region.minX
        }
        // Down to its last ink, not the blank space under it.
        let inkBottom = min(bottom, region.maxY + 8)
        region = CGRect(x: region.minX - 8, y: top, width: region.width + 16, height: max(inkBottom, min(bottom, p.y + lineHeight)) - top).intersection(bounds)
        guard region.width > 20, region.height > 10 else { return nil }

        let inside = lines.filter { line in
            region.contains(CGPoint(x: line.rect.midX, y: line.rect.midY)) && !(footerTop.map { line.rect.minY >= $0 - 1 } ?? false)
        }
        // Words inside the figure itself (a circuit's "1 kΩ", "a", "b") are
        // part of the drawing, not of the statement: keep options and labels.
        let drawn = figures.map { $0.insetBy(dx: -4, dy: -4) }
        let prose = inside.filter { line in
            QuestionBand.label(of: line.text) != nil || QuestionBand.isOption(line.text)
                || !drawn.contains { $0.intersects(line.rect) && line.text.count <= 14 }
        }
        var crops = [region]
        var figuresPerCrop = [figures]
        var text = readingOrder(prose, lineHeight: lineHeight)
        var hasFigure = !figures.isEmpty
        // A numbered part (2.1) is cropped alone; what its siblings share (the
        // statement, a function's definition, a figure) goes above it.
        if band?.part != nil, let stemBox = band?.stemFrame {
            let box = CGRect(x: max(0, left - lineHeight), y: max(0, stemBox.minY - lineHeight * 0.4), width: pageRight - max(0, left - lineHeight), height: min(stemBox.maxY - lineHeight * 0.7, region.minY - 1) - max(0, stemBox.minY - lineHeight * 0.4))
            if let found = ink.inkBounds(in: box), box.height > lineHeight {
                let stem = CGRect(x: min(found.minX, region.minX) - 8, y: box.minY, width: max(found.maxX, region.maxX) - min(found.minX, region.minX) + 16, height: min(found.maxY + 6, box.maxY) - box.minY).intersection(bounds)
                crops.insert(stem, at: 0)
                let stemLines = lines.filter { stem.contains(CGPoint(x: $0.rect.midX, y: $0.rect.midY)) }
                text = readingOrder(stemLines, lineHeight: lineHeight) + "\n" + text
                let stemFigures = Self.consolidated(notButtons(ink.figures(in: stem, excluding: textRects)), lines: lines.map { ($0.text, $0.rect) }, lineHeight: lineHeight)
                figuresPerCrop.insert(stemFigures, at: 0)
                hasFigure = hasFigure || !stemFigures.isEmpty
            }
        }
        return QuestionRegion(
            frame: region.offsetBy(dx: window.minX, dy: window.minY),
            label: band?.label,
            part: band?.part,
            displayFrame: crops.count > 1
                ? CGRect(x: crops[0].minX + window.minX, y: crops[0].minY + window.minY,
                         width: crops.map(\.width).max() ?? 0, height: crops.map(\.height).reduce(0, +) + 8)
                : nil,
            hasFigure: hasFigure,
            text: text,
            picture: jpeg(of: image, cropping: crops, windowSize: size),
            figureBoxes: shares(of: figuresPerCrop, in: crops),
            lines: inside.map { QuestionLocator.Line(text: $0.text, rect: $0.rect.offsetBy(dx: window.minX, dy: window.minY)) }
        )
    }

    /// The ink the Mac found as figures, made whole: a box grows to hold the short labels beside it ("CLK", "Q1",
    /// "X" sit just left of a waveform), and boxes that overlap, or stack with only a label between them, are one
    /// figure. Statement text and option letters keep separate figures apart.
    static func consolidated(_ found: [CGRect], lines: [(text: String, rect: CGRect)], lineHeight: CGFloat) -> [CGRect] {
        guard !found.isEmpty else { return found }
        func isLabel(_ text: String) -> Bool {
            text.count <= 14 && QuestionBand.label(of: text) == nil && !QuestionBand.isOption(text)
        }
        func blocked(between a: CGRect, and b: CGRect) -> Bool {
            let strip = CGRect(x: min(a.minX, b.minX), y: min(a.maxY, b.maxY), width: max(a.maxX, b.maxX) - min(a.minX, b.minX), height: max(0, max(a.minY, b.minY) - min(a.maxY, b.maxY)))
            return lines.contains { !isLabel($0.text) && $0.rect.intersects(strip) }
        }
        var boxes = found
        for index in boxes.indices {
            for _ in 0..<5 {
                let box = boxes[index]
                for line in lines where isLabel(line.text) {
                    let rowOverlap = line.rect.maxY > box.minY - 0.3 * lineHeight && line.rect.minY < box.maxY + 0.3 * lineHeight
                    let gap = max(box.minX - line.rect.maxX, line.rect.minX - box.maxX)
                    if rowOverlap, gap < 3 * lineHeight { boxes[index] = boxes[index].union(line.rect) }
                    // A name under or over a waveform whose own line was too faint to count ("Q1", "Q0").
                    let columnOverlap = line.rect.maxX > box.minX && line.rect.minX < box.maxX
                    let rise = max(box.minY - line.rect.maxY, line.rect.minY - box.maxY)
                    if columnOverlap, rise > 0, rise < 4 * lineHeight, !rowOverlap, line.text.count <= 8, line.rect.minX < box.minX + 0.3 * box.width,
                       !blocked(between: box, and: line.rect) {
                        boxes[index] = boxes[index].union(line.rect)
                    }
                }
            }
        }
        var merged = true
        while merged {
            merged = false
            outer: for i in boxes.indices {
                for j in boxes.indices where j > i {
                    let a = boxes[i], b = boxes[j]
                    let overlapping = a.insetBy(dx: -2, dy: -2).intersects(b)
                    let shared = min(a.maxX, b.maxX) - max(a.minX, b.minX)
                    let stacked = shared > 0.3 * min(a.width, b.width)
                        && max(a.minY, b.minY) - min(a.maxY, b.maxY) <= 2.5 * lineHeight && !blocked(between: a, and: b)
                    if overlapping || stacked {
                        boxes[i] = a.union(b)
                        boxes.remove(at: j)
                        merged = true
                        break outer
                    }
                }
            }
        }
        return boxes
    }

    /// The figures as shares of the stacked picture (see `jpeg`): the crops one under another, 8 points apart.
    private static func shares(of figures: [[CGRect]], in crops: [CGRect]) -> [CGRect] {
        guard !crops.isEmpty, figures.count == crops.count else { return [] }
        let gap: CGFloat = crops.count > 1 ? 8 : 0
        let width = crops.map(\.width).max() ?? 1
        let height = crops.map(\.height).reduce(0, +) + gap * CGFloat(crops.count - 1)
        guard width > 0, height > 0 else { return [] }
        var found: [CGRect] = []
        var top: CGFloat = 0
        for (crop, inCrop) in zip(crops, figures) {
            for figure in inCrop {
                let part = figure.intersection(crop)
                guard !part.isNull, part.width > 4, part.height > 4 else { continue }
                found.append(CGRect(
                    x: (part.minX - crop.minX) / width, y: (top + part.minY - crop.minY) / height,
                    width: part.width / width, height: part.height / height
                ))
            }
            top += crop.height + gap
        }
        return found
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

    /// Numbers set apart in a margin column ("1." far left of "Um corpo de massa…") are often dropped by the
    /// page-wide reading, which kept one of them: the strip of that margin is read again on its own, enlarged,
    /// and each number found there is added as a line of its own. Without them a question runs on into the next.
    static func withGutterLabels(_ lines: [Line], in image: CGImage, size: CGSize) -> [Line] {
        let lone = lines.filter { $0.text.trimmingCharacters(in: .whitespaces).range(of: #"^\(?\d{1,2}[.)]$"#, options: .regularExpression) != nil }
        guard let first = lone.first, size.width > 0 else { return lines }
        // The text column: lines starting right of the margin numbers, on a number's row.
        let textStart = lines.filter { $0.rect.minX > first.rect.maxX + 4 && abs($0.rect.midY - first.rect.midY) < first.rect.height }
            .map(\.rect.minX).min()
        guard let textStart else { return lines }
        let left = max(0, lone.map(\.rect.minX).min()! - 8), right = textStart - 2
        guard right - left >= 8 else { return lines }
        let scale = CGFloat(image.width) / size.width
        let strip = CGRect(x: left * scale, y: 0, width: (right - left) * scale, height: CGFloat(image.height)).integral
        guard let cropped = image.cropping(to: strip), let enlarged = Self.enlarged(cropped, by: 3) else { return lines }
        let found = readLines(enlarged, size: CGSize(width: right - left, height: size.height), accurate: true)
        var out = lines
        for line in found {
            let text = line.text.trimmingCharacters(in: .whitespaces)
            guard text.range(of: #"^\(?\d{1,2}[.)]$"#, options: .regularExpression) != nil else { continue }
            let rect = line.rect.offsetBy(dx: left, dy: 0)
            if out.contains(where: { $0.rect.intersects(rect.insetBy(dx: 1, dy: 1)) }) { continue }
            out.append(Line(text: text, rect: rect))
        }
        return out
    }

    private static func enlarged(_ image: CGImage, by factor: Int) -> CGImage? {
        let width = image.width * factor, height = image.height * factor
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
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

    /// The start of a whole question ("Questão 2", "3."), as `QuestionBand` reads it.
    static func label(of text: String) -> String? { QuestionBand.label(of: text) }

    // MARK: Picture

    /// The picture on white: a transparent background would read as black.
    static func opaque(_ image: CGImage) -> CGImage {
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

    /// The regions cropped from the picture and stacked, at most 1400 pixels wide or high.
    private static func jpeg(of image: CGImage, cropping regions: [CGRect], windowSize: CGSize) -> Data? {
        let scale = CGFloat(image.width) / windowSize.width
        let pieces = regions.compactMap { region in
            image.cropping(to: CGRect(x: region.minX * scale, y: region.minY * scale, width: region.width * scale, height: region.height * scale).integral)
        }
        guard !pieces.isEmpty else { return nil }
        let gap = pieces.count > 1 ? Int(8 * scale) : 0
        let width = pieces.map(\.width).max() ?? 0
        let height = pieces.map(\.height).reduce(0, +) + gap * (pieces.count - 1)
        let shrink = min(1, 1400 / CGFloat(max(width, height)))
        let outWidth = max(1, Int(CGFloat(width) * shrink)), outHeight = max(1, Int(CGFloat(height) * shrink))
        guard let context = CGContext(
            data: nil, width: outWidth, height: outHeight, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: outWidth, height: outHeight))
        context.interpolationQuality = .high
        var y = CGFloat(outHeight)
        for piece in pieces {
            let h = CGFloat(piece.height) * shrink
            y -= h
            context.draw(piece, in: CGRect(x: 0, y: y, width: CGFloat(piece.width) * shrink, height: h))
            y -= CGFloat(gap) * shrink
        }
        guard let output = context.makeImage() else { return nil }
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

    /// `around`: the page's background is read from the columns near that x, not the whole
    /// window: a dark canvas around a white page (Preview) would otherwise be the background,
    /// and the whole page "ink".
    init?(_ image: CGImage, size: CGSize, around x: CGFloat? = nil) {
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
        let strip = x.map { max(0, Int($0) - 120)...min(width - 1, Int($0) + 120) } ?? 0...(width - 1)
        for row in 0..<height {
            for column in stride(from: strip.lowerBound, through: strip.upperBound, by: 3) { counts[Int(buffer[row * width + column])] += 1 }
        }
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

    /// The page's left and right edges around `x`: the nearest column on each side that is ink
    /// over nearly the whole window's height (the canvas around a page, a scroll bar, a rule).
    /// The column itself is the edge, so a crop can stop one point short of it.
    func pageEdges(around x: CGFloat) -> (left: CGFloat?, right: CGFloat?) {
        let start = min(width - 1, max(0, Int(x)))
        func isEdge(_ column: Int) -> Bool {
            var inked = 0, total = 0
            for row in stride(from: 0, to: height, by: 3) {
                total += 1
                if isInk(column, row) { inked += 1 }
            }
            return total > 0 && Double(inked) / Double(total) >= 0.9
        }
        var right: CGFloat?
        for column in start..<width where isEdge(column) { right = CGFloat(column) - 1; break }
        var left: CGFloat?
        for column in stride(from: start, through: 0, by: -1) where isEdge(column) { left = CGFloat(column) + 1; break }
        return (left, right)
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
