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
    /// The page `statementBounds` is on, when not this one (the statement ends on the page before).
    var statementPageIndex: Int?

    /// The group's shared statement, lifted with the part, on the page it is printed on.
    func statement(on page: PDFPage) -> Equation? {
        guard let statementBounds else { return nil }
        let index = statementPageIndex ?? pageIndex
        guard let statementPage = index == pageIndex ? page : page.document?.page(at: index) else { return nil }
        return Equation(page: statementPage, pageIndex: index, bounds: statementBounds, text: "", context: "")
    }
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
        // A group heading at the foot of the page before ("Grupo IV — …" and its statement) whose items are all on
        // this page: they are that group's, with that statement.
        var trailing: (name: String, bounds: CGRect, text: String)?
        var lastSection: String?
        if let document = page.document, document.index(for: page) > 0,
           let previous = document.page(at: document.index(for: page) - 1) {
            lastSection = lastHeadingName(on: previous)
            trailing = trailingHeading(on: previous)
            if let trailing { carried = (trailing.name, trailing.text) }
        }
        var found = detect(on: page, carried: carried, carriedSection: trailing?.name ?? lastSection)
        if let document = page.document, document.index(for: page) > 0,
           let previous = document.page(at: document.index(for: page) - 1) {
            if let trailing {
                found = found.map { question in
                    guard question.group == trailing.name, question.label != question.group, question.statementBounds == nil else { return question }
                    var question = question
                    question.statementBounds = trailing.bounds
                    question.statementPageIndex = document.index(for: previous)
                    return question
                }
            } else if let last = questions(on: previous).last(where: { $0.group == carried?.label && !$0.label.contains("(") }) {
                found = withCarriedStatement(found, from: last, previousPageIndex: document.index(for: previous))
            }
        }
        cache.setObject(Box(found), forKey: page)
        return found
    }

    /// Parts at the top of a page whose group's statement ("3. Considere a função f definida por…") is on the
    /// page before show that statement too: the last question there is the statement itself ("3") or a part
    /// that already carries it ("2.2").
    static func withCarriedStatement(_ questions: [ExamQuestion], from last: ExamQuestion, previousPageIndex: Int) -> [ExamQuestion] {
        let stem: (pageIndex: Int, bounds: CGRect)?
        if let bounds = last.statementBounds {
            stem = (last.statementPageIndex ?? last.pageIndex, bounds)
        } else if last.label == last.group, !last.bounds.isNull, !last.bounds.isEmpty {
            stem = (previousPageIndex, last.bounds)
        } else {
            stem = nil
        }
        guard let stem else { return questions }
        return questions.map { question in
            guard question.group == last.group, question.label != question.group, question.statementBounds == nil else { return question }
            var question = question
            question.statementBounds = stem.bounds
            question.statementPageIndex = stem.pageIndex
            return question
        }
    }

    /// The ways exams number their questions, at the start of a line.
    private enum Kind {
        case roman, alternative, decimal, nested, top, named, sub

        /// A part of a group that has its own statement ("I.2", "2.1", "(b)").
        var isPart: Bool { self == .sub || self == .roman || self == .decimal || self == .nested || self == .alternative }
    }

    private static let patterns: [(Kind, NSRegularExpression)] = [
        // I.1)  II.3)
        (.roman, try! NSRegularExpression(pattern: #"(?m)^[ \t]*(([IVX]+)\.(\d+))\)"#)),
        // 5.(AE2018): one of two items in alternative (national exams)
        (.alternative, try! NSRegularExpression(pattern: #"(?m)^[ \t]*((\d{1,2})\.\(AE\d{4}\))"#)),
        // 2.1.  8.4.  A glued glyph still counts ("2.3.@−1, 0,"), but not "2.3.1".
        (.decimal, QuestionText.decimalPartExpression),
        // 1.2.1   2.3.1.4   at every depth, a part of its own
        (.nested, QuestionLabels.nestedExpression),
        // Questão 1   Pergunta 2   Exercício 3   Question 4
        // Not a marks table's header and first cells ("Problema | 5 a) | 5 b)" read as "Problema 5 a) 5 b)").
        (.named, try! NSRegularExpression(pattern: #"(?m)^[ \t]*((?:Questão|Questao|Pergunta|Exercício|Exercicio|Problema|Question|Exercise|Problem)\s+(\d{1,2}))\b(?![ \t]+\d)(?!\s+[a-h]\)\s+\d)"#)),
        // (1)   1.   2)   followed by text, or alone on its line before a sentence
        // 1o)   2.º)   as well, also after the first column's text on the same line
        (.top, try! NSRegularExpression(pattern: QuestionLabels.topPattern)),
        (.top, QuestionLabels.midLineOrdinalExpression),
        // (a)   a)   PDF text often uses U+00A0 after the label, not ASCII space.
        // (i)   (ii)   (iv) as well, kept only when they run as a roman sequence.
        // j) … q): a letter past h is kept only after the letter before it (`inLetterSequence`).
        (.sub, try! NSRegularExpression(pattern: #"(?m)^[ \t]*(\(?([a-z]|"# + romanSubPattern + #")\))\s+"#)),
        // (f)x+cos x   (i)ex: a part in a grid of formulas, its formula set right against the label.
        (.sub, try! NSRegularExpression(pattern: #"(?m)^[ \t]*(\(([a-z])\))(?=[\p{L}\d(|√])"#)),
        // g)3 √x−1   i)3 √x2: a TeX grid's label with a root's index glued on. Kept only inside a run of letters.
        (.sub, try! NSRegularExpression(pattern: #"(?m)^[ \t]*(([a-z])\))(?=[\d√(|])"#)),
    ]
    /// Lower-case roman part numbers, i to x; none of them is a letter a–h.
    static let romanSubPattern = "i{1,3}|iv|vi{0,3}|ix|x"
    private static let romanValues = ["i", "ii", "iii", "iv", "v", "vi", "vii", "viii", "ix", "x"]

    /// 1 for "i", 4 for "iv"…; nil for a letter part.
    static func romanSubValue(_ number: String) -> Int? {
        romanValues.firstIndex(of: number).map { $0 + 1 }
    }

    /// Whether each part number belongs: a letter always, a roman one only
    /// inside a run "(i)", "(ii)"…, so a lone "i)" or "v)" isn't a part.
    static func inRomanSequence(_ numbers: [String]) -> [Bool] {
        let values = numbers.map(romanSubValue)
        return values.enumerated().map { index, value in
            guard let value else { return true }
            // "(i)" after "(h)" is the ninth letter, not the first roman number; "v)" after "u)", "x)" after "w)" too.
            if value == 1, numbers.prefix(index).contains("h") { return true }
            if value == 5, numbers.prefix(index).contains("u") { return true }
            if value == 10, numbers.prefix(index).contains("w") { return true }
            if value == 1 { return values.dropFirst(index + 1).contains(2) }
            return values.prefix(index).contains(value - 1)
        }
    }
    /// Whether each part letter belongs to a run "a)", "b)", …: a–h always (as before), a letter past h only when
    /// the letter before it is on the page before it ("j)" after "i)"), and a label glued to its formula ("g)3 √x")
    /// only when the letter before it is there too (or it is "a)" with "b)" after it). Roman numbers are left to
    /// `inRomanSequence`; "i)" after "h)", "v)" after "u)", "x)" after "w)" are letters.
    static func inLetterSequence(_ numbers: [String], glued: [Bool]) -> [Bool] {
        numbers.enumerated().map { index, number in
            guard number.count == 1, let letter = number.unicodeScalars.first, ("a"..."z").contains(letter) else { return true }
            let before = numbers.prefix(index)
            let previous = letter == "a" ? nil : String(UnicodeScalar(letter.value - 1)!)
            let follows = previous.map { before.contains($0) } ?? numbers.dropFirst(index + 1).contains("b")
            let isGlued = index < glued.count && glued[index]
            if romanSubValue(number) != nil {
                // "i", "v", "x": roman numbers unless the letter before is there.
                return isGlued ? follows : true
            }
            if isGlued { return follows }
            return letter <= "h" || follows
        }
    }

    nonisolated private static let headingPattern = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(?:GRUPO|Grupo|GROUP|Group|PARTE|Parte|PART|Part|Secção|Seção|SECÇÃO|SEÇÃO|Section|SECTION)\s+([IVX]+|[A-D])\b|^[ \t]*([IVX]+)\s+-\s"#)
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

    private static func detect(on page: PDFPage, carried: (label: String, text: String)?, carriedSection: String? = nil) -> [ExamQuestion] {
        guard var raw = page.string, let document = page.document else { return [] }
        let visual = withVisualLineBreaks(raw, on: page)
        raw = visual.text
        // The marking scheme ("COTAÇÕES") ends the questions; a last item above it stays.
        if let scores = scoresPattern.firstMatch(in: raw, range: NSRange(location: 0, length: (raw as NSString).length)) {
            raw = (raw as NSString).substring(to: scores.range.location)
        }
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
            if let last = kept.last, abs(last.location - mark.location) < 2 || last.labelRange.location == mark.labelRange.location { return }
            kept.append(mark)
        }
        let subs = marks.indices.filter { marks[$0].kind == .sub }
        let romanKept = inRomanSequence(subs.map { marks[$0].number })
        let glued = subs.map { index -> Bool in
            let range = marks[index].labelRange
            let after = NSMaxRange(range)
            return !text.substring(with: range).hasPrefix("(") && after < text.length
                && !CharacterSet.whitespacesAndNewlines.contains(UnicodeScalar(text.character(at: after)) ?? " ")
        }
        let letterKept = inLetterSequence(subs.map { marks[$0].number }, glued: glued)
        let strayRoman = Set(subs.indices.filter { !romanKept[$0] || !letterKept[$0] }.map { subs[$0] })
        marks = marks.indices.filter { !strayRoman.contains($0) }.map { marks[$0] }
        marks = withoutOptions(marks, in: text, separated: visual.breaks)
        let headings = headingPattern.matches(in: raw, range: all)
        // Papers that number the items of each group from 1 again ("Grupo II" 1. 2. 3., "Grupo III" 1. 2.):
        // an item is its group's ("VII.2"), with the group's statement, and a "1." under another heading is
        // not a repeat of this one.
        let sections = headingSections(headings, in: text)
        let sectionOf: (Int) -> String? = { location in sections.last { $0.location < location }?.name ?? carriedSection }
        let restarting = numberingRestarts(marks.filter { $0.kind == .top }.map { ($0.number, sectionOf($0.location)) })
        // "13." over items in alternative isn't a question, but it still ends the one before.
        let alternativeHeadings = marks.enumerated().filter { index, mark in
            mark.kind == .top && index + 1 < marks.count && marks[index + 1].kind == .alternative && marks[index + 1].number == mark.number
        }.map(\.element.location)
        marks = withoutMidLineNumbers(marks, on: page)
        marks = withoutRepeatedLabels(marks, in: text, section: restarting ? sectionOf : { _ in nil })
        marks = marks.map { placed($0, in: text, on: page) }
        guard !marks.isEmpty else { return [] }
        let pageIndex = document.index(for: page)
        // Two columns: the questions are read down the left one, then down the right one.
        let columns = columnLayout(of: page)
        if let columns {
            marks = PDFColumns.readingOrder(marks, in: columns) { mark in
                page.selection(for: mark.labelRange).map { CGPoint(x: $0.bounds(for: page).midX, y: $0.bounds(for: page).maxY) }
            }
        }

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
        // Items labelled by their group's heading: parts of it, like "I.2)".
        var scoped = Set<Int>()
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
            case .nested:
                // "1.2.1" (or "1.2.1.") → "1.2.1", in group 1.
                let full = Self.withoutTrailingMark(text.substring(with: mark.labelRange))
                labelled.append((mark, full, mark.number))
                currentTop = full
            case .top where restarting && sectionOf(mark.location) != nil:
                let section = sectionOf(mark.location) ?? ""
                let label = "\(section).\(mark.number)"
                currentTop = label
                scoped.insert(labelled.count)
                labelled.append((mark, label, section))
            case .named, .top:
                currentTop = mark.number
                labelled.append((mark, mark.number, mark.number))
            case .sub:
                // "(a)" belongs to the numbered question above it.
                let top = currentTop ?? owningTop(before: mark.location, in: marks, text: text) ?? ""
                let group = String(top.prefix { $0 != "." })
                let label = top.isEmpty ? "(\(mark.number))" : "\(top)(\(mark.number))"
                labelled.append((mark, label, top.isEmpty ? mark.number : group))
            }
        }

        if let columns {
            labelled = withGridOwners(labelled, in: columns, on: page)
            return withGroups(
                columnQuestions(labelled, in: columns, on: page, pageIndex: pageIndex, carried: carried), carried: carried
            )
        }

        var questions: [ExamQuestion] = []
        for (index, item) in labelled.enumerated() {
            let start = item.mark.location
            let nextBoundary = partEnd(
                at: index, in: labelled, text: text,
                headings: headings.map(\.range.location), alternativeHeadings: alternativeHeadings
            )
            let blockRange = NSRange(location: start, length: nextBoundary - start)
            guard let block = page.selection(for: blockRange), let labelSelection = page.selection(for: item.mark.labelRange) else { continue }

            // The group runs from its first mark (or heading) to the first mark of another group.
            let firstOfGroup = labelled.first { $0.group == item.group }?.mark.location ?? start
            let groupStart = min(groupStarts[item.group] ?? firstOfGroup, firstOfGroup)
            let groupEnd = (labelled.filter { $0.group != item.group && $0.mark.location > groupStart }.map(\.mark.location)
                + alternativeHeadings.filter { $0 > groupStart }).min() ?? text.length
            var groupText = readingOrder(text, range: NSRange(location: groupStart, length: max(0, groupEnd - groupStart)), on: page)
            if let carried, item.group == carried.label {
                // The statement is on the page before.
                groupText = carried.text + "\n" + groupText
            }

            // A part's group statement: from the group's start to its first part.
            var statementBounds: CGRect?
            let isPart: (Int) -> Bool = { labelled[$0].mark.kind.isPart || scoped.contains($0) }
            if isPart(index),
               let firstPart = labelled.indices.first(where: { labelled[$0].group == item.group && isPart($0) }).map({ labelled[$0].mark.location }),
               firstPart > groupStart,
               let statement = page.selection(for: NSRange(location: groupStart, length: firstPart - groupStart)),
               !(statement.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                statementBounds = withFigureEdge(statement.bounds(for: page).insetBy(dx: -6, dy: -4), on: page)
            }

            var bounds = withFigureEdge(block.bounds(for: page).insetBy(dx: -6, dy: -4), on: page)
            if labelled.indices.contains(index + 1), labelled[index + 1].mark.location == nextBoundary,
               let next = page.selection(for: labelled[index + 1].mark.labelRange) {
                bounds = Self.withoutNextLineSliver(bounds, text: block.bounds(for: page), nextLabel: next.bounds(for: page))
            }
            var body = TextNormalizer.normalize(withoutFooters(readingOrder(text, range: blockRange, on: page))).trimmingCharacters(in: .whitespacesAndNewlines)
            let labelBounds = labelSelection.bounds(for: page)
            // A figure straddling two questions stores its labels after the next question's mark:
            // lines above this label, inside the previous question's height, are that figure's.
            if let previous = questions.last, previous.pageIndex == pageIndex,
               let own = Self.withoutStrayLines(of: block, label: labelBounds, previous: previous.bounds, on: page) {
                bounds = own.bounds
                body = TextNormalizer.normalize(withoutFooters(own.text)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if labelled.indices.contains(index + 1),
               let next = page.selection(for: labelled[index + 1].mark.labelRange) {
                bounds = Self.endingAbove(bounds, label: labelBounds, nextLabel: next.bounds(for: page))
            }
            questions.append(ExamQuestion(
                label: item.label,
                group: item.group,
                pageIndex: pageIndex,
                labelBounds: labelBounds,
                bounds: bounds,
                text: body,
                groupText: TextNormalizer.normalize(withoutFooters(groupText)).trimmingCharacters(in: .whitespacesAndNewlines),
                statementBounds: statementBounds
            ))
        }
        return withGroups(questions, carried: carried)
    }

    /// A figure's frame runs a little below its lowest label (a pin, an axis number): the crop takes that edge in
    /// when the strip under the text holds no text of its own (so never a line of the next question).
    private static func withFigureEdge(_ bounds: CGRect, on page: PDFPage) -> CGRect {
        // A frame or a feedback wire runs 10 to 20 points under its lowest label: the most that is free of text.
        for reach in [20.0, 10.0] {
            let strip = CGRect(x: bounds.minX, y: bounds.minY - reach, width: bounds.width, height: reach)
                .intersection(page.bounds(for: .mediaBox))
            guard strip.height > 4 else { continue }
            let text = page.selection(for: strip)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard text.isEmpty else { continue }
            return CGRect(x: bounds.minX, y: strip.minY, width: bounds.width, height: bounds.height + (bounds.minY - strip.minY))
        }
        return bounds
    }

    /// The question's own lines, when some of the selection are stray: above its label and inside the
    /// vertical span of the question before (a figure that straddles the two). Nil when nothing is stray.
    private static func withoutStrayLines(of block: PDFSelection, label: CGRect, previous: CGRect, on page: PDFPage) -> (bounds: CGRect, text: String)? {
        let lines = block.selectionsByLine()
        let stray: (PDFSelection) -> Bool = { line in
            let box = line.bounds(for: page)
            return box.midY > label.maxY + 2 && box.midY >= previous.minY && box.midY <= previous.maxY
        }
        guard lines.contains(where: stray), lines.contains(where: { !stray($0) }) else { return nil }
        let kept = lines.filter { !stray($0) }
        let bounds = kept.reduce(CGRect.null) { $0.union($1.bounds(for: page)) }.union(label).insetBy(dx: -6, dy: -4)
        return (bounds, kept.compactMap(\.string).joined(separator: "\n"))
    }

    /// Each question knows the labels of its whole group, for the model.
    private static func withGroups(_ questions: [ExamQuestion], carried: (label: String, text: String)?) -> [ExamQuestion] {
        questions.map { question in
            var question = question
            let group = questions.filter { $0.group == question.group }
            question.groupLabels = group.map(\.label)
            question.groupBounds = group.reduce(CGRect.null) { $0.union($1.bounds) }
            question.startsOnPreviousPage = carried.map { $0.label == question.group } ?? false
            return question
        }
    }

    // MARK: Two columns

    /// The columns of a page, or nil for one column.
    private static func columnLayout(of page: PDFPage) -> PDFColumns.Layout? {
        let media = page.bounds(for: .mediaBox)
        guard let whole = page.selection(for: media) else { return nil }
        let lines = whole.selectionsByLine().map { $0.bounds(for: page) }
        return PDFColumns.layout(lines: lines, pageWidth: Double(media.width))
    }

    /// A grid of parts set across both columns under one statement («1. Resolva…» over a)–h) and i)–q)): read column
    /// by column, the right column's parts come after the next question («2.») in the left one and were taken for its
    /// parts. A part level with a part of the left column, whose letter comes after it, is a part of that one's question.
    private static func withGridOwners(
        _ labelled: [(mark: Mark, label: String, group: String)], in layout: PDFColumns.Layout, on page: PDFPage
    ) -> [(mark: Mark, label: String, group: String)] {
        let boxes = labelled.map { page.selection(for: $0.mark.labelRange)?.bounds(for: page) }
        var out = labelled
        // The question the last right-column part was given, and that part's letter: the next letter follows it.
        var previous: (top: String, group: String, number: String)?
        for (index, item) in labelled.enumerated() {
            guard item.mark.kind == .sub, let box = boxes[index], layout.column(of: Double(box.midX)) == 1 else {
                if item.mark.kind != .sub { previous = nil }
                continue
            }
            let level = labelled.indices.first { other in
                guard labelled[other].mark.kind == .sub, let rect = boxes[other], layout.column(of: Double(rect.midX)) == 0 else { return false }
                return abs(rect.midY - box.midY) < max(4, min(rect.height, box.height) * 0.6) && labelled[other].mark.number < item.mark.number
            }
            var owner: (top: String, group: String)?
            if let level {
                owner = (String(labelled[level].label.prefix { $0 != "(" }), labelled[level].group)
            } else if let previous, let last = previous.number.unicodeScalars.first, let this = item.mark.number.unicodeScalars.first,
                      item.mark.number.count == 1, this.value == last.value + 1 {
                // Under the left column's last row: the letter after the part above it.
                owner = (previous.top, previous.group)
            }
            if let owner, owner.group != item.group {
                out[index] = (item.mark, "\(owner.top)(\(item.mark.number))", owner.group)
            }
            let kept = out[index]
            previous = (String(kept.label.prefix { $0 != "(" }), kept.group, item.mark.number)
        }
        return out
    }

    /// Questions of a two-column page. Each runs from its label down to the next label in the
    /// same column (or the column's last line), so what the text layer stores between the columns
    /// does not matter, and one column's text is never mixed into the other's.
    private static func columnQuestions(
        _ labelled: [(mark: Mark, label: String, group: String)], in layout: PDFColumns.Layout,
        on page: PDFPage, pageIndex: Int, carried: (label: String, text: String)?
    ) -> [ExamQuestion] {
        let anchors = labelled.map { page.selection(for: $0.mark.labelRange)?.bounds(for: page) }
        var blocks: [(bounds: CGRect, text: String)?] = []
        for (index, anchor) in anchors.enumerated() {
            guard let anchor else { blocks.append(nil); continue }
            let column = layout.column(of: Double(anchor.midX))
            let next = anchors.enumerated().first { other in
                guard other.offset > index, let rect = other.element else { return false }
                return layout.column(of: Double(rect.midX)) == column && rect.midY < anchor.midY - 1
            }?.element
            let top = Double(anchor.maxY) + 2
            let floor = next.map { Double($0.maxY) + 1 } ?? layout.bottom(of: column) - 2
            let sides = layout.range(of: column)
            guard floor < top else { blocks.append(nil); continue }
            let area = CGRect(x: sides.lowerBound - 2, y: floor, width: sides.upperBound - sides.lowerBound + 4, height: top - floor)
            guard let selection = page.selection(for: area) else { blocks.append(nil); continue }
            let text = TextNormalizer.normalize(withoutFooters(selection.string ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
            blocks.append((selection.bounds(for: page).union(anchor).insetBy(dx: -6, dy: -4), text))
        }
        var questions: [ExamQuestion] = []
        for (index, item) in labelled.enumerated() {
            guard let anchor = anchors[index], let block = blocks[index] else { continue }
            let members = labelled.indices.filter { labelled[$0].group == item.group }
            var groupText = members.compactMap { blocks[$0]?.text }.joined(separator: "\n")
            if let carried, item.group == carried.label { groupText = carried.text + "\n" + groupText }
            var statementBounds: CGRect?
            if item.mark.kind == .sub,
               let parent = members.last(where: { $0 < index && labelled[$0].mark.kind != .sub }),
               let statement = blocks[parent], !statement.text.isEmpty {
                statementBounds = statement.bounds
            }
            questions.append(ExamQuestion(
                label: item.label, group: item.group, pageIndex: pageIndex, labelBounds: anchor,
                bounds: block.bounds, text: block.text,
                groupText: groupText.trimmingCharacters(in: .whitespacesAndNewlines), statementBounds: statementBounds
            ))
        }
        return questions
    }

    /// Where this part's own text ends: the next sibling label or question
    /// number in the raw text, even when that label was not kept as a mark.
    private static func partEnd(
        at index: Int, in labelled: [(mark: Mark, label: String, group: String)],
        text: NSString, headings: [Int], alternativeHeadings: [Int]
    ) -> Int {
        let item = labelled[index]
        let start = item.mark.location
        let fromLabel = NSMaxRange(item.mark.labelRange)
        var ends = labelled.dropFirst(index + 1).map(\.mark.location)
            + headings + alternativeHeadings
        ends.append(contentsOf: scannedPartBoundaries(after: fromLabel, kind: item.mark.kind, in: text))
        return ends.filter { $0 > start }.min() ?? text.length
    }

    private static let subSiblingPattern = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(\(?(?:[a-z]|"# + romanSubPattern + #")\))(?:\s+|(?=[\d√(|]))"#)

    /// The numbered or decimal item this alínea continues, when marks are in order.
    private static func owningTop(before location: Int, in marks: [Mark], text: NSString) -> String? {
        for mark in marks.reversed() where mark.location < location {
            switch mark.kind {
            case .top, .named: return mark.number
            case .decimal: return String(text.substring(with: mark.labelRange).dropLast())
            case .nested: return withoutTrailingMark(text.substring(with: mark.labelRange))
            case .alternative: return text.substring(with: mark.labelRange)
            case .roman:
                let full = text.substring(with: mark.labelRange)
                return String(full.prefix { $0 != "." })
            case .sub: continue
            }
        }
        return nil
    }
    private static let topSiblingPattern = try! NSRegularExpression(pattern: QuestionLabels.topPattern)

    /// The 4 pt of padding under a question reaches into the next line when the lines are tight:
    /// keep the padding off the next label's top (never the question's own text or a figure's edge).
    static func withoutNextLineSliver(_ bounds: CGRect, text: CGRect, nextLabel: CGRect) -> CGRect {
        let padded = bounds.minY < text.minY && text.minY - bounds.minY <= 4.5
        guard padded, nextLabel.maxY < text.minY + 4.5, nextLabel.maxY > bounds.minY else { return bounds }
        var trimmed = bounds
        trimmed.size.height -= max(nextLabel.maxY, text.minY - 1) - bounds.minY
        trimmed.origin.y = max(nextLabel.maxY, text.minY - 1)
        return trimmed
    }

    /// A part ends above the next part's label: a figure edge or the padding never shows half of "(iv) Determine".
    /// Only when the next label is on a line below this one (not beside it).
    static func endingAbove(_ bounds: CGRect, label: CGRect, nextLabel: CGRect) -> CGRect {
        guard nextLabel.height > 0, nextLabel.maxY < label.minY + 1, nextLabel.maxY > bounds.minY else { return bounds }
        var trimmed = bounds
        trimmed.size.height -= nextLabel.maxY - bounds.minY
        trimmed.origin.y = nextLabel.maxY
        return trimmed
    }

    /// "1.2.1." or "1.2.1)" → "1.2.1".
    static func withoutTrailingMark(_ label: String) -> String {
        label.last.map { $0 == "." || $0 == ")" } == true ? String(label.dropLast()) : label
    }

    private static func scannedPartBoundaries(after location: Int, kind: Kind, in text: NSString) -> [Int] {
        guard location < text.length else { return [] }
        let range = NSRange(location: location, length: text.length - location)
        let raw = text as String
        var found: [Int] = []
        if kind == .sub {
            found += subSiblingPattern.matches(in: raw, range: range).map(\.range.location)
        }
        if kind == .sub || kind == .decimal || kind == .nested {
            found += QuestionText.decimalPartExpression.matches(in: raw, range: range).map(\.range.location)
            found += QuestionLabels.nestedExpression.matches(in: raw, range: range).map(\.range.location)
        }
        if kind == .sub || kind == .decimal || kind == .nested || kind == .top {
            found += topSiblingPattern.matches(in: raw, range: range).map(\.range.location)
            found += patterns.filter { $0.0 == .roman || $0.0 == .named || $0.0 == .alternative }.flatMap { _, pattern in
                pattern.matches(in: raw, range: range).map(\.range.location)
            }
        }
        return found
    }

    /// A number the text layer stores at the start of a line that the page prints after other words on its line:
    /// «3.» of «x0 = 2/3.», a fraction's denominator and its full stop (CDI sheet 1, question 3). Not a question: kept,
    /// it hid the real «3.» as a repeat, and question 3's parts were labelled 2(a)…
    private static func withoutMidLineNumbers(_ marks: [Mark], on page: PDFPage) -> [Mark] {
        marks.filter { mark in
            guard mark.kind == .top, let box = page.selection(for: mark.labelRange)?.bounds(for: page), box.width > 0 else { return true }
            let before = CGRect(x: box.minX - 14, y: box.minY + box.height * 0.2, width: 13, height: box.height * 0.6)
            return (page.selection(for: before)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// A numbered list inside a statement ("Procedimento: 1. Marcaram-se…")
    /// reuses the labels of the questions after it: when a label comes back
    /// later on the page, the earlier one is not a question.
    /// Likewise "5." over its two items in alternative, "5.(AE2018)" and
    /// "5.(AE2023)", only introduces them.
    private static func withoutRepeatedLabels(_ marks: [Mark], in text: NSString, section: (Int) -> String? = { _ in nil }) -> [Mark] {
        marks.enumerated().filter { index, mark in
            guard mark.kind == .top else { return true }
            let label = text.substring(with: mark.labelRange)
            if index + 1 < marks.count, marks[index + 1].kind == .alternative, marks[index + 1].number == mark.number { return false }
            let own = section(mark.location)
            return !marks.dropFirst(index + 1).contains {
                $0.kind == .top && text.substring(with: $0.labelRange) == label && section($0.location) == own
            }
        }.map(\.element)
    }

    // MARK: Groups that number from 1

    /// The page's group headings ("Grupo VII", "PARTE B") by name, where each starts in the text, in order.
    private static func headingSections(_ headings: [NSTextCheckingResult], in text: NSString) -> [(name: String, location: Int)] {
        headings.compactMap { heading -> (name: String, location: Int)? in
            let range = heading.range(at: 1).location != NSNotFound ? heading.range(at: 1) : heading.range(at: 2)
            guard range.location != NSNotFound else { return nil }
            return (text.substring(with: range), heading.range.location)
        }.sorted { $0.location < $1.location }
    }

    /// Whether the items under the headings are numbered from 1 in each group: a number comes back under another
    /// heading, or a group other than the first starts at 1. Items with no heading above them (nil) don't count
    /// as a group. "GRUPO I 1. 2. 3. GRUPO II 4. 5." numbers on and keeps its labels.
    static func numberingRestarts(_ items: [(number: String, section: String?)]) -> Bool {
        var seen: [String: String] = [:]
        var firsts: [String: String] = [:]
        for item in items {
            guard let section = item.section else { continue }
            if let other = seen[item.number], other != section { return true }
            seen[item.number] = seen[item.number] ?? section
            firsts[section] = firsts[section] ?? item.number
        }
        let firstGroups: Set<String> = ["I", "A", "1"]
        return firsts.contains { section, number in number == "1" && !firstGroups.contains(section) }
    }

    /// Where each group heading ("Grupo II", "Secção II") is printed on `page`.
    nonisolated static func headingBounds(on page: PDFPage) -> [CGRect] {
        guard let raw = page.string else { return [] }
        return headingPattern.matches(in: raw, range: NSRange(location: 0, length: (raw as NSString).length)).compactMap { match in
            guard let bounds = page.selection(for: match.range)?.bounds(for: page), !bounds.isNull, !bounds.isEmpty else { return nil }
            return bounds
        }
    }

    /// The name of the last group heading printed on `page`, if any.
    static func lastHeadingName(on page: PDFPage) -> String? {
        guard let raw = page.string else { return nil }
        let text = raw as NSString
        return headingSections(headingPattern.matches(in: raw, range: NSRange(location: 0, length: text.length)), in: text).last?.name
    }

    /// The last heading of `page` when no item of it is on that page: its statement (from the heading to the end of
    /// the page's text, page number left out) belongs to the items at the top of the next page.
    static func trailingHeading(on page: PDFPage) -> (name: String, bounds: CGRect, text: String)? {
        guard let raw = page.string else { return nil }
        let text = raw as NSString
        guard let last = headingSections(headingPattern.matches(in: raw, range: NSRange(location: 0, length: text.length)), in: text).last else { return nil }
        let questions = questions(on: page)
        let heading = page.selection(for: NSRange(location: last.location, length: 1))?.bounds(for: page) ?? .null
        // No item of its own on this page, and no item printed under it (numbering that runs on across groups).
        guard !heading.isNull, !questions.contains(where: { $0.group == last.name || $0.labelBounds.maxY < heading.minY }) else { return nil }
        var tail = text.substring(from: last.location)
        // The page number under the text is not the statement's.
        if let range = tail.range(of: #"\s*\n\s*\d{1,3}\s*$"#, options: .regularExpression) { tail.removeSubrange(range) }
        tail = tail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard tail.count > 12, let selection = page.selection(for: NSRange(location: last.location, length: (tail as NSString).length)) else { return nil }
        let statement = TextNormalizer.normalize(withoutFooters(tail))
        return (last.name, selection.bounds(for: page).insetBy(dx: -6, dy: -4), statement)
    }

    /// Some PDFs put a label in the text beside the wrong line ("7.3. 2019,"
    /// where "2019," ends the line of 7.2). Then the question starts at the
    /// line printed level with the label, a little further on.
    private static func placed(_ mark: Mark, in text: NSString, on page: PDFPage) -> Mark {
        guard mark.kind == .decimal || mark.kind == .nested || mark.kind == .top,
              let label = page.selection(for: mark.labelRange)?.bounds(for: page), label.height > 0
        else { return mark }
        let tolerance = label.height * 0.6
        func firstCharacter(from location: Int) -> (index: Int, bounds: CGRect)? {
            var index = location
            while index < text.length, let scalar = UnicodeScalar(text.character(at: index)),
                  CharacterSet.whitespacesAndNewlines.contains(scalar) { index += 1 }
            guard index < text.length, let character = page.selection(for: NSRange(location: index, length: 1)) else { return nil }
            return (index, character.bounds(for: page))
        }
        guard let next = firstCharacter(from: NSMaxRange(mark.labelRange)),
              abs(next.bounds.midY - label.midY) > tolerance else { return mark }
        // Look a few lines on for the line level with the label, right of it.
        var lineStart = NSMaxRange(text.lineRange(for: NSRange(location: next.index, length: 0)))
        for _ in 0..<20 where lineStart < text.length {
            if let first = firstCharacter(from: lineStart),
               abs(first.bounds.midY - label.midY) <= tolerance, first.bounds.minX >= label.maxX - 2 {
                return Mark(kind: mark.kind, location: first.index, labelRange: mark.labelRange, number: mark.number)
            }
            lineStart = NSMaxRange(text.lineRange(for: NSRange(location: lineStart, length: 0)))
        }
        return mark
    }

    /// Glyphs in x-order, with operators that sat on their own baseline or in
    /// a gap put back into the equation, and a stem clause that was stored
    /// after the options put back in front of them.
    private static func readingOrder(_ string: NSString, range: NSRange, on page: PDFPage) -> String {
        guard range.location >= 0, range.length >= 0, NSMaxRange(range) <= string.length else { return "" }
        var glyphs: [PDFReadingOrder.Glyph] = []
        var index = range.location
        while index < NSMaxRange(range) {
            // A whole character: maths letters (𝑘, 𝑅) are two UTF-16 units, and half of one is dropped.
            let unit = string.rangeOfComposedCharacterSequence(at: index)
            let ch = TextNormalizer.mathLettersToPlain(string.substring(with: unit))
            if ch == "\n" || ch == "\r" {
                glyphs.append(.init(x: 0, y: 0, character: "\n"))
                index = NSMaxRange(unit)
                continue
            }
            let bounds = page.selection(for: unit)?.bounds(for: page)
            let placed = (bounds?.width ?? 0) > 0 || (bounds?.height ?? 0) > 0
            let x = placed ? Double(bounds!.minX) : Double(index)
            let y = placed ? Double(bounds!.midY) : 0
            glyphs.append(.init(x: x, y: y, character: ch))
            index = NSMaxRange(unit)
        }
        glyphs = PDFReadingOrder.inserting(operators(among: glyphs, on: page), into: glyphs)
        let assembled = PDFReadingOrder.stemBeforeOptions(PDFReadingOrder.assemble(glyphs))
        let decoded = PDFContentText.glyphs(on: page)
        guard !decoded.isEmpty else { return assembled }
        return PDFReadingOrder.restoringOptions(in: assembled, glyphs: decoded)
    }

    /// Operators whose glyph is missing from the string but still selectable in the gap.
    private static func operators(among glyphs: [PDFReadingOrder.Glyph], on page: PDFPage) -> [(x: Double, y: Double, text: String)] {
        let placed = glyphs.filter { $0.character != "\n" && $0.character != "\r" }
        let ordered = placed.sorted { $0.x < $1.x }
        var found: [(x: Double, y: Double, text: String)] = []
        for pair in zip(ordered, ordered.dropFirst()) {
            guard abs(pair.0.y - pair.1.y) < 4 else { continue }
            let gap = pair.1.x - pair.0.x
            guard gap > 7 else { continue }
            let x = (pair.0.x + pair.1.x) / 2
            let y = (pair.0.y + pair.1.y) / 2
            let rect = CGRect(x: x - 3, y: y - 5, width: 6, height: 10)
            guard let raw = page.selection(for: rect)?.string, let text = PDFReadingOrder.operatorText(raw) else { continue }
            found.append((x, y, text))
        }
        return found
    }

    private static func withoutFooters(_ text: String) -> String {
        footerPattern.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: "")
    }

    /// Option lists aren't questions. On a page numbered "1.", "2.1." or
    /// "I.1)", a "(1)" is an option ("(1) Basalto", "(2) Calcário"), and a
    /// short "(a)" is a row to match or a gap to fill, answered with its
    /// question; a header row "(a) (b) (c) (d)" is never a part. Pages that
    /// number their questions "(1)", "(2)" keep them.
    /// A label the text layer stores after other words on the same line ("…dx. 2. Let F", "1.1. 1.2. Determine")
    /// that the page prints at the start of a line of its own: the space before it becomes a line break, so the
    /// label patterns, which look at line starts, find it. The text keeps its length, so every range still holds.
    /// `breaks`: where a line break was put in.
    static func withVisualLineBreaks(_ raw: String, on page: PDFPage) -> (text: String, breaks: Set<Int>) {
        let text = raw as NSString
        let candidates = midLineLabel.matches(in: raw, range: NSRange(location: 0, length: text.length))
        guard !candidates.isEmpty else { return (raw, []) }
        let out = NSMutableString(string: raw)
        var breaks = Set<Int>()
        for match in candidates {
            let label = match.range(at: 1)
            let space = label.location - 1
            guard space > 0 else { continue }
            var previous = space - 1
            while previous > 0, CharacterSet.whitespaces.contains(UnicodeScalar(text.character(at: previous)) ?? " ") { previous -= 1 }
            guard let labelBox = page.selection(for: label)?.bounds(for: page),
                  let before = page.selection(for: NSRange(location: previous, length: 1))?.bounds(for: page),
                  !labelBox.isEmpty, !before.isEmpty else { continue }
            if startsVisualLine(label: labelBox, after: before) {
                out.replaceCharacters(in: NSRange(location: space, length: 1), with: "\n")
                breaks.insert(space)
            }
        }
        return (out as String, breaks)
    }

    /// The label is printed below the glyph stored before it, or back at the left of the line: a line of its own.
    static func startsVisualLine(label: CGRect, after previous: CGRect) -> Bool {
        let lineHeight = max(min(label.height, previous.height), 4)
        let below = label.midY < previous.midY - lineHeight * 0.6
        let backLeft = label.minX < previous.minX - 40 && abs(label.midY - previous.midY) > lineHeight * 0.3
        return below || backLeft
    }

    /// "2.", "1.2." or "(b)" after a space in the middle of a stored line, followed by a space.
    private static let midLineLabel = try! NSRegularExpression(
        pattern: #"(?<=\S[ \t\x{00A0}])(\d{1,2}(?:\.\d{1,2})?\.|\([a-h]\))(?=[ \t\x{00A0}])"#
    )

    /// `separated`: line breaks put in before labels the page prints on lines of their own. A part label right
    /// before one ("(a)⏎(b)⏎Figure 1 … Find the maximum height …") has its words stored further on: still a part.
    private static func withoutOptions(_ marks: [Mark], in text: NSString, separated: Set<Int> = []) -> [Mark] {
        let numbered = marks.contains { mark in
            switch mark.kind {
            case .roman, .alternative, .decimal, .nested, .named: return true
            case .top: return !text.substring(with: mark.labelRange).hasPrefix("(")
            case .sub: return false
            }
        }
        var kept: [Mark] = []
        for (index, mark) in marks.enumerated() {
            let end = index + 1 < marks.count ? marks[index + 1].location : text.length
            let afterLabel = NSMaxRange(mark.labelRange)
            let body = text.substring(with: NSRange(location: afterLabel, length: max(0, end - afterLabel)))
            // The question this mark would be a part of, and its instructions.
            let owner = kept.last { $0.kind != .sub }
            let instructions = owner.map { text.substring(with: NSRange(location: $0.location, length: mark.location - $0.location)) } ?? ""
            switch mark.kind {
            case .top where numbered && text.substring(with: mark.labelRange).hasPrefix("("):
                continue
            // A real part keeps its text, however short ("(c) g(x)"); a header row, a gap
            // in a sentence and rows to match are not parts.
            case .sub where !separated.contains(afterLabel + (body.hasPrefix(" ") ? 1 : 0)) && !separated.contains(afterLabel)
                && !QuestionLabels.isSubItem(body: body, instructions: instructions, numbered: numbered):
                continue
            default:
                kept.append(mark)
            }
        }
        return kept
    }
}
