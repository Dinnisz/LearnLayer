//
//  TranscriptionRenderer.swift
//  LearnLayer
//

import AppKit
#if canImport(SwiftMath)
import SwiftMath
#endif

/// A transcribed question typeset in white, like the ink lifted from a page: prose in
/// STIX Two, formulas by SwiftMath, figures as clean crops of only the figure on a white
/// plate. It also answers where things are in what it drew, so the tutor's underlines and
/// marks (made against the transcription, and the crop) land on what the student sees.
@MainActor
final class RenderedQuestion {
    let image: NSImage
    /// The text the highlights are looked up in (`QuestionTranscription.plainText`).
    let plainText: String
    /// The size of the body text, in the image's own points.
    let bodySize: CGFloat

    private struct TextBlock {
        var plainStart: Int
        var plainLength: Int
        var origin: CGPoint
        var layout: NSLayoutManager
        var container: NSTextContainer
        var storage: NSTextStorage
        /// Plain range (within the block) and attributed range of each piece.
        var pieces: [(plain: NSRange, attributed: NSRange)]
    }

    private struct FormulaBlock {
        var plainStart: Int
        var plainLength: Int
        var rect: CGRect
    }

    /// How many figures were redrawn from the PDF's own paths, and how many are crops of the picture.
    private(set) var vectorFigureCount = 0
    private(set) var croppedFigureCount = 0
    private(set) var figureKinds: [String] = []

    private var texts: [TextBlock] = []
    private var formulas: [FormulaBlock] = []
    /// How many formula blocks were typeset (not written out as words).
    var typesetFormulaCount: Int { formulas.count }
    /// A figure crop: where it is in the picture, and where it is drawn.
    private var figures: [(source: CGRect, drawn: CGRect)] = []
    /// Where each block that knows its place in the picture is drawn.
    private var spans: [(source: ClosedRange<Double>, drawn: CGRect)] = []
    /// Each option drawing (A)–(D) by letter, with its label, in the image's points.
    private(set) var optionCellRects: [String: CGRect] = [:]
    /// The printed figures that are not options, in the image's points.
    private(set) var plainFigureRects: [CGRect] = []
    /// The words printed inside a figure drawn from the PDF's own paths ("3 mA", "R2", "a"), where
    /// each is drawn, in the image's points.
    private(set) var figureLabels: [(text: String, rect: CGRect)] = []

    fileprivate init(image: NSImage, plainText: String, bodySize: CGFloat) {
        self.image = image
        self.plainText = plainText
        self.bodySize = bodySize
    }

    // MARK: Where things are

    /// The lines a quote of the transcription's text is on, in the image's points.
    func rects(ofQuote quote: String) -> [CGRect] {
        for range in StatementQuotes.ranges(of: quote, in: plainText) {
            var found: [CGRect] = []
            for formula in formulas where NSIntersectionRange(range, NSRange(location: formula.plainStart, length: formula.plainLength)).length > 0 {
                found.append(formula.rect)
            }
            for block in texts {
                let overlap = NSIntersectionRange(range, NSRange(location: block.plainStart, length: block.plainLength))
                guard overlap.length > 0 else { continue }
                let local = NSRange(location: overlap.location - block.plainStart, length: overlap.length)
                for piece in block.pieces {
                    let shared = NSIntersectionRange(local, piece.plain)
                    guard shared.length > 0 else { continue }
                    // A typeset piece is underlined whole; text only where the quote is.
                    let attributed = piece.attributed.length == 1 && piece.plain.length > 1
                        ? piece.attributed
                        : NSRange(location: piece.attributed.location + shared.location - piece.plain.location, length: shared.length)
                    let glyphs = block.layout.glyphRange(forCharacterRange: attributed, actualCharacterRange: nil)
                    block.layout.enumerateEnclosingRects(
                        forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: block.container
                    ) { rect, _ in
                        let line = rect.offsetBy(dx: block.origin.x, dy: block.origin.y)
                        found.append(CGRect(x: line.minX, y: line.minY + line.height * 0.12, width: line.width, height: line.height * 0.76))
                    }
                }
            }
            if !found.isEmpty { return found }
        }
        return []
    }

    /// The model's focus box, which is on the picture of the question, moved to where that
    /// part of the picture is now drawn: inside the figure's crop for a figure, over the
    /// block it falls in for text. Nil when it falls on nothing drawn, so no mark is better
    /// than a wrong one.
    func focus(_ focus: ProblemSolution.Focus) -> ProblemSolution.Focus? {
        let size = image.size
        guard size.width > 1, size.height > 1 else { return nil }
        let box = CGRect(x: focus.x, y: focus.y, width: focus.w, height: focus.h)
        let center = CGPoint(x: box.midX, y: box.midY)
        var drawn: CGRect?
        if let figure = figures.first(where: { $0.source.insetBy(dx: -0.01, dy: -0.01).contains(center) }) {
            let within = box.intersection(figure.source)
            let part = within.isNull || within.isEmpty ? CGRect(origin: center, size: .zero) : within
            drawn = CGRect(
                x: figure.drawn.minX + (part.minX - figure.source.minX) / figure.source.width * figure.drawn.width,
                y: figure.drawn.minY + (part.minY - figure.source.minY) / figure.source.height * figure.drawn.height,
                width: part.width / figure.source.width * figure.drawn.width,
                height: part.height / figure.source.height * figure.drawn.height
            )
        } else if let span = spans.first(where: { $0.source.contains(Double(center.y)) }) {
            drawn = span.drawn
        }
        guard let drawn else { return nil }
        var moved = focus
        moved.x = Double(drawn.minX / size.width)
        moved.y = Double(drawn.minY / size.height)
        moved.w = Double(drawn.width / size.width)
        moved.h = Double(drawn.height / size.height)
        return moved
    }

    // MARK: A soft placeholder

    /// Bars in the question's proportions, while it is being read.
    static func placeholder(size: CGSize) -> NSImage {
        let width = max(size.width, 200), height = max(size.height, 60)
        let line: CGFloat = 20, pitch: CGFloat = 32
        let count = max(2, min(9, Int((height - 8) / pitch)))
        let shares: [CGFloat] = [1, 0.94, 0.98, 0.62, 0.9, 0.97, 0.7, 0.92, 0.5]
        return NSImage(size: CGSize(width: width, height: height), flipped: true) { _ in
            NSColor.white.withAlphaComponent(0.2).setFill()
            for index in 0..<count {
                let bar = CGRect(x: 6, y: 6 + CGFloat(index) * pitch, width: (width - 12) * shares[index % shares.count], height: line)
                NSBezierPath(roundedRect: bar, xRadius: line / 2, yRadius: line / 2).fill()
            }
            return true
        }
    }

    // MARK: Typesetting

    /// - picture: the question's crop (JPEG), which figures are cut from.
    /// - detected: the figures found on the Mac, as shares of the picture.
    /// - width: how wide the question is drawn, in points; `pictureWidth` is the crop's own, in points.
    /// - vector: where the figure's drawing can be read from the PDF itself; a figure it answers for is
    ///   redrawn in the app's ink instead of cropped.
    static func make(
        _ transcription: QuestionTranscription, picture: Data?, detected: [CGRect], width: CGFloat, pictureWidth: CGFloat,
        fontSize: CGFloat = 18, vector: VectorFigureLookup? = nil
    ) -> RenderedQuestion? {
        // Maths SwiftMath can't draw is never written out as its stripped LaTeX: nothing is typeset, and the
        // caller shows the placeholder or the crop.
        guard transcription.isUsable, untypesetMath(in: transcription) == nil else { return nil }
        let source = picture.flatMap { NSBitmapImageRep(data: $0)?.cgImage }
        let margin: CGFloat = 6, spacing: CGFloat = 12
        let inner = max(160, width - 2 * margin)
        let font = NSFont(name: "STIXTwoText", size: fontSize) ?? NSFont.systemFont(ofSize: fontSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4

        var items: [RenderedEntry] = []
        var plain = ""
        var usedDetected: [Int: Int] = [:]
        // Which detected figure each figure block is, when it overlaps one and no other block does.
        let boxes = transcription.blocks.filter(\.isFigure).map(\.rect)
        let matches: [Int?] = boxes.map { box in
            guard let box else { return nil }
            let best = detected.enumerated().map { ($0.offset, overlap($0.element, box)) }.max { $0.1 < $1.1 }
            return best.flatMap { $0.1 >= 0.15 ? $0.0 : nil }
        }
        for match in matches.compactMap({ $0 }) { usedDetected[match, default: 0] += 1 }
        var figureIndex = 0

        var vectorCount = 0, cropCount = 0
        var kinds: [String] = []
        var pendingOptions: [FigureCell] = []
        /// Option drawings (A)–(D) that came one after another: one aligned grid, not a stack.
        func flushOptions() {
            defer { pendingOptions = [] }
            guard !pendingOptions.isEmpty else { return }
            items.append(Self.optionGrid(pendingOptions, inner: inner))
        }

        for block in transcription.blocks {
            if !block.isFigure { flushOptions() }
            switch block.type {
            case "figure":
                let matched = matches[figureIndex]
                figureIndex += 1
                let model = block.rect
                var rect: CGRect?
                if let matched, usedDetected[matched] == 1 {
                    // The detected box hugs the drawing; terminals, labels and a table of values sit just
                    // outside it, to the sides. The model's box can reach into the text above the figure,
                    // so only its width is used, and its height by no more than a little.
                    rect = detected[matched]
                    if let model, let found = rect {
                        let minX = min(found.minX, model.minX), maxX = max(found.maxX, model.maxX)
                        let minY = min(found.minY, max(model.minY, found.minY - 0.02))
                        let maxY = max(found.maxY, min(model.maxY, found.maxY + 0.02))
                        rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
                    }
                } else { rect = model?.insetBy(dx: -0.01, dy: -0.01) }
                if rect == nil, matches.isEmpty || matched == nil { rect = detected.first(where: { d in !items.contains { $0.source == d } }) }
                guard let rect = rect?.intersection(CGRect(x: 0, y: 0, width: 1, height: 1)), !rect.isNull else { continue }
                let pictureHeight = pictureWidth * CGFloat(source?.height ?? 1) / CGFloat(max(source?.width ?? 1, 1))
                let padded = rect.insetBy(dx: -6 / max(pictureWidth, 1), dy: -6 / max(pictureHeight, 1)).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                var cell: FigureCell?
                let pick = vector?(padded)
                if let picked = pick, let listing = Self.codeListing(picked.figure) {
                    // A program, not a drawing: its words set in the editor's colours, every indent kept.
                    flushOptions()
                    let code = Self.codeText(listing, fontSize: fontSize * 0.85)
                    let bounds = code.boundingRect(with: CGSize(width: 10_000, height: 10_000), options: [.usesLineFragmentOrigin])
                    kinds.append("code")
                    items.append(RenderedEntry(
                        item: .code(code, CGSize(width: min(inner, ceil(bounds.width) + 28), height: ceil(bounds.height) + 22)),
                        size: CGSize(width: inner, height: ceil(bounds.height) + 22), box: block.rect, source: padded
                    ))
                    continue
                }
                if let picked = pick {
                    // Drawn from the PDF's own paths, cut to the ink: no crop, no plate.
                    let natural = picked.figure.size(scale: picked.scale)
                    cell = FigureCell(art: .vector(picked.figure), natural: natural, source: padded, label: nil)
                } else if let source {
                    let pixels = CGRect(
                        x: padded.minX * CGFloat(source.width), y: padded.minY * CGFloat(source.height),
                        width: padded.width * CGFloat(source.width), height: padded.height * CGFloat(source.height)
                    ).integral
                    if let cut = source.cropping(to: pixels), cut.width > 8, cut.height > 8 {
                        // At the size it has on the page, no wider than the column.
                        cell = FigureCell(
                            art: .crop(cut), natural: CGSize(width: padded.width * pictureWidth, height: padded.height * pictureHeight),
                            source: padded, label: nil
                        )
                    }
                }
                guard var cell else { continue }
                switch cell.art {
                case let .vector(figure): vectorCount += 1; kinds.append("vector:\(figure.kind.rawValue)")
                case .crop: cropCount += 1; kinds.append("crop")
                }
                cell.box = block.rect
                let caption = block.caption.flatMap { $0.isEmpty ? nil : $0 }
                if let letter = caption.flatMap(Self.optionLetter) {
                    cell.label = "(\(letter))"
                    pendingOptions.append(cell)
                    continue
                }
                flushOptions()
                let fit = min(1.15, (inner - 12) / max(cell.natural.width, 1))
                let drawn = CGSize(width: cell.natural.width * fit, height: cell.natural.height * fit)
                items.append(RenderedEntry(
                    item: .figure(cell.art, drawn, caption),
                    size: CGSize(width: drawn.width + 12, height: drawn.height + 12 + (caption == nil ? 0 : 22)), box: block.rect, source: padded
                ))
            case "formula":
                // A formula block is maths throughout; `$…$` / `$$…$$` around it are only marks.
                guard let source = block.text?.replacingOccurrences(of: "$", with: "").trimmingCharacters(in: .whitespacesAndNewlines),
                      !source.isEmpty else { continue }
                guard let math = mathImage(source, size: fontSize * 1.2, mode: .display) else {
                    // Mostly words (`untypesetMath` has turned away anything else): written as words.
                    let words = LatexText.unicode(source)
                    append(words, as: block, font: font, paragraph: paragraph, inner: inner, plain: &plain, items: &items)
                    continue
                }
                if !plain.isEmpty { plain += "\n" }
                let at = (plain as NSString).length
                plain += source
                let fit = min(1, inner / max(math.size.width, 1))
                let size = CGSize(width: math.size.width * fit, height: math.size.height * fit)
                items.append(RenderedEntry(
                    item: .formula(math, size, at, (source as NSString).length), size: CGSize(width: inner, height: size.height + 6),
                    box: block.rect, source: nil
                ))
            default:
                guard let text = block.text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                append(text, as: block, font: font, paragraph: paragraph, inner: inner, plain: &plain, items: &items)
            }
        }
        flushOptions()
        guard !items.isEmpty else { return nil }

        let total = items.map(\.size.height).reduce(0, +) + spacing * CGFloat(items.count - 1) + 2 * margin
        let size = CGSize(width: width, height: ceil(total))
        let scale: CGFloat = 3
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        bitmap.size = size
        let cg = context.cgContext
        cg.translateBy(x: 0, y: size.height * scale)
        cg.scaleBy(x: scale, y: -scale)
        let flipped = NSGraphicsContext(cgContext: cg, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = flipped
        flipped.imageInterpolation = .high

        let rendered = RenderedQuestion(image: NSImage(size: size), plainText: plain, bodySize: fontSize)
        var y = margin
        for entry in items {
            let top = y
            switch entry.item {
            case let .text(storage, layout, container, pieces, maths, textSize, start, length):
                let origin = CGPoint(x: margin, y: top)
                let glyphs = layout.glyphRange(for: container)
                layout.drawGlyphs(forGlyphRange: glyphs, at: origin)
                // Typeset maths sits in the gaps left for it.
                for (range, math, bounds) in maths {
                    let glyph = layout.glyphIndexForCharacter(at: range.location)
                    let line = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                    let place = layout.location(forGlyphAt: glyph)
                    let baseline = line.minY + place.y
                    let rect = CGRect(x: origin.x + line.minX + place.x, y: origin.y + baseline - bounds.height - bounds.minY_up, width: bounds.width, height: bounds.height)
                    math.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                }
                rendered.texts.append(TextBlock(
                    plainStart: start, plainLength: length, origin: origin, layout: layout, container: container, storage: storage, pieces: pieces
                ))
                if let box = entry.box { rendered.spans.append((Double(box.minY)...Double(box.maxY), CGRect(x: 0, y: top - 2, width: size.width, height: textSize.height + 4))) }
            case let .formula(math, drawnSize, start, length):
                let rect = CGRect(x: (size.width - drawnSize.width) / 2, y: top + 3, width: drawnSize.width, height: drawnSize.height)
                math.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                rendered.formulas.append(FormulaBlock(plainStart: start, plainLength: length, rect: rect))
                if let box = entry.box { rendered.spans.append((Double(box.minY)...Double(box.maxY), rect.insetBy(dx: -4, dy: -3))) }
            case let .figure(art, drawnSize, caption):
                let plate = CGRect(x: margin, y: top, width: drawnSize.width + 12, height: drawnSize.height + 12)
                let content = CGRect(x: plate.minX + 6, y: plate.minY + 6, width: drawnSize.width, height: drawnSize.height)
                art.draw(plate: plate, content: content, in: cg)
                if let caption {
                    let label = NSAttributedString(string: caption, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.white.withAlphaComponent(0.85)])
                    label.draw(at: CGPoint(x: plate.minX + 4, y: plate.maxY + 3))
                }
                if let source = entry.source { rendered.figures.append((source, content)) }
                rendered.plainFigureRects.append(plate)
                if case let .vector(figure) = art { rendered.figureLabels += Self.labels(of: figure, drawnIn: content) }
            case let .code(code, plateSize):
                let plate = CGRect(x: margin, y: top, width: plateSize.width, height: plateSize.height)
                let path = NSBezierPath(roundedRect: plate, xRadius: 10, yRadius: 10)
                CodeTheme.background(dark: true).nsColor.setFill()
                path.fill()
                NSColor.white.withAlphaComponent(0.1).setStroke()
                path.lineWidth = 1
                path.stroke()
                code.draw(with: plate.insetBy(dx: 14, dy: 11), options: [.usesLineFragmentOrigin])
                // Each line of the program, where it is drawn: a step that names one finds it.
                let codeLines = code.string.components(separatedBy: "\n")
                let lineHeight = (plate.height - 22) / CGFloat(max(codeLines.count, 1))
                for (index, line) in codeLines.enumerated() where !line.trimmingCharacters(in: .whitespaces).isEmpty {
                    rendered.figureLabels.append((line.trimmingCharacters(in: .whitespaces), CGRect(x: plate.minX + 14, y: plate.minY + 11 + CGFloat(index) * lineHeight, width: plate.width - 28, height: lineHeight)))
                }
                // The model's focus on a line of the printed listing lands on that line here.
                if let source = entry.source { rendered.figures.append((source, plate)) }
                rendered.plainFigureRects.append(plate)
            case let .options(grid):
                for cell in grid.cells {
                    let area = cell.frame.offsetBy(dx: margin, dy: top)
                    let label = NSAttributedString(string: cell.label, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.white.withAlphaComponent(0.85)])
                    label.draw(at: CGPoint(x: area.minX + 4, y: area.minY))
                    let plate = CGRect(x: area.minX, y: area.minY + 22, width: cell.drawn.width + 12, height: cell.drawn.height + 12)
                    let content = plate.insetBy(dx: 6, dy: 6)
                    cell.art.draw(plate: plate, content: content, in: cg)
                    rendered.figures.append((cell.source, content))
                    if case let .vector(figure) = cell.art { rendered.figureLabels += Self.labels(of: figure, drawnIn: content) }
                    let letter = cell.label.trimmingCharacters(in: CharacterSet(charactersIn: " ()[].:")).uppercased()
                    if !letter.isEmpty { rendered.optionCellRects[letter] = CGRect(x: area.minX, y: area.minY, width: plate.width, height: plate.maxY - area.minY) }
                }
            }
            y = top + entry.size.height + spacing
        }
        NSGraphicsContext.restoreGraphicsState()
        let output = NSImage(size: size)
        output.addRepresentation(bitmap)
        rendered.vectorFigureCount = vectorCount
        rendered.croppedFigureCount = cropCount
        rendered.figureKinds = kinds
        return RenderedQuestion(carrying: rendered, image: output)
    }

    private convenience init(carrying other: RenderedQuestion, image: NSImage) {
        self.init(image: image, plainText: other.plainText, bodySize: other.bodySize)
        texts = other.texts
        formulas = other.formulas
        figures = other.figures
        spans = other.spans
        vectorFigureCount = other.vectorFigureCount
        croppedFigureCount = other.croppedFigureCount
        figureKinds = other.figureKinds
        optionCellRects = other.optionCellRects
        figureLabels = other.figureLabels
        plainFigureRects = other.plainFigureRects
    }

    /// Where the words of a vector figure land when it is drawn into `content` (as `VectorFigure.draw` fits it).
    /// The program a figure holds, when the "figure" is a printed listing (a framed box of code):
    /// its words read line by line, top to bottom, each line indented by where it starts. Nil for
    /// a drawing, a graph or a table, and when no line reads as code.
    nonisolated static func codeListing(_ figure: VectorFigure) -> String? {
        let runs = figure.labels.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty && $0.rect.height > 0 }
        guard runs.count >= 2 else { return nil }
        // Lines: runs whose middles sit at about the same height (PDF space, y up).
        var lines: [[VectorFigure.Run]] = []
        for run in runs.sorted(by: { $0.rect.midY > $1.rect.midY }) {
            if let last = lines.last?.first, abs(last.rect.midY - run.rect.midY) < min(last.rect.height, run.rect.height) * 0.5 {
                lines[lines.count - 1].append(run)
            } else {
                lines.append([run])
            }
        }
        guard lines.count >= 2 else { return nil }
        let widths = runs.compactMap { run -> CGFloat? in
            let count = run.text.count
            return count > 0 ? run.rect.width / CGFloat(count) : nil
        }.sorted()
        guard let charWidth = widths.isEmpty ? nil : widths[widths.count / 2], charWidth > 0 else { return nil }
        let left = runs.map(\.rect.minX).min() ?? 0
        let text = lines.map { line -> String in
            let ordered = line.sorted { $0.rect.minX < $1.rect.minX }
            var out = String(repeating: " ", count: max(0, Int(((ordered[0].rect.minX - left) / charWidth).rounded())))
            var end = ordered[0].rect.minX
            for (index, run) in ordered.enumerated() {
                if index > 0 {
                    out += String(repeating: " ", count: max(1, Int(((run.rect.minX - end) / charWidth).rounded())))
                }
                out += run.text.trimmingCharacters(in: .whitespaces)
                end = run.rect.maxX
            }
            return out
        }
        let rows = text.map { $0.trimmingCharacters(in: .whitespaces) }
        guard rows.contains(where: CodeText.isStrongCode),
              rows.filter({ CodeText.isStrongCode($0) || CodeText.isCodeLike($0, after: nil) }).count * 2 >= rows.count
        else { return nil }
        return text.joined(separator: "\n")
    }

    /// The listing in a monospaced font, coloured as VS Code's Dark+ colours it.
    static func codeText(_ code: String, fontSize: CGFloat) -> NSAttributedString {
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = fontSize * 0.3
        let result = NSMutableAttributedString()
        for token in CodeTokenizer.tokens(code, language: CodeLanguage.guess(code)) {
            result.append(NSAttributedString(string: token.text.replacingOccurrences(of: "\t", with: "    "), attributes: [
                .font: font, .paragraphStyle: paragraph,
                .foregroundColor: CodeTheme.rgb(token.kind, dark: true).nsColor,
            ]))
        }
        return result
    }

    fileprivate static func labels(of figure: VectorFigure, drawnIn content: CGRect) -> [(text: String, rect: CGRect)] {
        let box = figure.bounds
        guard box.width > 0, box.height > 0 else { return [] }
        let scale = min(content.width / box.width, content.height / box.height)
        let originX = content.minX + (content.width - box.width * scale) / 2
        let originY = content.minY + (content.height - box.height * scale) / 2
        return figure.labels.compactMap { run in
            let text = run.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let rect = CGRect(
                x: originX + (run.rect.minX - box.minX) * scale, y: originY + (box.maxY - run.rect.maxY) * scale,
                width: run.rect.width * scale, height: run.rect.height * scale
            )
            guard rect.width > 0.5, rect.height > 0.5, rect.intersects(content.insetBy(dx: -4, dy: -4)) else { return nil }
            return (text, rect)
        }
    }

    // MARK: Option drawings

    /// "A", "(B)", "c)" → the letter, for an option drawn as a picture.
    private static func optionLetter(_ caption: String) -> String? {
        let trimmed = caption.trimmingCharacters(in: CharacterSet(charactersIn: " ()[].:"))
        guard trimmed.count == 1, let letter = trimmed.uppercased().first, ("A"..."E").contains(letter) else { return nil }
        return String(letter)
    }

    /// (A)–(D) drawn side by side in equal cells, so the options line up and compare at one scale:
    /// two columns for four (one row when they are small), else as many as there are.
    fileprivate static func optionGrid(_ cells: [FigureCell], inner: CGFloat) -> RenderedEntry {
        let gap: CGFloat = 14, labelHeight: CGFloat = 22, pad: CGFloat = 12
        guard !cells.isEmpty else { return RenderedEntry(item: .options(OptionGrid(cells: [])), size: .zero, box: nil, source: nil) }
        func columnsFit(_ columns: Int) -> CGFloat {
            let width = (inner - gap * CGFloat(columns - 1)) / CGFloat(columns) - pad
            return cells.map { width / max($0.natural.width, 1) }.min() ?? 1
        }
        var columns = cells.count <= 3 ? cells.count : 2
        if cells.count == 4, columnsFit(4) >= 0.95 { columns = 4 }
        if columns > 1, columnsFit(columns) < 0.5 { columns = max(1, columns - 1) }
        let scale = min(1.15, columnsFit(columns))
        let cellWidth = (inner - gap * CGFloat(columns - 1)) / CGFloat(columns)
        var placed: [OptionGrid.Cell] = []
        var y: CGFloat = 0
        for start in stride(from: 0, to: cells.count, by: columns) {
            let row = Array(cells[start..<min(start + columns, cells.count)])
            let height = (row.map { $0.natural.height * scale }.max() ?? 0) + pad + labelHeight
            for (index, cell) in row.enumerated() {
                let frame = CGRect(x: CGFloat(index) * (cellWidth + gap), y: y, width: cellWidth, height: height)
                placed.append(OptionGrid.Cell(
                    art: cell.art, label: cell.label ?? "", drawn: CGSize(width: cell.natural.width * scale, height: cell.natural.height * scale),
                    frame: frame, source: cell.source
                ))
            }
            y += height + gap
        }
        return RenderedEntry(item: .options(OptionGrid(cells: placed)), size: CGSize(width: inner, height: max(0, y - gap)), box: nil, source: nil)
    }

    // MARK: Pieces

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let shared = a.intersection(b)
        guard !shared.isNull else { return 0 }
        let union = a.union(b)
        return shared.width * shared.height / max(union.width * union.height, 0.0001)
    }

    private enum MathMode { case text, display }

    /// The first piece of maths in `transcription` that SwiftMath can't draw (a formula block, or `$…$` in a line);
    /// nil when all of it can. Mostly words (`LatexText.isProse`) are written as words, which is no failure. A
    /// reading with such maths is not shown, kept or accepted (`QuestionReading`, `FastTranscription`).
    static func untypesetMath(in transcription: QuestionTranscription) -> String? {
        for block in transcription.blocks where !block.isFigure {
            guard let text = block.text else { continue }
            if block.type == "formula" {
                let source = text.replacingOccurrences(of: "$", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !source.isEmpty, mathImage(source, size: 18, mode: .display) == nil, !isWords(source) { return source }
                continue
            }
            let parts = text.components(separatedBy: "$")
            for (index, part) in parts.enumerated() where index % 2 == 1 && index < parts.count - (parts.count % 2 == 0 ? 1 : 0) {
                guard !part.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
                if mathImage(part, size: 18, mode: .text) == nil, !isWords(part) { return part }
            }
        }
        return nil
    }

    /// LaTeX that is mostly words, written as words rather than typeset.
    private static func isWords(_ latex: String) -> Bool {
        LatexText.isProse(MathView.withAccents(LatexText.normalized(latex)))
    }

    /// The formula drawn by SwiftMath, in white; nil if it can't be (an error, or LaTeX that
    /// would trip the typesetter's assertion).
    private static func mathImage(_ latex: String, size: CGFloat, mode: MathMode) -> NSImage? {
        #if canImport(SwiftMath)
        // \arcsen, \sen, \tg (what \operatorname{arcsen} is normalized to) are ours, not SwiftMath's.
        MathSymbols.register()
        let cleaned = MathView.withAccents(LatexText.normalized(latex))
        guard !cleaned.isEmpty, !LatexText.wouldTripTypesetter(cleaned), !LatexText.isProse(cleaned) else { return nil }
        let math = MTMathImage(
            latex: cleaned, fontSize: size, textColor: .white, labelMode: mode == .display ? .display : .text, textAlignment: .center
        )
        let (error, image) = math.asImage()
        guard error == nil, let image, image.size.width > 0, image.size.height > 0 else { return nil }
        return image
        #else
        return nil
        #endif
    }

    /// How far inline maths reaches under its baseline, in the picture `mathImage` draws for it (as tall as the
    /// formula's ascent and descent); nil when that can't be told, and the formula is centred on the maths axis.
    private static func mathDescent(_ latex: String, size: CGFloat, imageHeight: CGFloat) -> CGFloat? {
        #if canImport(SwiftMath)
        let label = MTMathUILabel(frame: .zero)
        label.fontSize = size
        label.labelMode = .text
        label.latex = MathView.withAccents(LatexText.normalized(latex))
        guard label.error == nil, label.mathList != nil else { return nil }
        label.frame = CGRect(origin: .zero, size: label.fittingSize)
        label.layout()
        guard let display = label.displayList, abs(display.ascent + display.descent - imageHeight) < 1 else { return nil }
        return display.descent
        #else
        return nil
        #endif
    }

    /// The letters of a part's label at the start of a paragraph («l)», «(b)», «iv)»), set in italic: upright, the
    /// text face's «l)» is read as «1)», and «I)» passes for «l)»; in italic each letter has a shape of its own.
    static func italicizePartLabel(in storage: NSMutableAttributedString, font: NSFont) {
        let range = partLabelLetters(in: storage.string)
        guard range.location != NSNotFound else { return }
        let italic = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        guard italic != font else { return }
        storage.addAttribute(.font, value: italic, range: range)
    }

    /// Where the letters of a leading part label are in `text` (NSNotFound: none). A digit («1)») is not a part's label.
    static func partLabelLetters(in text: String) -> NSRange {
        guard let pattern = try? NSRegularExpression(pattern: #"^\s*\(?([a-z]|[ivx]{1,4})\)(?=\s|\x{FFFC}|$)"#),
              let match = pattern.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length))
        else { return NSRange(location: NSNotFound, length: 0) }
        return match.range(at: 1)
    }

    /// A paragraph: its words, with `$…$` typeset in the gaps left for it. Whatever can't be
    /// typeset is written as plain words.
    private static func append(
        _ text: String, as block: QuestionTranscription.Block, font: NSFont, paragraph: NSParagraphStyle, inner: CGFloat,
        plain: inout String,
        items: inout [RenderedEntry]
    ) {
        // The model's Markdown is never shown as marks: `**bold**` is set bold, a pipe table as rows on tab stops.
        let markup = Self.markup(text)
        let text = markup.text
        var paragraph = paragraph
        if markup.hasTable, let style = paragraph.mutableCopy() as? NSMutableParagraphStyle {
            style.tabStops = Self.tabStops(forRowsIn: text, font: font, inner: inner)
            style.defaultTabInterval = 0
            paragraph = style
        }
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white, .paragraphStyle: paragraph]
        let storage = NSTextStorage()
        var pieces: [(plain: NSRange, attributed: NSRange)] = []
        var maths: [(NSRange, NSImage, SpanBounds)] = []
        var blockPlain = ""
        let parts = text.components(separatedBy: "$")
        for (index, part) in parts.enumerated() where !part.isEmpty {
            let isMath = index % 2 == 1 && index < parts.count - (parts.count % 2 == 0 ? 1 : 0)
            let plainRange = NSRange(location: (blockPlain as NSString).length, length: (part as NSString).length)
            blockPlain += part
            if isMath, let math = mathImage(part, size: font.pointSize * 1.12, mode: .text) {
                let height = math.size.height
                // On the words' baseline, as TeX sets it ("$x = 0$" no lower than the text around it); else its
                // middle on the maths axis, a quarter of an em over the baseline.
                let up = mathDescent(part, size: font.pointSize * 1.12, imageHeight: height).map { -$0 }
                    ?? font.pointSize * 0.25 - height / 2
                let attachment = NSTextAttachment()
                // An empty picture of its size keeps the gap; the formula is drawn into it afterwards.
                attachment.image = NSImage(size: math.size)
                attachment.bounds = CGRect(x: 0, y: up, width: math.size.width, height: height)
                let attributed = NSMutableAttributedString(attachment: attachment)
                attributed.addAttributes(attributes, range: NSRange(location: 0, length: attributed.length))
                let at = storage.length
                storage.append(attributed)
                pieces.append((plainRange, NSRange(location: at, length: 1)))
                maths.append((NSRange(location: at, length: 1), math, SpanBounds(width: math.size.width, height: height, minY_up: up)))
            } else {
                let words = isMath ? LatexText.unicode(part) : part
                let at = storage.length
                storage.append(NSAttributedString(string: words, attributes: attributes))
                pieces.append((plainRange, NSRange(location: at, length: (words as NSString).length)))
            }
        }
        guard storage.length > 0 else { return }
        if !markup.bold.isEmpty {
            let bold = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
            for piece in pieces where piece.plain.length == piece.attributed.length {
                for range in markup.bold {
                    guard let shared = range.intersection(piece.plain), shared.length > 0 else { continue }
                    let at = NSRange(location: piece.attributed.location + shared.location - piece.plain.location, length: shared.length)
                    storage.addAttribute(.font, value: bold, range: at)
                }
            }
        }
        italicizePartLabel(in: storage, font: font)
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: inner, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        let used = layout.usedRect(for: container)
        if !plain.isEmpty { plain += "\n" }
        let start = (plain as NSString).length
        plain += blockPlain
        items.append(RenderedEntry(
            item: .text(storage, layout, container, pieces, maths, used.size, start, (blockPlain as NSString).length),
            size: CGSize(width: inner, height: ceil(used.height)), box: block.rect, source: nil
        ))
    }

}

// MARK: Markdown in a paragraph

extension RenderedQuestion {
    /// A paragraph with the Markdown the model may write taken out: its words, where `**…**` made them bold, and a
    /// pipe table's rows as cells joined by tabs (its `| --- |` rule dropped). `__` is left alone: it is a blank to fill.
    struct Markup: Equatable {
        var text: String
        /// Bold spans, in `text` (UTF-16).
        var bold: [NSRange]
        var hasTable: Bool
    }

    nonisolated static func markup(_ source: String) -> Markup {
        // A table: lines that start with a pipe and have another one; the rule under its header is not a row.
        var lines: [String] = []
        var hasTable = false
        for line in source.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("|"), trimmed.dropFirst().contains("|") else { lines.append(line); continue }
            hasTable = true
            var cells = trimmed.dropFirst()
            if cells.hasSuffix("|") { cells = cells.dropLast() }
            let row = cells.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            if row.allSatisfy({ cell in !cell.isEmpty && cell.allSatisfy { "-:".contains($0) } && cell.contains("-") }) { continue }
            lines.append(row.joined(separator: "\t"))
        }
        let joined = lines.joined(separator: "\n")
        // Bold marks outside `$…$` (a `**` is never LaTeX).
        var text = ""
        var bold: [NSRange] = []
        var open: Int?
        var inMath = false
        var index = joined.startIndex
        while index < joined.endIndex {
            let character = joined[index]
            if character == "$" { inMath.toggle() }
            let next = joined.index(after: index)
            if !inMath, character == "*", next < joined.endIndex, joined[next] == "*" {
                let at = (text as NSString).length
                if let start = open {
                    if at > start { bold.append(NSRange(location: start, length: at - start)) }
                    open = nil
                } else { open = at }
                index = joined.index(after: next)
                continue
            }
            text.append(character)
            index = next
        }
        return Markup(text: text, bold: bold, hasTable: hasTable)
    }

    /// Tab stops that line up the cells of the paragraph's table rows: each column as wide as its widest cell, or
    /// the width shared evenly when they don't fit.
    static func tabStops(forRowsIn text: String, font: NSFont, inner: CGFloat) -> [NSTextTab] {
        let rows = text.components(separatedBy: "\n").filter { $0.contains("\t") }.map { $0.components(separatedBy: "\t") }
        let columns = rows.map(\.count).max() ?? 0
        guard columns > 1 else { return [] }
        let gap: CGFloat = 16
        var widths = [CGFloat](repeating: 0, count: columns)
        for row in rows {
            for (column, cell) in row.enumerated() {
                widths[column] = max(widths[column], ceil((cell as NSString).size(withAttributes: [.font: font]).width))
            }
        }
        var stops: [NSTextTab] = []
        if widths.reduce(0, +) + gap * CGFloat(columns - 1) <= inner {
            var x: CGFloat = 0
            for width in widths.dropLast() {
                x += width + gap
                stops.append(NSTextTab(textAlignment: .left, location: x))
            }
        } else {
            for column in 1..<columns { stops.append(NSTextTab(textAlignment: .left, location: inner * CGFloat(column) / CGFloat(columns))) }
        }
        return stops
    }
}

fileprivate struct SpanBounds {
    var width: CGFloat
    var height: CGFloat
    /// The attachment's offset up from the baseline.
    var minY_up: CGFloat
}

fileprivate enum RenderedItem {
    case text(NSTextStorage, NSLayoutManager, NSTextContainer, [(plain: NSRange, attributed: NSRange)], [(NSRange, NSImage, SpanBounds)], CGSize, Int, Int)
    case formula(NSImage, CGSize, Int, Int)
    case figure(FigureArt, CGSize, String?)
    case options(OptionGrid)
    /// A program printed on the page, set as an editor shows it.
    case code(NSAttributedString, CGSize)
}

/// How a figure is drawn: a crop of the page on a white plate, or its own paths in the app's ink.
fileprivate enum FigureArt {
    case crop(CGImage)
    case vector(VectorFigure)

    func draw(plate: CGRect, content: CGRect, in context: CGContext) {
        switch self {
        case let .crop(cut):
            NSColor.white.setFill()
            NSBezierPath(roundedRect: plate, xRadius: 10, yRadius: 10).fill()
            NSImage(cgImage: cut, size: content.size).draw(in: content, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        case let .vector(figure):
            figure.draw(in: content, context: context)
        }
    }
}

fileprivate struct FigureCell {
    var art: FigureArt
    var natural: CGSize
    var source: CGRect
    var label: String?
    var box: CGRect?
}

/// Where each option drawing sits, relative to the grid's top-left.
fileprivate struct OptionGrid {
    struct Cell {
        var art: FigureArt
        var label: String
        var drawn: CGSize
        var frame: CGRect
        var source: CGRect
    }
    var cells: [Cell]
}

fileprivate struct RenderedEntry {
    var item: RenderedItem
    var size: CGSize
    var box: CGRect?
    var source: CGRect?
}

extension CodeTheme.RGB {
    var nsColor: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
}
