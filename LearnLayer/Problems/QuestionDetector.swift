//
//  QuestionDetector.swift
//  LearnLayer
//

import PDFKit

/// A numbered exam question (I.1, II.3…) found in a PDF's text: from its
/// label up to the next label or group heading.
struct ExamQuestion {
    let label: String
    /// The group it belongs to: "I" for I.1, I.2, I.3.
    let group: String
    let pageIndex: Int
    /// The printed label "I.1)", where a click starts the question flow.
    let labelBounds: CGRect
    /// The whole question, in PDF points.
    let bounds: CGRect
    let text: String
    /// The group's statement and all its questions, so parts are solved together.
    let groupText: String
    /// Every label in the group, in order ("2", "2(a)", "2(b)").
    var groupLabels: [String] = []
    /// The page area the whole group covers, in PDF points (for a picture of its figures).
    var groupBounds: CGRect = .null
    /// The group's statement started on the page before (its picture is needed too).
    var startsOnPreviousPage = false
    /// For a part ("(a)", "I.2"), where its group's shared statement sits on
    /// this page ("(2) Determine uma solução…"), so it is shown with the part.
    var statementBounds: CGRect?
}

enum QuestionDetector {
    /// Keyed weakly by page, so a page freed with its document never hands its
    /// questions to a new page that happens to reuse the same memory.
    private static let cache = NSMapTable<PDFPage, Box>.weakToStrongObjects()

    private final class Box {
        let questions: [ExamQuestion]
        init(_ questions: [ExamQuestion]) { self.questions = questions }
    }

    /// The question whose printed label is under `point`, if any.
    static func question(labelAt point: CGPoint, on page: PDFPage) -> ExamQuestion? {
        questions(on: page).first { $0.labelBounds.insetBy(dx: -4, dy: -4).contains(point) }
    }

    static func questions(on page: PDFPage) -> [ExamQuestion] {
        if let cached = cache.object(forKey: page) { return cached.questions }
        // Parts at the top of a page ("b)", "c)") continue the last question of
        // the page before; carry its label and statement over.
        var carried: (label: String, text: String)?
        if let document = page.document, document.index(for: page) > 0,
           let previous = document.page(at: document.index(for: page) - 1),
           let last = questions(on: previous).last(where: { !$0.label.contains("(") && $0.label.first?.isNumber == true })
            ?? questions(on: previous).last {
            carried = (last.group, last.groupText)
        }
        let found = detect(on: page, carried: carried)
        cache.setObject(Box(found), forKey: page)
        return found
    }

    /// The ways exams number their questions, at the start of a line.
    private enum Kind {
        case roman, alternative, decimal, top, named, sub

        /// A part of a group that has its own statement ("I.2", "2.1", "(b)").
        var isPart: Bool { self == .sub || self == .roman || self == .decimal || self == .alternative }
    }

    private static let patterns: [(Kind, NSRegularExpression)] = [
        // I.1)  II.3)
        (.roman, try! NSRegularExpression(pattern: #"(?m)^[ \t]*(([IVX]+)\.(\d+))\)"#)),
        // 5.(AE2018): one of two items in alternative (national exams)
        (.alternative, try! NSRegularExpression(pattern: #"(?m)^[ \t]*((\d{1,2})\.\(AE\d{4}\))"#)),
        // 2.1.  8.4.  (national exams number the items of a group this way)
        (.decimal, try! NSRegularExpression(pattern: #"(?m)^[ \t]*((\d{1,2})\.\d{1,2}\.)(?=[ \t]|$)"#)),
        // Questão 1   Pergunta 2   Exercício 3   Question 4
        (.named, try! NSRegularExpression(pattern: #"(?m)^[ \t]*((?:Questão|Questao|Pergunta|Exercício|Exercicio|Problema|Question|Exercise|Problem)\s+(\d{1,2}))\b(?![ \t]+\d)"#)),
        // (1)   1.   2)   followed by text
        (.top, try! NSRegularExpression(pattern: #"(?m)^[ \t]*(\(?(\d{1,2})[\.\)])[ \t]+(?=[\p{L}(\[])"#)),
        // (a)   a)
        (.sub, try! NSRegularExpression(pattern: #"(?m)^[ \t]*(\(?([a-h])\))[ \t]+"#)),
    ]
    private static let headingPattern = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(?:GRUPO|Grupo|GROUP|Group|PARTE|Parte|PART|Part)\s+([IVX]+|[A-D])\b|^[ \t]*([IVX]+)\s+-\s"#)
    /// The marking scheme at the end of a paper ("COTAÇÕES"): a table of labels, not questions.
    private static let scoresPattern = try! NSRegularExpression(pattern: #"COTAÇÕES|Cotação \(em pontos\)|Cotações"#)
    /// Page footers ("Prova 715.V1/1.ª F. • Página 5/ 15"), left out of a question's text.
    private static let footerPattern = try! NSRegularExpression(pattern: #"(?m)^.*Prova \d{3}.*Página \d+ ?/ ?\d+.*$"#)

    private struct Mark {
        let kind: Kind
        let location: Int
        let labelRange: NSRange
        let number: String
    }

    private static func detect(on page: PDFPage, carried: (label: String, text: String)?) -> [ExamQuestion] {
        guard let raw = page.string, let document = page.document else { return [] }
        let text = raw as NSString
        let all = NSRange(location: 0, length: text.length)
        if scoresPattern.firstMatch(in: raw, range: all) != nil { return [] }
        var marks: [Mark] = []
        for (kind, pattern) in patterns {
            for match in pattern.matches(in: raw, range: all) {
                marks.append(Mark(kind: kind, location: match.range.location, labelRange: match.range(at: 1), number: text.substring(with: match.range(at: 2))))
            }
        }
        // A line can match more than one pattern ("1." inside "I.1)"); keep the first kind listed.
        marks.sort { $0.location < $1.location }
        marks = marks.reduce(into: []) { kept, mark in
            if let last = kept.last, abs(last.location - mark.location) < 2 { return }
            kept.append(mark)
        }
        marks = withoutOptions(marks, in: text)
        guard !marks.isEmpty else { return [] }
        let headings = headingPattern.matches(in: raw, range: all)
        let pageIndex = document.index(for: page)

        // Roman groups start at their heading ("Grupo II"), if any.
        var groupStarts: [String: Int] = [:]
        for heading in headings {
            let nameRange = heading.range(at: 1).location != NSNotFound ? heading.range(at: 1) : heading.range(at: 2)
            guard nameRange.location != NSNotFound else { continue }
            let name = text.substring(with: nameRange)
            groupStarts[name] = groupStarts[name] ?? heading.range.location
        }

        // Label and group of every mark, walking in reading order.
        var labelled: [(mark: Mark, label: String, group: String)] = []
        var currentTop: String? = carried?.label
        for mark in marks {
            switch mark.kind {
            case .roman:
                let full = text.substring(with: mark.labelRange)
                let group = String(full.prefix { $0 != "." })
                labelled.append((mark, full, group))
                currentTop = nil
            case .alternative:
                labelled.append((mark, text.substring(with: mark.labelRange), mark.number))
                currentTop = text.substring(with: mark.labelRange)
            case .decimal:
                // "2.1." → "2.1", in group 2 with its statement.
                let full = String(text.substring(with: mark.labelRange).dropLast())
                labelled.append((mark, full, mark.number))
                currentTop = full
            case .named, .top:
                currentTop = mark.number
                labelled.append((mark, mark.number, mark.number))
            case .sub:
                // "(a)" belongs to the numbered question above it.
                let top = currentTop ?? ""
                let group = String(top.prefix { $0 != "." })
                labelled.append((mark, top.isEmpty ? mark.number : "\(top)(\(mark.number))", top.isEmpty ? mark.number : group))
            }
        }

        var questions: [ExamQuestion] = []
        for (index, item) in labelled.enumerated() {
            let start = item.mark.location
            let nextBoundary = (labelled.dropFirst(index + 1).map(\.mark.location) + headings.map(\.range.location))
                .filter { $0 > start }.min() ?? text.length
            let blockRange = NSRange(location: start, length: nextBoundary - start)
            guard let block = page.selection(for: blockRange), let labelSelection = page.selection(for: item.mark.labelRange) else { continue }

            // The group runs from its first mark (or heading) to the first mark of another group.
            let firstOfGroup = labelled.first { $0.group == item.group }?.mark.location ?? start
            let groupStart = min(groupStarts[item.group] ?? firstOfGroup, firstOfGroup)
            let groupEnd = labelled.filter { $0.group != item.group && $0.mark.location > groupStart }.map(\.mark.location).min() ?? text.length
            var groupText = text.substring(with: NSRange(location: groupStart, length: max(0, groupEnd - groupStart)))
            if let carried, item.group == carried.label {
                // The statement is on the page before.
                groupText = carried.text + "\n" + groupText
            }

            // A part's group statement: from the group's start to its first part.
            var statementBounds: CGRect?
            if item.mark.kind.isPart,
               let firstPart = labelled.first(where: { $0.group == item.group && $0.mark.kind.isPart })?.mark.location,
               firstPart > groupStart,
               let statement = page.selection(for: NSRange(location: groupStart, length: firstPart - groupStart)),
               !(statement.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                statementBounds = statement.bounds(for: page).insetBy(dx: -6, dy: -4)
            }

            questions.append(ExamQuestion(
                label: item.label,
                group: item.group,
                pageIndex: pageIndex,
                labelBounds: labelSelection.bounds(for: page),
                bounds: block.bounds(for: page).insetBy(dx: -6, dy: -4),
                text: TextNormalizer.normalize(withoutFooters(text.substring(with: blockRange))).trimmingCharacters(in: .whitespacesAndNewlines),
                groupText: TextNormalizer.normalize(withoutFooters(groupText)).trimmingCharacters(in: .whitespacesAndNewlines),
                statementBounds: statementBounds
            ))
        }
        // Each question knows the labels of its whole group, for the model.
        return questions.map { question in
            var question = question
            let group = questions.filter { $0.group == question.group }
            question.groupLabels = group.map(\.label)
            question.groupBounds = group.reduce(CGRect.null) { $0.union($1.bounds) }
            question.startsOnPreviousPage = carried.map { $0.label == question.group } ?? false
            return question
        }
    }

    private static func withoutFooters(_ text: String) -> String {
        footerPattern.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: "")
    }

    /// Option lists aren't questions. On a page numbered "1.", "2.1." or
    /// "I.1)", a "(1)" is an option ("(1) Basalto", "(2) Calcário"), and a
    /// short "(a)" is a row to match or a gap to fill, answered with its
    /// question; a header row "(a) (b) (c) (d)" is never a part. Pages that
    /// number their questions "(1)", "(2)" keep them.
    private static func withoutOptions(_ marks: [Mark], in text: NSString) -> [Mark] {
        let numbered = marks.contains { mark in
            switch mark.kind {
            case .roman, .alternative, .decimal, .named: return true
            case .top: return !text.substring(with: mark.labelRange).hasPrefix("(")
            case .sub: return false
            }
        }
        var kept: [Mark] = []
        for (index, mark) in marks.enumerated() {
            let end = index + 1 < marks.count ? marks[index + 1].location : text.length
            let afterLabel = NSMaxRange(mark.labelRange)
            let body = text.substring(with: NSRange(location: afterLabel, length: max(0, end - afterLabel)))
            let letters = body.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
            switch mark.kind {
            case .top where numbered && text.substring(with: mark.labelRange).hasPrefix("("):
                continue
            case .sub where letters < 3:
                continue
            case .sub where numbered && letters < 80:
                continue
            default:
                kept.append(mark)
            }
        }
        return kept
    }
}
