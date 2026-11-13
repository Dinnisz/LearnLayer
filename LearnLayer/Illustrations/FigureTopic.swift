//
//  FigureTopic.swift
//  LearnLayer
//

import Foundation

/// What a maths question is about, as far as its figure goes: read from the
/// question's words by cheap local rules, else from the solver's "topic"
/// field. It decides which figure the app draws beside the solution, with no
/// separate request for a drawing.
enum FigureTopic: String, Codable {
    /// Complex numbers: the plane with z and its power.
    case complex
    /// Points, lines and planes in an Oxyz frame.
    case space
    /// Monotony and extrema: the sign table.
    case monotony
    /// Continuity at a point: both branches.
    case continuity
    /// Trigonometry: the unit circle.
    case unitCircle
    /// Forces on a body on a slope.
    case inclinedPlane
    /// A function whose graph (zeros, extrema, a tangent) is the picture.
    case function
    case other

    /// Topics the app can draw from a template, beside the steps.
    var drawsFromTemplate: Bool {
        switch self {
        case .complex, .space, .unitCircle, .inclinedPlane, .function: return true
        case .monotony, .continuity, .other: return false
        }
    }

    /// The topic the question's own words name, or nil when no rule matches.
    static func detect(in text: String) -> FigureTopic? {
        let lower = text.lowercased()
        let folded = fold(text)
        func has(_ words: [String]) -> Bool { words.contains { lower.contains($0) } }
        if text.contains("ℂ") || has(["número complexo", "números complexos", "plano complexo", "afixo", "complex number", "complex plane"])
            || lower.range(of: #"e\s*\^?\s*\{?\s*i\s*[θα\\]"#, options: .regularExpression) != nil {
            return .complex
        }
        if folded.contains("plano inclinado") || folded.contains("inclined plane") || folded.contains("plan incline")
            || folded.contains("rampa")
            || (folded.contains("atrito") && (folded.contains("plano") || folded.contains("encosta"))) {
            return .inclinedPlane
        }
        if lower.contains("oxyz") || has(["referencial o.n. oxyz", "no espaço", "in space"])
            || (has(["plano", "reta ", "recta ", "plane", "line "]) && lower.range(of: #"\(\s*-?\d+\s*[,;]\s*-?\d+\s*[,;]\s*-?\d+\s*\)"#, options: .regularExpression) != nil) {
            return .space
        }
        if folded.contains("circulo trigonometrico") || folded.contains("unit circle") || folded.contains("cercle trigonometrique")
            || folded.contains("trigonometr") {
            return .unitCircle
        }
        let angle = folded.contains("angulo") || folded.contains("radiano")
        let ratio = folded.range(of: #"\b(seno|cosseno|coseno)\b"#, options: .regularExpression) != nil
        if angle && ratio { return .unitCircle }
        if has(["monotonia", "extremos relativos", "extremo relativo", "monotony", "increasing", "decreasing"]) { return .monotony }
        if has(["contínua", "continuidade", "continuous", "continuity"]) { return .continuity }
        let namesFunction = folded.range(of: #"\b(funcao|function|fonction)\b"#, options: .regularExpression) != nil
        let hasFormula = folded.range(of: #"\b[fg]\s*\(\s*[a-z]\s*\)"#, options: .regularExpression) != nil
        if namesFunction && (hasFormula || folded.contains("grafico") || folded.contains("esboc") || folded.contains("parabola")) {
            return .function
        }
        return nil
    }

    /// The exam already prints the curve, so a second copy of it adds nothing.
    static func examPrintsCurve(_ text: String) -> Bool {
        let folded = fold(text)
        let printed = folded.contains("na figura") || folded.contains("a figura mostra") || folded.contains("a figura representa")
            || folded.contains("esta representad") || folded.contains("the figure shows") || folded.contains("shown in the figure")
            || folded.contains("grafico seguinte") || folded.contains("grafico da figura")
            || folded.range(of: #"representad\w* (na|pela) figura"#, options: .regularExpression) != nil
        guard printed else { return false }
        return folded.contains("parabola") || folded.contains("grafico de") || folded.contains("grafico da funcao")
            || folded.contains("graph of") || folded.contains("a curva")
    }

    /// Whether a drawing belongs beside the steps. A topic with a template is
    /// drawn even when the model said no; a curve the exam already prints is not.
    static func shouldDraw(
        topic: FigureTopic?, modelAsked: Bool, questionText: String, subjectAllows: Bool, diagramAid: Bool
    ) -> Bool {
        guard subjectAllows else { return false }
        if wants3D(questionText) { return true }
        if examPrintsCurve(questionText), topic == nil || topic == .function || topic == .other {
            return false
        }
        if topic?.drawsFromTemplate == true { return true }
        return modelAsked || diagramAid
    }

    /// A volume or solid of revolution, or an electric circuit: the 3D premade
    /// figure explains it better than a plot of the curve.
    /// The text that decides a question's figure: its group's shared statement (the lines before the first numbered
    /// item) and its own text. A group of separate questions («Grupo I Questões rápidas»: two spheres, …, a capacitor)
    /// must not make the spheres a circuit. A group with no item line found, or a lone question, is read whole.
    static func topicText(groupText: String, ownText: String, groupLabels: [String]) -> String {
        let own = ownText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard groupLabels.count > 1, !own.isEmpty else { return groupText }
        let lines = groupText.components(separatedBy: .newlines)
        let item = #"^\s*(?:\d{1,2}\s*[.)]|\(?[a-z]\)|\([ivx]+\)|[IVX]+\.\d{1,2})\s"#
        guard let first = lines.firstIndex(where: { $0.range(of: item, options: .regularExpression) != nil }) else { return groupText }
        let statement = lines[..<first].joined(separator: "\n")
        return statement.isEmpty ? own : statement + "\n" + own
    }

    static func wants3D(_ questionText: String) -> Bool {
        let folded = fold(questionText)
        let revolution = ["solido de revolucao", "solid of revolution", "volume of revolution"].contains { folded.contains($0) }
            || (folded.contains("volume") && (folded.contains("rotacao") || folded.contains("rotation") || folded.contains("revolution")
                || (folded.contains("rotating") && folded.contains("about") && folded.contains("axis"))))
        return revolution || isSolid(questionText) || isCircuit(questionText)
    }

    /// A solid's volume, a triple integral or a surface z = f(x, y): drawn by the generic 3D figure.
    static func isSolid(_ questionText: String) -> Bool {
        let folded = fold(questionText)
        let volumeOfSolid = folded.contains("volume") && ["solido", "solid "].contains { folded.contains($0) }
        let triple = ["integral tripla", "triple integral", "integrais triplos", "integral triplo"].contains { folded.contains($0) }
        let surface = (folded.contains("superficie") || folded.contains("surface"))
            && folded.range(of: #"\bz\s*=\s*[^=]"#, options: .regularExpression) != nil
        return volumeOfSolid || triple || surface
    }

    /// An electric circuit, from the words, the units or the parts, even when the PDF's
    /// text is scrambled (labels and values loose between the options, Ω read as "W").
    static func isCircuit(_ questionText: String) -> Bool {
        let folded = fold(questionText)
        if ["circuito eletrico", "circuito electrico", "electric circuit", "electrical circuit", "resistencia equivalente",
            "equivalent resistance", "equivalente de thevenin", "equivalente de norton", "thevenin equivalent", "norton equivalent",
            "lei de ohm", "ohm's law", "leis de kirchhoff", "kirchhoff"].contains(where: { folded.contains($0) }) {
            return true
        }
        let parts = ["resistencia", "resistor", "condensador", "capacitor", "bobina", "indutor", "inductor", "fonte de tensao",
                     "fonte de corrente", "voltage source", "current source", "gerador de tensao", "pilha", "bateria", "battery",
                     "amperimetro", "voltimetro", "ammeter", "voltmeter", "lampada", "interruptor"]
        // Values with electrical units: 2 kΩ, 1,5 kW (Ω in the Symbol font), 10 mH, 3 mA, 12 V, 4 μF.
        // W counts only when the statement is not about power or energy (there it is watts).
        let aboutPower = ["potencia", "power", "energia", "energy", "consum", "kwh", "dissip"].contains { folded.contains($0) }
        let unitPattern = aboutPower ? #"\d\s*(k|m|μ|u|n|p|M)?\s*(Ω|ohm|H\b|A\b|V\b|F\b)"# : #"\d\s*(k|m|μ|u|n|p|M)?\s*(Ω|ohm|W\b|H\b|A\b|V\b|F\b)"#
        let units = questionText.ranges(of: try! Regex(unitPattern)).count
        let ohms = questionText.filter { $0 == "Ω" }.count
        let namesPart = parts.contains { folded.contains($0) }
        let wiring = ["serie", "paralelo", "series", "parallel", "terminais", "terminals", "visto dos", "seen from", "malha", "mesh"]
            .contains { folded.contains($0) }
        let saysCircuit = folded.range(of: #"\b(circuito|circuit|circuits|circuitos)\b"#, options: .regularExpression) != nil
        if saysCircuit && (namesPart || units > 0 || wiring) { return true }
        if namesPart && (units > 0 || wiring) { return true }
        return ohms >= 2
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
    }

    /// The rules first; the solver's word when they say nothing.
    static func of(questionText: String, part: ProblemSolution.Part) -> FigureTopic? {
        detect(in: questionText) ?? part.figureTopic.flatMap(FigureTopic.init(rawValue:))
    }
}

/// A complex number and one of its powers, from the solver's numbers: the
/// app computes zⁿ itself and draws both, the argument arc multiplied and
/// the modulus raised.
struct ComplexFigure: Codable, Equatable {
    /// Its name in the exam ("z", "w").
    var name: String?
    /// Its point's name in the figure ("P"), if the exam names one.
    var pointName: String?
    var modulus: Double
    /// Radians. For a symbolic θ in a range, a value inside it.
    var argument: Double
    /// How the exam writes them ("1", "θ"), for the labels.
    var modulusText: String?
    var argumentText: String?
    /// The power drawn (2 for z²).
    var power: Int?
    /// The solver's own modulus and argument of zⁿ, checked against the app's.
    var resultModulus: Double?
    var resultArgument: Double?

    var n: Int { power ?? 2 }

    /// zⁿ as the app computes it, multiplying out (not from the formula), so
    /// |zⁿ| = |z|ⁿ and arg zⁿ = n·arg z are checked; nil when anything is off,
    /// the solver's own result included.
    var checkedPower: (x: Double, y: Double, modulus: Double, argument: Double)? {
        guard modulus > 0, modulus.isFinite, argument.isFinite, (2...8).contains(n) else { return nil }
        let zx = modulus * cos(argument), zy = modulus * sin(argument)
        var wx = zx, wy = zy
        for _ in 1..<n { (wx, wy) = (wx * zx - wy * zy, wx * zy + wy * zx) }
        let expectedModulus = pow(modulus, Double(n)), expectedArgument = Double(n) * argument
        let measured = (wx * wx + wy * wy).squareRoot()
        guard Self.close(measured, expectedModulus), Self.sameAngle(atan2(wy, wx), expectedArgument) else { return nil }
        if let resultModulus, !Self.close(resultModulus, expectedModulus) { return nil }
        if let resultArgument, !Self.sameAngle(resultArgument, expectedArgument) { return nil }
        return (wx, wy, expectedModulus, expectedArgument)
    }

    private static func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 0.01 * max(abs(b), 1e-9) }

    private static func sameAngle(_ a: Double, _ b: Double) -> Bool {
        let difference = (a - b).truncatingRemainder(dividingBy: 2 * .pi)
        return min(abs(difference), 2 * .pi - abs(difference)) < 0.01
    }

    /// The drawing, its power shown from the step that first writes it; nil
    /// when the numbers don't check out.
    func illustration(cards: [ProblemSolution.Card], title: String, language: String) -> Illustration? {
        guard let power = checkedPower else { return nil }
        var builder = TemplateBuilder(words: TemplateWords(language: language))
        let name = name ?? "z"
        let written = name + Self.superscript(n)
        // The first step whose formula or words write zⁿ.
        let forms = ["\(name)^\(n)", "\(name)^{\(n)}", written]
        let step = cards.firstIndex { card in forms.contains { (card.latex + " " + (card.note ?? "")).replacingOccurrences(of: " ", with: "").contains($0) } }
        let visible = step.map { "step - \($0 + 1) + 0.5" } ?? "revealed"
        builder.complexPower(self, power: power, written: written, visible: visible)
        return Illustration(title: title, width: 10, height: 6, duration: nil, parameters: [], elements: builder.elements)
    }

    static func superscript(_ n: Int) -> String {
        let digits = Dictionary(uniqueKeysWithValues: zip("0123456789", "⁰¹²³⁴⁵⁶⁷⁸⁹"))
        return String(String(n).compactMap { digits[$0] })
    }
}

extension TemplateBuilder {
    /// z and zⁿ on the complex plane: the axes, the circles of their moduli
    /// near them, the argument arcs (θ and nθ) and both points.
    mutating func complexPower(_ figure: ComplexFigure, power: (x: Double, y: Double, modulus: Double, argument: Double),
                               written: String, visible: String) {
        let r = figure.modulus, theta = figure.argument
        let z = (x: r * cos(theta), y: r * sin(theta))
        // The arcs run a little past both points.
        let low = min(0, theta, power.argument) - 0.25, high = max(theta, power.argument) + 0.25
        var xs = [0.0, z.x, power.x], ys = [0.0, z.y, power.y]
        for radius in [r, power.modulus] {
            for index in 0...24 {
                let angle = low + (high - low) * Double(index) / 24
                xs.append(radius * cos(angle)); ys.append(radius * sin(angle))
            }
        }
        let spanX = max(xs.max()! - xs.min()!, 1e-6), spanY = max(ys.max()! - ys.min()!, 1e-6)
        let padX = spanX * 0.12, padY = spanY * 0.12
        let minX = xs.min()! - padX, maxX = xs.max()! + padX, minY = ys.min()! - padY, maxY = ys.max()! + padY
        let k = min((9.4 - 1.0) / (maxX - minX), (5.6 - 0.6) / (maxY - minY))
        // Centred in the world.
        let ox = 5.2 - (minX + maxX) / 2 * k, oy = 3.1 - (minY + maxY) / 2 * k
        func wx(_ x: Double) -> Double { ox + x * k }
        func wy(_ y: Double) -> Double { oy + y * k }
        axis(wx(minX) - 0.1, oy, wx(maxX) + 0.3, oy, name: "Re")
        axis(ox, wy(minY) - 0.1, ox, wy(maxY) + 0.3, name: "Im")
        label(Self.n(ox - 0.3), Self.n(oy - 0.3), "O", color: "muted", counted: false)
        // The circle of each modulus, only near the points.
        func arc(_ radius: Double, color: String, dashed: Bool, from: Double, to: Double, visible: String? = nil) {
            elements.append(.init(kind: .curve, color: color, dashed: dashed ? true : nil,
                                  curveX: "\(Self.n(ox)) + \(Self.n(radius * k))*cos(s)", curveY: "\(Self.n(oy)) + \(Self.n(radius * k))*sin(s)",
                                  from: Self.n(from), to: Self.n(to), visible: visible))
        }
        arc(r, color: "muted", dashed: true, from: low, to: high)
        let sameCircle = abs(power.modulus - r) <= 0.02 * r
        if !sameCircle { arc(power.modulus, color: "muted", dashed: true, from: low, to: high, visible: visible) }
        // z, with the arc of its argument.
        let pointText = figure.pointName.map { "\($0) (\(figure.name ?? "z"))" } ?? (figure.name ?? "z")
        line(ox, oy, wx(z.x), wy(z.y), color: "white")
        point(Self.n(wx(z.x)), Self.n(wy(z.y)), text: pointText, color: "white")
        let small = 0.55, large = 0.95
        arc(small / k, color: "white", dashed: false, from: 0, to: theta)
        let thetaText = figure.argumentText ?? words.number(theta * 180 / .pi) + "°"
        label(Self.n(ox + (small + 0.12) * cos(theta / 2)), Self.n(oy + (small + 0.12) * sin(theta / 2)), thetaText)
        // zⁿ, with its argument n times as wide and its modulus raised.
        line(Self.n(ox), Self.n(oy), Self.n(wx(power.x)), Self.n(wy(power.y)), color: "accent", visible: visible)
        point(Self.n(wx(power.x)), Self.n(wy(power.y)), text: written, color: "accent", visible: visible)
        arc(large / k, color: "accent", dashed: false, from: 0, to: power.argument, visible: visible)
        let multiple = figure.argumentText.map { "\(figure.n)\($0)" } ?? words.number(power.argument * 180 / .pi) + "°"
        label(Self.n(ox + (large + 0.12) * cos(power.argument / 2)), Self.n(oy + (large + 0.12) * sin(power.argument / 2)),
              multiple, color: "accent", visible: visible)
        // The moduli, written as the exam writes them.
        let modulusText = figure.modulusText ?? words.number(r)
        let raised = TemplateBuilder.value(of: modulusText).map { words.number(pow($0, Double(figure.n))) }
            ?? "\(modulusText)\(ComplexFigure.superscript(figure.n))"
        let name = figure.name ?? "z"
        label(Self.n(wx(z.x) + 0.2), Self.n(wy(z.y) - 0.35), "|\(name)| = \(modulusText)", color: "muted")
        label(Self.n(wx(power.x) + 0.2), Self.n(wy(power.y) + 0.35), "|\(written)| = \(raised)", color: "accent", visible: visible)
    }
}

extension ExamQuestion {
    /// What decides this question's figure (3D, circuit): `FigureTopic.topicText`.
    var figureTopicText: String {
        FigureTopic.topicText(groupText: groupText, ownText: text, groupLabels: groupLabels)
    }
}
