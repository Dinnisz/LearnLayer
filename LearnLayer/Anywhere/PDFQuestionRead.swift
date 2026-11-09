//
//  PDFQuestionRead.swift
//  LearnLayer
//

import AppKit
import PDFKit

/// A question read from the PDF a window shows (Preview, or any viewer that tells Accessibility which file it has
/// open), found from where the student clicked: the page is placed on the screen from the lines the Mac read,
/// the click becomes a point on the page, and the question there comes from the PDF's own text layer and paths.
/// Its words are typeset by the app and its figures redrawn from the page's vectors; a picture of the page is
/// only ever a stand-in for a figure that is itself a raster image, and is cut from the PDF, never from the screen.
nonisolated struct PDFQuestionRead {
    /// The question as the PDF's text layer has it, with the words of its figures left out of its text.
    let exam: ExamQuestion
    let transcription: QuestionTranscription
    /// Each figure's box as a share of the question's area (top-left origin), in the order they sit.
    let figureBoxes: [CGRect]
    /// Where the question is shown, in screen points (global, top-left origin): its area, or a part's stem with
    /// the part stacked under it (`stackedArea(of: modelRegions)`), from the stem's place on the page.
    let screenFrame: CGRect
    /// Asks the page for the drawing in a share of the question's area.
    let lookup: VectorFigureLookup
    /// The question's area drawn from the PDF, for a figure that is a picture (nil when it has none).
    let picture: Data?
    /// The question's width on screen, for placing shares.
    let pictureWidth: CGFloat
    /// What the model gets to see: the page's area, drawn from the PDF (empty when there is no figure).
    let modelImages: [Data]
    /// The page areas `modelImages` are drawn from, in order (page points).
    let modelRegions: [CGRect]
    let page: PDFPage
    let placement: PDFFigureSource.Placement
    /// The text layer lost the layout of a formula (a sum, a fraction, a brace): the model reads the page's
    /// picture and the question is drawn from its LaTeX; until then `crop` is shown in place of this read's text.
    let textIsFlattened: Bool
    /// The model's regions (the stem, then the part under it) drawn from the page, when the text is flattened:
    /// the stand-in for the LaTeX, showing exactly what the model reads.
    let crop: Data?
    /// What the page prints before the question (with the page before when the question sits near the top):
    /// the poem or excerpt a reading question is about. The session sends it only to a question that names a text.
    let supportText: String?
    /// What the Mac reads before the cloud (`LocalQuestionReader`), one piece per model region: its picture, or
    /// the PDF's words when that region's text is clean (a part under a garbled statement). Empty unless flattened.
    let localPieces: [LocalQuestionReader.Piece]
    /// The page draws a power or an index in the question (`hasLostScripts`): a reading must have one too.
    var hasScripts = false

    var hasFigure: Bool { !figureBoxes.isEmpty }

    /// The part clicked ("i"), which a reading must be of; nil for a whole question.
    var part: String? { QuestionTranscription.part(ofLabel: exam.label, group: exam.group) }

    /// A reading of the picture that may stand for this question: of the part clicked, keeping the PDF's numbers.
    func accepts(_ found: QuestionTranscription) -> Bool { rejection(found) == nil }

    /// Why a reading may not stand for this question (the check it fails); nil when it may.
    func rejection(_ found: QuestionTranscription) -> String? {
        if let reason = found.rejection(part: part, reading: exam.text) { return reason }
        // The page draws a power or an index here: a reading with none lost it too («x3 + x ≤ 2x2»).
        if hasScripts, !found.plainText.contains(where: { "^_²³⁴⁵⁶⁷⁸⁹⁰¹₀₁₂₃₄₅₆₇₈₉".contains($0) }) { return "powers or indices lost" }
        return nil
    }

    /// Text the PDF's text layer garbled or flattened: read from the picture instead.
    static func needsPicture(_ text: String) -> Bool {
        FlattenedMath.looksFlattened(text) || TextLayerMath.looksGarbled(text)
    }

    // MARK: Reading

    /// The question at `point` (global, top-left) of a window showing `document`, from the lines read on a
    /// picture of that window. Nil when the page can't be placed or the point is not in a question.
    static func read(
        lines: [QuestionLocator.Line], at point: CGPoint, in document: PDFDocument
    ) -> PDFQuestionRead? {
        guard let placement = PDFFigureSource.place(lines: lines, in: document), placement.residual <= 4 else { return nil }
        let page = placement.page
        let click = point.applying(placement.place)
        guard page.bounds(for: .mediaBox).contains(click),
              let question = question(at: click, on: page) else { return nil }
        return make(question, on: page, placement: placement)
    }

    /// The question the page point is in: the nearest label above it whose area (down to the next label of its
    /// column) holds the point.
    static func question(at click: CGPoint, on page: PDFPage) -> ExamQuestion? {
        let all = QuestionDetector.questions(on: page)
        return all
            .filter { $0.labelBounds.maxY >= click.y - 2 }
            .sorted { $0.labelBounds.maxY - click.y < $1.labelBounds.maxY - click.y }
            .first { questionArea(of: $0, among: all, on: page).insetBy(dx: -20, dy: 0).contains(click) }
    }

    /// Where a question is on the page: from just under its label to just above the next label of its column
    /// (or where its own text ends), across the column. The detector's box follows the order the text is stored
    /// in, which for a figure's labels is not the order they are printed in.
    static func questionArea(of question: ExamQuestion, among all: [ExamQuestion], on page: PDFPage? = nil) -> CGRect {
        let typical = typicalLabelHeight(all)
        let label = lineBox(question.labelBounds, typical: typical)
        let top = label.maxY + 3
        // A group's statement clicked with its parts under it: the whole group, down to the next question.
        let wholeGroup = isGroupStem(question, among: all)
        let column = all.filter {
            abs($0.labelBounds.minX - label.minX) < 60 && lineBox($0.labelBounds, typical: typical).midY < label.midY - 2
                && !(wholeGroup && $0.group == question.group)
        }
        let ownEnd = wholeGroup ? all.filter { $0.group == question.group }.map(\.bounds.minY).min() ?? question.bounds.minY : question.bounds.minY
        var bottom = column.map { lineBox($0.labelBounds, typical: typical).maxY + 2 }.max() ?? ownEnd
        // The last question ends where the paper does ("FIM", "COTAÇÕES"), not at the marking table under it.
        if let page, let end = endMarkTop(on: page, below: top), end > bottom { bottom = end + 2 }
        let floor = min(bottom, top - 10)
        var right = max(question.bounds.maxX, all.filter { abs($0.labelBounds.minX - label.minX) < 60 }.map(\.bounds.maxX).max() ?? 0)
        if wholeGroup {
            right = max(right, all.filter { $0.group == question.group }.map(\.bounds.maxX).max() ?? right)
        } else {
            // Parts set in a grid ("(a) … (d) … (g)"): the part ends where the next one on its rows begins.
            let beside = all.filter { other in
                let box = lineBox(other.labelBounds, typical: typical)
                return box.minX > label.maxX + 20 && box.midY < top && box.midY > floor
            }
            if let next = beside.map(\.labelBounds.minX).min() { right = min(right, next - 4) }
        }
        let left = label.minX - 6
        // Never above the bottom of the question's own line: the next label of the column can have its box stretched
        // up into this line by a tall bracket beside it («(g) ln(arccos(1/√x))» under «(f) (e^{2x} + …)^8»).
        var bottomEdge = min(floor, label.minY - 1)
        if !wholeGroup, question.label != question.group, let page {
            // Part labels the detector did not keep (a TeX grid «a) … i)» in two columns, a «g)» it lost) still end
            // the part: the next one under it in its column, and the first one beside it on its rows. Without them
            // the part's area ran across both columns and down to the next label it knew (CDI sheet 1(f)).
            let others = partLabelBoxes(on: page).filter { abs($0.midY - label.midY) > 2 || abs($0.minX - label.minX) > 2 }
            if let under = others.filter({ abs($0.minX - label.minX) < 15 && $0.midY < label.minY && $0.midY > bottomEdge })
                .map({ lineBox($0, typical: typical).maxY + 1 }).max() {
                // A label stretched by a tall sign on its line («g) ∛x−1») reaches up into this one: never above
                // this label's own bottom, so the part's own line is never cut.
                bottomEdge = max(bottomEdge, min(under, question.labelBounds.minY - 1))
            }
            if let next = others.filter({ $0.minX > label.maxX + 40 && $0.minX < right && $0.midY < top && $0.midY > bottomEdge })
                .map(\.minX).min() {
                right = min(right, next - 4)
            }
        }
        return CGRect(x: left, y: bottomEdge, width: max(right - left, 20), height: max(top - bottomEdge, 10))
    }

    /// Whether `rect` holds a character the page draws smaller and raised or lowered right after a lone letter or a
    /// bracket (x², xₙ, (…)²): the text layer has it on the line, so its text says «x2». A word's footnote mark
    /// («palavra¹») is not one: the letter before it is part of a word.
    static func hasLostScripts(in rect: CGRect, on page: PDFPage) -> Bool {
        guard let selection = page.selection(for: rect), let raw = page.string else { return false }
        let string = raw as NSString
        func isLetter(_ c: unichar) -> Bool { (c >= 65 && c <= 90) || (c >= 97 && c <= 122) }
        func isAnyLetter(_ c: unichar) -> Bool { Character(UnicodeScalar(c) ?? " ").isLetter }
        for rangeIndex in 0..<selection.numberOfTextRanges(on: page) {
            let range = selection.range(at: rangeIndex, on: page)
            guard range.location != NSNotFound else { continue }
            let end = min(NSMaxRange(range), string.length)
            guard range.location + 1 < end else { continue }
            for index in (range.location + 1)..<end {
                // A digit (digits sit on the line, so one off it is a script) after a lone letter or a bracket.
                let c = string.character(at: index), base = string.character(at: index - 1)
                guard c >= 48, c <= 57, isLetter(base) || base == 41 else { continue }
                if isLetter(base), index >= 2, isAnyLetter(string.character(at: index - 2)) { continue }
                if index + 1 < string.length, isAnyLetter(string.character(at: index + 1)) { continue }
                let box = page.characterBounds(at: index), under = page.characterBounds(at: index - 1)
                guard box.height > 0.5, under.height > 0.5, rect.contains(CGPoint(x: box.midX, y: box.midY)) else { continue }
                // A bracket reaches under the line, a letter does not.
                let rise = box.minY - under.minY
                if rise > under.height * (base == 41 ? 0.45 : 0.3) || rise < -under.height * 0.2 { return true }
            }
        }
        return false
    }

    /// A part whose words are a formula over two lines or more, with no prose («d) x−1 ⏎ x2 ⏎ −1 ≤ 1,»): a fraction
    /// or a stacked formula the text layer laid flat, line by line.
    static func isStackedFormula(_ text: String) -> Bool {
        let body = text.replacingOccurrences(of: #"^\s*\(?(?:[a-z]|[ivx]{1,4})\)\s*"#, with: "", options: .regularExpression)
        let lines = body.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.count >= 2 else { return false }
        return lines.allSatisfy { line in
            line.range(of: #"[A-Za-zÀ-ÿ]{4,}"#, options: .regularExpression) == nil
                && line.range(of: #"[0-9=+\-−×·/^()<>≤≥|]"#, options: .regularExpression) != nil
        }
    }

    /// Every part label of the page's text («f)», «(b)», «iv)») that starts something: blank page before it on its
    /// line, so not a bracket closing a formula («(1 + x)»). Page points.
    static func partLabelBoxes(on page: PDFPage) -> [CGRect] {
        guard let raw = page.string else { return [] }
        let matches = partLabel.matches(in: raw, range: NSRange(location: 0, length: (raw as NSString).length))
        return matches.compactMap { match -> CGRect? in
            guard let box = page.selection(for: match.range)?.bounds(for: page), box.width > 0, box.height > 0 else { return nil }
            let before = CGRect(x: box.minX - 14, y: box.midY - 1, width: 13, height: 2)
            let text = page.selection(for: before)?.string ?? ""
            return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? box : nil
        }
    }

    private static let partLabel = try! NSRegularExpression(pattern: #"(?<![^\s])\(?(?:[a-z]|[ivx]{2,4})\)"#)

    /// The top of the line that ends the paper ("FIM", "COTAÇÕES", "END OF TEST") under `top` on `page`.
    static func endMarkTop(on page: PDFPage, below top: CGFloat) -> CGFloat? {
        guard let raw = page.string else { return nil }
        let text = raw as NSString
        let marks = endMark.matches(in: raw, range: NSRange(location: 0, length: text.length))
        return marks.compactMap { page.selection(for: $0.range(at: 1))?.bounds(for: page) }
            .filter { $0.maxY < top }.map(\.maxY).max()
    }

    private static let endMark = try! NSRegularExpression(
        pattern: #"(?m)^[ \t]*(FIM|Fim|FIM DA PROVA|COTAÇÕES|Cotações|END OF TEST|END OF EXAM|THE END)[ \t]*$"#
    )

    /// A group's statement ("5.") whose parts ("5.1.", "5.2.") are printed under it on this page.
    static func isGroupStem(_ question: ExamQuestion, among all: [ExamQuestion]) -> Bool {
        question.label == question.group && all.contains { $0.group == question.group && $0.label != question.label }
    }

    /// The usual height of a label on the page: a label stretched by a tall bracket next to it ("(f)  (e^{2x} …)^8")
    /// is brought back to it.
    static func typicalLabelHeight(_ all: [ExamQuestion]) -> CGFloat {
        let heights = all.map(\.labelBounds.height).filter { $0 > 1 }.sorted()
        return heights.isEmpty ? 12 : heights[heights.count / 2]
    }

    /// `box` as tall as one line of text, around its middle, when a tall glyph stretched it.
    static func lineBox(_ box: CGRect, typical: CGFloat) -> CGRect {
        guard box.height > typical * 1.6 else { return box }
        return CGRect(x: box.minX, y: box.midY - typical / 2, width: box.width, height: typical)
    }

    static func make(_ question: ExamQuestion, on page: PDFPage, placement: PDFFigureSource.Placement) -> PDFQuestionRead? {
        let area = questionArea(of: question, among: QuestionDetector.questions(on: page), on: page)
        guard area.width > 20, area.height > 8 else { return nil }
        let vectors = VectorPage.of(page)
        // Figures: what the page draws in the question's area, whole with the labels that belong to it.
        func figures(in region: CGRect) -> [CGRect] {
            merged((vectors?.drawnBoxes(in: region.insetBy(dx: 4, dy: 2)) ?? []).map { box in
                guard let figure = vectors?.figure(in: box), figure.isDrawable else { return box }
                return box.union(figure.region).union(figure.bounds)
            })
        }
        let figureRects = figures(in: area)

        // A part ("3(ii)") goes with its group's statement above it, display formula and all: shown, read and solved with it.
        let stem = stemArea(of: question, above: area, among: QuestionDetector.questions(on: page))
        // The stem's own drawing (a circuit above the parts): its labels are not words of the statement.
        // Kept to the statement's area: a drawing whose box reaches down past it is not the part's.
        let stemFigures = stem.map { area in figures(in: area).map { $0.intersection(area) }.filter { !$0.isNull && !$0.isEmpty } } ?? []
        let own = isGroupStem(question, among: QuestionDetector.questions(on: page))
            ? groupStatement(of: question, in: area, on: page, minus: figureRects)
            : statement(in: area, fallback: question.text, on: page, minus: figureRects + stemFigures)
        let stemText = stem.map { statement(in: $0, fallback: "", on: page, minus: stemFigures + figureRects) } ?? ""
        let text = stemText.isEmpty ? own : stemText + "\n" + own
        var blocks = blocks(of: own, figures: [])
        let shares = figureRects.map { share(of: $0, in: area) }
        let figureBlocks = shares.map {
            QuestionTranscription.Block(type: "figure", text: nil, box: [$0.minX, $0.minY, $0.width, $0.height].map(Double.init), caption: nil)
        }
        // Between the statement and its options, where the page has the drawing beside them.
        let optionAt = blocks.firstIndex { Self.isOption($0.text ?? "") } ?? blocks.count
        blocks.insert(contentsOf: figureBlocks, at: optionAt)
        let ownBlocks = blocks
        let stemBlocks = Self.blocks(of: stemText, figures: [])
        if !stemText.isEmpty { blocks = stemBlocks + blocks }

        let scale = 1 / max(placement.pageUnitsPerPoint, 0.01)
        // Also read from the picture: a text layer with maths debris or figure labels in it, and a stem whose
        // drawing has no place among the blocks of the part's area.
        // A power or an index the text layer set on the line («x2» for x², a fraction's «x2 −1» under «x−1») is
        // never typeset as it is: what the page draws raised or lowered is read from the picture.
        let ownScripts = hasLostScripts(in: area, on: page) || isStackedFormula(own)
        let stemScripts = stem.map { hasLostScripts(in: $0, on: page) } ?? false
        let flattened = needsPicture(text) || !stemFigures.isEmpty || ownScripts || stemScripts
        let clean = ExamQuestion(
            label: question.label, group: question.group, pageIndex: question.pageIndex, labelBounds: question.labelBounds,
            bounds: area, text: text, groupText: question.groupLabels.count > 1 ? question.groupText : text,
            groupLabels: question.groupLabels, groupBounds: question.groupBounds, startsOnPreviousPage: question.startsOnPreviousPage,
            statementBounds: question.statementBounds, statementPageIndex: question.statementPageIndex
        )
        let lookup: VectorFigureLookup = { share in
            let rect = CGRect(
                x: area.minX + share.minX * area.width, y: area.maxY - (share.minY + share.height) * area.height,
                width: share.width * area.width, height: share.height * area.height
            )
            guard let figure = VectorPage.of(page)?.figure(in: rect), figure.isDrawable else { return nil }
            return VectorPick(figure: figure, scale: scale)
        }
        // The model sees the statement's picture first, then the part's: nothing of the other parts or the next question.
        let regions = modelRegions(stem: stemText.isEmpty ? nil : stem, area: area, figures: figureRects)
        // Shown the same: the statement with the part stacked right under it, not the sibling parts printed between them.
        let screen = stackedArea(of: regions).applying(placement.toScreen)
        let images = figureRects.isEmpty && !flattened ? [] : regions.compactMap { PageImage.jpeg(of: $0, on: page, margin: 0, acrossPage: false) }
        // Each region's own words, where they are clean: the statement's (with no drawing of its own), the part's.
        var cleanTexts: [QuestionTranscription?] = []
        if !stemText.isEmpty {
            cleanTexts.append(needsPicture(stemText) || !stemFigures.isEmpty || stemScripts ? nil : QuestionTranscription(blocks: stemBlocks))
        }
        cleanTexts.append(needsPicture(own) || ownScripts ? nil : QuestionTranscription(blocks: ownBlocks))
        var read = PDFQuestionRead(
            exam: clean, transcription: QuestionTranscription(blocks: blocks), figureBoxes: shares, screenFrame: screen, lookup: lookup,
            picture: figureRects.isEmpty ? nil : render(area, on: page),
            pictureWidth: area.width * scale,
            modelImages: images,
            modelRegions: figureRects.isEmpty && !flattened ? [] : regions,
            page: page, placement: placement, textIsFlattened: flattened,
            crop: flattened ? render(stacked: regions, on: page) : nil,
            supportText: supportText(before: question, on: page),
            localPieces: flattened ? localPieces(images: images, shares: stackedShares(of: regions), cleanTexts: cleanTexts) : []
        )
        read.hasScripts = ownScripts || stemScripts
        return read
    }

    /// What the Mac reads of each model region: the picture, or the region's clean words. When every region's
    /// words are clean (the text was judged garbled only across them), every picture is read. Empty when the
    /// pictures, shares and texts do not line up.
    static func localPieces(images: [Data], shares: [CGRect], cleanTexts: [QuestionTranscription?]) -> [LocalQuestionReader.Piece] {
        guard !images.isEmpty, images.count == shares.count, images.count == cleanTexts.count else { return [] }
        let allClean = cleanTexts.allSatisfy { $0 != nil }
        return images.indices.map { index -> LocalQuestionReader.Piece in
            if !allClean, let text = cleanTexts[index] { return LocalQuestionReader.Piece(source: .text(text), share: shares[index]) }
            return LocalQuestionReader.Piece(source: .picture(images[index]), share: shares[index])
        }
    }

    /// Where each of `regions`, stacked one under the other (`render(stacked:on:)`), sits in the stacked picture,
    /// as shares of it from its top-left.
    static func stackedShares(of regions: [CGRect]) -> [CGRect] {
        let whole = stackedArea(of: regions)
        guard !whole.isNull, whole.width > 0, whole.height > 0 else { return [] }
        var top: CGFloat = 0
        return regions.map { region in
            defer { top += region.height }
            return CGRect(
                x: (region.minX - whole.minX) / whole.width, y: top / whole.height,
                width: region.width / whole.width, height: region.height / whole.height
            )
        }
    }

    /// The model's pictures of the other questions and parts on `read`'s page whose text lost a formula's layout:
    /// what a click on each would send the fast model, to read ahead (`FastTranscription.prefetch`).
    static func flattenedModelImages(onPageOf read: PDFQuestionRead) -> [[Data]] {
        QuestionDetector.questions(on: read.page).compactMap { question in
            guard question.label != read.exam.label,
                  let other = make(question, on: read.page, placement: read.placement),
                  other.textIsFlattened, !other.modelImages.isEmpty else { return nil }
            return other.modelImages
        }
    }

    /// The page areas the model's pictures are drawn from, exactly: the part's statement (when it has one), then the
    /// clicked question's own area with its figures. No margin, so a sibling part or the next question's first line,
    /// a few points away, is not in the picture for the model to read as part of this one.
    static func modelRegions(stem: CGRect?, area: CGRect, figures: [CGRect]) -> [CGRect] {
        let own = figures.reduce(area) { $0.union($1) }
        return [stem, own].compactMap { $0 }
    }

    /// Where a part's shared statement is printed above it on the same page ("3. Considere a função f definida
    /// por" and the formula under it), across the part's width; nil for a question that is not a part.
    static func stemArea(of question: ExamQuestion, above area: CGRect, among all: [ExamQuestion] = []) -> CGRect? {
        guard question.label != question.group, question.statementPageIndex == nil,
              let bounds = question.statementBounds, bounds.minY > area.minY else { return nil }
        let left = min(bounds.minX, area.minX), right = max(bounds.maxX, area.maxX)
        // The statement ends above the group's first part, even when the text layer stores the parts' labels
        // inside it ("5.1. 5.2. Mostre …").
        let typical = typicalLabelHeight(all)
        let firstPart = all.filter { $0.group == question.group && $0.label != question.group && $0.pageIndex == question.pageIndex }
            .map { lineBox($0.labelBounds, typical: typical).maxY + 2 }.max()
        let bottom = max(bounds.minY, area.maxY, firstPart ?? -.infinity)
        guard bounds.maxY - bottom > 4 else { return nil }
        return CGRect(x: left, y: bottom, width: right - left, height: bounds.maxY - bottom)
    }

    // MARK: Support text

    /// The page's text before the question; when that is short (the passage starts on the page before), the
    /// previous page's text in front of it.
    static func supportText(before question: ExamQuestion, on page: PDFPage) -> String? {
        let own = textBefore(label: question.label, text: question.text, in: page.string ?? "") ?? ""
        var support = own
        if own.count < 400, let document = page.document {
            let index = document.index(for: page)
            if index > 0, let previous = document.page(at: index - 1)?.string { support = previous + "\n" + own }
        }
        let trimmed = TextNormalizer.normalize(support).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// What `page` prints before the question: up to its first line, or else up to its label ("5." at the start
    /// of a line). Nil when neither is found.
    static func textBefore(label: String, text: String, in page: String) -> String? {
        let first = text.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        for length in [40, 20] where first.count >= length {
            if let range = page.range(of: String(first.prefix(length))) { return String(page[..<range.lowerBound]) }
        }
        let escaped = NSRegularExpression.escapedPattern(for: label)
        if let range = page.range(of: #"(?m)^\s*"# + escaped + #"[.)]\s"#, options: .regularExpression) {
            return String(page[..<range.lowerBound])
        }
        return nil
    }

    // MARK: Text

    /// The words of the question without those inside its figures: the area minus each figure's box, read
    /// above, beside and below it, so no label of a circuit lands in the middle of a sentence.
    static func statement(in region: CGRect, fallback: String, on page: PDFPage, minus figures: [CGRect]) -> String {
        var pieces = [region.insetBy(dx: 2, dy: 1)]
        for figure in figures {
            pieces = pieces.flatMap { subtract(figure.insetBy(dx: -1, dy: -1), from: $0) }
        }
        // Reading order: top to bottom, and left to right on one level.
        pieces.sort { abs($0.maxY - $1.maxY) > 2 ? $0.maxY > $1.maxY : $0.minX < $1.minX }
        var out: [String] = []
        for piece in pieces where piece.width > 3 && piece.height > 3 {
            guard let selection = page.selection(for: piece), let string = selection.string else { continue }
            // A text layer that stores a grid's columns apart («h) x²(1+x) … i) … q) … (x²+1)(2−x)») gives a rectangle's
            // selection with the lines stored between its own: only lines whose middle is in the rectangle are its.
            let inside = piece.insetBy(dx: -2, dy: -2)
            let lines = selection.selectionsByLine()
            let strays = lines.filter { line in
                let box = line.bounds(for: page)
                return !box.isEmpty && !inside.contains(CGPoint(x: box.midX, y: box.midY))
            }
            let kept = strays.isEmpty ? [string] : lines.filter { !strays.contains($0) }.compactMap(\.string)
            for line in kept.joined(separator: "\n").split(whereSeparator: \.isNewline) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty, out.last != trimmed { out.append(trimmed) }
            }
        }
        // A page number at the foot of the page is not the question's ("4", "Página 1", "Page 2 of 3").
        if let last = out.last, last.count <= 3, last.allSatisfy(\.isNumber) { out.removeLast() }
        if let last = out.last, last.range(of: #"^(?:Página|Pagina|Page|Pág\.)\s*\d+(?:\s*(?:/|de|of)\s*\d+)?$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            out.removeLast()
        }
        let text = TextNormalizer.normalize(out.joined(separator: "\n").replacingOccurrences(of: "ℎ", with: "h"))
            // A subscript the page sets apart ("V 5") is the symbol's own ("V5").
            .replacingOccurrences(of: #"\b([VIRCLPQU]) (\d)\b"#, with: "$1$2", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        // A page whose text can't be read by area: the question's own text, labels and all, is better than none.
        // The detector's own text can run long over a grid's other column (CDI 1(h): 200 characters of i)–q)), so
        // a short part read by area whole is never measured against all of it.
        return text.count >= max(8, min(fallback.count / 4, 24)) ? text : fallback
    }

    /// A group's statement and each of its parts, read one area at a time and in the order they are printed: the
    /// text layer may store the parts' labels before their words ("1.1. 1.2. Determine … Indique …").
    static func groupStatement(of question: ExamQuestion, in area: CGRect, on page: PDFPage, minus figures: [CGRect]) -> String {
        let all = QuestionDetector.questions(on: page)
        let parts = all.filter { $0.group == question.group && $0.label != question.label }
        let typical = typicalLabelHeight(all)
        let firstPartTop = parts.map { lineBox($0.labelBounds, typical: typical).maxY + 2 }.max() ?? area.minY
        let stemArea = CGRect(x: area.minX, y: firstPartTop, width: area.width, height: max(area.maxY - firstPartTop, 1))
        var pieces = [statement(in: stemArea, fallback: question.text, on: page, minus: figures)]
        // Top to bottom, left to right on one row (a grid of parts).
        let ordered = parts.sorted {
            abs($0.labelBounds.midY - $1.labelBounds.midY) > typical / 2 ? $0.labelBounds.midY > $1.labelBounds.midY : $0.labelBounds.minX < $1.labelBounds.minX
        }
        for part in ordered {
            let partArea = questionArea(of: part, among: all, on: page).intersection(area)
            guard !partArea.isNull else { continue }
            // A drawing whose box reaches over the part's own label (the statement's figure above it) is not in its way.
            let text = statement(in: partArea, fallback: part.text, on: page, minus: figures.filter { !$0.intersects(part.labelBounds) })
            if !text.isEmpty { pieces.append(text) }
        }
        return pieces.joined(separator: "\n")
    }

    /// What is left of `rect` when `hole` is taken out: the strips above, below and beside it.
    static func subtract(_ hole: CGRect, from rect: CGRect) -> [CGRect] {
        guard rect.intersects(hole) else { return [rect] }
        var out: [CGRect] = []
        if hole.maxY < rect.maxY { out.append(CGRect(x: rect.minX, y: hole.maxY, width: rect.width, height: rect.maxY - hole.maxY)) }
        if hole.minY > rect.minY { out.append(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: hole.minY - rect.minY)) }
        let bandMinY = max(rect.minY, hole.minY), bandMaxY = min(rect.maxY, hole.maxY)
        if hole.minX > rect.minX { out.append(CGRect(x: rect.minX, y: bandMinY, width: hole.minX - rect.minX, height: bandMaxY - bandMinY)) }
        if hole.maxX < rect.maxX { out.append(CGRect(x: hole.maxX, y: bandMinY, width: rect.maxX - hole.maxX, height: bandMaxY - bandMinY)) }
        return out
    }

    /// The statement as a paragraph (its lines wrapped by the page, joined), and the options one to a line.
    static func blocks(of text: String, figures: [QuestionTranscription.Block]) -> [QuestionTranscription.Block] {
        var paragraphs: [[String]] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "$", with: "")
            guard !line.isEmpty else { continue }
            if paragraphs.isEmpty || isOption(line) || isPartLine(line) { paragraphs.append([line]) } else { paragraphs[paragraphs.count - 1].append(line) }
        }
        var blocks: [QuestionTranscription.Block] = []
        var options: [String] = []
        func flush() {
            if !options.isEmpty { blocks.append(.init(type: "text", text: options.joined(separator: "\n"))); options = [] }
        }
        for paragraph in paragraphs {
            let joined = paragraph.joined(separator: " ")
            if isOption(joined) { options.append(joined) } else { flush(); blocks.append(.init(type: "text", text: joined)) }
        }
        flush()
        return blocks + figures
    }

    /// "5.1. …", "(ii) …": a line that starts a part of the group, a paragraph of its own.
    static func isPartLine(_ line: String) -> Bool {
        line.range(of: #"^\s*(?:\d{1,2}\.\d{1,2}\.?|\((?:i{1,3}|iv|vi{0,3}|ix|x)\))\s"#, options: .regularExpression) != nil
    }

    /// "A. …", "B) …", "(c) …": a line that starts an option.
    static func isOption(_ line: String) -> Bool {
        line.range(of: #"^\s*\(?[A-Ha-h][.)]\s"#, options: .regularExpression) != nil
    }

    // MARK: Geometry

    /// `rect` (page points) as a share of `area`, top-left origin.
    static func share(of rect: CGRect, in area: CGRect) -> CGRect {
        let clipped = rect.intersection(area)
        guard !clipped.isNull else { return .zero }
        return CGRect(
            x: (clipped.minX - area.minX) / area.width, y: (area.maxY - clipped.maxY) / area.height,
            width: clipped.width / area.width, height: clipped.height / area.height
        )
    }

    /// Boxes that overlap or nearly touch are one figure.
    static func merged(_ rects: [CGRect]) -> [CGRect] {
        var list = rects
        var changed = true
        while changed {
            changed = false
            outer: for i in list.indices {
                for j in list.indices where j > i && list[i].insetBy(dx: -3, dy: -3).intersects(list[j]) {
                    list[i] = list[i].union(list[j])
                    list.remove(at: j)
                    changed = true
                    break outer
                }
            }
        }
        return list.sorted { abs($0.maxY - $1.maxY) > 12 ? $0.maxY > $1.maxY : $0.minX < $1.minX }
    }

    /// `area` of `page` drawn at three times its size, as a JPEG: where a figure can't be redrawn (a scan, a photo),
    /// this is cut from, so the crop comes from the PDF and not from the screen.
    static func render(_ area: CGRect, on page: PDFPage) -> Data? {
        render(stacked: [area], on: page)
    }

    /// `regions` of `page` drawn one under the other, in order, each where it sits across the page, as one JPEG:
    /// a part's statement with the part right under it, without the sibling parts printed between them.
    static func render(stacked regions: [CGRect], on page: PDFPage) -> Data? {
        let whole = stackedArea(of: regions)
        guard !whole.isNull else { return nil }
        let scale: CGFloat = min(3, 2400 / max(whole.width, whole.height, 1))
        let width = Int(whole.width * scale), height = Int(whole.height * scale)
        guard width > 0, height > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        var top = whole.height
        for region in regions {
            context.saveGState()
            context.translateBy(x: -whole.minX, y: top - region.maxY)
            context.clip(to: region)
            page.draw(with: .mediaBox, to: context)
            context.restoreGState()
            top -= region.height
        }
        return context.makeImage().flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .jpeg, properties: [.compressionFactor: 0.9]) }
    }

    /// Where `regions` stacked one under the other stand on the page: from the first one's top, across all
    /// their widths, as tall as their heights together. One region is itself.
    static func stackedArea(of regions: [CGRect]) -> CGRect {
        guard let first = regions.first else { return .null }
        let left = regions.map(\.minX).min() ?? first.minX, right = regions.map(\.maxX).max() ?? first.maxX
        let height = regions.reduce(0) { $0 + $1.height }
        return CGRect(x: left, y: first.maxY - height, width: right - left, height: height)
    }
}
