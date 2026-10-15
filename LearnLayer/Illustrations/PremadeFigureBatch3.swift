//
//  PremadeFigureBatch3.swift
//  LearnLayer
//

import Foundation

/// Animated premade figures for mathematics, physics, chemistry and biology (batch 3).
/// Same contract as batches 1 and 2: the model gives `{ "type", "params" }`, the app does
/// the maths and draws; wrong or missing params return nil so free-form runs.
/// Every figure builds up in a teaching order (`recordSteps`), writes its words in
/// Portuguese or English through `FigureCanvas.say`, and keeps labels clear of each other.
extension PremadeFigure {
    enum Batch3Kind: String, CaseIterable {
        // Mathematics
        case modulus, bolzano, sequenceTerms, argandPlane, space3D, solids, probabilityTree, vennDiagram
        // Physics
        case freeBody, circularMotion, energyBars, collision, springOscillator, resistorNetwork, atwood
        // Chemistry and biology
        case lewisStructure, reactionProfile, titrationCurve, iceTable, periodicTrends, concentrationTime, punnettSquare
        // Physics and chemistry of matter
        case heatingCurve
    }

    func compileBatch3(title: String, language: String) -> Illustration? {
        guard let kind = Batch3Kind(rawValue: type) else { return compileBatch4(title: title, language: language) }
        let scene: Illustration?
        switch kind {
        case .modulus: scene = compileModulus(title: title, language: language)
        case .bolzano: scene = compileBolzano(title: title, language: language)
        case .sequenceTerms: scene = compileSequenceTerms(title: title, language: language)
        case .argandPlane: scene = compileArgandPlane(title: title, language: language)
        case .space3D: scene = compileSpace3D(title: title, language: language)
        case .solids: scene = compileSolids(title: title, language: language)
        case .probabilityTree: scene = compileProbabilityTree(title: title, language: language)
        case .vennDiagram: scene = compileVennDiagram(title: title, language: language)
        case .freeBody: scene = compileFreeBody(title: title, language: language)
        case .circularMotion: scene = compileCircularMotion(title: title, language: language)
        case .energyBars: scene = compileEnergyBars(title: title, language: language)
        case .collision: scene = compileCollision(title: title, language: language)
        case .springOscillator: scene = compileSpringOscillator(title: title, language: language)
        case .resistorNetwork: scene = compileResistorNetwork(title: title, language: language)
        case .atwood: scene = compilePulley(title: title, language: language)
        case .lewisStructure: scene = compileLewisStructure(title: title, language: language)
        case .reactionProfile: scene = compileReactionProfile(title: title, language: language)
        case .titrationCurve: scene = compileTitrationCurve(title: title, language: language)
        case .iceTable: scene = compileICETable(title: title, language: language)
        case .periodicTrends: scene = compilePeriodicTrends(title: title, language: language)
        case .concentrationTime: scene = compileConcentrationTime(title: title, language: language)
        case .punnettSquare: scene = compilePunnettSquare(title: title, language: language)
        case .heatingCurve: scene = compileHeatingCurve(title: title, language: language)
        }
        // A figure the renderer could not draw is not offered: free-form runs instead.
        guard let scene, CompiledIllustration(scene).isDrawable, !scene.elements.isEmpty else { return nil }
        if scene.parameters?.isEmpty == false { return tagged(scene) }
        return scene
    }

    /// What the model is told about the batch 3 types: one clause per type, in the order of `Batch3Kind`.
    static let batch3PromptText: String = [
        "Mathematics and sciences, built up step by step with pt-PT labels:",
        "modulus {f in x, xMin, xMax, k optional} — graph of f, |f| with the negative part reflected, and the points where |f(x)| = k;",
        "bolzano {f in x, a, b with f(a)·f(b) < 0, n halvings 1…6} — the intermediate value theorem with bisection of [a, b];",
        "sequenceTerms {kind \"arithmetic\" (u1, d) | \"geometric\" (u1, r) | \"general\" (u in n), count 4…16} — the terms one by one, with the limit when it converges;",
        "argandPlane {operation \"polar\" (re, im: modulus, argument, conjugate) | \"add\" | \"multiply\" (also re2, im2)} — complex numbers as vectors in the Argand plane;",
        "space3D {mode \"vectors\" (u [x, y, z], v [x, y, z], operation \"sum\"|\"cross\"|\"dot\") | \"plane\" (a, b, c, d for ax + by + cz = d)} — vectors and planes in space, cabinet projection;",
        "solids {kind \"prism\" (a, b, h) | \"pyramid\" (a the square base, h) | \"cylinder\" (r, h) | \"cone\" (r, h) | \"sphere\" (r)} — the solid, its measures, volume and total area;",
        "probabilityTree {events1 [\"A\", \"B\"] (2…3 names of at most 3 letters), p1 [0.3, 0.7], events2 [\"R\", \"V\"], p2 [[0.5, 0.5], [0.2, 0.8]] (probabilities of the second stage given each first outcome; one flat list if independent), highlight [\"A,R\", \"B,R\"] optional ends to add up} — a two-stage tree with the product on every end branch;",
        "vennDiagram {sets 2|3, A, B, AB (and C, AC, BC, ABC for three sets) are the sizes of each set and of the overlaps (not of the regions), U the universe size, measure \"count\"|\"probability\"} — a Venn diagram with the number in every region and the inclusion–exclusion count;",
        "freeBody {m kg, F N pulling at angle degrees above the floor, mu friction coefficient} — free-body diagram of a block on a floor: P, N, F, friction and the resultant;",
        "circularMotion {r in m, v in m/s (or T the period in s, or omega in rad/s), m optional in kg} — uniform circular motion: tangent velocity, centripetal acceleration, ω, T, aₙ = v²/r;",
        "energyBars {m kg, h m the starting height, v0 m/s upward speed (0 to drop it)} — kinetic, potential and mechanical energy as bars while a body falls or is thrown;",
        "collision {m1, m2 in kg, v1, v2 in m/s with v1 > v2 (block 1 on the left catches block 2), e restitution 0…1 or kind \"elastic\"|\"inelastic\"} — a one-dimensional collision before and after, with momentum and kinetic energy;",
        "springOscillator {m kg, k N/m, A m amplitude} — a mass on a spring released from x = A: simple harmonic motion with ω = √(k/m), T, f, vmax, amax and the x–t graph;",
        "resistorNetwork {kind \"series\"|\"parallel\", V the source in volts, R [10, 20, 30] (2 or 3 resistances in ohms)} — a circuit with moving current: equivalent resistance, current and voltage of each resistor;",
        "atwood {kind \"atwood\" (two masses over a pulley) | \"table\" (m1 on a smooth table pulled by the hanging m2), m1, m2 in kg} — pulley systems: forces on each mass, a and T from Newton's laws;",
        "lewisStructure {molecule: H2, F2, Cl2, O2, N2, HF, HCl, H2O, H2S, NH3, PH3, CH4, CCl4, CO2, HCN, CH2O, C2H4, C2H2 or BF3} — the Lewis structure built step by step: valence electrons, single bonds, lone pairs, multiple bonds and octets;",
        "reactionProfile {Ea activation energy and deltaH enthalpy change in kJ/mol (Ea above both levels), catalystEa optional lower activation energy} — the energy profile of a reaction: reactants, products, Ea, ΔH, exo- or endothermic, and the effect of a catalyst;",
        "titrationCurve {acid \"strong\"|\"weak\", Ca mol/L and Va mL of the acid, Cb mol/L of the strong base, pKa for a weak acid} — the pH of an acid titrated with a strong base: starting pH, equivalence point and, for a weak acid, the half-equivalence point where pH = pKa;",
        "iceTable {reactants [{name, coeff, c0}], products [{name, coeff, c0}] (1…2 species each, names of at most 6 characters, c0 initial mol/L), K the equilibrium constant Kc} — the Initial–Change–Equilibrium table solved for x, with Kc checked;",
        "periodicTrends {series \"period2\"|\"period3\"|\"group1\"|\"group17\", property \"radius\"|\"ionization\"|\"electronegativity\"} — measured values of one period or group as a chart with the overall trend and the elements that go against it;",
        "concentrationTime {order 0|1|2, k the rate constant, A0 the initial concentration in mol/L} — [A] against t for a reaction of order 0, 1 or 2 with its successive half-lives and the straight line that tells the order;",
        "punnettSquare {parent1, parent2 genotypes such as \"Aa\" or \"AaBb\" (one or two genes, the same genes in both, dominant allele in capitals)} — a Punnett square built cell by cell with the genotype and phenotype counts;",
        "heatingCurve {m in g, T0 initial temperature in °C (below 0 for ice), T1 final temperature in °C, optional cIce, cWater, cVapour in kJ/(kg·K) and Lf, Lv in kJ/kg} — the heating curve of water: temperature against the energy supplied, with the warming stages (Q = m·c·ΔT) and the plateaus where it melts at 0 °C and boils at 100 °C (Q = m·L);",
    ].joined(separator: " ")

    /// Batch 3 types that offer sliders: each slider recompiles the figure locally (no model call).
    static let batch3SliderTypes: Set<String> = [
        "modulus", "bolzano", "sequenceTerms", "argandPlane", "space3D", "solids", "probabilityTree", "vennDiagram", "freeBody", "circularMotion", "energyBars", "collision", "springOscillator", "resistorNetwork", "atwood", "reactionProfile", "titrationCurve", "iceTable", "concentrationTime", "heatingCurve",
    ]

    /// Sliders that stand for whole numbers, with the range they are held to ("type.param").
    static let batch3IntegerParams: [String: ClosedRange<Int>] = ["bolzano.n": 1...6, "sequenceTerms.count": 4...16]

    /// One worked sample of every batch 3 type and its variants.
    static let batch3Gallery: [PremadeFigure] = [
        sample("modulus", #"{"f": "x-1", "xMin": -4, "xMax": 6, "k": 2}"#),
        sample("modulus", #"{"f": "x^2-4", "xMin": -4, "xMax": 4, "k": 3}"#),
        sample("modulus", #"{"f": "2*x+3", "xMin": -5, "xMax": 3}"#),
        sample("bolzano", #"{"f": "x^3-x-2", "a": 1, "b": 2}"#),
        sample("bolzano", #"{"f": "cos(x)-x", "a": 0, "b": 1.5, "n": 5}"#),
        sample("sequenceTerms", #"{"kind": "arithmetic", "u1": 2, "d": 3, "count": 8}"#),
        sample("sequenceTerms", #"{"kind": "geometric", "u1": 8, "r": 0.5, "count": 10}"#),
        sample("sequenceTerms", #"{"kind": "general", "u": "(2*n+1)/(n+1)", "count": 12}"#),
        sample("sequenceTerms", #"{"kind": "general", "u": "(-1)^n*n", "count": 9}"#),
        sample("argandPlane", #"{"operation": "polar", "re": 3, "im": 4}"#),
        sample("argandPlane", #"{"operation": "polar", "re": -2, "im": -2}"#),
        sample("argandPlane", #"{"operation": "add", "re": 3, "im": 1, "re2": -1, "im2": 2}"#),
        sample("argandPlane", #"{"operation": "multiply", "re": 1, "im": 1, "re2": 0, "im2": 2}"#),
        sample("argandPlane", #"{"operation": "multiply", "re": -2, "im": 1, "re2": -1, "im2": -1}"#),
        sample("space3D", #"{"mode": "vectors", "operation": "cross", "u": [2, 0, 0], "v": [0, 3, 1]}"#),
        sample("space3D", #"{"mode": "vectors", "operation": "sum", "u": [2, 1, 0], "v": [-1, 2, 2]}"#),
        sample("space3D", #"{"mode": "vectors", "operation": "dot", "u": [2, 2, 0], "v": [0, 2, 2]}"#),
        sample("space3D", #"{"mode": "plane", "a": 2, "b": 1, "c": -1, "d": 6}"#),
        sample("space3D", #"{"mode": "plane", "a": 1, "b": 1, "c": 1, "d": 0}"#),
        sample("solids", #"{"kind": "prism", "a": 3, "b": 2, "h": 4}"#),
        sample("solids", #"{"kind": "pyramid", "a": 4, "h": 3}"#),
        sample("solids", #"{"kind": "cylinder", "r": 2, "h": 5}"#),
        sample("solids", #"{"kind": "cone", "r": 3, "h": 4}"#),
        sample("solids", #"{"kind": "sphere", "r": 3}"#),
        sample("probabilityTree", #"{"events1": ["A", "B"], "p1": [0.3, 0.7], "events2": ["R", "V"], "p2": [[0.5, 0.5], [0.2, 0.8]], "highlight": ["A,R", "B,R"]}"#),
        sample("probabilityTree", #"{"events1": ["X", "Y", "Z"], "p1": [0.2, 0.5, 0.3], "events2": ["S", "N"], "p2": [0.6, 0.4]}"#),
        sample("vennDiagram", #"{"sets": 2, "A": 12, "B": 8, "AB": 3, "U": 20}"#),
        sample("vennDiagram", #"{"sets": 3, "A": 10, "B": 8, "C": 6, "AB": 4, "AC": 3, "BC": 2, "ABC": 1, "U": 20}"#),
        sample("vennDiagram", #"{"sets": 2, "A": 0.5, "B": 0.4, "AB": 0.2, "measure": "probability"}"#),
        sample("freeBody", #"{"m": 5, "F": 20, "angle": 30, "mu": 0.2}"#),
        sample("freeBody", #"{"m": 4, "F": 10, "angle": 0, "mu": 0.4}"#),
        sample("freeBody", #"{"m": 3, "F": 0, "angle": 0, "mu": 0.3}"#),
        sample("circularMotion", #"{"r": 2, "v": 4, "m": 1.5}"#),
        sample("circularMotion", #"{"r": 0.8, "T": 2}"#),
        sample("energyBars", #"{"m": 2, "h": 10}"#),
        sample("energyBars", #"{"m": 1, "h": 5, "v0": 8}"#),
        sample("collision", #"{"m1": 2, "m2": 1, "v1": 3, "v2": 0, "kind": "elastic"}"#),
        sample("collision", #"{"m1": 2, "m2": 3, "v1": 4, "v2": -1, "kind": "inelastic"}"#),
        sample("collision", #"{"m1": 1, "m2": 1, "v1": 3, "v2": 1, "e": 0.5}"#),
        sample("springOscillator", #"{"m": 0.5, "k": 20, "A": 0.2}"#),
        sample("springOscillator", #"{"m": 2, "k": 8, "A": 0.4}"#),
        sample("resistorNetwork", #"{"kind": "series", "V": 12, "R": [10, 20, 30]}"#),
        sample("resistorNetwork", #"{"kind": "parallel", "V": 12, "R": [10, 20, 30]}"#),
        sample("resistorNetwork", #"{"kind": "parallel", "V": 9, "R": [6, 3]}"#),
        sample("resistorNetwork", #"{"kind": "series", "V": 6, "R": [4, 8]}"#),
        sample("atwood", #"{"kind": "atwood", "m1": 2, "m2": 3}"#),
        sample("atwood", #"{"kind": "atwood", "m1": 4, "m2": 4}"#),
        sample("atwood", #"{"kind": "table", "m1": 2, "m2": 3}"#),
        sample("lewisStructure", #"{"molecule": "H2O"}"#),
        sample("lewisStructure", #"{"molecule": "NH3"}"#),
        sample("lewisStructure", #"{"molecule": "CO2"}"#),
        sample("lewisStructure", #"{"molecule": "N2"}"#),
        sample("lewisStructure", #"{"molecule": "C2H4"}"#),
        sample("lewisStructure", #"{"molecule": "CH2O"}"#),
        sample("lewisStructure", #"{"molecule": "HCN"}"#),
        sample("lewisStructure", #"{"molecule": "BF3"}"#),
        sample("lewisStructure", #"{"molecule": "CCl4"}"#),
        sample("reactionProfile", #"{"Ea": 100, "deltaH": -60}"#),
        sample("reactionProfile", #"{"Ea": 120, "deltaH": 40}"#),
        sample("reactionProfile", #"{"Ea": 100, "deltaH": -60, "catalystEa": 60}"#),
        sample("titrationCurve", #"{"acid": "strong", "Ca": 0.1, "Va": 25, "Cb": 0.1}"#),
        sample("titrationCurve", #"{"acid": "weak", "Ca": 0.1, "Va": 25, "Cb": 0.1, "pKa": 4.76}"#),
        sample("iceTable", #"{"reactants": [{"name": "H₂", "coeff": 1, "c0": 1}, {"name": "I₂", "coeff": 1, "c0": 1}], "products": [{"name": "HI", "coeff": 2, "c0": 0}], "K": 50}"#),
        sample("iceTable", #"{"reactants": [{"name": "HA", "coeff": 1, "c0": 0.1}], "products": [{"name": "H⁺", "coeff": 1, "c0": 0}, {"name": "A⁻", "coeff": 1, "c0": 0}], "K": 0.000018}"#),
        sample("iceTable", #"{"reactants": [{"name": "N₂", "coeff": 1, "c0": 1}, {"name": "H₂", "coeff": 3, "c0": 3}], "products": [{"name": "NH₃", "coeff": 2, "c0": 0}], "K": 0.5}"#),
        sample("periodicTrends", #"{"series": "period2", "property": "ionization"}"#),
        sample("periodicTrends", #"{"series": "period3", "property": "radius"}"#),
        sample("periodicTrends", #"{"series": "group1", "property": "ionization"}"#),
        sample("periodicTrends", #"{"series": "group17", "property": "electronegativity"}"#),
        sample("periodicTrends", #"{"series": "period3", "property": "electronegativity"}"#),
        sample("concentrationTime", #"{"order": 0, "k": 0.05, "A0": 1}"#),
        sample("concentrationTime", #"{"order": 1, "k": 0.1, "A0": 1}"#),
        sample("concentrationTime", #"{"order": 2, "k": 0.1, "A0": 1}"#),
        sample("heatingCurve", #"{"m": 100, "T0": -20, "T1": 120}"#),
        sample("heatingCurve", #"{"m": 200, "T0": -10, "T1": 60}"#),
        sample("heatingCurve", #"{"m": 50, "T0": -15, "T1": 100}"#),
        sample("punnettSquare", #"{"parent1": "Aa", "parent2": "Aa"}"#),
        sample("punnettSquare", #"{"parent1": "Aa", "parent2": "aa"}"#),
        sample("punnettSquare", #"{"parent1": "AaBb", "parent2": "AaBb"}"#),
    ]
}

// MARK: - Teaching order

/// When each teaching step starts, and the scene times at which each has finished.
enum Teach {
    static func start(_ step: Int, first: Double = 0.4, gap: Double = 1.7) -> Double { first + gap * Double(step) }

    /// Step 0 is the page before anything is drawn; step k is complete `grow` seconds after it starts.
    static func boundaries(steps: Int, first: Double = 0.4, gap: Double = 1.7, grow: Double = 0.9) -> [Double] {
        [0] + (0..<steps).map { start($0, first: first, gap: gap) + min(grow, gap - 0.05) + 0.05 }
    }

    /// When the last of `steps` steps is complete.
    static func finish(steps: Int, first: Double = 0.4, gap: Double = 1.7, grow: Double = 0.9) -> Double {
        boundaries(steps: steps, first: first, gap: gap, grow: grow).last ?? 0
    }
}

// MARK: - Text

extension PremadeFigure {
    private static let superscripts: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
    ]

    /// An expression the model wrote (`x^2-4`, `2*x`) as it is printed in the exam.
    static func prettyExpression(_ text: String, decimalComma: Bool) -> String {
        var result = ""
        let characters = Array(text.replacingOccurrences(of: " ", with: ""))
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == "^" {
                // The digits after a caret become a superscript; anything else keeps the caret.
                var digits = ""
                var next = index + 1
                while next < characters.count, let mark = superscripts[characters[next]] {
                    digits.append(mark)
                    next += 1
                }
                if digits.isEmpty {
                    result.append("^")
                } else {
                    result += digits
                    index = next
                    continue
                }
            } else if character == "*" {
                result += "·"
            } else if character == "-" {
                result += "−"
            } else if character == "." && decimalComma {
                result += ","
            } else {
                result.append(character)
            }
            index += 1
        }
        return result
            .replacingOccurrences(of: "sqrt(", with: "√(")
            .replacingOccurrences(of: "pi", with: "π")
    }

    /// A complex number as written: 3 + 4i, −1 − 2i, 2i, i, −i, 5.
    static func complexText(_ re: Double, _ im: Double, number: (Double) -> String) -> String {
        let tiny = 1e-9
        if abs(im) < tiny { return number(re) }
        let imaginary: String = abs(abs(im) - 1) < tiny ? "i" : number(abs(im)) + "i"
        if abs(re) < tiny { return (im < 0 ? "−" : "") + imaginary }
        return number(re) + (im < 0 ? " − " : " + ") + imaginary
    }
}

// MARK: - Drawing helpers shared by the batch 3 figures

extension FigureCanvas {
    /// An arrow that grows from `a` to `b` over `duration` seconds from `start`.
    mutating func growingArrow(_ a: Point2D, _ b: Point2D, start: Double, duration: Double = 0.8, color: String? = nil) {
        let grow = Anim.ramp(start, start + duration)
        arrow(a.x, a.y, "\(Anim.n(a.x)) + \(Anim.lit(b.x - a.x))*\(grow)", "\(Anim.n(a.y)) + \(Anim.lit(b.y - a.y))*\(grow)", color: color)
    }
}

// MARK: - Reading lists of words and rows of numbers

extension PremadeFigure {
    /// A list of words (`["A", "B"]`), nil unless every entry is text.
    func stringsParam(_ key: String) -> [String]? {
        guard let entries = params[key]?.asArray else { return nil }
        let words = entries.compactMap { entry -> String? in
            guard case .string(let text) = entry else { return nil }
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty ? nil : trimmed
        }
        return words.count == entries.count ? words : nil
    }

    /// A table of numbers given as rows. One flat row stands for the same row `rows` times.
    func matrixParam(_ key: String, rows: Int, columns: Int) -> [[Double]]? {
        guard let entries = params[key]?.asArray, !entries.isEmpty else { return nil }
        func numbers(_ value: PremadeValue) -> [Double]? {
            guard let list = value.asArray else { return nil }
            let values = list.compactMap(\.number).filter(\.isFinite)
            return values.count == list.count ? values : nil
        }
        var table: [[Double]]
        if entries.allSatisfy({ $0.asArray == nil }) {
            guard let row = numbers(.array(entries)) else { return nil }
            table = Array(repeating: row, count: rows)
        } else {
            table = []
            for entry in entries {
                guard let row = numbers(entry) else { return nil }
                table.append(row)
            }
        }
        guard table.count == rows, table.allSatisfy({ $0.count == columns }) else { return nil }
        return table
    }
}
