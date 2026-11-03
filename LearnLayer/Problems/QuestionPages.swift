//
//  QuestionPages.swift
//  LearnLayer
//

import PDFKit

/// The pages sent with a clicked question: its own page, the page before when
/// its statement starts there, and the pages holding the figures, documents
/// or texts it names ("Figura 1", "documentos 1 e 2") when they are printed
/// elsewhere. Used by the reader and by the paper evaluation alike.
enum QuestionPages {
    /// At most this many pages beyond the question's own.
    private static let maxExtra = 2

    #if DEBUG
    /// `-fullPages`: whole pages at the old size, to compare.
    static var fullPages = ProcessInfo.processInfo.arguments.contains("-fullPages")
    #endif

    static func images(for question: ExamQuestion, on page: PDFPage) -> [Data] {
        images(for: question, on: page, pages: pages(for: question, on: page))
    }

    /// The pictures of `pages`, each cropped to what the question needs, at
    /// most 1100 pixels on a side.
    static func images(for question: ExamQuestion, on page: PDFPage, pages: [PDFPage]) -> [Data] {
        #if DEBUG
        if fullPages { return pages.compactMap { PageImage.jpeg(of: $0.bounds(for: .mediaBox), on: $0) } }
        #endif
        return pages.compactMap { PageImage.jpeg(of: region(of: $0, for: question, questionPage: page), on: $0, maxPixels: 1100) }
    }

    /// What of `sent` goes in the picture. The question's page: the question,
    /// its group and statement, and the figures on it that the group names.
    /// A page of material: the band around each caption the group names (or
    /// the caption that opens it), between the captions, questions and
    /// headings above and below. The whole page when a figure is mentioned
    /// without a caption to find, the bounds are missing, or the crop is under
    /// a quarter of the page (likely mis-detected).
    static func region(of sent: PDFPage, for question: ExamQuestion, questionPage: PDFPage) -> CGRect {
        let media = sent.bounds(for: .mediaBox)
        let text = question.groupText.isEmpty ? question.text : question.groupText
        // A comparison prints one excerpt above the item and the other on the
        // page before. Cropping to the item drops the excerpt on this page.
        if RouteDecision.comparesTwoTexts(text) { return media }
        let named = Set(references(in: text))
        let bands = captionBands(on: sent)
        var region: CGRect?
        if sent == questionPage {
            // "a figura", "o documento" with no number: it could be anywhere on the page.
            guard unnumberedKinds(in: text).isEmpty, !question.bounds.isNull, !question.bounds.isEmpty else { return media }
            var rect = question.groupBounds.isNull ? question.bounds : question.groupBounds.union(question.bounds)
            if let statement = question.statementBounds, question.statementPageIndex == nil { rect = rect.union(statement) }
            for band in bands where named.contains(band.reference) { rect = rect.union(band.rect) }
            if named.isEmpty, mentionsFigure(text) { return media }
            region = rect
        } else if question.startsOnPreviousPage, let document = sent.document,
                  document.index(for: sent) + 1 == document.index(for: questionPage) {
            // The page the group's statement starts on: all of it.
            return media
        } else {
            let wanted = bands.filter { named.contains($0.reference) }
            if !wanted.isEmpty {
                region = wanted.map(\.rect).reduce(CGRect.null) { $0.union($1) }
            } else if opensMaterial(sent), let first = bands.first {
                region = first.rect
            }
        }
        guard let region, !region.isNull, region.height >= 0.25 * media.height else { return media }
        return region.intersection(media)
    }

    /// The figure words that make a question depend on what's printed near it.
    private static func mentionsFigure(_ text: String) -> Bool {
        let text = text.lowercased()
        return ["figura", "figure", "circuito", "circuit", "diagrama", "diagram", "esquema", "gráfico", "graph", "tabela", "table", "documento"]
            .contains { text.contains($0) }
    }

    /// Each caption on the page with the band it sits in: from the nearest
    /// caption, question label or heading above it to the nearest below.
    private static func captionBands(on page: PDFPage) -> [(reference: Reference, rect: CGRect)] {
        guard let raw = page.string else { return [] }
        let string = raw as NSString
        let media = page.bounds(for: .mediaBox)
        var captions: [(Reference, CGRect)] = []
        for match in captionPattern.matches(in: raw, range: NSRange(location: 0, length: string.length)) {
            guard let kind = kind(of: string.substring(with: match.range(at: 1))),
                  let number = Int(string.substring(with: match.range(at: 2))),
                  let bounds = page.selection(for: match.range(at: 1))?.bounds(for: page) else { continue }
            captions.append((Reference(kind: kind, number: number), bounds))
        }
        let headings = groupPattern.matches(in: raw, range: NSRange(location: 0, length: string.length))
            .compactMap { page.selection(for: $0.range)?.bounds(for: page) }
        let others = captions.map(\.1) + QuestionDetector.questions(on: page).map(\.labelBounds) + headings
        return captions.map { reference, bounds in
            let above = others.filter { $0.minY > bounds.maxY + 1 }.map(\.minY).min() ?? media.maxY
            let below = others.filter { $0.maxY < bounds.minY - 1 }.map(\.maxY).max() ?? media.minY
            return (reference, CGRect(x: media.minX, y: below, width: media.width, height: above - below))
        }
    }

    /// The text layer already says all of it: one page, no figure, table or document
    /// named, and maths that kept its layout. Such a question goes to the model
    /// without its picture (about 2 000 prompt tokens, and a second reading of the
    /// same words), as a PDF question read on screen already does (`PDFQuestionRead`).
    static func textSuffices(for question: ExamQuestion, pages: [PDFPage]) -> Bool {
        let text = question.groupText.isEmpty ? question.text : question.groupText
        guard pages.count == 1, !question.startsOnPreviousPage, !text.isEmpty,
              references(in: text).isEmpty, unnumberedKinds(in: text).isEmpty, !mentionsFigure(text)
        else { return false }
        return !FlattenedMath.looksFlattened(text) && !TextLayerMath.looksGarbled(text)
            && !QuestionText.isGarbledMath(text) && !QuestionTranscription.looksGarbled(text)
    }

    /// Pages beyond the question's own (and the one its statement starts on)
    /// go with it: a figure, document or text it relies on.
    static func sendsMaterial(_ pages: [PDFPage], for question: ExamQuestion) -> Bool {
        let baseline = 1 + ((question.startsOnPreviousPage && wantsPreviousPageImage(question)) ? 1 : 0)
        return pages.count > baseline
    }

    static func pages(for question: ExamQuestion, on page: PDFPage) -> [PDFPage] {
        guard let document = page.document else { return [page] }
        let index = document.index(for: page)
        var sent = [index]
        // A decimal group already carries the previous page's statement in its
        // text. Another picture of that page is sent only when the item names
        // a figure, a document, a text, or a page, or compares two excerpts.
        if question.startsOnPreviousPage, index > 0, wantsPreviousPageImage(question) { sent.append(index - 1) }
        var extra: [Int] = []
        func add(_ found: Int?) {
            guard let found, !sent.contains(found), !extra.contains(found), extra.count < maxExtra else { return }
            extra.append(found)
        }

        let text = question.groupText.isEmpty ? question.text : question.groupText
        for found in PassagePages.extraIndexes(questionIndex: index, pageCount: document.pageCount, text: text) {
            add(found)
        }
        let captioned = (0..<document.pageCount).map { captions(on: document.page(at: $0)) }
        for reference in references(in: text) {
            // Already on a page being sent.
            if sent.contains(where: { captioned[$0].contains(reference) }) { continue }
            // The nearest page before the question, else one of the next two.
            let before = stride(from: index - 1, through: 0, by: -1).first { captioned[$0].contains(reference) }
            let after = (index + 1..<min(document.pageCount, index + 3)).first { captioned[$0].contains(reference) }
            add(before ?? after)
        }
        // "o documento", "a figura" with no number: the material printed on
        // the page before, when that page has no questions of its own and
        // this page has no such caption.
        let kinds = unnumberedKinds(in: text)
        if index > 0, !kinds.isEmpty,
           !kinds.contains(where: { kind in captioned[index].contains { $0.kind == kind } }),
           let previous = document.page(at: index - 1), QuestionDetector.questions(on: previous).isEmpty {
            add(index - 1)
        }
        // The material that opens this part of the paper ("Texto 2" at the top
        // of a page, or a page of texts under "GRUPO I"), which every item
        // after it relies on.
        if !opensMaterial(document.page(at: index)), !startsGroup(document.page(at: index)) {
            var previous = index - 1
            while previous >= 0, let candidate = document.page(at: previous) {
                if opensMaterial(candidate) { add(previous); break }
                // A part that opens with its heading and then its texts, no questions.
                if startsGroup(candidate) {
                    if QuestionDetector.questions(on: candidate).isEmpty { add(previous) }
                    break
                }
                previous -= 1
            }
        }
        return (sent + extra).sorted().compactMap { document.page(at: $0) }
    }

    /// "2.1" / "8.4": the items of one group, solved from one statement.
    private static func isDecimalGroup(_ question: ExamQuestion) -> Bool {
        (question.groupLabels + [question.label]).contains {
            $0.range(of: #"^\d{1,2}\.\d{1,2}$"#, options: .regularExpression) != nil
        }
    }

    /// The previous page's picture. Reading items keep it. A decimal group
    /// keeps it only when something printed there is not already in the text.
    private static func wantsPreviousPageImage(_ question: ExamQuestion) -> Bool {
        guard isDecimalGroup(question) else { return true }
        return namesOutsideMaterial(question)
    }

    /// A named figure, document, text, or page, or a comparison of two excerpts.
    /// "gráfico" is the curve the solution draws, not a page to attach.
    private static func namesOutsideMaterial(_ question: ExamQuestion) -> Bool {
        let text = question.groupText.isEmpty ? question.text : question.groupText
        if RouteDecision.comparesTwoTexts(text) { return true }
        if !references(in: text).isEmpty { return true }
        if !unnumberedKinds(in: text).isEmpty { return true }
        if !PassagePages.referencedPageNumbers(in: text).isEmpty { return true }
        let folded = text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        let printed = ["figura", "figure", "circuito", "circuit", "diagrama", "diagram", "esquema", "documento", "document"]
        return printed.contains { folded.contains($0) }
    }

    private static let groupPattern = try! NSRegularExpression(
        pattern: #"(?m)^[ \t]*(?:GRUPO|Grupo|PARTE|Parte|GROUP|Group|PART|Part)[ \t]+(?:[IVX]+|[A-D])\b"#
    )

    /// The page's first lines hold a caption: the start of a text, figure or document.
    private static func opensMaterial(_ page: PDFPage?) -> Bool {
        let top = top(of: page)
        return captionPattern.firstMatch(in: top, range: NSRange(location: 0, length: (top as NSString).length)) != nil
    }

    /// A heading ("GRUPO II", "Part B –") at the top of the page.
    private static func startsGroup(_ page: PDFPage?) -> Bool {
        let top = top(of: page)
        return groupPattern.firstMatch(in: top, range: NSRange(location: 0, length: (top as NSString).length)) != nil
    }

    private static func top(of page: PDFPage?) -> String {
        (page?.string ?? "").split(separator: "\n", omittingEmptySubsequences: true).prefix(3).joined(separator: "\n")
    }

    // MARK: Captions and mentions

    struct Reference: Hashable {
        /// "figure", "document", "text", "table", "chart" or "frame".
        let kind: String
        let number: Int
    }

    private static func kind(of word: String) -> String? {
        let word = word.lowercased()
        if word.hasPrefix("fig") { return "figure" }
        if word.hasPrefix("doc") { return "document" }
        if word.hasPrefix("text") { return "text" }
        if word.hasPrefix("tab") { return "table" }
        if word.hasPrefix("gráf") || word.hasPrefix("graf") { return "chart" }
        if word.hasPrefix("quadro") { return "frame" }
        return nil
    }

    private static let words = #"Figuras?|Fig\.|Documentos?|Docs?\.|Textos?|Tabelas?|Gr[áa]ficos?|Quadros?|Figures?|Documents?|Texts?|Tables?"#

    /// A caption or heading: a line that starts with "Figura 1", "Figura 1A –",
    /// "Documento 2 (conjunto documental)" or "Texto 1" alone, never a
    /// sentence that wraps onto a new line ("Figura 2, são, respetivamente").
    private static let captionPattern = try! NSRegularExpression(
        pattern: #"(?m)^[ \t]*("# + words + #")[ \t]+(\d{1,2})[A-Z]?[ \t]*(?:$|[–—:(-])"#
    )

    /// "Figura 1", "Figuras 1A e 1B", "documentos 1 e 2", "Doc. 3".
    private static let mentionPattern = try! NSRegularExpression(
        pattern: #"(?i)\b("# + words + #")\s+(\d{1,2}[A-Za-z]?(?:\s*(?:,|e|and)\s*\d{1,2}[A-Za-z]?)*)"#
    )

    private static let unnumberedPattern = try! NSRegularExpression(
        pattern: #"(?i)\b(?:o|no|do|ao|pelo|a|na|da|à|pela|the)\s+(documento|figura|texto|document|figure|text)\b(?!\s+(?:\d|seguinte|abaixo|below))"#
    )

    private static func captions(on page: PDFPage?) -> Set<Reference> {
        guard let raw = page?.string else { return [] }
        var found: Set<Reference> = []
        for match in captionPattern.matches(in: raw, range: NSRange(location: 0, length: (raw as NSString).length)) {
            let text = raw as NSString
            if let kind = kind(of: text.substring(with: match.range(at: 1))), let number = Int(text.substring(with: match.range(at: 2))) {
                found.insert(Reference(kind: kind, number: number))
            }
        }
        return found
    }

    static func references(in text: String) -> [Reference] {
        let string = text as NSString
        var found: [Reference] = []
        for match in mentionPattern.matches(in: text, range: NSRange(location: 0, length: string.length)) {
            guard let kind = kind(of: string.substring(with: match.range(at: 1))) else { continue }
            let numbers = string.substring(with: match.range(at: 2))
                .components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
            for number in numbers where !found.contains(Reference(kind: kind, number: number)) {
                found.append(Reference(kind: kind, number: number))
            }
        }
        return found
    }

    private static func unnumberedKinds(in text: String) -> Set<String> {
        let string = text as NSString
        return Set(unnumberedPattern.matches(in: text, range: NSRange(location: 0, length: string.length)).compactMap {
            kind(of: string.substring(with: $0.range(at: 1)))
        })
    }
}
