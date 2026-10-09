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
}

enum QuestionDetector {
    private static var cache: [ObjectIdentifier: [ExamQuestion]] = [:]

    /// The question whose printed label is under `point`, if any.
    static func question(labelAt point: CGPoint, on page: PDFPage) -> ExamQuestion? {
        questions(on: page).first { $0.labelBounds.insetBy(dx: -4, dy: -4).contains(point) }
    }

    static func questions(on page: PDFPage) -> [ExamQuestion] {
        let id = ObjectIdentifier(page)
        if let cached = cache[id] { return cached }
        let found = detect(on: page)
        cache[id] = found
        return found
    }

    private static let labelPattern = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(([IVX]+)\.(\d+))\)"#)
    private static let headingPattern = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(?:Grupo|Group|Parte|Part)\s+([IVX]+)\b|^[ \t]*([IVX]+)\s+-\s"#)

    private static func detect(on page: PDFPage) -> [ExamQuestion] {
        guard let raw = page.string, let document = page.document else { return [] }
        let text = raw as NSString
        let all = NSRange(location: 0, length: text.length)
        let labels = labelPattern.matches(in: raw, range: all)
        guard !labels.isEmpty else { return [] }
        let headings = headingPattern.matches(in: raw, range: all)
        let pageIndex = document.index(for: page)

        // Where each group's statement starts: its heading, or its first label.
        var groupStarts: [String: Int] = [:]
        var headingGroups: [(location: Int, name: String)] = []
        for heading in headings {
            let nameRange = heading.range(at: 1).location != NSNotFound ? heading.range(at: 1) : heading.range(at: 2)
            guard nameRange.location != NSNotFound else { continue }
            let name = text.substring(with: nameRange)
            groupStarts[name] = groupStarts[name] ?? heading.range.location
            headingGroups.append((heading.range.location, name))
        }
        let boundaries = (labels.map(\.range.location) + headings.map(\.range.location)).sorted()

        var questions: [ExamQuestion] = []
        for match in labels {
            let label = text.substring(with: match.range(at: 1))
            let group = text.substring(with: match.range(at: 2))
            let start = match.range.location
            let end = boundaries.first { $0 > start } ?? text.length
            let blockRange = NSRange(location: start, length: end - start)
            let labelRange = NSRange(location: match.range(at: 1).location, length: match.range.length - (match.range(at: 1).location - match.range.location))
            guard let block = page.selection(for: blockRange), let labelSelection = page.selection(for: labelRange) else { continue }

            // The group: from its heading to the start of the next group.
            let groupStart = groupStarts[group] ?? labels.first { text.substring(with: $0.range(at: 2)) == group }?.range.location ?? start
            let nextGroup = (headingGroups.filter { $0.name != group }.map(\.location)
                + labels.filter { text.substring(with: $0.range(at: 2)) != group }.map(\.range.location))
                .filter { $0 > groupStart }
                .min() ?? text.length
            let groupText = text.substring(with: NSRange(location: groupStart, length: max(0, nextGroup - groupStart)))

            questions.append(ExamQuestion(
                label: label,
                group: group,
                pageIndex: pageIndex,
                labelBounds: labelSelection.bounds(for: page),
                bounds: block.bounds(for: page).insetBy(dx: -6, dy: -4),
                text: TextNormalizer.normalize(text.substring(with: blockRange)).trimmingCharacters(in: .whitespacesAndNewlines),
                groupText: TextNormalizer.normalize(groupText).trimmingCharacters(in: .whitespacesAndNewlines)
            ))
        }
        return questions
    }
}
