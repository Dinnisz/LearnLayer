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
    private enum Kind { case roman, top, named, sub }

    private static let patterns: [(Kind, NSRegularExpression)] = [
        // I.1)  II.3)
        (.roman, try! NSRegularExpression(pattern: #"(?m)^[ \t]*(([IVX]+)\.(\d+))\)"#)),
        // Questão 1   Pergunta 2   Exercício 3   Question 4
        (.named, try! NSRegularExpression(pattern: #"(?m)^[ \t]*((?:Questão|Questao|Pergunta|Exercício|Exercicio|Problema|Question|Exercise|Problem)\s+(\d{1,2}))\b(?![ \t]+\d)"#)),
        // (1)   1.   2)   followed by text
        (.top, try! NSRegularExpression(pattern: #"(?m)^[ \t]*(\(?(\d{1,2})[\.\)])[ \t]+(?=[\p{L}(\[])"#)),
        // (a)   a)
        (.sub, try! NSRegularExpression(pattern: #"(?m)^[ \t]*(\(?([a-h])\))[ \t]+"#)),
    ]
    private static let headingPattern = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(?:Grupo|Group|Parte|Part)\s+([IVX]+)\b|^[ \t]*([IVX]+)\s+-\s"#)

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
            case .named, .top:
                currentTop = mark.number
                labelled.append((mark, mark.number, mark.number))
            case .sub:
                // "(a)" belongs to the numbered question above it.
                let top = currentTop ?? ""
                labelled.append((mark, top.isEmpty ? mark.number : "\(top)(\(mark.number))", top.isEmpty ? mark.number : top))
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
            if item.mark.kind == .sub || item.mark.kind == .roman,
               let firstPart = labelled.first(where: { $0.group == item.group && ($0.mark.kind == .sub || $0.mark.kind == .roman) })?.mark.location,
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
                text: TextNormalizer.normalize(text.substring(with: blockRange)).trimmingCharacters(in: .whitespacesAndNewlines),
                groupText: TextNormalizer.normalize(groupText).trimmingCharacters(in: .whitespacesAndNewlines),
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
}
