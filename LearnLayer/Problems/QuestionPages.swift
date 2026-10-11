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

    static func images(for question: ExamQuestion, on page: PDFPage) -> [Data] {
        pages(for: question, on: page).compactMap { PageImage.jpeg(of: $0.bounds(for: .mediaBox), on: $0) }
    }

    /// Pages beyond the question's own (and the one its statement starts on)
    /// go with it: a figure, document or text it relies on.
    static func sendsMaterial(_ pages: [PDFPage], for question: ExamQuestion) -> Bool {
        pages.count > (question.startsOnPreviousPage ? 2 : 1)
    }

    static func pages(for question: ExamQuestion, on page: PDFPage) -> [PDFPage] {
        guard let document = page.document else { return [page] }
        let index = document.index(for: page)
        var sent = [index]
        if question.startsOnPreviousPage, index > 0 { sent.append(index - 1) }
        var extra: [Int] = []
        func add(_ found: Int?) {
            guard let found, !sent.contains(found), !extra.contains(found), extra.count < maxExtra else { return }
            extra.append(found)
        }

        let text = question.groupText.isEmpty ? question.text : question.groupText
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
        // of a page, after "GRUPO I"), which every item after it relies on.
        if !opensMaterial(document.page(at: index)), !startsGroup(document.page(at: index)) {
            var previous = index - 1
            while previous >= 0, let candidate = document.page(at: previous) {
                if opensMaterial(candidate) { add(previous); break }
                if startsGroup(candidate) { break }
                previous -= 1
            }
        }
        return (sent + extra).sorted().compactMap { document.page(at: $0) }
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
