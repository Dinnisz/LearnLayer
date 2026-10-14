//
//  PremadeFigureFallacies.swift
//  LearnLayer
//

import Foundation

// MARK: - Fallacies

/// A common mistake of reasoning, with an example in which it is easy to see and a word on why it fails.
struct Fallacy {
    let key: String
    let name: (pt: String, en: String)
    let premises: [(pt: String, en: String)]
    let conclusion: (pt: String, en: String)
    let flaw: (pt: String, en: String)
    /// For formal fallacies: the form in propositional logic, checked by truth table.
    let formal: (premises: [String], conclusion: String)?

    static let all: [Fallacy] = [
        Fallacy(key: "adHominem", name: ("Ataque à pessoa (ad hominem)", "Attack on the person (ad hominem)"),
                premises: [("O Pedro quer poupar na cantina.", "Pedro wants to save in the canteen."),
                           ("O Pedro reprovou a Matemática.", "Pedro failed Maths.")],
                conclusion: ("Logo, a proposta é má.", "So the proposal is bad."),
                flaw: ("Uma proposta avalia-se pelas suas razões, não por quem a faz. Reprovar a Matemática não diz nada sobre a cantina.",
                       "A proposal is judged by its reasons, not by who makes it. Failing Maths says nothing about the canteen."),
                formal: nil),
        Fallacy(key: "strawMan", name: ("Boneco de palha", "Straw man"),
                premises: [("A Ana quer mais uma aula de Educação Física.", "Ana wants one more PE lesson."),
                           ("O Rui diz que ela quer acabar com as outras disciplinas.", "Rui says she wants to abolish the other subjects.")],
                conclusion: ("Logo, a Ana está errada.", "So Ana is wrong."),
                flaw: ("O Rui ataca uma caricatura da posição da Ana, não a posição que ela defendeu.",
                       "Rui attacks a caricature of Ana's position, not the position she actually held."),
                formal: nil),
        Fallacy(key: "appealToAuthority", name: ("Apelo à autoridade falaciosa", "Appeal to a false authority"),
                premises: [("Um famoso ator diz que esta dieta funciona.", "A famous actor says this diet works.")],
                conclusion: ("Logo, a dieta funciona.", "So the diet works."),
                flaw: ("O ator não é especialista em nutrição. Só a opinião de especialistas na matéria dá apoio sério a uma conclusão.",
                       "The actor is no expert in nutrition. Only the opinion of experts in the field gives real support."),
                formal: nil),
        Fallacy(key: "appealToPopularity", name: ("Apelo ao povo", "Appeal to the crowd (ad populum)"),
                premises: [("Toda a gente usa esta aplicação.", "Everybody uses this app.")],
                conclusion: ("Logo, a aplicação é segura.", "So the app is safe."),
                flaw: ("Muita gente acreditar ou fazer algo não prova que seja verdade ou seguro: popularidade não é prova.",
                       "Many people believing or doing something does not make it true or safe: popularity is not proof."),
                formal: nil),
        Fallacy(key: "falseDilemma", name: ("Falso dilema", "False dilemma"),
                premises: [("Ou aprovas esta lei, ou és contra a segurança.", "Either you pass this law, or you are against safety.")],
                conclusion: ("Logo, quem a recusa é contra a segurança.", "So whoever refuses it is against safety."),
                flaw: ("Só apresenta duas opções, quando há outras: pode-se apoiar a segurança e recusar esta lei.",
                       "It offers only two options when there are others: one can support safety and still refuse this law."),
                formal: nil),
        Fallacy(key: "slipperySlope", name: ("Derrapagem", "Slippery slope"),
                premises: [("Com telemóveis no intervalo, vão usá-los nas aulas.", "With phones at break, they will be used in class."),
                           ("Depois ninguém estuda e a escola fecha.", "Then nobody studies and the school closes.")],
                conclusion: ("Logo, proíbe-se o telemóvel.", "So phones must be banned."),
                flaw: ("Passa de um primeiro passo a consequências extremas sem mostrar que cada passo tem de acontecer.",
                       "It jumps from a first step to extreme results without showing that each step must happen."),
                formal: nil),
        Fallacy(key: "hastyGeneralization", name: ("Generalização apressada", "Hasty generalisation"),
                premises: [("Dois alunos da turma B fizeram barulho.", "Two pupils of class B made noise.")],
                conclusion: ("Logo, a turma B é toda barulhenta.", "So all of class B is noisy."),
                flaw: ("Dois casos, escolhidos ao acaso, são uma amostra demasiado pequena para falar de todos os alunos.",
                       "Two cases, picked at random, are too small a sample to speak of every pupil."),
                formal: nil),
        Fallacy(key: "circularReasoning", name: ("Petição de princípio", "Begging the question (circular reasoning)"),
                premises: [("O jornal diz sempre a verdade.", "The paper never lies."),
                           ("Sabemo-lo porque o jornal o diz.", "We know: the paper says so.")],
                conclusion: ("Logo, o jornal diz a verdade.", "So the paper tells the truth."),
                flaw: ("A conclusão já está nas premissas: o argumento dá voltas e não apresenta razões independentes.",
                       "The conclusion is already in the premises: the argument goes round in circles with no independent reasons."),
                formal: nil),
        Fallacy(key: "falseCause", name: ("Falsa causa (post hoc)", "False cause (post hoc)"),
                premises: [("Vesti a camisola da sorte.", "I wore my lucky shirt."),
                           ("Depois ganhámos o jogo.", "Then we won the match.")],
                conclusion: ("Logo, a camisola fez-nos ganhar.", "So the shirt made us win."),
                flaw: ("Acontecer depois não é ser causado por: uma coincidência no tempo não prova uma causa.",
                       "Coming after is not being caused by: a coincidence in time does not prove a cause."),
                formal: nil),
        Fallacy(key: "affirmingConsequent", name: ("Afirmação do consequente", "Affirming the consequent"),
                premises: [("Se chove, a rua fica molhada.", "If it rains, the street gets wet."),
                           ("A rua está molhada.", "The street is wet.")],
                conclusion: ("Logo, choveu.", "So it rained."),
                flaw: ("A forma p → q, q ⊢ p é inválida: a rua pode estar molhada por outra razão.",
                       "The form p → q, q ⊢ p is invalid: the street may be wet for another reason."),
                formal: (["p -> q", "q"], "p")),
        Fallacy(key: "denyingAntecedent", name: ("Negação do antecedente", "Denying the antecedent"),
                premises: [("Se chove, a rua fica molhada.", "If it rains, the street gets wet."),
                           ("Não choveu.", "It did not rain.")],
                conclusion: ("Logo, a rua não está molhada.", "So the street is not wet."),
                flaw: ("A forma p → q, ¬p ⊢ ¬q é inválida: a rua pode estar molhada sem ter chovido.",
                       "The form p → q, ¬p ⊢ ¬q is invalid: the street may be wet without rain."),
                formal: (["p -> q", "!p"], "!q")),
    ]
}

extension PremadeFigure {
    func compileFallacies(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        guard let index = choiceIndex("fallacy", keys: Fallacy.all.map(\.key)) else { return nil }
        let fallacy = Fallacy.all[index]

        // The example, in boxes one under the other (the conclusion last).
        let boxLeft = 0.6, boxWidth = 4.4, linePitch = 0.47, lineLimit = Self.charLimit(width: boxWidth, padding: 0.15)
        let texts = fallacy.premises.map { canvas.say($0.pt, $0.en) } + [canvas.say(fallacy.conclusion.pt, fallacy.conclusion.en)]
        let wrapped = texts.map { Self.wrapped($0, limit: lineLimit) }
        guard wrapped.allSatisfy({ (1...3).contains($0.count) }) else { return nil }
        let heights = wrapped.map { Double($0.count) * linePitch + 0.1 }
        // Room between boxes for the "+" or, before the conclusion, the struck-out leap and its words.
        let gaps = (1..<texts.count).map { $0 == texts.count - 1 ? 0.55 : 0.5 }
        guard heights.reduce(0, +) + gaps.reduce(0, +) <= 4.6 else { return nil }
        var tops: [Double] = []
        var cursor = 4.95
        for (position, height) in heights.enumerated() {
            tops.append(cursor)
            cursor -= height + (position < gaps.count ? gaps[position] : 0)
        }
        let arrowX = boxLeft + 0.8
        let columnLeft = boxLeft + boxWidth + 0.4

        // Why it fails, on the right; for a formal fallacy, with the counterexample the truth table finds.
        let flaw = canvas.say(fallacy.flaw.pt, fallacy.flaw.en)
        let explanation = Self.wrapped(flaw, limit: Self.charLimit(width: 9.9 - columnLeft, padding: 0))
        var counterexample: [String]?
        if let formal = fallacy.formal {
            var premises: [PropFormula] = []
            for text in formal.premises {
                guard let parsed = PropFormula.parse(text) else { return nil }
                premises.append(parsed)
            }
            guard let conclusion = PropFormula.parse(formal.conclusion) else { return nil }
            let check = ArgumentCheck(premises: premises, conclusion: conclusion)
            guard let row = check.counterexample else { return nil }
            let values = check.names.map { "\($0) = \((check.rows[row][$0] ?? false) ? canvas.say("V", "T") : canvas.say("F", "F"))" }
            counterexample = Self.wrapped(canvas.say("Contraexemplo: ", "Counterexample: ") + canvas.list(values),
                                          limit: Self.charLimit(width: 9.9 - columnLeft, padding: 0))
        }
        let step = 0.48
        let explanationTop = 4.47
        guard explanation.count <= 8 else { return nil }
        let counterexampleY = explanationTop - step * Double(explanation.count) - 0.2

        let heading = canvas.say("Falácia: ", "Fallacy: ") + canvas.say(fallacy.name.pt, fallacy.name.en)
        canvas.caption(heading, row: 0, color: "white", visible: Anim.after(0.1))

        let boxTimes: [Double] = texts.indices.map { 0.4 + 1.0 * Double($0) }
        let tags = (1...fallacy.premises.count).map { "P\($0)" } + ["C"]
        for (position, lines) in wrapped.enumerated() {
            let isConclusion = position == texts.count - 1
            let appears = Anim.after(boxTimes[position])
            let height = heights[position], top = tops[position]
            canvas.box(boxLeft, top - height, width: boxWidth, height: height, color: isConclusion ? "accent" : "white", visible: appears)
            canvas.label(tags[position], 0.35, top - height / 2, anchor: "center", color: "muted", visible: appears)
            for (lineIndex, line) in lines.enumerated() {
                let y = top - height / 2 + Double(lines.count - 1) * linePitch / 2 - Double(lineIndex) * linePitch
                canvas.label(line, boxLeft + boxWidth / 2, y, anchor: "center", color: "white", visible: appears)
            }
            if position > 0 {
                let previousBottom = tops[position - 1] - heights[position - 1]
                let x = arrowX
                if isConclusion {
                    canvas.arrow(x, previousBottom, x, top, color: "muted", visible: appears)
                } else {
                    canvas.line(x, previousBottom, x, top, color: "muted", visible: appears)
                    canvas.label("+", x + 0.25, (previousBottom + top) / 2, anchor: "center", color: "muted", visible: appears, claim: false)
                }
            }
        }

        // The leap that does not follow: the last arrow is struck out and named.
        let last = texts.count - 1
        let leapAt = (boxTimes.last ?? 2.4) + 1.2
        let leapFrom = tops[last - 1] - heights[last - 1], leapTo = tops[last]
        let x = arrowX
        canvas.line(x, leapFrom, x, leapTo, color: "second", dashed: true, visible: Anim.after(leapAt))
        canvas.label(canvas.say("✗ não se segue", "✗ does not follow"), x + 0.25, (leapFrom + leapTo) / 2, anchor: "leading", color: "second",
                     visible: Anim.after(leapAt), claim: false)
        canvas.box(boxLeft, tops[last] - heights[last], width: boxWidth, height: heights[last], color: "second", visible: Anim.after(leapAt))

        let whyAt = leapAt + 1.2
        canvas.label(canvas.say("Porque falha", "Why it fails"), columnLeft, 4.95, anchor: "leading", color: "second", visible: Anim.after(whyAt))
        for (lineIndex, line) in explanation.enumerated() {
            canvas.label(line, columnLeft, explanationTop - step * Double(lineIndex), anchor: "leading", color: "white", visible: Anim.after(whyAt))
        }
        var boundaries: [Double] = [0] + boxTimes.map { $0 + 0.4 } + [leapAt + 0.4, whyAt + 0.4]
        var end = whyAt
        if let counterexample {
            let proofAt = whyAt + 1.2
            for (lineIndex, line) in counterexample.enumerated() {
                canvas.label(line, columnLeft, counterexampleY - step * Double(lineIndex), anchor: "leading", color: "accent",
                             visible: Anim.after(proofAt))
            }
            boundaries.append(proofAt + 0.4)
            end = proofAt
        }
        canvas.recordSteps(boundaries)

        let parameters = [Self.slider("fallacy", label: canvas.say("falácia (0 a 10)", "fallacy (0 to 10)"), value: Double(index),
                                      min: 0, max: Double(Fallacy.all.count - 1))]
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 1.2), parameters: parameters)
    }
}

// MARK: - Square of opposition

/// What the square says about the other three propositions once one is taken as true or false.
struct SquareOfOpposition {
    enum Status: Equatable {
        case isTrue, isFalse, open
    }

    /// The four propositions about S and P, with the regions S∧P, S∧¬P, ¬S∧P, ¬S∧¬P possibly empty.
    /// The traditional square assumes S has members (existential import); the modern one does not.
    static func statement(_ kind: CategoricalKind, filled: [Bool]) -> Bool {
        switch kind {
        case .a: return !filled[1]
        case .e: return !filled[0]
        case .i: return filled[0]
        case .o: return filled[1]
        }
    }

    /// For each of A, E, I, O (in that order), whether it must be true, must be false, or is left open, given that
    /// `given` is `value`.
    static func statuses(given: CategoricalKind, value: Bool, existentialImport: Bool) -> [Status]? {
        var results: [Set<Bool>] = Array(repeating: [], count: 4)
        var consistent = false
        for pattern in 0..<16 {
            let filled = (0..<4).map { (pattern >> $0) & 1 == 1 }
            // Regions 0 and 1 are the ones inside S: with the import, S has at least one member.
            if existentialImport && !(filled[0] || filled[1]) { continue }
            guard statement(given, filled: filled) == value else { continue }
            consistent = true
            for kind in CategoricalKind.allCases { results[kind.rawValue].insert(statement(kind, filled: filled)) }
        }
        guard consistent else { return nil }
        return results.map { set in set == [true] ? .isTrue : set == [false] ? .isFalse : .open }
    }

    /// How two propositions stand to each other on the square.
    enum Relation {
        case contradictory, contrary, subcontrary, subalternation
    }

    static func relation(_ a: CategoricalKind, _ b: CategoricalKind) -> Relation? {
        switch (a, b) {
        case (.a, .o), (.o, .a), (.e, .i), (.i, .e): return .contradictory
        case (.a, .e), (.e, .a): return .contrary
        case (.i, .o), (.o, .i): return .subcontrary
        case (.a, .i), (.i, .a), (.e, .o), (.o, .e): return .subalternation
        default: return nil
        }
    }
}

extension PremadeFigure {
    func compileSquareOfOpposition(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        guard let subject = textParam("S"), let predicate = textParam("P"), subject.count <= 8, predicate.count <= 8 else { return nil }
        guard let givenValue = params["given"] else { return nil }
        let given: CategoricalKind
        if case .string(let text) = givenValue, text.count == 1, let letter = text.first, let kind = CategoricalKind(letter: letter) {
            given = kind
        } else if let number = givenValue.number, number.isFinite, abs(number) < 100, let kind = CategoricalKind(rawValue: Int(number.rounded())) {
            given = kind
        } else {
            return nil
        }
        guard let valueParam = params["value"], let value = valueParam.bool ?? valueParam.number.map({ $0 != 0 }) else { return nil }
        var existentialImport = true
        if let flag = params["existentialImport"] {
            guard let parsed = flag.bool ?? flag.number.map({ $0 != 0 }) else { return nil }
            existentialImport = parsed
        }
        guard let statuses = SquareOfOpposition.statuses(given: given, value: value, existentialImport: existentialImport) else { return nil }

        let statementTexts: [CategoricalKind: String] = [
            .a: canvas.say("A: Tudo o que é \(subject) é \(predicate)", "A: Everything that is \(subject) is \(predicate)"),
            .e: canvas.say("E: Nada do que é \(subject) é \(predicate)", "E: Nothing that is \(subject) is \(predicate)"),
            .i: canvas.say("I: Existe algo que é \(subject) e é \(predicate)", "I: Something is both \(subject) and \(predicate)"),
            .o: canvas.say("O: Existe algo que é \(subject) e não é \(predicate)", "O: Something is \(subject) and is not \(predicate)"),
        ]
        // Two columns of boxes with a gap between them wide enough for the names of the relations written across it
        // ("subcontrárias" is the widest); the rows of boxes hug the top and the bottom, and the band between holds the rest.
        let boxWidth = 3.7, lineLimit = Self.charLimit(width: boxWidth, padding: 0.15), pitch = 0.47
        let leftEdge = 0.15, rightEdge = 10 - 0.15 - boxWidth
        var mostLines = 1
        for text in statementTexts.values { mostLines = max(mostLines, Self.wrapped(text, limit: lineLimit).count) }
        guard mostLines <= 3 else { return nil }
        // Each box has its lines of text and one more row for what is known of it.
        let boxHeight = Double(mostLines + 1) * pitch + 0.1
        let topY = 5.2 - boxHeight / 2, bottomY = 0.8 + boxHeight / 2
        let centres: [CategoricalKind: Point2D] = [
            .a: Point2D(x: leftEdge + boxWidth / 2, y: topY), .e: Point2D(x: rightEdge + boxWidth / 2, y: topY),
            .i: Point2D(x: leftEdge + boxWidth / 2, y: bottomY), .o: Point2D(x: rightEdge + boxWidth / 2, y: bottomY),
        ]
        let innerLeft = leftEdge + boxWidth, innerRight = rightEdge, middleX = 5.0
        let upperBottom = topY - boxHeight / 2, lowerTop = bottomY + boxHeight / 2, bandY = (upperBottom + lowerTop) / 2

        let heading = existentialImport
            ? canvas.say("Quadrado da oposição", "Square of opposition")
            : canvas.say("Quadrado da oposição, sem pressuposto existencial", "Square of opposition, without existential import")
        canvas.caption(heading, row: 0, color: "white", visible: Anim.after(0.1))

        func word(_ status: SquareOfOpposition.Status) -> String {
            switch status {
            case .isTrue: return canvas.say("verdadeira", "true")
            case .isFalse: return canvas.say("falsa", "false")
            case .open: return canvas.say("indeterminada", "undetermined")
            }
        }

        // The four propositions.
        for kind in CategoricalKind.allCases {
            guard let centre = centres[kind], let text = statementTexts[kind] else { return nil }
            let lines = Self.wrapped(text, limit: lineLimit)
            guard (1...3).contains(lines.count) else { return nil }
            canvas.box(centre.x - boxWidth / 2, centre.y - boxHeight / 2, width: boxWidth, height: boxHeight,
                       color: kind == given ? "accent" : "white", visible: Anim.after(0.3))
            let rows = lines.count + 1
            for (lineIndex, line) in lines.enumerated() {
                let y = centre.y + Double(rows - 1) * pitch / 2 - Double(lineIndex) * pitch
                canvas.label(line, centre.x, y, anchor: "center", color: "white", visible: Anim.after(0.3))
            }
        }

        // The relations of the square, as arrows (a pair with an arrow at each end is two arrows from its middle).
        struct Connector {
            var pair: (CategoricalKind, CategoricalKind)
            var segments: [(Point2D, Point2D)]
        }
        func segment(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double) -> (Point2D, Point2D) {
            (Point2D(x: ax, y: ay), Point2D(x: bx, y: by))
        }
        let sideLeftX = 1.0, sideRightX = 9.0
        let connectors: [Connector] = [
            Connector(pair: (.a, .o), segments: [segment(middleX, bandY, innerLeft, upperBottom), segment(middleX, bandY, innerRight, lowerTop)]),
            Connector(pair: (.e, .i), segments: [segment(middleX, bandY, innerRight, upperBottom), segment(middleX, bandY, innerLeft, lowerTop)]),
            Connector(pair: (.a, .e), segments: [segment(middleX, topY, innerLeft, topY), segment(middleX, topY, innerRight, topY)]),
            Connector(pair: (.i, .o), segments: [segment(middleX, bottomY, innerLeft, bottomY), segment(middleX, bottomY, innerRight, bottomY)]),
            Connector(pair: (.a, .i), segments: [segment(sideLeftX, upperBottom, sideLeftX, lowerTop)]),
            Connector(pair: (.e, .o), segments: [segment(sideRightX, upperBottom, sideRightX, lowerTop)]),
        ]
        let structureAt = Anim.after(0.8)
        for connector in connectors {
            for (from, to) in connector.segments {
                canvas.arrow(from.x, from.y, to.x, to.y, color: "muted", visible: structureAt)
            }
        }
        // The names sit where nothing else is: across the band, or above the arrow in the gap between two boxes.
        canvas.label(canvas.say("contraditórias", "contradictories"), middleX, bandY, anchor: "center", color: "muted", visible: structureAt)
        canvas.label(canvas.say("contrárias", "contraries"), middleX, topY + 0.32, anchor: "center", color: "muted", visible: structureAt)
        canvas.label(canvas.say("subcontrárias", "subcontraries"), middleX, bottomY + 0.32, anchor: "center", color: "muted", visible: structureAt)
        canvas.label(canvas.say("subalternas", "subalterns"), sideLeftX + 0.15, bandY, anchor: "leading", color: "muted", visible: structureAt)
        canvas.label(canvas.say("subalternas", "subalterns"), sideRightX - 0.15, bandY, anchor: "trailing", color: "muted", visible: structureAt)

        // The proposition taken as given, then what follows for each of the others, the strongest relation first.
        let givenAt = 1.8
        let givenCentre = centres[given] ?? Point2D(x: 5, y: 3)
        let givenWord = value ? canvas.say("dada verdadeira", "given true") : canvas.say("dada falsa", "given false")
        // Under its words, each box says what is known of it.
        func statusY(_ kind: CategoricalKind) -> Double {
            let lines = Self.wrapped(statementTexts[kind] ?? "", limit: lineLimit)
            return (centres[kind]?.y ?? 3) - Double(lines.count) * pitch / 2
        }
        canvas.label(givenWord, givenCentre.x, statusY(given), anchor: "center", color: "accent", visible: Anim.after(givenAt), claim: false)
        let priority: [SquareOfOpposition.Relation] = [.contradictory, .contrary, .subcontrary, .subalternation]
        let others = CategoricalKind.allCases.filter { $0 != given }.sorted { first, second in
            let a = priority.firstIndex(of: SquareOfOpposition.relation(given, first) ?? .subalternation) ?? 0
            let b = priority.firstIndex(of: SquareOfOpposition.relation(given, second) ?? .subalternation) ?? 0
            return a < b
        }
        var times: [Double] = []
        for (position, kind) in others.enumerated() {
            let at = givenAt + 1.5 * Double(position + 1)
            times.append(at)
            guard let centre = centres[kind] else { return nil }
            let status = statuses[kind.rawValue]
            let color: String = status == .isTrue ? "accent" : status == .isFalse ? "second" : "muted"
            canvas.label(word(status), centre.x, statusY(kind), anchor: "center", color: color, visible: Anim.after(at), claim: false)
            // The relation that gives the answer lights up.
            if let connector = connectors.first(where: {
                ($0.pair.0 == given && $0.pair.1 == kind) || ($0.pair.0 == kind && $0.pair.1 == given)
            }) {
                for (from, to) in connector.segments {
                    canvas.arrow(from.x, from.y, to.x, to.y, color: status == .open ? "muted" : color, visible: Anim.after(at))
                }
            }
        }
        let end = (times.last ?? givenAt) + 1.5
        let names = ["A", "E", "I", "O"]
        let summary = CategoricalKind.allCases.filter { $0 != given }.map { "\(names[$0.rawValue]) \(word(statuses[$0.rawValue]))" }
        let givenName = names[given.rawValue] + " " + (value ? canvas.say("verdadeira", "true") : canvas.say("falsa", "false"))
        canvas.caption(canvas.say("Dada \(givenName): ", "Given \(givenName): ") + summary.joined(separator: ", "), row: 1, color: "accent",
                       visible: Anim.after(end))

        let parameters = [
            Self.slider("given", label: canvas.say("dada (0A 1E 2I 3O)", "given (0A 1E 2I 3O)"), value: Double(given.rawValue), min: 0, max: 3),
            Self.slider("value", label: canvas.say("valor (0 falsa, 1 verdadeira)", "value (0 false, 1 true)"), value: value ? 1 : 0, min: 0, max: 1),
            Self.slider("existentialImport", label: canvas.say("pressuposto existencial (0 não, 1 sim)", "existential import (0 no, 1 yes)"),
                        value: existentialImport ? 1 : 0, min: 0, max: 1),
        ]
        canvas.recordSteps([0, 0.7, 1.3, givenAt + 0.6] + times.map { $0 + 0.6 } + [end + 0.8])
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 1.2), parameters: parameters)
    }
}
