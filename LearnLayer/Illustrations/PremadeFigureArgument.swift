//
//  PremadeFigureArgument.swift
//  LearnLayer
//

import Foundation

// MARK: - Validity by truth table

/// An argument in propositional logic: premises and a conclusion. It is valid when no row of the truth table
/// makes every premise true and the conclusion false; that row, when there is one, is the counterexample.
struct ArgumentCheck {
    var premises: [PropFormula]
    var conclusion: PropFormula
    var names: [Character]
    var rows: [[Character: Bool]]

    init(premises: [PropFormula], conclusion: PropFormula) {
        self.premises = premises
        self.conclusion = conclusion
        var found = Set<Character>(conclusion.variables)
        for premise in premises { found.formUnion(premise.variables) }
        names = found.sorted()
        rows = PropFormula.assignments(of: names)
    }

    func premisesHold(_ row: Int) -> Bool { premises.allSatisfy { $0.evaluate(rows[row]) } }

    /// The rows where every premise is true: the only ones that decide validity.
    var criticalRows: [Int] { rows.indices.filter { premisesHold($0) } }

    /// The first row where the premises are true and the conclusion false.
    var counterexample: Int? { criticalRows.first { !conclusion.evaluate(rows[$0]) } }

    var isValid: Bool { counterexample == nil }
}

extension PremadeFigure {
    struct ArgumentForm {
        let key: String
        let name: (pt: String, en: String)
        let premises: [String]
        let conclusion: String
        let premiseTexts: [(pt: String, en: String)]
        let conclusionText: (pt: String, en: String)
        /// Whether each premise is true of the world in the example.
        let premisesTrue: [Bool]
    }

    /// Classic forms, each with an everyday example.
    static let argumentForms: [ArgumentForm] = [
        ArgumentForm(key: "modusPonens", name: ("Modus ponens", "Modus ponens"), premises: ["p -> q", "p"], conclusion: "q",
                     premiseTexts: [("Se chove, a rua fica molhada.", "If it rains, the street is wet."),
                                    ("Chove.", "It is raining.")],
                     conclusionText: ("Logo, a rua fica molhada.", "So the street gets wet."), premisesTrue: [true, true]),
        ArgumentForm(key: "modusTollens", name: ("Modus tollens", "Modus tollens"), premises: ["p -> q", "!q"], conclusion: "!p",
                     premiseTexts: [("Se chove, a rua fica molhada.", "If it rains, the street is wet."),
                                    ("A rua não está molhada.", "The street is not wet.")],
                     conclusionText: ("Logo, não chove.", "So it is not raining."), premisesTrue: [true, true]),
        ArgumentForm(key: "hypotheticalSyllogism", name: ("Silogismo hipotético", "Hypothetical syllogism"),
                     premises: ["p -> q", "q -> r"], conclusion: "p -> r",
                     premiseTexts: [("Se estudo, aprendo.", "If I study, I learn."),
                                    ("Se aprendo, passo no teste.", "If I learn, I pass the test.")],
                     conclusionText: ("Logo, se estudo, passo no teste.", "So if I study, I pass the test."), premisesTrue: [true, true]),
        ArgumentForm(key: "disjunctiveSyllogism", name: ("Silogismo disjuntivo", "Disjunctive syllogism"),
                     premises: ["p | q", "!p"], conclusion: "q",
                     premiseTexts: [("Vamos ao cinema ou ficamos em casa.", "We go to the cinema or we stay in."),
                                    ("Não vamos ao cinema.", "We are not going to the cinema.")],
                     conclusionText: ("Logo, ficamos em casa.", "So we stay in."), premisesTrue: [true, true]),
        ArgumentForm(key: "affirmingConsequent", name: ("Afirmação do consequente: inválido", "Affirming the consequent: invalid"),
                     premises: ["p -> q", "q"], conclusion: "p",
                     premiseTexts: [("Se chove, a rua fica molhada.", "If it rains, the street is wet."),
                                    ("A rua está molhada.", "The street is wet.")],
                     conclusionText: ("Logo, choveu.", "So it rained."), premisesTrue: [true, true]),
        ArgumentForm(key: "denyingAntecedent", name: ("Negação do antecedente: inválido", "Denying the antecedent: invalid"),
                     premises: ["p -> q", "!p"], conclusion: "!q",
                     premiseTexts: [("Se chove, a rua fica molhada.", "If it rains, the street is wet."),
                                    ("Não choveu.", "It did not rain.")],
                     conclusionText: ("Logo, a rua não está molhada.", "So the street is not wet."), premisesTrue: [true, true]),
        ArgumentForm(key: "validButUnsound", name: ("Válido, mas não sólido", "Valid but not sound"),
                     premises: ["p -> q", "p"], conclusion: "q",
                     premiseTexts: [("Se um animal tem asas, é uma ave.", "If it has wings, it is a bird."),
                                    ("O morcego tem asas.", "The bat has wings.")],
                     conclusionText: ("Logo, o morcego é uma ave.", "So the bat is a bird."), premisesTrue: [false, true]),
    ]

    private func boolParam(_ key: String) -> Bool? {
        guard let value = params[key] else { return nil }
        if let flag = value.bool { return flag }
        if let number = value.number, number.isFinite { return number != 0 }
        return nil
    }

    func compileArgumentMap(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)

        // The argument: a classic form, or premises and a conclusion written as formulas.
        let heading: String
        var formulas: [String]
        var conclusionFormula: String
        var premiseTexts: [String]
        var conclusionText: String
        var premisesTrue: [Bool]?
        var formChoice: Int?
        if params["form"] != nil {
            guard let index = choiceIndex("form", keys: Self.argumentForms.map(\.key)) else { return nil }
            let form = Self.argumentForms[index]
            formChoice = index
            heading = canvas.say(form.name.pt, form.name.en)
            formulas = form.premises
            conclusionFormula = form.conclusion
            premiseTexts = form.premiseTexts.map { canvas.say($0.pt, $0.en) }
            conclusionText = canvas.say(form.conclusionText.pt, form.conclusionText.en)
            premisesTrue = form.premisesTrue
        } else {
            guard let entries = params["premises"]?.asArray, (1...2).contains(entries.count),
                  let conclusion = textParam("conclusion") else { return nil }
            formulas = []
            for entry in entries {
                guard let text = entry.string else { return nil }
                formulas.append(text)
            }
            conclusionFormula = conclusion
            heading = canvas.say("Argumento: validade e solidez", "Argument: validity and soundness")
            let written = params["premiseTexts"]?.asArray?.compactMap(\.string)
            if let written, written.count != formulas.count { return nil }
            premiseTexts = written ?? []
            conclusionText = textParam("conclusionText") ?? ""
            if let flags = params["premisesTrue"]?.asArray {
                let values = flags.compactMap(\.bool)
                guard values.count == flags.count, values.count == formulas.count else { return nil }
                premisesTrue = values
            }
        }
        var parsedPremises: [PropFormula] = []
        for text in formulas {
            guard let formula = PropFormula.parse(text) else { return nil }
            parsedPremises.append(formula)
        }
        guard let parsedConclusion = PropFormula.parse(conclusionFormula) else { return nil }
        let check = ArgumentCheck(premises: parsedPremises, conclusion: parsedConclusion)
        guard (1...3).contains(check.names.count) else { return nil }
        // Without texts of their own, the boxes show the formulas.
        if premiseTexts.isEmpty { premiseTexts = parsedPremises.map(\.text) }
        if conclusionText.isEmpty { conclusionText = canvas.say("Logo, ", "So ") + parsedConclusion.text }

        // The verification table: the variables, the premises, then the conclusion.
        let headers = check.names.map { String($0) } + parsedPremises.map(\.text) + [parsedConclusion.text]
        // Variables are one letter; a formula column keeps room on both sides of its text, so neighbours never touch.
        let widths = headers.indices.map { column in
            column < check.names.count ? 0.4 : max(0.5, Double(headers[column].count) * 0.168 + 0.28)
        }
        let total = widths.reduce(0, +)

        // The boxes of the argument, one under the other. A sentence is wrapped to the box with padding on both sides
        // (and clear of the P1/P2/C label at its left); one that needs more than two lines is refused.
        let texts = premiseTexts + [conclusionText]
        let boxLeft = 0.9, boxWidth = 4.1
        let lineLimit = Self.charLimit(width: boxWidth, padding: 0.25)
        let wrapped = texts.map { Self.wrapped($0, limit: lineLimit) }
        guard wrapped.allSatisfy({ (1...2).contains($0.count) && $0.allSatisfy { $0.count <= lineLimit } }) else { return nil }
        // Two lines sit closer than the soundness lines below, so the box keeps clear space above the first and below the last.
        let linePitch = 0.47, boxLinePitch = 0.43
        let heights = wrapped.map { $0.count == 1 ? 0.56 : 0.97 }
        // The gap holds the "+" or the arrow, so it is as tall as a line of text.
        let gap = 0.47
        guard heights.reduce(0, +) + gap * Double(heights.count - 1) <= 3.46 else { return nil }
        var tops: [Double] = []
        var cursor = 5.15
        for height in heights {
            tops.append(cursor)
            cursor -= height + gap
        }

        // The table takes what the boxes leave, from just right of them to the edge.
        let regionLeft = boxLeft + boxWidth + 0.2, regionWidth = 9.8 - regionLeft
        guard total <= regionWidth else { return nil }
        let valid = check.isValid
        let critical = check.criticalRows
        let counterexample = check.counterexample
        let trueText = canvas.say("V", "T"), falseText = canvas.say("F", "F")
        let tableLeft = regionLeft + (regionWidth - total) / 2
        var lefts: [Double] = []
        var cell = tableLeft
        for width in widths {
            lefts.append(cell)
            cell += width
        }
        func centre(_ column: Int) -> Double { lefts[column] + widths[column] / 2 }
        let variableCount = check.names.count
        let premiseColumns = variableCount..<(variableCount + parsedPremises.count)
        let conclusionColumn = headers.count - 1
        let rowCount = check.rows.count
        let headerY = 4.95, ruleY = 4.68, pitch = 0.48
        func rowBottom(_ row: Int) -> Double { ruleY - pitch * Double(row + 1) }

        // Timing.
        let boxTimes: [Double] = texts.indices.map { 0.3 + 1.0 * Double($0) }
        let tableAt = (boxTimes.last ?? 2.3) + 1.1
        let rowStep = 0.8
        let rowsStart = tableAt + 0.8
        let tableEnd = rowsStart + rowStep * Double(rowCount)

        canvas.caption(heading, row: 0, color: "white", visible: Anim.after(0.1))

        let tags = (1...parsedPremises.count).map { "P\($0)" } + ["C"]
        for (index, lines) in wrapped.enumerated() {
            let isConclusion = index == texts.count - 1
            let appears = Anim.after(boxTimes[index])
            let height = heights[index], top = tops[index]
            canvas.box(boxLeft, top - height, width: boxWidth, height: height, color: isConclusion ? "accent" : "white", visible: appears)
            canvas.label(tags[index], 0.45, top - height / 2, anchor: "center", color: "muted", visible: appears)
            for (lineIndex, line) in lines.enumerated() {
                let y = top - height / 2 + Double(lines.count - 1) * boxLinePitch / 2 - Double(lineIndex) * boxLinePitch
                // The first line carries the whole sentence, so the label list still reads one sentence per box.
                canvas.label(line, boxLeft + boxWidth / 2, y, anchor: "center", color: "white", visible: appears,
                             sentence: lineIndex == 0 && lines.count > 1 ? texts[index] : nil)
            }
            if index > 0 {
                // A plus between the premises, an arrow down to the conclusion.
                let previousBottom = tops[index - 1] - heights[index - 1]
                if isConclusion {
                    canvas.arrow(boxLeft + boxWidth / 2, previousBottom, boxLeft + boxWidth / 2, top, color: "muted", visible: appears)
                } else {
                    canvas.line(boxLeft + boxWidth / 2, previousBottom, boxLeft + boxWidth / 2, top, color: "muted", visible: appears)
                    canvas.label("+", boxLeft + boxWidth / 2 + 0.25, (previousBottom + top) / 2, anchor: "center", color: "muted",
                                 visible: appears, claim: false)
                }
            }
        }

        // The table.
        canvas.line(tableLeft, ruleY, tableLeft + total, ruleY, color: "muted", visible: Anim.after(tableAt))
        let firstPremiseX = lefts[premiseColumns.lowerBound], conclusionX = lefts[conclusionColumn]
        canvas.line(firstPremiseX, headerY + 0.25, firstPremiseX, rowBottom(rowCount - 1), color: "muted", visible: Anim.after(tableAt))
        canvas.line(conclusionX, headerY + 0.25, conclusionX, rowBottom(rowCount - 1), color: "muted", visible: Anim.after(tableAt))
        for column in headers.indices {
            let color: String = column == conclusionColumn ? "accent" : "white"
            canvas.label(headers[column], centre(column), headerY, anchor: "center", color: color, visible: Anim.after(tableAt))
        }
        for row in 0..<rowCount {
            let start = rowsStart + rowStep * Double(row)
            let isCritical = critical.contains(row)
            let values = check.rows[row]
            for column in headers.indices {
                let value: Bool
                if column < variableCount {
                    value = values[check.names[column]] ?? false
                } else if premiseColumns.contains(column) {
                    value = parsedPremises[column - variableCount].evaluate(values)
                } else {
                    value = parsedConclusion.evaluate(values)
                }
                let delay = column < variableCount ? 0.0 : 0.3
                canvas.label(value ? trueText : falseText, centre(column), rowBottom(row) + pitch / 2, anchor: "center",
                             color: isCritical || column < variableCount ? "white" : "muted", visible: Anim.after(start + delay))
            }
            // A row where every premise is true is marked: the conclusion must be true in it.
            if isCritical {
                let failing = row == counterexample
                let color: String = failing ? "second" : "accent"
                canvas.box(firstPremiseX + 0.03, rowBottom(row) + 0.03, width: cell - firstPremiseX - 0.06, height: pitch - 0.06,
                           color: color, visible: Anim.after(start + 0.3))
            }
        }

        // The verdict, and whether the argument is also sound.
        let verdictAt = Anim.after(tableEnd)
        var verdict: String
        if valid {
            verdict = critical.isEmpty
                ? canvas.say("Válido, mas as premissas são incompatíveis", "Valid, but the premises are inconsistent")
                : canvas.say("Válido: premissas verdadeiras ⇒ conclusão verdadeira", "Valid: true premises ⇒ true conclusion")
        } else if let row = counterexample {
            let assignment = check.names.map { "\($0) = \((check.rows[row][$0] ?? false) ? trueText : falseText)" }
            verdict = canvas.say("Inválido: contraexemplo com ", "Invalid: counterexample with ") + canvas.list(assignment)
        } else {
            verdict = ""
        }
        canvas.caption(verdict, row: 1, color: valid ? "accent" : "second", visible: verdictAt)
        canvas.box(boxLeft, tops[texts.count - 1] - heights[texts.count - 1], width: boxWidth, height: heights[texts.count - 1],
                   color: valid ? "accent" : "second", visible: verdictAt)
        var soundness: String
        if !valid {
            soundness = canvas.say("Inválido: não pode ser sólido", "Invalid, so it cannot be sound")
        } else if let flags = premisesTrue {
            let falseOnes = flags.indices.filter { !flags[$0] }.map { "P\($0 + 1)" }
            let plural = falseOnes.count > 1
            soundness = falseOnes.isEmpty
                ? canvas.say("Sólido: válido e premissas verdadeiras", "Sound: valid, with true premises")
                : canvas.say("Válido, mas não sólido: \(falseOnes.joined(separator: " e ")) \(plural ? "falsas" : "falsa")",
                             "Valid but not sound: \(falseOnes.joined(separator: " and ")) false")
        } else {
            soundness = canvas.say("Solidez: as premissas são verdadeiras?", "Sound only if the premises are true")
        }
        // One line, a label height above the verdict caption (row 1, y = 0.5) and centred under the boxes, unless it would run into the bottom rows of the table: then two lines
        // in the space left of the table.
        let soundnessWidth = Double(soundness.count) * Self.textCharWidth
        let tableBottom = rowBottom(rowCount - 1)
        if 2.85 + soundnessWidth / 2 > tableLeft - 0.15 && tableBottom < 1.35 {
            let room = (tableLeft - 0.15) - 0.25
            let lines = Self.wrapped(soundness, limit: Int(room / Self.textCharWidth))
            guard (1...2).contains(lines.count) else { return nil }
            for (index, line) in lines.enumerated() {
                canvas.label(line, 0.25 + room / 2, 0.99 + linePitch * Double(lines.count - 1 - index), anchor: "center", color: "white",
                             visible: verdictAt, claim: false)
            }
        } else {
            canvas.label(soundness, 2.85, 1.25, anchor: "center", color: "white", visible: verdictAt, claim: false)
        }

        var parameters: [Illustration.Parameter] = []
        if let formChoice {
            parameters.append(Self.slider("form", label: canvas.say("forma (0 a 6)", "form (0 to 6)"), value: Double(formChoice),
                                          min: 0, max: Double(Self.argumentForms.count - 1)))
        }
        var boundaries: [Double] = [0]
        for time in boxTimes { boundaries.append(time + 0.4) }
        boundaries.append(tableAt + 0.4)
        for row in 0..<rowCount { boundaries.append(rowsStart + rowStep * Double(row) + 0.5) }
        boundaries.append(tableEnd + 0.8)
        canvas.recordSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: tableEnd + 1.2), parameters: parameters)
    }
}
