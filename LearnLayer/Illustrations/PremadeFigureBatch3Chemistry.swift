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
                          atoms: [atom("C", 0, 0, 0), atom("Cl", -0.8, 0.8, 3), atom("Cl", 0.8, 0.8, 3), atom("Cl", -0.8, -0.8, 3), atom("Cl", 0.8, -0.8, 3)],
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

    /// The octet circle round an atom (a duet for hydrogen), in world units; the lone pairs sit well inside it.
    static func lewisRingRadius(of symbol: String) -> Double { symbol == "H" ? 0.5 : 0.8 }
    /// How far from its atom the two dots of a lone pair sit: clear of the symbol and of the circle.
    static let lewisPairDistance = 0.5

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

        // Layout: the sketch scaled to the room (a bond never longer than 2), so that every atom's octet circle stays inside
        // the picture, clear of the captions, and no two circles overlap.
        let xs = molecule.atoms.map(\.x), ys = molecule.atoms.map(\.y)
        let midX = ((xs.max() ?? 0) + (xs.min() ?? 0)) / 2, midY = ((ys.max() ?? 0) + (ys.min() ?? 0)) / 2
        var scale = 2.0
        for atom in molecule.atoms {
            let radius = Self.lewisRingRadius(of: atom.symbol)
            if abs(atom.x - midX) > 1e-9 { scale = min(scale, (4.6 - radius) / abs(atom.x - midX)) }
            if abs(atom.y - midY) > 1e-9 { scale = min(scale, (2.1 - radius) / abs(atom.y - midY)) }
        }
        let centre = Point2D(x: 5.0, y: 3.0)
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
                let cx = spots[index].x + Self.lewisPairDistance * cos(radians), cy = spots[index].y + Self.lewisPairDistance * sin(radians)
                let sx = -sin(radians) * 0.1, sy = cos(radians) * 0.1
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
            canvas.ring(spots[index].x, spots[index].y, radius: Self.lewisRingRadius(of: atom.symbol), color: exception ? "second" : "accent",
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
        let frame = PremadeFrame(xLow: 0, xHigh: 1, yLow: bottom, yHigh: top, left: 1.6, right: 8.6, bottom: 1.5, top: 4.65)
        canvas.arrow(frame.left, frame.bottom, frame.right + 0.5, frame.bottom, color: "muted")
        canvas.arrow(frame.left, frame.bottom, frame.left, frame.top + 0.3, color: "muted")
        canvas.label(canvas.say("coordenada de reação", "reaction coordinate"), frame.right + 0.4, frame.bottom - 0.3, anchor: "trailing", color: "muted")
        canvas.label(canvas.say("energia (kJ/mol)", "energy (kJ/mol)"), frame.left + 0.15, frame.top + 0.25, anchor: "leading", color: "muted")
        let curve = PlottedFunction(Self.profileExpression(deltaH: deltaH, bump: profile.bumpHeight))
        if let curve { canvas.plot(curve, in: frame, from: 0, to: 1, color: "white", start: Teach.start(0), end: Teach.start(0) + 1.0) }
        // Everything drawn as a line, sampled, so that the labels of the barriers can keep clear of it.
        var drawn: [Point2D] = (0...200).map { Point2D(x: frame.x(Double($0) / 200), y: frame.y(profile.energy(at: Double($0) / 200))) }
        func remember(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
            let steps = max(2, Int(hypot(x2 - x1, y2 - y1) / 0.05))
            for step in 0...steps { drawn.append(Point2D(x: x1 + (x2 - x1) * Double(step) / Double(steps), y: y1 + (y2 - y1) * Double(step) / Double(steps))) }
        }
        /// The first spot whose text stays 0.1 clear of every line, and of the other labels; the first spot if none does.
        @discardableResult
        func placeLabel(_ text: String, color: String, visible: String, leading: Bool, spots: [(x: Double, y: Double)], fallback: Bool = true) -> Bool {
            let width = Double(text.count) * 0.14
            for spot in spots {
                let minX = leading ? spot.x : spot.x - width
                let near = drawn.contains { $0.x > minX - 0.1 && $0.x < minX + width + 0.1 && abs($0.y - spot.y) < 0.17 + 0.1 }
                if near { continue }
                if canvas.label(text, spot.x, spot.y, anchor: leading ? "leading" : "trailing", color: color, visible: visible) { return true }
            }
            guard fallback, let first = spots.first else { return false }
            canvas.label(text, first.x, first.y, anchor: leading ? "leading" : "trailing", color: color, visible: visible, claim: false)
            return true
        }
        // The two levels.
        let levels = Anim.after(Teach.start(1))
        canvas.line(frame.left, frame.y(0), frame.x(0.5), frame.y(0), color: "muted", dashed: true, visible: levels)
        canvas.line(frame.x(0.5), frame.y(deltaH), frame.right, frame.y(deltaH), color: "muted", dashed: true, visible: levels)
        remember(frame.left, frame.y(0), frame.x(0.5), frame.y(0))
        remember(frame.x(0.5), frame.y(deltaH), frame.right, frame.y(deltaH))
        canvas.label(canvas.say("reagentes", "reactants"), frame.x(0.1), frame.y(0) + 0.28, anchor: "center", color: "white", visible: levels)
        canvas.label(canvas.say("produtos", "products"), frame.x(0.9), frame.y(deltaH) + (deltaH >= 0 ? 0.28 : -0.28), anchor: "center", color: "white", visible: levels)
        // The activation energy, from the reactants' level to the top of the peak, comes with the levels.
        let eaX = frame.x(0.3)
        canvas.line(eaX, frame.y(activation), frame.x(0.5), frame.y(activation), color: "muted", dashed: true, visible: Anim.after(Teach.start(2)))
        canvas.growingArrow(Point2D(x: eaX, y: frame.y(0)), Point2D(x: eaX, y: frame.y(activation)), start: Teach.start(2), color: "accent")
        remember(eaX, frame.y(0), eaX, frame.y(activation))
        remember(eaX, frame.y(activation), frame.x(0.5), frame.y(activation))
        // The enthalpy change, from the reactants level to the products level.
        let dhX = frame.x(0.78)
        if abs(deltaH) > 1e-9 {
            canvas.growingArrow(Point2D(x: dhX, y: frame.y(0)), Point2D(x: dhX, y: frame.y(deltaH)), start: Teach.start(3), color: "second")
            remember(dhX, frame.y(0), dhX, frame.y(deltaH))
            canvas.label("ΔH = \(n(deltaH)) kJ/mol", dhX + 0.12, frame.y(deltaH / 2), anchor: "leading", color: "second", visible: Anim.after(Teach.start(3) + 0.8))
        } else {
            canvas.label("ΔH = 0", dhX + 0.12, frame.y(0) + 0.28, anchor: "leading", color: "second", visible: Anim.after(Teach.start(3)))
        }
        // Ea: above the dashed line of the peak, to the right of the arrow's tip, else beside the arrow.
        let eaText = "Ea = \(n(activation)) kJ/mol"
        placeLabel(eaText, color: "accent", visible: Anim.after(Teach.start(2) + 0.8), leading: true,
                   spots: [(eaX + 0.3, frame.y(activation) + 0.33), (eaX + 0.3, frame.y(activation) + 0.5), (eaX + 0.3, frame.y(activation) - 0.5)])
        // A catalyst opens a lower peak between the same two levels.
        if let lowCurve, let catalysed, let lowFunction = PlottedFunction(Self.profileExpression(deltaH: deltaH, bump: lowCurve.bumpHeight)) {
            canvas.plot(lowFunction, in: frame, from: 0, to: 1, color: "accent", dashed: true, start: Teach.start(4), end: Teach.start(4) + 1.0)
            // The arrow stands where the uncatalysed curve does not cross it, and clear of the other two arrows.
            let lowArrowTop = frame.y(catalysed), lowArrowBase = frame.y(0)
            let plainCurve = Array(drawn.prefix(201))
            var lowX = frame.x(0.62)
            var nearest = Double.infinity
            for percent in 36...96 {
                let x = frame.x(Double(percent) / 100)
                if abs(x - eaX) < 0.5 || (abs(deltaH) > 1e-9 && abs(x - dhX) < 0.5) { continue }
                let crossed = plainCurve.contains { point in
                    abs(point.x - x) < 0.12 && point.y > lowArrowBase - 0.12 && point.y < lowArrowTop + 0.12
                }
                let distance = abs(x - frame.x(0.62))
                if !crossed && distance < nearest { lowX = x; nearest = distance }
            }
            canvas.line(frame.x(0.5), frame.y(catalysed), lowX, frame.y(catalysed), color: "accent", dashed: true, visible: Anim.after(Teach.start(4)))
            canvas.growingArrow(Point2D(x: lowX, y: frame.y(0)), Point2D(x: lowX, y: frame.y(catalysed)), start: Teach.start(4), color: "accent")
            for step in 0...200 { drawn.append(Point2D(x: frame.x(Double(step) / 200), y: frame.y(lowCurve.energy(at: Double(step) / 200)))) }
            remember(frame.x(0.5), frame.y(catalysed), lowX, frame.y(catalysed))
            remember(lowX, frame.y(0), lowX, frame.y(catalysed))
            // To the right of the arrow, as high as there is room, clear of both curves.
            let heights = [0.8, 0.65, 0.5, 0.35, 0.2, 0.9, 1.1]
            let catalystText = "Ea = \(n(catalysed))", catalystVisible = Anim.after(Teach.start(4) + 0.8)
            // Beside the arrow, else a little above its top.
            let levels = heights.map { frame.y(catalysed * $0) } + [lowArrowTop + 0.4, lowArrowTop + 0.8, lowArrowTop + 1.2]
            let rightSpots = levels.map { (x: lowX + 0.25, y: $0) }
            let leftSpots = levels.map { (x: lowX - 0.25, y: $0) }
            if !placeLabel(catalystText, color: "accent", visible: catalystVisible, leading: true, spots: rightSpots, fallback: false),
               !placeLabel(catalystText, color: "accent", visible: catalystVisible, leading: false, spots: leftSpots, fallback: false) {
                placeLabel(catalystText, color: "accent", visible: catalystVisible, leading: true, spots: rightSpots)
            }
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

// MARK: - Titration curve

extension PremadeFigure {
    /// A monoprotic acid (strong, or weak with a pKa) titrated with a strong base.
    struct Titration: Equatable {
        /// Nil for a strong acid.
        var pKa: Double?
        /// Acid concentration in mol/L and volume in mL; base concentration in mol/L.
        var acidConcentration: Double
        var acidVolume: Double
        var baseConcentration: Double

        static let kw = 1e-14

        /// Volume of base at the equivalence point, in mL.
        var equivalenceVolume: Double { acidConcentration * acidVolume / baseConcentration }

        /// The pH after `base` mL of base, from the charge balance [H⁺] + [Na⁺] = [OH⁻] + [A⁻], solved exactly.
        func pH(addingBase base: Double) -> Double {
            let total = (acidVolume + base) / 1000
            let acid = acidConcentration * acidVolume / 1000 / total
            let sodium = baseConcentration * base / 1000 / total
            let ka = pKa.map { pow(10, -$0) }
            // f(pH) falls as pH rises; the root is the pH of the solution.
            func balance(_ pH: Double) -> Double {
                let h = pow(10, -pH)
                let anion = ka.map { acid * $0 / ($0 + h) } ?? acid
                return h + sodium - Self.kw / h - anion
            }
            var low = -2.0, high = 16.0
            for _ in 0..<100 {
                let middle = (low + high) / 2
                if balance(middle) > 0 { low = middle } else { high = middle }
            }
            return (low + high) / 2
        }
    }

    func titration() -> Titration? {
        let kind = textParam("acid") ?? "strong"
        let concentration = numberParam("Ca") ?? 0.1, volume = numberParam("Va") ?? 25
        let base = numberParam("Cb") ?? numberParam("Ca") ?? 0.1
        guard kind == "strong" || kind == "weak" else { return nil }
        guard (1e-3...5).contains(concentration), (1...1000).contains(volume), (1e-3...5).contains(base) else { return nil }
        var pKa: Double?
        if kind == "weak" {
            let value = numberParam("pKa") ?? 4.76
            // A weak acid with a pKa this low or this high is not one a titration curve can show.
            guard (2...12).contains(value) else { return nil }
            pKa = value
        }
        return Titration(pKa: pKa, acidConcentration: concentration, acidVolume: volume, baseConcentration: base)
    }

    func compileTitrationCurve(title: String, language: String) -> Illustration? {
        guard let titration = titration() else { return nil }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double, _ digits: Int = 3) -> String { canvas.number(value, digits: digits) }
        let weak = titration.pKa != nil
        let steps = weak ? 4 : 3
        let equivalence = titration.equivalenceVolume
        let initial = titration.pH(addingBase: 0)
        let atEquivalence = titration.pH(addingBase: equivalence)
        let halfway = titration.pH(addingBase: equivalence / 2)

        // Words first.
        let heading = weak
            ? canvas.say("Ácido fraco (pKa = \(n(titration.pKa ?? 0)), \(n(titration.acidConcentration)) mol/L, \(n(titration.acidVolume)) mL) + base forte \(n(titration.baseConcentration)) mol/L",
                         "Weak acid (pKa = \(n(titration.pKa ?? 0)), \(n(titration.acidConcentration)) mol/L, \(n(titration.acidVolume)) mL) + strong base \(n(titration.baseConcentration)) mol/L")
            : canvas.say("Ácido forte (\(n(titration.acidConcentration)) mol/L, \(n(titration.acidVolume)) mL) + base forte \(n(titration.baseConcentration)) mol/L",
                         "Strong acid (\(n(titration.acidConcentration)) mol/L, \(n(titration.acidVolume)) mL) + strong base \(n(titration.baseConcentration)) mol/L")
        canvas.caption(heading, row: 0, color: "white", visible: Anim.after(Teach.start(0)))
        let equivalenceLine = "Ve = Ca·Va/Cb = \(n(equivalence)) mL  ·  pH = \(n(atEquivalence, 3))"
        if weak {
            canvas.caption(canvas.say("Meia-equivalência: [HA] = [A⁻], logo pH = pKa = \(n(halfway, 3))", "Half-equivalence: [HA] = [A⁻], so pH = pKa = \(n(halfway, 3))"),
                           row: 1, color: "second", visible: Anim.after(Teach.start(3)))
            canvas.caption(equivalenceLine + canvas.say("  (> 7: base fraca A⁻)", "  (> 7: the weak base A⁻)"),
                           row: 1, color: "accent", visible: Anim.window(Teach.start(2), Teach.start(3)), claim: false)
        } else {
            canvas.caption(equivalenceLine + canvas.say("  (= 7: sal neutro)", "  (= 7: a neutral salt)"), row: 1, color: "accent", visible: Anim.after(Teach.start(2)))
        }

        // The graph: volume of base along x up to twice the equivalence volume, pH from 0 to 14.
        let frame = PremadeFrame(xLow: 0, xHigh: 2 * equivalence, yLow: 0, yHigh: 14, left: 1.7, right: 9.0, bottom: 1.5, top: 4.85)
        canvas.axes(frame, xName: "V (mL)", yName: "pH")
        canvas.line(frame.left, frame.y(7), frame.right, frame.y(7), color: "muted", dashed: true)
        // Step 1: where the titration starts.
        let start = Anim.after(Teach.start(0))
        canvas.dot(frame.x(0), frame.y(initial), color: "white", visible: start)
        // Step 2: the curve, from many small steps of the exact pH, laid out by length along it.
        let raw = (0...400).map { Point2D(x: frame.x(2 * equivalence * Double($0) / 400), y: frame.y(titration.pH(addingBase: 2 * equivalence * Double($0) / 400))) }
        let curve = PlaneGeometry.resample(raw, spacing: 0.08)
        let speed = 6.0
        canvas.growingPolyline(curve, start: Teach.start(1), speed: speed, color: "white")
        let curveEnd = Teach.start(1) + Self.length(of: curve) / speed
        // The label of the start is placed once the curve is on the board, so that it keeps off it.
        canvas.labelBeside("pH₀ = \(n(initial, 3))", frame.x(0), frame.y(initial), color: "white", visible: start)
        // Step 3: the equivalence point, where the pH climbs fastest.
        let marked = Anim.after(max(Teach.start(2), curveEnd + 0.1))
        canvas.line(frame.x(equivalence), frame.axisY, frame.x(equivalence), frame.y(atEquivalence), color: "accent", dashed: true, visible: marked)
        canvas.dot(frame.x(equivalence), frame.y(atEquivalence), color: "accent", visible: marked)
        canvas.labelBeside("pH = \(n(atEquivalence, 3))", frame.x(equivalence), frame.y(atEquivalence), color: "accent", visible: marked)
        // Step 4 (weak acids): half-way to equivalence, where pH = pKa.
        if weak {
            let half = Anim.after(max(Teach.start(3), curveEnd + 0.1))
            canvas.line(frame.x(equivalence / 2), frame.axisY, frame.x(equivalence / 2), frame.y(halfway), color: "second", dashed: true, visible: half)
            canvas.line(frame.left, frame.y(halfway), frame.x(equivalence / 2), frame.y(halfway), color: "second", dashed: true, visible: half)
            canvas.dot(frame.x(equivalence / 2), frame.y(halfway), color: "second", visible: half)
            canvas.labelBeside("pH = pKa", frame.x(equivalence / 2), frame.y(halfway), color: "second", visible: half)
        }
        // The steps end when the pen has finished the curve and the points are on it.
        var boundaries: [Double] = [0, Teach.start(0) + 0.1, curveEnd + 0.05, max(Teach.start(2), curveEnd + 0.1) + 0.2]
        if weak { boundaries.append(max(Teach.start(3), curveEnd + 0.1) + 0.3) }
        canvas.recordSteps(boundaries)
        var parameters = [Self.slider("Ca", label: "Ca (mol/L)", value: titration.acidConcentration, min: min(0.05, titration.acidConcentration), max: max(0.5, titration.acidConcentration))]
        if let pKa = titration.pKa { parameters.append(Self.slider("pKa", label: "pKa", value: pKa, min: min(3, pKa), max: max(9, pKa))) }
        let end = max(boundaries.last ?? 0, Teach.start(steps - 1)) + 1.0
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end), parameters: parameters)
    }
}

// MARK: - ICE table

extension PremadeFigure {
    struct Species: Equatable {
        var name: String
        var coefficient: Int
        var initial: Double
    }

    /// aA + bB ⇌ cC + dD with initial concentrations: the extent x that brings the reaction quotient to K.
    struct Equilibrium: Equatable {
        var reactants: [Species]
        var products: [Species]
        var k: Double

        /// The concentration of a species after x mol/L of reaction (negative x: the reverse way).
        func concentration(_ species: Species, isReactant: Bool, at x: Double) -> Double {
            species.initial + (isReactant ? -1.0 : 1.0) * Double(species.coefficient) * x
        }

        /// Q at extent x. Infinite when a reactant is used up; zero when a product is.
        func quotient(at x: Double) -> Double {
            var numerator = 1.0, denominator = 1.0
            for product in products { numerator *= pow(max(concentration(product, isReactant: false, at: x), 0), Double(product.coefficient)) }
            for reactant in reactants { denominator *= pow(max(concentration(reactant, isReactant: true, at: x), 0), Double(reactant.coefficient)) }
            if denominator == 0 { return numerator == 0 ? .nan : .infinity }
            return numerator / denominator
        }

        /// The allowed extents: no concentration may go negative.
        var bounds: (low: Double, high: Double) {
            let high = reactants.map { $0.initial / Double($0.coefficient) }.min() ?? 0
            let low = -(products.map { $0.initial / Double($0.coefficient) }.min() ?? 0)
            return (low, high)
        }

        /// The extent at equilibrium: Q rises with x, so one bisection finds where it equals K.
        var extent: Double? {
            let range = bounds
            guard range.high > range.low else { return nil }
            var low = range.low, high = range.high
            for _ in 0..<200 {
                let middle = (low + high) / 2
                let q = quotient(at: middle)
                if q.isNaN { return nil }
                if q < k { low = middle } else { high = middle }
            }
            return (low + high) / 2
        }
    }

    private func species(_ key: String) -> [Species]? {
        guard let entries = objectsParam(key), (1...2).contains(entries.count) else { return nil }
        var list: [Species] = []
        for entry in entries {
            let coefficient = entry["coeff"]?.number ?? 1, initial = entry["c0"]?.number ?? 0
            guard let name = entry["name"]?.string?.trimmingCharacters(in: .whitespaces), !name.isEmpty, name.count <= 6,
                  coefficient == coefficient.rounded(), (1...4).contains(coefficient), initial >= 0, initial <= 1000 else { return nil }
            list.append(Species(name: name, coefficient: Int(coefficient), initial: initial))
        }
        return list
    }

    func equilibrium() -> Equilibrium? {
        guard let reactants = species("reactants"), let products = species("products"), let k = numberParam("K"), (1e-6...1e6).contains(k) else { return nil }
        let names = (reactants + products).map(\.name)
        guard Set(names).count == names.count else { return nil }
        return Equilibrium(reactants: reactants, products: products, k: k)
    }

    private static func power(_ name: String, _ coefficient: Int) -> String {
        coefficient == 1 ? "[\(name)]" : "[\(name)]" + String(String(coefficient).map { c in
            Character(["0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴"][String(c)] ?? "^")
        })
    }

    func compileICETable(title: String, language: String) -> Illustration? {
        guard let system = equilibrium(), let x = system.extent else { return nil }
        let all = system.reactants.map { ($0, true) } + system.products.map { ($0, false) }
        let equilibria = all.map { system.concentration($0.0, isReactant: $0.1, at: x) }
        guard equilibria.allSatisfy({ $0 >= -1e-9 }) else { return nil }
        // The solution must satisfy Kc: a check on the arithmetic before it is shown.
        let quotient = system.quotient(at: x)
        guard abs(quotient - system.k) <= 1e-6 * system.k else { return nil }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }
        let steps = 5

        // Words: the reaction, then what each step is doing.
        func side(_ list: [Species]) -> String { list.map { ($0.coefficient == 1 ? "" : "\($0.coefficient)") + $0.name }.joined(separator: " + ") }
        canvas.caption("\(side(system.reactants)) ⇌ \(side(system.products))", row: 0, color: "white", visible: Anim.after(Teach.start(0)))
        let numerator = system.products.map { Self.power($0.name, $0.coefficient) }.joined()
        let denominator = system.reactants.map { Self.power($0.name, $0.coefficient) }.joined()
        let expression = "Kc = " + (system.reactants.count > 1 ? "\(numerator)/(\(denominator))" : "\(numerator)/\(denominator)")
        canvas.caption(canvas.say("Tabela I-V-E: concentrações iniciais, variação (em x) e equilíbrio", "ICE table: initial concentrations, change (in x) and equilibrium"),
                       row: 1, color: "white", visible: Anim.window(Teach.start(0), Teach.start(3)))
        canvas.caption("\(expression) = \(n(system.k))", row: 1, color: "accent", visible: Anim.window(Teach.start(3), Teach.start(4)), claim: false)
        let direction = x >= 0 ? "" : canvas.say("  (x < 0: a reação evolui no sentido inverso)", "  (x < 0: the reaction runs in reverse)")
        canvas.caption("x = \(n(x)) mol/L" + direction + "  ·  Kc = \(n(quotient))", row: 1, color: "accent", visible: Anim.after(Teach.start(4)), claim: false)

        // The table: a column for each species, a row for each stage.
        let columns = all.count
        let first = 3.6 + Double(4 - columns) * 0.75
        func columnX(_ index: Int) -> Double { first + 1.5 * Double(index) + 0.75 }
        let rows: [(name: String, y: Double)] = [
            (canvas.say("Início", "Initial"), 3.9), (canvas.say("Variação", "Change"), 3.2), (canvas.say("Equilíbrio", "Equilibrium"), 2.5),
            (canvas.say("Valores", "Values"), 1.8),
        ]
        canvas.line(0.7, 4.25, 9.3, 4.25, color: "muted")
        canvas.line(first, 4.95, first, 1.45, color: "muted")
        for (index, (species, isReactant)) in all.enumerated() {
            canvas.label("[\(species.name)]", columnX(index), 4.6, anchor: "center", color: isReactant ? "accent" : "second", visible: Anim.after(Teach.start(0)))
        }
        func writeRow(_ row: Int, step: Int, texts: [String], color: String) {
            let shown = Anim.after(Teach.start(step))
            canvas.label(rows[row].name, first - 0.2, rows[row].y, anchor: "trailing", color: "muted", visible: shown)
            for (index, text) in texts.enumerated() { canvas.label(text, columnX(index), rows[row].y, anchor: "center", color: color, visible: shown) }
        }
        func coefficientText(_ coefficient: Int) -> String { coefficient == 1 ? "x" : "\(coefficient)x" }
        writeRow(0, step: 0, texts: all.map { n($0.0.initial) }, color: "white")
        writeRow(1, step: 1, texts: all.map { ($0.1 ? "−" : "+") + coefficientText($0.0.coefficient) }, color: "second")
        writeRow(2, step: 2, texts: all.map { entry in
            let species = entry.0
            if species.initial == 0 { return entry.1 ? "−" + coefficientText(species.coefficient) : coefficientText(species.coefficient) }
            return "\(n(species.initial)) " + (entry.1 ? "−" : "+") + " " + coefficientText(species.coefficient)
        }, color: "white")
        writeRow(3, step: 4, texts: equilibria.map { n($0) }, color: "accent")
        canvas.recordSteps(Teach.boundaries(steps: steps))
        let parameters = [Self.slider("K", label: "Kc", value: system.k, min: system.k * 0.2, max: system.k * 5)]
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps) + 1.0), parameters: parameters)
    }
}

// MARK: - Periodic trends

extension PremadeFigure {
    /// Measured values of the first three periods and two groups. Radius: calculated atomic radius (Clementi), pm.
    /// Ionization: first ionization energy, kJ/mol. Electronegativity: Pauling scale (none for the noble gases).
    enum PeriodicData {
        static let radius: [String: Double] = [
            "Li": 167, "Be": 112, "B": 87, "C": 67, "N": 56, "O": 48, "F": 42, "Ne": 38,
            "Na": 190, "Mg": 145, "Al": 118, "Si": 111, "P": 98, "S": 88, "Cl": 79, "Ar": 71,
            "K": 243, "Rb": 265, "Cs": 298, "Br": 94, "I": 115,
        ]
        static let ionization: [String: Double] = [
            "Li": 520.2, "Be": 899.5, "B": 800.6, "C": 1086.5, "N": 1402.3, "O": 1313.9, "F": 1681.0, "Ne": 2080.7,
            "Na": 495.8, "Mg": 737.7, "Al": 577.5, "Si": 786.5, "P": 1011.8, "S": 999.6, "Cl": 1251.2, "Ar": 1520.6,
            "K": 418.8, "Rb": 403.0, "Cs": 375.7, "Br": 1139.9, "I": 1008.4,
        ]
        static let electronegativity: [String: Double] = [
            "Li": 0.98, "Be": 1.57, "B": 2.04, "C": 2.55, "N": 3.04, "O": 3.44, "F": 3.98,
            "Na": 0.93, "Mg": 1.31, "Al": 1.61, "Si": 1.90, "P": 2.19, "S": 2.58, "Cl": 3.16,
            "K": 0.82, "Rb": 0.82, "Cs": 0.79, "Br": 2.96, "I": 2.66,
        ]
        static let series: [String: [String]] = [
            "period2": ["Li", "Be", "B", "C", "N", "O", "F", "Ne"],
            "period3": ["Na", "Mg", "Al", "Si", "P", "S", "Cl", "Ar"],
            "group1": ["Li", "Na", "K", "Rb", "Cs"],
            "group17": ["F", "Cl", "Br", "I"],
        ]
        /// The F, Cl, Br, I of group 17 are listed with F first, so the order is down the group (increasing period).
        static let acrossPeriod: Set<String> = ["period2", "period3"]

        static func values(_ property: String) -> [String: Double]? {
            switch property {
            case "radius": return radius
            case "ionization": return ionization
            case "electronegativity": return electronegativity
            default: return nil
            }
        }
    }

    struct PeriodicTrend: Equatable {
        var symbols: [String]
        var values: [Double]
        /// The elements where the value goes against the overall trend.
        var exceptions: [Int]
        var rises: Bool
    }

    /// The elements of a series that have the property, with the overall direction and the elements against it.
    static func periodicTrend(series: String, property: String) -> PeriodicTrend? {
        guard let symbols = PeriodicData.series[series], let table = PeriodicData.values(property) else { return nil }
        let present = symbols.filter { table[$0] != nil }
        let values = present.compactMap { table[$0] }
        guard values.count >= 3, let first = values.first, let last = values.last, first != last else { return nil }
        let rises = last > first
        var exceptions: [Int] = []
        for index in 1..<values.count where (rises ? values[index] < values[index - 1] : values[index] > values[index - 1]) { exceptions.append(index) }
        return PeriodicTrend(symbols: present, values: values, exceptions: exceptions, rises: rises)
    }

    func compilePeriodicTrends(title: String, language: String) -> Illustration? {
        let series = textParam("series") ?? "period2"
        var property = textParam("property") ?? "ionization"
        if property == "ionisation" { property = "ionization" }
        guard let trend = Self.periodicTrend(series: series, property: property) else { return nil }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 4) }
        let acrossPeriod = PeriodicData.acrossPeriod.contains(series)
        let hasExceptions = !trend.exceptions.isEmpty

        // Words first.
        let propertyName: String
        let unit: String
        switch property {
        case "radius": propertyName = canvas.say("raio atómico", "atomic radius"); unit = "pm"
        case "ionization": propertyName = canvas.say("1.ª energia de ionização", "first ionization energy"); unit = "kJ/mol"
        default: propertyName = canvas.say("eletronegatividade (Pauling)", "electronegativity (Pauling)"); unit = ""
        }
        let place = acrossPeriod ? canvas.say("ao longo do período", "across the period") : canvas.say("ao longo do grupo", "down the group")
        canvas.caption("\(propertyName[propertyName.startIndex].uppercased())\(propertyName.dropFirst()) \(place)", row: 0, color: "white", visible: Anim.after(Teach.start(0)))
        let reason: String
        switch (property, acrossPeriod, trend.rises) {
        case ("radius", true, _): reason = canvas.say("diminui: a carga nuclear efetiva aumenta e atrai mais os eletrões", "decreases: the effective nuclear charge grows and pulls electrons in")
        case ("radius", false, _): reason = canvas.say("aumenta: há mais níveis de energia ocupados", "increases: more energy levels are occupied")
        case ("ionization", true, _): reason = canvas.say("aumenta: é mais difícil arrancar um eletrão de um átomo mais pequeno", "increases: an electron is harder to remove from a smaller atom")
        case ("ionization", false, _): reason = canvas.say("diminui: o eletrão exterior está mais longe do núcleo", "decreases: the outer electron is farther from the nucleus")
        case (_, true, _): reason = canvas.say("aumenta: o átomo atrai mais os eletrões da ligação", "increases: the atom pulls bonding electrons harder")
        default: reason = canvas.say("diminui: o núcleo atrai menos os eletrões da ligação", "decreases: the nucleus pulls bonding electrons less")
        }
        canvas.caption(reason, row: 1, color: "accent", visible: hasExceptions ? Anim.window(Teach.start(2), Teach.start(3)) : Anim.after(Teach.start(2)))
        if hasExceptions {
            canvas.caption(canvas.say("Quedas (círculos): sai um eletrão p (B, Al) ou de um par (O, S)", "Dips (circles): a p electron (B, Al) or one of a pair (O, S)"),
                           row: 1, color: "second", visible: Anim.after(Teach.start(3)), claim: false)
        }

        // The chart: a point per element, heights in proportion to the values from zero.
        let count = trend.symbols.count
        let top = (trend.values.max() ?? 1) * 1.15
        let frame = PremadeFrame(xLow: 0.4, xHigh: Double(count) + 0.6, yLow: 0, yHigh: top, left: 1.7, right: 9.1, bottom: 1.6, top: 4.85)
        canvas.arrow(frame.left, frame.bottom, frame.right + 0.2, frame.bottom, color: "muted")
        canvas.arrow(frame.left, frame.bottom, frame.left, frame.top + 0.25, color: "muted")
        canvas.label(unit.isEmpty ? propertyName : "\(propertyName) (\(unit))", frame.left + 0.15, frame.top + 0.1, anchor: "leading", color: "muted")
        let tickStep = TemplateBuilder.step(for: top)
        var tick = tickStep
        while tick < top - tickStep * 0.1 {
            if canvas.label(n(tick), frame.left - 0.12, frame.y(tick), anchor: "trailing", color: "muted") {
                canvas.line(frame.left - 0.06, frame.y(tick), frame.left + 0.06, frame.y(tick), color: "muted")
            }
            tick += tickStep
        }
        for (index, symbol) in trend.symbols.enumerated() {
            canvas.label(symbol, frame.x(Double(index + 1)), frame.bottom - 0.3, anchor: "center", color: "white", visible: Anim.after(Teach.start(0)))
        }
        // Step 2: the points appear one after the other, joined by a line.
        let spacing = 0.45
        let points = trend.values.enumerated().map { Point2D(x: frame.x(Double($0.offset + 1)), y: frame.y($0.element)) }
        for (index, point) in points.enumerated() {
            let when = Teach.start(1) + spacing * Double(index)
            if index > 0 { canvas.growingLine(points[index - 1], point, start: when - spacing, end: when, color: "white") }
            canvas.dot(point.x, point.y, color: "accent", visible: Anim.after(when))
            canvas.label(n(trend.values[index]), point.x, point.y + 0.32, anchor: "center", color: "white", visible: Anim.after(when))
        }
        let drawn = Teach.start(1) + spacing * Double(count - 1)
        // Step 3: the overall direction, from the first element to the last.
        if let first = points.first, let last = points.last {
            canvas.growingArrow(Point2D(x: first.x, y: frame.bottom + 0.35), Point2D(x: last.x, y: frame.bottom + 0.35), start: max(Teach.start(2), drawn + 0.2), color: "accent")
            canvas.label(canvas.say("número atómico crescente", "increasing atomic number"), (first.x + last.x) / 2, frame.bottom + 0.68, anchor: "center", color: "accent",
                         visible: Anim.after(max(Teach.start(2), drawn + 0.2) + 0.8), avoidStrokes: true)
        }
        // Step 4: the elements that go against the trend.
        for index in trend.exceptions {
            canvas.ring(points[index].x, points[index].y, radius: 0.2, color: "second", visible: Anim.after(max(Teach.start(3), drawn + 1.2)))
        }
        var boundaries: [Double] = [0, Teach.start(0) + 0.1, drawn + 0.15, max(Teach.start(2), drawn + 0.2) + 0.95]
        if hasExceptions { boundaries.append(max(Teach.start(3), drawn + 1.2) + 0.3) }
        canvas.recordSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: (boundaries.last ?? 0) + 1.0))
    }
}

// MARK: - Concentration against time

extension PremadeFigure {
    /// A reaction A → products of order 0, 1 or 2: [A] against t, with the successive half-lives.
    struct Kinetics: Equatable {
        var order: Int
        var rate: Double
        var initial: Double

        func concentration(at t: Double) -> Double {
            switch order {
            case 0: return max(initial - rate * t, 0)
            case 1: return initial * exp(-rate * t)
            default: return 1 / (1 / initial + rate * t)
            }
        }

        /// When [A] has fallen to [A]₀/2ⁿ.
        func time(whenHalvedTimes n: Int) -> Double {
            let factor = pow(2.0, Double(n))
            switch order {
            case 0: return initial * (1 - 1 / factor) / rate
            case 1: return Double(n) * log(2) / rate
            default: return (factor - 1) / (rate * initial)
            }
        }

        /// The n-th half-life: the time [A] takes to halve once more, from [A]₀/2ⁿ⁻¹ to [A]₀/2ⁿ.
        func halfLife(_ n: Int) -> Double { time(whenHalvedTimes: n) - (n > 1 ? time(whenHalvedTimes: n - 1) : 0) }

        /// The quantity that is a straight line against t: [A], ln [A] or 1/[A].
        func linearized(at t: Double) -> Double {
            switch order {
            case 0: return initial - rate * t
            case 1: return log(initial) - rate * t
            default: return 1 / initial + rate * t
            }
        }

        /// The slope of that line: −k, −k and +k.
        var slope: Double { order == 2 ? rate : -rate }

        /// The time shown: for order 0 until [A] reaches zero, otherwise until it has halved four times.
        var duration: Double { order == 0 ? initial / rate : time(whenHalvedTimes: 4) }
    }

    func kinetics() -> Kinetics? {
        guard let order = numberParam("order"), order == 0 || order == 1 || order == 2 else { return nil }
        let defaults = [0: 0.05, 1: 0.1, 2: 0.1]
        let initial = numberParam("A0") ?? 1, rate = numberParam("k") ?? defaults[Int(order)] ?? 0.1
        guard (1e-3...1e3).contains(initial), (1e-4...1e3).contains(rate) else { return nil }
        return Kinetics(order: Int(order), rate: rate, initial: initial)
    }

    /// The two graphs: [A] on the left, its straight-line form on the right.
    static func kineticsFrames(_ kinetics: Kinetics) -> (concentration: PremadeFrame, line: PremadeFrame) {
        let end = kinetics.duration
        let left = PremadeFrame(xLow: 0, xHigh: end, yLow: -0.04 * kinetics.initial, yHigh: 1.1 * kinetics.initial, left: 1.3, right: 4.6, bottom: 1.75, top: 4.6)
        let values = [kinetics.linearized(at: 0), kinetics.linearized(at: end)]
        let low = values.min() ?? 0, high = values.max() ?? 1
        let pad = max(high - low, 1e-6) * 0.12
        let right = PremadeFrame(xLow: 0, xHigh: end, yLow: low - pad, yHigh: high + pad, left: 5.9, right: 9.2, bottom: 1.75, top: 4.6)
        return (left, right)
    }

    func compileConcentrationTime(title: String, language: String) -> Illustration? {
        guard let kinetics = kinetics() else { return nil }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }
        let order = kinetics.order
        let frames = Self.kineticsFrames(kinetics)
        let end = kinetics.duration

        // Words first.
        let rateLaw = order == 0 ? "v = k" : (order == 1 ? "v = k[A]" : "v = k[A]²")
        let integrated = order == 0 ? "[A] = [A]₀ − kt" : (order == 1 ? "[A] = [A]₀·e⁻ᵏᵗ" : "1/[A] = 1/[A]₀ + kt")
        canvas.caption(canvas.say("Ordem \(order): \(rateLaw)  ·  \(integrated)", "Order \(order): \(rateLaw)  ·  \(integrated)"),
                       row: 0, color: "white", visible: Anim.after(Teach.start(0)))
        let intervals = (1...3).map { kinetics.halfLife($0) }
        let pattern: String
        switch order {
        case 0: pattern = canvas.say("cada meia-vida é metade da anterior", "each half-life is half the last")
        case 1: pattern = canvas.say("meias-vidas iguais", "equal half-lives")
        default: pattern = canvas.say("cada meia-vida é o dobro da anterior", "each half-life is twice the last")
        }
        canvas.caption(canvas.say("Meias-vidas: \(canvas.list(intervals.map { n($0) })) s (\(pattern))", "Half-lives: \(canvas.list(intervals.map { n($0) })) s (\(pattern))"),
                       row: 1, color: "second", visible: Anim.window(Teach.start(2), Teach.start(3)))
        let unit = order == 0 ? "mol·L⁻¹·s⁻¹" : (order == 1 ? "s⁻¹" : "L·mol⁻¹·s⁻¹")
        let lineName = order == 0 ? "[A]" : (order == 1 ? "ln [A]" : "1/[A]")
        let signed = order == 2 ? "+k" : "−k"
        canvas.caption(canvas.say("\(lineName) em função de t é uma reta de declive \(signed) = \(order == 2 ? "" : "−")\(n(kinetics.rate)) \(unit)",
                                  "\(lineName) against t is a straight line of slope \(signed) = \(order == 2 ? "" : "−")\(n(kinetics.rate)) \(unit)"),
                       row: 1, color: "accent", visible: Anim.after(Teach.start(3)), claim: false)

        // Step 1: the concentration curve.
        canvas.axes(frames.concentration, xName: "t (s)", yName: "[A] (mol/L)", ticks: false, titles: false)
        let curve: String
        switch order {
        case 0: curve = "\(Anim.n(kinetics.initial)) - \(Anim.n(kinetics.rate))*x"
        case 1: curve = "\(Anim.n(kinetics.initial))*exp(-\(Anim.n(kinetics.rate))*x)"
        default: curve = "1/(1/\(Anim.n(kinetics.initial)) + \(Anim.n(kinetics.rate))*x)"
        }
        if let function = PlottedFunction(curve) {
            canvas.plot(function, in: frames.concentration, from: 0, to: end, color: "white", start: Teach.start(0), end: Teach.start(0) + 1.0)
        }
        // Step 2: the concentration halves, again and again: [A]₀/2, /4, /8.
        for index in 1...3 {
            let when = Teach.start(2) + 0.4 * Double(index - 1)
            let t = kinetics.time(whenHalvedTimes: index), value = kinetics.initial / pow(2, Double(index))
            canvas.line(frames.concentration.x(t), frames.concentration.axisY, frames.concentration.x(t), frames.concentration.y(value), color: "second", dashed: true, visible: Anim.after(when))
            canvas.line(frames.concentration.left, frames.concentration.y(value), frames.concentration.x(t), frames.concentration.y(value), color: "second", dashed: true, visible: Anim.after(when))
            canvas.dot(frames.concentration.x(t), frames.concentration.y(value), color: "second", visible: Anim.after(when))
        }
        // Step 3: the straight line that tells the order.
        canvas.axes(frames.line, xName: "t (s)", yName: lineName, ticks: false, titles: false)
        if let straight = PlottedFunction(order == 0 ? curve : (order == 1 ? "ln(\(Anim.n(kinetics.initial))) - \(Anim.n(kinetics.rate))*x" : "1/\(Anim.n(kinetics.initial)) + \(Anim.n(kinetics.rate))*x")) {
            canvas.plot(straight, in: frames.line, from: 0, to: end, color: "accent", start: Teach.start(3), end: Teach.start(3) + 1.0)
        }
        canvas.axisTitles(frames.concentration, xName: "t (s)", yName: "[A] (mol/L)")
        canvas.axisTitles(frames.line, xName: "t (s)", yName: lineName)
        canvas.axisTicks(frames.concentration)
        canvas.axisTicks(frames.line)
        canvas.recordSteps([0, Teach.start(0) + 1.05, Teach.start(2) + 1.3, Teach.start(3) + 1.05])
        let parameters = [
            Self.slider("k", label: "k (\(unit))", value: kinetics.rate, min: kinetics.rate / 4, max: kinetics.rate * 4),
            Self.slider("A0", label: "[A]₀ (mol/L)", value: kinetics.initial, min: kinetics.initial / 2, max: kinetics.initial * 2),
        ]
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.start(3) + 2.2), parameters: parameters)
    }
}

// MARK: - Punnett square

extension PremadeFigure {
    struct PunnettSquare: Equatable {
        /// The letters of the genes, in order (one for a monohybrid cross, two for a dihybrid one).
        var genes: [Character]
        var gametes1: [String]
        var gametes2: [String]
        /// cells[row][column]: the genotype written dominant allele first.
        var cells: [[String]]

        /// The genotypes that occur, dominant homozygous first, with how many cells have each.
        var genotypeCounts: [(genotype: String, count: Int)] {
            var counts: [String: Int] = [:]
            for row in cells { for cell in row { counts[cell, default: 0] += 1 } }
            return counts.keys.sorted { rank($0).lexicographicallyPrecedes(rank($1)) }.map { ($0, counts[$0] ?? 0) }
        }

        /// The phenotype classes (`A_B_`, `A_bb`, `aaB_`, `aabb`) with how many cells show each.
        var phenotypeCounts: [(phenotype: String, count: Int)] {
            var counts: [String: Int] = [:]
            for row in cells { for cell in row { counts[phenotype(of: cell), default: 0] += 1 } }
            return counts.keys.sorted { rank($0).lexicographicallyPrecedes(rank($1)) }.map { ($0, counts[$0] ?? 0) }
        }

        /// A genotype's class: a dominant allele present means the dominant trait (`A_`), otherwise `aa`.
        func phenotype(of genotype: String) -> String {
            let letters = Array(genotype)
            var text = ""
            var index = 0
            while index + 1 < letters.count {
                let pair = [letters[index], letters[index + 1]]
                text += pair.contains(where: \.isUppercase) ? "\(pair.first(where: \.isUppercase) ?? "_")_" : "\(letters[index])\(letters[index])"
                index += 2
            }
            return text
        }

        /// Sorting key: per gene, dominant homozygous (0), heterozygous (1), recessive homozygous (2); classes the same way.
        private func rank(_ text: String) -> [Int] {
            var result: [Int] = []
            var letters = Array(text)
            while letters.count >= 2 {
                let first = letters.removeFirst(), second = letters.removeFirst()
                if second == "_" { result.append(0) } else if first.isUppercase && second.isUppercase { result.append(0) } else if first.isUppercase != second.isUppercase { result.append(1) } else { result.append(2) }
            }
            return result
        }
    }

    /// The gametes of a genotype such as "Aa" or "AaBb": one allele of every gene, in all combinations.
    static func gametes(of genotype: String) -> [String]? {
        let letters = Array(genotype)
        guard letters.count == 2 || letters.count == 4, letters.allSatisfy(\.isLetter) else { return nil }
        var result: [String] = [""]
        var index = 0
        while index < letters.count {
            let pair = [letters[index], letters[index + 1]]
            // The two alleles of a gene are the same letter, in either case.
            guard String(pair[0]).lowercased() == String(pair[1]).lowercased() else { return nil }
            result = result.flatMap { prefix in pair.map { prefix + String($0) } }
            index += 2
        }
        return result
    }

    static func punnettSquare(parent1: String, parent2: String) -> PunnettSquare? {
        guard let first = gametes(of: parent1), let second = gametes(of: parent2) else { return nil }
        let genes1 = stride(from: 0, to: parent1.count, by: 2).map { Array(parent1)[$0] }
        let genes2 = stride(from: 0, to: parent2.count, by: 2).map { Array(parent2)[$0] }
        // The same genes, in the same order, whatever the case.
        guard genes1.count == genes2.count, zip(genes1, genes2).allSatisfy({ String($0).lowercased() == String($1).lowercased() }) else { return nil }
        let cells = first.map { mother in
            second.map { father -> String in
                var genotype = ""
                for gene in 0..<genes1.count {
                    let pair = [Array(mother)[gene], Array(father)[gene]]
                    genotype += String(pair.sorted { $0.isUppercase && !$1.isUppercase })
                }
                return genotype
            }
        }
        return PunnettSquare(genes: genes1.map { Character(String($0).lowercased()) }, gametes1: first, gametes2: second, cells: cells)
    }

    private static func fraction(_ count: Int, of total: Int) -> String {
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        let divisor = gcd(count, total)
        let top = count / divisor, bottom = total / divisor
        return bottom == 1 ? "\(top)" : "\(top)/\(bottom)"
    }

    func compilePunnettSquare(title: String, language: String) -> Illustration? {
        guard let one = textParam("parent1"), let two = textParam("parent2"), let square = Self.punnettSquare(parent1: one, parent2: two) else { return nil }
        var canvas = FigureCanvas(language: language)
        let size = square.cells.count
        let total = size * size
        // Words first: the cross and its gametes; the lists of results are written at the right.
        let gameteText1 = square.gametes1.joined(separator: " "), gameteText2 = square.gametes2.joined(separator: " ")
        canvas.caption(canvas.say("Cruzamento \(one) × \(two)  ·  gâmetas \(gameteText1) × \(gameteText2)", "Cross \(one) × \(two)  ·  gametes \(gameteText1) × \(gameteText2)"),
                       row: 0, color: "white", visible: Anim.after(Teach.start(0)))

        // The grid: the first parent's gametes down the side, the second's across the top.
        // A 4 × 4 grid is kept low and to the left, so that the two lists of results (one result a line) stand clear of it.
        let cellWidth = size == 2 ? 1.4 : 1.1, cellHeight = size == 2 ? 1.0 : 0.6
        let left = size == 2 ? 2.1 : 1.7, top = size == 2 ? 3.9 : 4.35
        func centre(_ row: Int, _ column: Int) -> Point2D {
            Point2D(x: left + cellWidth * (Double(column) + 0.5), y: top - cellHeight * (Double(row) + 0.5))
        }
        let bottom = top - cellHeight * Double(size), right = left + cellWidth * Double(size)
        let frame = Anim.after(Teach.start(0))
        for index in 0...size {
            canvas.line(left, top - cellHeight * Double(index), right, top - cellHeight * Double(index), color: "muted", visible: frame)
            canvas.line(left + cellWidth * Double(index), top, left + cellWidth * Double(index), bottom, color: "muted", visible: frame)
        }
        for (column, gamete) in square.gametes2.enumerated() {
            canvas.label(gamete, centre(0, column).x, top + 0.35, anchor: "center", color: "second", visible: frame)
        }
        for (row, gamete) in square.gametes1.enumerated() {
            canvas.label(gamete, left - 0.2, centre(row, 0).y, anchor: "trailing", color: "accent", visible: frame)
        }
        // Step 2: every cell gets the genotype its two gametes make, one after another.
        let delay = min(0.3, 2.4 / Double(total))
        for row in 0..<size {
            for column in 0..<size {
                let shown = Anim.after(Teach.start(1) + delay * Double(row * size + column))
                canvas.label(square.cells[row][column], centre(row, column).x, centre(row, column).y, anchor: "center", color: "white", visible: shown)
            }
        }
        // Step 3: the genotypes, counted. Step 4: the phenotypes, counted, and the cells coloured by their class.
        let genotypes = square.genotypeCounts, phenotypes = square.phenotypeCounts
        let cellsEnd = Teach.start(1) + delay * Double(total)
        let genotypesAt = cellsEnd + 0.4, phenotypesAt = genotypesAt + 1.3
        // The lists at the right, a row every 0.48 so that no two touch. A short cross has them in one block; the 4 × 4 grid has
        // the genotypes in one column and the phenotypes in another, each result on a line, in the order of the genotypes.
        let tall = size > 2
        let genotypeX = tall ? 6.5 : 7.0, phenotypeX = tall ? 8.3 : 7.0, rowStep = tall ? 0.48 : 0.47
        func list(_ entries: [(String, Int)], title: String, x: Double, titleY: Double, firstRow: Double, rows: Int, at when: Double, color: (String) -> String) {
            canvas.label(title, x, titleY, anchor: "leading", color: "muted", visible: Anim.after(when))
            for (index, entry) in entries.enumerated() {
                let column = index / rows, row = index % rows
                canvas.label("\(Self.fraction(entry.1, of: total)) \(entry.0)", x + 1.55 * Double(column), firstRow - rowStep * Double(row), anchor: "leading",
                             color: color(entry.0), visible: Anim.after(when))
            }
        }
        list(genotypes.map { ($0.genotype, $0.count) }, title: canvas.say("Genótipos", "Genotypes"), x: genotypeX, titleY: tall ? 4.93 : 4.62, firstRow: tall ? 4.42 : 4.12,
             rows: tall ? max(genotypes.count, 1) : (genotypes.count > 5 ? 5 : max(genotypes.count, 1)), at: genotypesAt, color: { _ in "white" })
        // A class with every gene dominant is blue, every gene recessive orange, the others grey.
        func color(_ phenotype: String) -> String {
            let genes = phenotype.count / 2, dominant = phenotype.filter { $0 == "_" }.count
            return dominant == genes ? "accent" : (dominant == 0 ? "second" : "muted")
        }
        let genotypeRows = genotypes.count > 5 ? 5 : genotypes.count
        let phenotypeTitle = tall ? 4.93 : 4.12 - 0.47 * Double(genotypeRows - 1) - 0.55
        list(phenotypes.map { ($0.phenotype, $0.count) }, title: canvas.say("Fenótipos", "Phenotypes"), x: phenotypeX, titleY: phenotypeTitle, firstRow: tall ? 4.42 : phenotypeTitle - 0.5,
             rows: tall ? max(phenotypes.count, 1) : (phenotypes.count > 3 ? 2 : max(phenotypes.count, 1)), at: phenotypesAt, color: color)
        for row in 0..<size {
            for column in 0..<size {
                let cellClass = square.phenotype(of: square.cells[row][column])
                canvas.box(centre(row, column).x - cellWidth / 2 + 0.04, centre(row, column).y - cellHeight / 2 + 0.04, width: cellWidth - 0.08, height: cellHeight - 0.08,
                           color: color(cellClass), visible: Anim.after(phenotypesAt))
            }
        }
        canvas.recordSteps([0, Teach.start(0) + 0.1, cellsEnd + 0.15, genotypesAt + 0.1, phenotypesAt + 0.1])
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: phenotypesAt + 1.2))
    }
}
