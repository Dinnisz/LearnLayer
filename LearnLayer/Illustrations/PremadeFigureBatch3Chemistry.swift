//
//  PremadeFigureBatch3Chemistry.swift
//  LearnLayer
//

import Foundation

// MARK: - Lewis structures

extension PremadeFigure {
    struct LewisAtom: Equatable {
        var symbol: String
        /// Where the atom sits in the sketch, in bond lengths.
        var x: Double
        var y: Double
        /// Lone pairs once every bond is drawn, and while the bonds are still all single.
        var finalPairs: Int
        var skeletonPairs: Int
    }

    struct LewisBond: Equatable {
        var a: Int
        var b: Int
        var order: Int
    }

    struct LewisMolecule: Equatable {
        var formula: String
        var namePT: String
        var nameEN: String
        var atoms: [LewisAtom]
        var bonds: [LewisBond]

        /// Electrons that must be placed: the valence electrons of all the atoms.
        var valenceElectrons: Int { atoms.reduce(0) { $0 + (PremadeFigure.valenceElectrons[$1.symbol] ?? 0) } }
        /// The electrons drawn once every bond has its final order.
        var drawnElectrons: Int { 2 * bonds.reduce(0) { $0 + $1.order } + 2 * atoms.reduce(0) { $0 + $1.finalPairs } }
        /// The electrons drawn while every bond is still single.
        var skeletonElectrons: Int { 2 * bonds.count + 2 * atoms.reduce(0) { $0 + $1.skeletonPairs } }
        /// Electrons an atom has round it: its lone pairs, and every pair it shares.
        func electronsAround(_ index: Int, final: Bool = true) -> Int {
            let shared = bonds.filter { $0.a == index || $0.b == index }.reduce(0) { $0 + (final ? $1.order : 1) }
            return 2 * (final ? atoms[index].finalPairs : atoms[index].skeletonPairs) + 2 * shared
        }
        /// valence electrons − electrons the atom keeps (its lone pairs and one of every shared pair).
        func formalCharge(_ index: Int) -> Int {
            let shared = bonds.filter { $0.a == index || $0.b == index }.reduce(0) { $0 + $1.order }
            return (PremadeFigure.valenceElectrons[atoms[index].symbol] ?? 0) - 2 * atoms[index].finalPairs - shared
        }
    }

    static let valenceElectrons: [String: Int] = ["H": 1, "B": 3, "C": 4, "N": 5, "O": 6, "F": 7, "P": 5, "S": 6, "Cl": 7, "Br": 7, "I": 7]

    private static func atom(_ symbol: String, _ x: Double, _ y: Double, _ final: Int, _ skeleton: Int? = nil) -> LewisAtom {
        LewisAtom(symbol: symbol, x: x, y: y, finalPairs: final, skeletonPairs: skeleton ?? final)
    }

    private static func bond(_ a: Int, _ b: Int, _ order: Int = 1) -> LewisBond { LewisBond(a: a, b: b, order: order) }

    /// Molecules a student draws by the octet rule. The lone pairs are those of the correct Lewis structure;
    /// the skeleton column is what is left to place when every bond is single (it differs where a bond is multiple).
    static let lewisMolecules: [LewisMolecule] = {
        let s = 0.79, c = 0.616                     // a 104.5° bend: sin 52.25°, cos 52.25°
        return [
            LewisMolecule(formula: "H₂", namePT: "hidrogénio", nameEN: "hydrogen",
                          atoms: [atom("H", -0.5, 0, 0), atom("H", 0.5, 0, 0)], bonds: [bond(0, 1)]),
            LewisMolecule(formula: "F₂", namePT: "flúor", nameEN: "fluorine",
                          atoms: [atom("F", -0.6, 0, 3), atom("F", 0.6, 0, 3)], bonds: [bond(0, 1)]),
            LewisMolecule(formula: "Cl₂", namePT: "cloro", nameEN: "chlorine",
                          atoms: [atom("Cl", -0.6, 0, 3), atom("Cl", 0.6, 0, 3)], bonds: [bond(0, 1)]),
            LewisMolecule(formula: "O₂", namePT: "oxigénio", nameEN: "oxygen",
                          atoms: [atom("O", -0.6, 0, 2, 3), atom("O", 0.6, 0, 2, 2)], bonds: [bond(0, 1, 2)]),
            LewisMolecule(formula: "N₂", namePT: "azoto", nameEN: "nitrogen",
                          atoms: [atom("N", -0.6, 0, 1, 3), atom("N", 0.6, 0, 1, 1)], bonds: [bond(0, 1, 3)]),
            LewisMolecule(formula: "HF", namePT: "fluoreto de hidrogénio", nameEN: "hydrogen fluoride",
                          atoms: [atom("H", -0.8, 0, 0), atom("F", 0.8, 0, 3)], bonds: [bond(0, 1)]),
            LewisMolecule(formula: "HCl", namePT: "cloreto de hidrogénio", nameEN: "hydrogen chloride",
                          atoms: [atom("H", -0.8, 0, 0), atom("Cl", 0.8, 0, 3)], bonds: [bond(0, 1)]),
            LewisMolecule(formula: "H₂O", namePT: "água", nameEN: "water",
                          atoms: [atom("O", 0, 0, 2), atom("H", -s, -c, 0), atom("H", s, -c, 0)], bonds: [bond(0, 1), bond(0, 2)]),
            LewisMolecule(formula: "H₂S", namePT: "sulfureto de hidrogénio", nameEN: "hydrogen sulfide",
                          atoms: [atom("S", 0, 0, 2), atom("H", -s, -c, 0), atom("H", s, -c, 0)], bonds: [bond(0, 1), bond(0, 2)]),
            LewisMolecule(formula: "NH₃", namePT: "amoníaco", nameEN: "ammonia",
                          atoms: [atom("N", 0, 0, 1), atom("H", -0.95, -0.3, 0), atom("H", 0.95, -0.3, 0), atom("H", 0, -1.0, 0)],
                          bonds: [bond(0, 1), bond(0, 2), bond(0, 3)]),
            LewisMolecule(formula: "PH₃", namePT: "fosfina", nameEN: "phosphine",
                          atoms: [atom("P", 0, 0, 1), atom("H", -0.95, -0.3, 0), atom("H", 0.95, -0.3, 0), atom("H", 0, -1.0, 0)],
                          bonds: [bond(0, 1), bond(0, 2), bond(0, 3)]),
            LewisMolecule(formula: "CH₄", namePT: "metano", nameEN: "methane",
                          atoms: [atom("C", 0, 0, 0), atom("H", -1, 0, 0), atom("H", 1, 0, 0), atom("H", 0, 1, 0), atom("H", 0, -1, 0)],
                          bonds: [bond(0, 1), bond(0, 2), bond(0, 3), bond(0, 4)]),
            LewisMolecule(formula: "CCl₄", namePT: "tetraclorometano", nameEN: "carbon tetrachloride",
                          atoms: [atom("C", 0, 0, 0), atom("Cl", -1.15, 0, 3), atom("Cl", 1.15, 0, 3), atom("Cl", 0, 1.15, 3), atom("Cl", 0, -1.15, 3)],
                          bonds: [bond(0, 1), bond(0, 2), bond(0, 3), bond(0, 4)]),
            LewisMolecule(formula: "CO₂", namePT: "dióxido de carbono", nameEN: "carbon dioxide",
                          atoms: [atom("O", -1.2, 0, 2, 3), atom("C", 0, 0, 0), atom("O", 1.2, 0, 2, 3)], bonds: [bond(0, 1, 2), bond(1, 2, 2)]),
            LewisMolecule(formula: "HCN", namePT: "cianeto de hidrogénio", nameEN: "hydrogen cyanide",
                          atoms: [atom("H", -1.1, 0, 0), atom("C", 0, 0, 0), atom("N", 1.15, 0, 1, 3)], bonds: [bond(0, 1), bond(1, 2, 3)]),
            LewisMolecule(formula: "CH₂O", namePT: "metanal", nameEN: "formaldehyde",
                          atoms: [atom("C", 0, 0, 0), atom("O", 0, 1.15, 2, 3), atom("H", -0.95, -0.6, 0), atom("H", 0.95, -0.6, 0)],
                          bonds: [bond(0, 1, 2), bond(0, 2), bond(0, 3)]),
            LewisMolecule(formula: "C₂H₄", namePT: "eteno", nameEN: "ethene",
                          atoms: [atom("C", -0.7, 0, 0, 1), atom("C", 0.7, 0, 0, 0), atom("H", -1.35, 0.9, 0), atom("H", -1.35, -0.9, 0),
                                  atom("H", 1.35, 0.9, 0), atom("H", 1.35, -0.9, 0)],
                          bonds: [bond(0, 1, 2), bond(0, 2), bond(0, 3), bond(1, 4), bond(1, 5)]),
            LewisMolecule(formula: "C₂H₂", namePT: "etino", nameEN: "ethyne",
                          atoms: [atom("H", -1.9, 0, 0), atom("C", -0.65, 0, 0, 1), atom("C", 0.65, 0, 0, 1), atom("H", 1.9, 0, 0)],
                          bonds: [bond(0, 1), bond(1, 2, 3), bond(2, 3)]),
            LewisMolecule(formula: "BF₃", namePT: "trifluoreto de boro", nameEN: "boron trifluoride",
                          atoms: [atom("B", 0, 0, 0), atom("F", 0, 1.15, 3), atom("F", -1.0, -0.6, 3), atom("F", 1.0, -0.6, 3)],
                          bonds: [bond(0, 1), bond(0, 2), bond(0, 3)]),
        ]
    }()

    /// A formula as the model may write it ("H2O", "h2o", "H₂O") to the key used in the table.
    static func lewisMolecule(named text: String) -> LewisMolecule? {
        let subscripts: [Character: Character] = ["₀": "0", "₁": "1", "₂": "2", "₃": "3", "₄": "4", "₅": "5", "₆": "6", "₇": "7", "₈": "8", "₉": "9"]
        func key(_ value: String) -> String {
            String(value.replacingOccurrences(of: " ", with: "").map { subscripts[$0] ?? $0 }).lowercased()
        }
        let wanted = key(text)
        return lewisMolecules.first { key($0.formula) == wanted }
    }

    /// The directions (degrees) of the lone pairs of one atom: spread evenly over the widest gap between its bonds.
    static func lonePairAngles(of index: Int, pairs: Int, in molecule: LewisMolecule) -> [Double] {
        guard pairs > 0 else { return [] }
        let here = molecule.atoms[index]
        var bonded: [Double] = []
        for bond in molecule.bonds where bond.a == index || bond.b == index {
            let other = molecule.atoms[bond.a == index ? bond.b : bond.a]
            bonded.append(atan2(other.y - here.y, other.x - here.x) * 180 / Double.pi)
        }
        let sorted = bonded.sorted()
        guard !sorted.isEmpty else { return (0..<pairs).map { 360 * Double($0) / Double(pairs) } }
        // The widest arc between neighbouring bonds, going round.
        var best = (start: sorted[0], gap: 0.0)
        for (offset, angle) in sorted.enumerated() {
            let next = offset + 1 < sorted.count ? sorted[offset + 1] : sorted[0] + 360
            if next - angle > best.gap { best = (angle, next - angle) }
        }
        let spacing = best.gap / Double(pairs + 1)
        return (1...pairs).map { best.start + spacing * Double($0) }
    }

    /// The angles of the pairs kept in the final structure: the skeleton's positions nearest to where the final pairs would go.
    static func finalPairIndices(of index: Int, in molecule: LewisMolecule) -> [Int] {
        let atom = molecule.atoms[index]
        let skeleton = lonePairAngles(of: index, pairs: atom.skeletonPairs, in: molecule)
        guard atom.finalPairs < atom.skeletonPairs else { return Array(skeleton.indices) }
        let wanted = lonePairAngles(of: index, pairs: atom.finalPairs, in: molecule)
        var taken: Set<Int> = []
        for angle in wanted {
            let nearest = skeleton.indices.filter { !taken.contains($0) }.min { first, second in
                func gap(_ other: Double) -> Double { let d = abs(angle - other).truncatingRemainder(dividingBy: 360); return min(d, 360 - d) }
                return gap(skeleton[first]) < gap(skeleton[second])
            }
            if let nearest { taken.insert(nearest) }
        }
        return taken.sorted()
    }

    func compileLewisStructure(title: String, language: String) -> Illustration? {
        guard let name = textParam("molecule") ?? textParam("formula"), let molecule = Self.lewisMolecule(named: name) else { return nil }
        var canvas = FigureCanvas(language: language)
        let steps = 4
        let total = molecule.valenceElectrons
        let bondCount = molecule.bonds.count
        let skeletonPairs = molecule.atoms.reduce(0) { $0 + $1.skeletonPairs }
        let multiple = molecule.bonds.contains { $0.order > 1 }

        // Words first: one line that changes with each step, and the name of the molecule.
        var symbols: [String] = []
        for atom in molecule.atoms where !symbols.contains(atom.symbol) { symbols.append(atom.symbol) }
        let composition = symbols.map { symbol -> String in
            let count = molecule.atoms.filter { $0.symbol == symbol }.count
            let value = Self.valenceElectrons[symbol] ?? 0
            return count == 1 ? "\(value)" : "\(count)×\(value)"
        }.joined(separator: " + ")
        let bondWord = bondCount == 1 ? canvas.say("ligação simples", "single bond") : canvas.say("ligações simples", "single bonds")
        let pairWord = skeletonPairs == 1 ? canvas.say("par isolado", "lone pair") : canvas.say("pares isolados", "lone pairs")
        let notes: [String] = [
            canvas.say("Eletrões de valência: \(composition) = \(total) e⁻", "Valence electrons: \(composition) = \(total) e⁻"),
            canvas.say("Esqueleto: \(bondCount) \(bondWord) (\(2 * bondCount) e⁻), restam \(total - 2 * bondCount) e⁻",
                       "Skeleton: \(bondCount) \(bondWord) (\(2 * bondCount) e⁻), \(total - 2 * bondCount) e⁻ left"),
            canvas.say("\(skeletonPairs) \(pairWord) (\(2 * skeletonPairs) e⁻): restam \(total - 2 * bondCount - 2 * skeletonPairs) e⁻",
                       "\(skeletonPairs) \(pairWord) (\(2 * skeletonPairs) e⁻): \(total - 2 * bondCount - 2 * skeletonPairs) e⁻ left"),
            multiple
                ? canvas.say("Faltam eletrões: partilham-se mais pares (ligações múltiplas)", "Electrons are short: more pairs are shared (multiple bonds)")
                : (molecule.formula == "BF₃"
                    ? canvas.say("O boro fica com 6 e⁻: exceção à regra do octeto", "Boron keeps 6 e⁻: an exception to the octet rule")
                    : canvas.say("Todos os átomos têm octeto (o H, dueto): estrutura completa", "Every atom has an octet (H a duet): the structure is complete")),
        ]
        for (index, text) in notes.enumerated() {
            let visible = index == steps - 1 ? Anim.after(Teach.start(index)) : Anim.window(Teach.start(index), Teach.start(index + 1))
            canvas.caption(text, row: 0, color: index == 3 ? "accent" : "white", visible: visible, claim: index == 0)
        }
        canvas.caption("\(molecule.formula): " + canvas.say(molecule.namePT, molecule.nameEN), row: 1, color: "white", visible: Anim.after(Teach.start(0)))

        // Layout: the sketch scaled to the room, but never larger than a bond of 1.7.
        let xs = molecule.atoms.map(\.x), ys = molecule.atoms.map(\.y)
        let spanX = max((xs.max() ?? 0) - (xs.min() ?? 0), 0.4), spanY = max((ys.max() ?? 0) - (ys.min() ?? 0), 0.4)
        let scale = min(1.7, (6.0 - 1.4) / spanX, (3.2 - 1.2) / max(spanY, 0.4))
        let centre = Point2D(x: 5.0, y: 3.1)
        let midX = ((xs.max() ?? 0) + (xs.min() ?? 0)) / 2, midY = ((ys.max() ?? 0) + (ys.min() ?? 0)) / 2
        func place(_ atom: LewisAtom) -> Point2D { Point2D(x: centre.x + scale * (atom.x - midX), y: centre.y + scale * (atom.y - midY)) }
        let spots = molecule.atoms.map(place)

        // Step 1: the atoms.
        let atoms = Anim.after(Teach.start(0))
        for (index, atom) in molecule.atoms.enumerated() {
            canvas.label(atom.symbol, spots[index].x, spots[index].y, anchor: "center", color: "white", visible: atoms)
        }
        // Step 2: single bonds.
        let bonds = Anim.after(Teach.start(1))
        let reach = 0.3
        func bondLine(_ bond: LewisBond, offset: Double, visible: String, color: String) {
            let p = spots[bond.a], q = spots[bond.b]
            let length = hypot(q.x - p.x, q.y - p.y)
            let ux = (q.x - p.x) / length, uy = (q.y - p.y) / length
            let nx = -uy * offset, ny = ux * offset
            canvas.line(p.x + ux * reach + nx, p.y + uy * reach + ny, q.x - ux * reach + nx, q.y - uy * reach + ny, color: color, visible: visible)
        }
        for bond in molecule.bonds {
            // A bond that will be multiple is drawn single first, and replaced when its order is completed.
            bondLine(bond, offset: 0, visible: bond.order > 1 ? Anim.window(Teach.start(1), Teach.start(3)) : bonds, color: "white")
        }
        // Step 3: the lone pairs of the skeleton, two dots each; step 4: the pairs that become bonds leave, the bonds are completed.
        let pairs = Anim.after(Teach.start(2))
        let converting = Anim.window(Teach.start(2), Teach.start(3))
        for (index, atom) in molecule.atoms.enumerated() where atom.skeletonPairs > 0 {
            let angles = Self.lonePairAngles(of: index, pairs: atom.skeletonPairs, in: molecule)
            let kept = Set(Self.finalPairIndices(of: index, in: molecule))
            for (slot, degrees) in angles.enumerated() {
                let radians = degrees * Double.pi / 180
                let visible = kept.contains(slot) ? pairs : converting
                let cx = spots[index].x + 0.45 * cos(radians), cy = spots[index].y + 0.45 * sin(radians)
                let sx = -sin(radians) * 0.09, sy = cos(radians) * 0.09
                canvas.dot(cx + sx, cy + sy, color: "second", visible: visible)
                canvas.dot(cx - sx, cy - sy, color: "second", visible: visible)
            }
        }
        let completed = Anim.after(Teach.start(3))
        for bond in molecule.bonds where bond.order > 1 {
            // The single line becomes the middle one of an odd number, or one of two beside it.
            let offsets: [Double] = bond.order == 2 ? [-0.09, 0.09] : [-0.14, 0, 0.14]
            for offset in offsets { bondLine(bond, offset: offset, visible: completed, color: "accent") }
        }
        // The octet of every atom (a duet for hydrogen), drawn once the structure is complete.
        for (index, atom) in molecule.atoms.enumerated() {
            let exception = molecule.formula == "BF₃" && atom.symbol == "B"
            canvas.ring(spots[index].x, spots[index].y, radius: atom.symbol == "H" ? 0.5 : 0.62, color: exception ? "second" : "accent",
                        dashed: true, visible: Anim.after(Teach.start(3) + 0.5))
        }
        canvas.recordSteps(Teach.boundaries(steps: steps))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps) + 1.0))
    }
}

// MARK: - Reaction energy profile

extension PremadeFigure {
    /// The energy of a reaction along its coordinate x in [0, 1]: reactants at 0, products at ΔH, a smooth peak at `peak`.
    struct ReactionProfile: Equatable {
        var deltaH: Double
        var activation: Double
        /// How tall the Gaussian bump over the step is, so that the highest point is exactly the activation energy.
        let bumpHeight: Double

        init(deltaH: Double, activation: Double) {
            self.deltaH = deltaH
            self.activation = activation
            var low = 0.0, high = 10 * max(activation, 1)
            for _ in 0..<60 {
                let middle = (low + high) / 2
                if Self.highest(deltaH: deltaH, bump: middle) < activation { low = middle } else { high = middle }
            }
            bumpHeight = (low + high) / 2
        }

        static func step(_ x: Double) -> Double {
            let u = min(max((x - 0.2) / 0.6, 0), 1)
            return u * u * (3 - 2 * u)
        }

        static func energy(deltaH: Double, bump: Double, at x: Double) -> Double {
            deltaH * step(x) + bump * exp(-pow((x - 0.5) / 0.14, 2))
        }

        /// The top of the curve: the best of a fine sampling, then refined round it.
        static func highest(deltaH: Double, bump: Double) -> Double {
            let samples = (0...400).map { energy(deltaH: deltaH, bump: bump, at: Double($0) / 400) }
            guard let best = samples.indices.max(by: { samples[$0] < samples[$1] }) else { return 0 }
            var low = Double(max(best - 1, 0)) / 400, high = Double(min(best + 1, 400)) / 400
            for _ in 0..<40 {
                let first = low + (high - low) / 3, second = high - (high - low) / 3
                if energy(deltaH: deltaH, bump: bump, at: first) < energy(deltaH: deltaH, bump: bump, at: second) { low = first } else { high = second }
            }
            return energy(deltaH: deltaH, bump: bump, at: (low + high) / 2)
        }

        func energy(at x: Double) -> Double { Self.energy(deltaH: deltaH, bump: bumpHeight, at: x) }
        /// The activation energy of the reverse reaction: from the products up to the peak.
        var reverseActivation: Double { activation - deltaH }
        var exothermic: Bool { deltaH < 0 }
    }

    /// The curve as an expression in x (for the renderer), with the step written out with `abs` as `Anim.clamp01` does.
    static func profileExpression(deltaH: Double, bump: Double) -> String {
        let u = Anim.clamp01("((x-0.2)/0.6)")
        return "\(Anim.lit(deltaH))*(\(u)*\(u)*(3-2*\(u))) + \(Anim.n(bump))*exp(-((x-0.5)/0.14)^2)"
    }

    func compileReactionProfile(title: String, language: String) -> Illustration? {
        guard let activation = numberParam("Ea"), let deltaH = numberParam("deltaH") ?? numberParam("dH") else { return nil }
        let catalysed = numberParam("catalystEa")
        guard (0...1000).contains(activation), abs(deltaH) <= 1000, activation > 0,
              // The peak must stand above both levels, or there is no barrier in one direction.
              activation - max(deltaH, 0) >= 10, activation - deltaH >= 10 else { return nil }
        if let catalysed { guard catalysed < activation, catalysed - max(deltaH, 0) >= 5, catalysed - deltaH >= 5 else { return nil } }
        let profile = ReactionProfile(deltaH: deltaH, activation: activation)
        let lowCurve = catalysed.map { ReactionProfile(deltaH: deltaH, activation: $0) }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }
        let steps = catalysed == nil ? 4 : 5

        // Words first: the definitions, then the line that goes with each step.
        canvas.caption("Ea = " + canvas.say("energia de ativação", "activation energy") + "  ·  ΔH = Hₚ − Hᵣ",
                       row: 0, color: "white", visible: Anim.after(Teach.start(0)))
        let reverse = profile.reverseActivation
        let barrier = canvas.say("Ea (direta) = \(n(activation)) kJ/mol  ·  Ea (inversa) = Ea − ΔH = \(n(reverse)) kJ/mol",
                                 "Ea (forward) = \(n(activation)) kJ/mol  ·  Ea (reverse) = Ea − ΔH = \(n(reverse)) kJ/mol")
        let nature = profile.exothermic
            ? canvas.say("ΔH = \(n(deltaH)) kJ/mol < 0: exotérmica, os produtos têm menos energia", "ΔH = \(n(deltaH)) kJ/mol < 0: exothermic, the products have less energy")
            : (deltaH > 0 ? canvas.say("ΔH = \(n(deltaH)) kJ/mol > 0: endotérmica, os produtos têm mais energia", "ΔH = \(n(deltaH)) kJ/mol > 0: endothermic, the products have more energy")
                          : canvas.say("ΔH = 0: os produtos têm a mesma energia", "ΔH = 0: the products have the same energy"))
        // Steps: 0 the curve, 1 the two levels, 2 the activation energy, 3 ΔH, 4 the catalyst.
        let intro = canvas.say("Energia ao longo da reação", "Energy along the reaction")
        canvas.caption(intro, row: 1, color: "white", visible: Anim.window(Teach.start(0), Teach.start(2)))
        canvas.caption(barrier, row: 1, color: "white", visible: Anim.window(Teach.start(2), Teach.start(3)), claim: false)
        canvas.caption(nature, row: 1, color: "accent", visible: catalysed == nil ? Anim.after(Teach.start(3)) : Anim.window(Teach.start(3), Teach.start(4)),
                       claim: false)
        if let catalysed {
            canvas.caption(canvas.say("Com catalisador: Ea baixa para \(n(catalysed)) kJ/mol, ΔH não muda", "With a catalyst: Ea drops to \(n(catalysed)) kJ/mol, ΔH is unchanged"),
                           row: 1, color: "accent", visible: Anim.after(Teach.start(4)), claim: false)
        }

        // The picture: energy up, reaction coordinate to the right, the reactants' level at height 0.
        let top = max(activation, 0) * 1.12, bottom = min(deltaH, 0) - 0.18 * (top - min(deltaH, 0))
        let frame = PremadeFrame(xLow: 0, xHigh: 1, yLow: bottom, yHigh: top, left: 1.6, right: 8.6, bottom: 1.5, top: 4.9)
        canvas.arrow(frame.left, frame.bottom, frame.right + 0.5, frame.bottom, color: "muted")
        canvas.arrow(frame.left, frame.bottom, frame.left, frame.top + 0.3, color: "muted")
        canvas.label(canvas.say("coordenada de reação", "reaction coordinate"), frame.right + 0.4, frame.bottom - 0.3, anchor: "trailing", color: "muted")
        canvas.label(canvas.say("energia (kJ/mol)", "energy (kJ/mol)"), frame.left + 0.15, frame.top + 0.25, anchor: "leading", color: "muted")
        let curve = PlottedFunction(Self.profileExpression(deltaH: deltaH, bump: profile.bumpHeight))
        if let curve { canvas.plot(curve, in: frame, from: 0, to: 1, color: "white", start: Teach.start(0), end: Teach.start(0) + 1.0) }
        // The two levels.
        let levels = Anim.after(Teach.start(1))
        canvas.line(frame.left, frame.y(0), frame.x(0.5), frame.y(0), color: "muted", dashed: true, visible: levels)
        canvas.line(frame.x(0.5), frame.y(deltaH), frame.right, frame.y(deltaH), color: "muted", dashed: true, visible: levels)
        canvas.label(canvas.say("reagentes", "reactants"), frame.x(0.1), frame.y(0) + 0.28, anchor: "center", color: "white", visible: levels)
        canvas.label(canvas.say("produtos", "products"), frame.x(0.9), frame.y(deltaH) + (deltaH >= 0 ? 0.28 : -0.28), anchor: "center", color: "white", visible: levels)
        // The activation energy, from the reactants' level to the top of the peak, comes with the levels.
        let eaX = frame.x(0.3)
        canvas.line(eaX, frame.y(activation), frame.x(0.5), frame.y(activation), color: "muted", dashed: true, visible: Anim.after(Teach.start(2)))
        canvas.growingArrow(Point2D(x: eaX, y: frame.y(0)), Point2D(x: eaX, y: frame.y(activation)), start: Teach.start(2), color: "accent")
        canvas.label("Ea = \(n(activation)) kJ/mol", eaX - 0.12, frame.y(activation / 2), anchor: "trailing", color: "accent", visible: Anim.after(Teach.start(2) + 0.8))
        // The enthalpy change, from the reactants level to the products level.
        let dhX = frame.x(0.78)
        if abs(deltaH) > 1e-9 {
            canvas.growingArrow(Point2D(x: dhX, y: frame.y(0)), Point2D(x: dhX, y: frame.y(deltaH)), start: Teach.start(3), color: "second")
            canvas.label("ΔH = \(n(deltaH)) kJ/mol", dhX + 0.12, frame.y(deltaH / 2), anchor: "leading", color: "second", visible: Anim.after(Teach.start(3) + 0.8))
        } else {
            canvas.label("ΔH = 0", dhX + 0.12, frame.y(0) + 0.28, anchor: "leading", color: "second", visible: Anim.after(Teach.start(3)))
        }
        // A catalyst opens a lower peak between the same two levels.
        if let lowCurve, let catalysed, let lowFunction = PlottedFunction(Self.profileExpression(deltaH: deltaH, bump: lowCurve.bumpHeight)) {
            canvas.plot(lowFunction, in: frame, from: 0, to: 1, color: "accent", dashed: true, start: Teach.start(4), end: Teach.start(4) + 1.0)
            let lowX = frame.x(0.62)
            canvas.line(frame.x(0.5), frame.y(catalysed), lowX, frame.y(catalysed), color: "accent", dashed: true, visible: Anim.after(Teach.start(4)))
            canvas.growingArrow(Point2D(x: lowX, y: frame.y(0)), Point2D(x: lowX, y: frame.y(catalysed)), start: Teach.start(4), color: "accent")
            canvas.label("Ea = \(n(catalysed))", lowX + 0.12, frame.y(catalysed / 2), anchor: "leading", color: "accent", visible: Anim.after(Teach.start(4) + 0.8))
        }
        canvas.recordSteps(Teach.boundaries(steps: steps, grow: 1.1))
        var parameters: [Illustration.Parameter] = []
        let highestEnthalpy = max(50, deltaH)
        if let catalysed {
            parameters.append(Self.slider("catalystEa", label: "Ea (cat.)", value: catalysed, min: max(0, deltaH) + 10, max: activation - 10))
        } else if activation >= highestEnthalpy + 20 {
            // Ea ≥ 70 and ΔH ≤ 50 hold together at every setting of the sliders.
            parameters.append(Self.slider("Ea", label: "Ea (kJ/mol)", value: activation, min: highestEnthalpy + 20, max: max(200, activation)))
            parameters.append(Self.slider("deltaH", label: "ΔH (kJ/mol)", value: deltaH, min: min(-100, deltaH), max: highestEnthalpy))
        }
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps, grow: 1.1) + 0.8), parameters: parameters)
    }
}
