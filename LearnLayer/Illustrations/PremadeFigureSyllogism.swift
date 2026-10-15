//
//  PremadeFigureSyllogism.swift
//  LearnLayer
//

import Foundation

// MARK: - Categorical syllogisms

/// The three terms of a syllogism: the subject S and the predicate P of the conclusion, and the middle term M.
enum SyllogismTerm: Int {
    case subject = 0, predicate = 1, middle = 2

    var letter: String {
        switch self {
        case .subject: return "S"
        case .predicate: return "P"
        case .middle: return "M"
        }
    }
}

/// The four categorical propositions: A "all x are y", E "no x is y", I "some x is y", O "some x is not y".
enum CategoricalKind: Int, CaseIterable {
    case a = 0, e, i, o

    var letter: String {
        switch self {
        case .a: return "A"
        case .e: return "E"
        case .i: return "I"
        case .o: return "O"
        }
    }

    var isUniversal: Bool { self == .a || self == .e }

    init?(letter: Character) {
        switch letter {
        case "A", "a": self = .a
        case "E", "e": self = .e
        case "I", "i": self = .i
        case "O", "o": self = .o
        default: return nil
        }
    }
}

struct CategoricalStatement: Equatable, Hashable {
    var kind: CategoricalKind
    var subject: SyllogismTerm
    var predicate: SyllogismTerm

    /// The term that is neither subject nor predicate.
    var other: SyllogismTerm {
        SyllogismTerm(rawValue: 3 - subject.rawValue - predicate.rawValue) ?? .middle
    }

    /// Whether the statement is true when region r (bit 0: in S, bit 1: in P, bit 2: in M) is non-empty exactly where `filled` says.
    func holds(_ filled: [Bool]) -> Bool {
        let regions = filled.indices.filter { Self.contains($0, subject) }
        switch kind {
        case .a: return regions.filter { !Self.contains($0, predicate) }.allSatisfy { !filled[$0] }
        case .e: return regions.filter { Self.contains($0, predicate) }.allSatisfy { !filled[$0] }
        case .i: return regions.contains { Self.contains($0, predicate) && filled[$0] }
        case .o: return regions.contains { !Self.contains($0, predicate) && filled[$0] }
        }
    }

    static func contains(_ region: Int, _ term: SyllogismTerm) -> Bool { (region >> term.rawValue) & 1 == 1 }

    /// The regions the statement is about: where its subject and predicate agree with it (for A and E: the ones it empties).
    var regions: [Int] {
        (0..<8).filter { region in
            guard Self.contains(region, subject) else { return false }
            switch kind {
            case .a, .o: return !Self.contains(region, predicate)
            case .e, .i: return Self.contains(region, predicate)
            }
        }
    }
}

enum SyllogismVerdict: Equatable {
    /// True in every situation where the premises are.
    case valid
    /// Only when no term is empty: the traditional "existential import".
    case validWithImport
    case invalid
    /// No situation makes both premises true.
    case incompatiblePremises
}

struct Syllogism: Equatable {
    var major: CategoricalKind
    var minor: CategoricalKind
    var conclusion: CategoricalKind
    /// 1 to 4: where the middle term stands in the two premises.
    var figure: Int

    var majorStatement: CategoricalStatement {
        let middleFirst = figure == 1 || figure == 3
        return CategoricalStatement(kind: major, subject: middleFirst ? .middle : .predicate, predicate: middleFirst ? .predicate : .middle)
    }

    var minorStatement: CategoricalStatement {
        let middleLast = figure == 1 || figure == 2
        return CategoricalStatement(kind: minor, subject: middleLast ? .subject : .middle, predicate: middleLast ? .middle : .subject)
    }

    var conclusionStatement: CategoricalStatement { CategoricalStatement(kind: conclusion, subject: .subject, predicate: .predicate) }

    var mood: String { major.letter + minor.letter + conclusion.letter + "-\(figure)" }

    /// "AAA-1": three letters and the figure.
    init?(mood text: String) {
        let characters = Array(text.trimmingCharacters(in: .whitespaces))
        guard characters.count == 5, characters[3] == "-" || characters[3] == " ",
              let a = CategoricalKind(letter: characters[0]), let b = CategoricalKind(letter: characters[1]),
              let c = CategoricalKind(letter: characters[2]),
              let figure = Int(String(characters[4])), (1...4).contains(figure) else { return nil }
        self.init(major: a, minor: b, conclusion: c, figure: figure)
    }

    init(major: CategoricalKind, minor: CategoricalKind, conclusion: CategoricalKind, figure: Int) {
        self.major = major
        self.minor = minor
        self.conclusion = conclusion
        self.figure = figure
    }

    /// Looks at every way the seven regions of three overlapping sets can be empty or not.
    var verdict: SyllogismVerdict {
        var premisesCan = false, failsAnywhere = false, failsWithImport = false
        for pattern in 0..<256 {
            let filled = (0..<8).map { (pattern >> $0) & 1 == 1 }
            guard majorStatement.holds(filled), minorStatement.holds(filled) else { continue }
            premisesCan = true
            if conclusionStatement.holds(filled) { continue }
            failsAnywhere = true
            let nonEmpty = [SyllogismTerm.subject, .predicate, .middle].allSatisfy { term in
                filled.indices.contains { CategoricalStatement.contains($0, term) && filled[$0] }
            }
            if nonEmpty { failsWithImport = true }
        }
        if !premisesCan { return .incompatiblePremises }
        if !failsAnywhere { return .valid }
        return failsWithImport ? .invalid : .validWithImport
    }

    /// The traditional names of the 24 valid moods; the nine marked need the existential import.
    static let names: [String: String] = [
        "AAA-1": "Barbara", "EAE-1": "Celarent", "AII-1": "Darii", "EIO-1": "Ferio", "AAI-1": "Barbari", "EAO-1": "Celaront",
        "EAE-2": "Cesare", "AEE-2": "Camestres", "EIO-2": "Festino", "AOO-2": "Baroco", "EAO-2": "Cesaro", "AEO-2": "Camestros",
        "IAI-3": "Disamis", "AII-3": "Datisi", "OAO-3": "Bocardo", "EIO-3": "Ferison", "AAI-3": "Darapti", "EAO-3": "Felapton",
        "AEE-4": "Camenes", "IAI-4": "Dimaris", "EIO-4": "Fresison", "AAI-4": "Bramantip", "AEO-4": "Camenos", "EAO-4": "Fesapo",
    ]
}

// MARK: - Three-circle Venn diagram

enum VennDiagram {
    struct Circle {
        var centre: Point2D
        var radius: Double

        func contains(_ point: Point2D) -> Bool { hypot(point.x - centre.x, point.y - centre.y) < radius }
        /// How far a point is from the circle's edge, inside or out.
        func edgeDistance(_ point: Point2D) -> Double { abs(hypot(point.x - centre.x, point.y - centre.y) - radius) }
    }

    /// S, P and M, in the order of `SyllogismTerm`.
    static let circles: [Circle] = [
        Circle(centre: Point2D(x: 1.9, y: 3.6), radius: 1.0),
        Circle(centre: Point2D(x: 3.3, y: 3.6), radius: 1.0),
        Circle(centre: Point2D(x: 2.6, y: 2.4), radius: 1.0),
    ]

    /// Bit 0: in S, bit 1: in P, bit 2: in M.
    static func region(at point: Point2D) -> Int {
        var region = 0
        for (index, circle) in circles.enumerated() where circle.contains(point) { region |= 1 << index }
        return region
    }

    /// For each region inside at least one circle, the point farthest from every edge, found on a fine grid.
    static let poles: [Int: (point: Point2D, clearance: Double)] = {
        var best: [Int: (point: Point2D, clearance: Double)] = [:]
        var y = 1.3
        while y <= 4.7 {
            var x = 0.8
            while x <= 4.4 {
                let point = Point2D(x: x, y: y)
                let region = region(at: point)
                if region != 0 {
                    let clearance = circles.map { $0.edgeDistance(point) }.min() ?? 0
                    if clearance > (best[region]?.clearance ?? -1) { best[region] = (point, clearance) }
                }
                x += 0.02
            }
            y += 0.02
        }
        return best
    }()

    /// A point on the edge of circle `edge` lying inside `inside` and, as asked, inside or outside `other`.
    static func edgePoint(of edge: SyllogismTerm, inside: SyllogismTerm, other: SyllogismTerm, otherInside: Bool) -> (point: Point2D, clearance: Double)? {
        let ring = circles[edge.rawValue]
        var best: (point: Point2D, clearance: Double)?
        for step in 0..<720 {
            let angle = Double(step) * Double.pi / 360
            let point = Point2D(x: ring.centre.x + ring.radius * cos(angle), y: ring.centre.y + ring.radius * sin(angle))
            guard circles[inside.rawValue].contains(point), circles[other.rawValue].contains(point) == otherInside else { continue }
            let clearance = min(circles[inside.rawValue].edgeDistance(point), circles[other.rawValue].edgeDistance(point))
            if clearance > (best?.clearance ?? -1) { best = (point, clearance) }
        }
        return best
    }
}

/// What the premises put on the diagram: the regions they empty, and where each "some" is marked.
struct VennMarks {
    struct Cross {
        var point: Point2D
        var clearance: Double
        /// The regions the "some" may be in: one, or two when it sits on the edge between them.
        var regions: [Int]
    }

    var shaded: Set<Int> = []
    var crosses: [Cross] = []
    /// A premise that wants a cross where every candidate region is already empty.
    var inconsistent = false
}

extension Syllogism {
    /// Premises in the order they are put on the diagram: the universal ones first, as the method asks.
    var drawingOrder: [CategoricalStatement] {
        let premises = [majorStatement, minorStatement]
        return premises.filter { $0.kind.isUniversal } + premises.filter { !$0.kind.isUniversal }
    }

    /// The diagram after each premise in `drawingOrder`.
    func vennMarks() -> [VennMarks] {
        var marks = VennMarks()
        var steps: [VennMarks] = []
        for statement in drawingOrder {
            if statement.kind.isUniversal {
                marks.shaded.formUnion(statement.regions)
            } else {
                // Candidates differ only in the third term. One left unshaded takes the cross; two put it on the edge between them.
                let open = statement.regions.filter { !marks.shaded.contains($0) && $0 != 0 }
                if open.count == 1, let pole = VennDiagram.poles[open[0]] {
                    marks.crosses.append(.init(point: pole.point, clearance: pole.clearance, regions: open))
                } else if open.count == 2 {
                    let wantsPredicate = statement.kind == .i
                    if let spot = VennDiagram.edgePoint(of: statement.other, inside: statement.subject, other: statement.predicate, otherInside: wantsPredicate) {
                        marks.crosses.append(.init(point: spot.point, clearance: spot.clearance, regions: open))
                    }
                } else {
                    marks.inconsistent = true
                }
            }
            steps.append(marks)
        }
        return steps
    }
}

extension Syllogism {
    /// Whether the diagram of the premises already shows the conclusion: its regions all shaded (for A and E),
    /// or a cross that can only be in them (for I and O). This is the method taught; `verdict` is the proof.
    var diagramShowsConclusion: Bool {
        guard let marks = vennMarks().last else { return false }
        let regions = conclusionStatement.regions
        if conclusion.isUniversal { return regions.allSatisfy { marks.shaded.contains($0) } }
        return marks.crosses.contains { cross in !cross.regions.isEmpty && cross.regions.allSatisfy { regions.contains($0) } }
    }
}

extension PremadeFigure {
    private func statementText(_ statement: CategoricalStatement, terms: [String], canvas: FigureCanvas) -> String {
        let x = terms[statement.subject.rawValue], y = terms[statement.predicate.rawValue]
        switch statement.kind {
        case .a: return canvas.say("Tudo o que é \(x) é \(y)", "Everything that is \(x) is \(y)")
        case .e: return canvas.say("Nada do que é \(x) é \(y)", "Nothing that is \(x) is \(y)")
        case .i: return canvas.say("Existe algo que é \(x) e é \(y)", "Something is both \(x) and \(y)")
        case .o: return canvas.say("Existe algo que é \(x) e não é \(y)", "Something is \(x) and is not \(y)")
        }
    }

    /// Reads a one-letter option (A, E, I, O) written as a letter or as 0 to 3.
    private func kindParam(_ key: String) -> CategoricalKind? {
        guard let value = params[key] else { return nil }
        if case .string(let text) = value, text.count == 1, let letter = text.first, let kind = CategoricalKind(letter: letter) { return kind }
        guard let number = value.number, number.isFinite, abs(number) < 100 else { return nil }
        return CategoricalKind(rawValue: Int(number.rounded()))
    }

    func compileSyllogismVenn(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        let syllogism: Syllogism
        if params["major"] != nil || params["minor"] != nil || params["conclusion"] != nil || params["figure"] != nil {
            guard let major = kindParam("major"), let minor = kindParam("minor"), let conclusion = kindParam("conclusion"),
                  let figure = integerParam("figure"), (1...4).contains(figure) else { return nil }
            syllogism = Syllogism(major: major, minor: minor, conclusion: conclusion, figure: figure)
        } else if let mood = textParam("mood"), let parsed = Syllogism(mood: mood) {
            syllogism = parsed
        } else {
            return nil
        }
        var terms: [String] = []
        for key in ["S", "P", "M"] {
            guard let text = textParam(key), text.count <= 10 else { return nil }
            terms.append(text)
        }
        let verdict = syllogism.verdict
        let marks = syllogism.vennMarks()
        let order = syllogism.drawingOrder
        let statements = [syllogism.majorStatement, syllogism.minorStatement, syllogism.conclusionStatement]

        // What each proposition says, in words: the model's own, or the neutral wording.
        var lines: [String] = statements.map { statementText($0, terms: terms, canvas: canvas) }
        if let written = params["texts"]?.asArray?.compactMap(\.string) {
            guard written.count == 3 else { return nil }
            lines = written
        }
        let prefixes = ["P1: ", "P2: ", "C: "]
        let wrapped = lines.indices.map { Self.wrapped(prefixes[$0] + lines[$0], limit: Self.charLimit(width: 4.5, padding: 0.1)) }
        guard wrapped.allSatisfy({ (1...3).contains($0.count) }) else { return nil }

        // The right-hand column: the key to S, M and P, then the three propositions.
        let columnLeft = 5.3, step = 0.48
        let legendLines = ["S = \(terms[0])  ·  M = \(terms[2])", "P = \(terms[1])"]
        let legendTop = 5.0, blockGap = 0.05
        var cursor = legendTop - step * Double(legendLines.count) - blockGap
        var blocks: [(top: Double, lines: [String])] = []
        for lines in wrapped {
            blocks.append((cursor, lines))
            cursor -= step * Double(lines.count) + blockGap
        }
        // The last line (a label's height above its centre line's bottom) must stay clear of the verdict below.
        guard cursor + blockGap + step >= 0.98 else { return nil }

        let name = Syllogism.names[syllogism.mood]
        var heading = canvas.say("Silogismo \(syllogism.mood)", "Syllogism \(syllogism.mood)")
        if let name { heading += ": \(name)" }
        canvas.caption(heading, row: 0, color: "white", visible: Anim.after(0.1))

        // The circles and their letters.
        let circlesAt = Anim.after(0.2)
        for circle in VennDiagram.circles {
            canvas.ring(circle.centre.x, circle.centre.y, radius: circle.radius, color: "white", visible: circlesAt)
        }
        canvas.label("S", 1.05, 4.45, anchor: "center", color: "white", visible: circlesAt)
        canvas.label("P", 4.15, 4.45, anchor: "center", color: "white", visible: circlesAt)
        canvas.label("M", 3.7, 1.35, anchor: "center", color: "white", visible: circlesAt)
        for (offset, line) in legendLines.enumerated() {
            canvas.label(line, columnLeft, legendTop - step * Double(offset), anchor: "leading", color: "muted", visible: circlesAt)
        }

        // The propositions, each lit while it is being put on the diagram (or checked, for the conclusion).
        let premiseTimes = [1.2, 2.8]
        let conclusionTime = 4.4
        let end = 5.8
        for (index, block) in blocks.enumerated() {
            let top = block.top
            let height = step * Double(block.lines.count)
            for (lineIndex, line) in block.lines.enumerated() {
                canvas.label(line, columnLeft, top - step * Double(lineIndex), anchor: "leading", color: index == 2 ? "accent" : "white",
                             visible: Anim.after(0.4))
            }
            // A premise is lit when its turn comes in the drawing order; the conclusion when it is checked.
            let time = index == 2 ? conclusionTime : premiseTimes[order.firstIndex(of: statements[index]) ?? index]
            canvas.box(columnLeft - 0.1, top - height + step / 2 - 0.03, width: 4.5, height: height + 0.06,
                       color: index == 2 ? "accent" : "second", visible: Anim.window(time - 0.4, time + 1.2))
        }

        // The marks the premises leave, in the order they are drawn: shading as slanted strokes, a cross for "some".
        var shadedSoFar = Set<Int>()
        var crossesSoFar = 0
        for (index, step) in marks.enumerated() {
            let appears = Anim.after(premiseTimes[index])
            for region in step.shaded.subtracting(shadedSoFar).sorted() {
                guard let pole = VennDiagram.poles[region] else { continue }
                let size = min(0.2, pole.clearance * 0.85)
                for offset in [-0.5, 0.0, 0.5] {
                    let shift = offset * size * 0.9
                    canvas.line(pole.point.x - size + shift, pole.point.y - size - shift, pole.point.x + size + shift, pole.point.y + size - shift,
                                color: "second", visible: appears)
                }
            }
            shadedSoFar = step.shaded
            for cross in step.crosses.dropFirst(crossesSoFar) {
                let size = min(0.13, max(cross.clearance, 0.05) * 0.9)
                canvas.line(cross.point.x - size, cross.point.y - size, cross.point.x + size, cross.point.y + size, color: "second", visible: appears)
                canvas.line(cross.point.x - size, cross.point.y + size, cross.point.x + size, cross.point.y - size, color: "second", visible: appears)
            }
            crossesSoFar = step.crosses.count
        }

        // The verdict.
        let verdictAt = Anim.after(end)
        let text: String
        let color: String
        switch verdict {
        case .valid:
            text = canvas.say("Válido: o diagrama das premissas contém a conclusão", "Valid: the premises' diagram already holds the conclusion")
            color = "accent"
        case .validWithImport:
            text = canvas.say("Válido só se nenhum termo for vazio (pressuposto existencial)", "Valid only if no term is empty (existential import)")
            color = "accent"
        case .invalid:
            text = canvas.say("Inválido: o diagrama das premissas não garante a conclusão", "Invalid: the premises' diagram does not guarantee the conclusion")
            color = "second"
        case .incompatiblePremises:
            text = canvas.say("Premissas incompatíveis: nenhuma situação as satisfaz", "Inconsistent premises: no situation satisfies them")
            color = "second"
        }
        canvas.caption(text, row: 1, color: color, visible: verdictAt)

        let kindLabel = canvas.say("(0A 1E 2I 3O)", "(0A 1E 2I 3O)")
        let parameters = [
            Self.slider("major", label: canvas.say("premissa maior ", "major premise ") + kindLabel, value: Double(syllogism.major.rawValue), min: 0, max: 3),
            Self.slider("minor", label: canvas.say("premissa menor ", "minor premise ") + kindLabel, value: Double(syllogism.minor.rawValue), min: 0, max: 3),
            Self.slider("conclusion", label: canvas.say("conclusão ", "conclusion ") + kindLabel, value: Double(syllogism.conclusion.rawValue), min: 0, max: 3),
            Self.slider("figure", label: canvas.say("figura (1 a 4)", "figure (1 to 4)"), value: Double(syllogism.figure), min: 1, max: 4),
        ]
        canvas.recordSteps([0, 0.9, premiseTimes[0] + 0.5, premiseTimes[1] + 0.5, conclusionTime + 0.6, end + 0.8])
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 1.2), parameters: parameters)
    }
}
