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
