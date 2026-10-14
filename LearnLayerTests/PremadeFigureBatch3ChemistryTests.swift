import Foundation
import Testing
@testable import LearnLayer

/// Semantic checks of the batch 3 chemistry and biology figures: the numbers, geometry and words they draw.
@Suite @MainActor struct PremadeFigureBatch3ChemistryTests {
    private func figure(_ type: String, _ json: String) -> PremadeFigure { PremadeFigure.sample(type, json) }

    private func scene(_ type: String, _ json: String) throws -> Illustration {
        try #require(AnimatedFigureCheck.scene(figure(type, json)))
    }

    // MARK: Lewis structures

    @Test func everyLewisStructureCountsItsElectronsAndFillsItsOctets() {
        for molecule in PremadeFigure.lewisMolecules {
            let name = molecule.formula
            // Every valence electron is drawn, as a bond or as a lone pair, whether the bonds are single or final.
            #expect(molecule.drawnElectrons == molecule.valenceElectrons, "\(name): \(molecule.drawnElectrons) drawn of \(molecule.valenceElectrons)")
            #expect(molecule.skeletonElectrons == molecule.valenceElectrons, "\(name) skeleton: \(molecule.skeletonElectrons) of \(molecule.valenceElectrons)")
            // Each extra bond order uses up one lone pair.
            let extra = molecule.bonds.reduce(0) { $0 + $1.order - 1 }
            let used = molecule.atoms.reduce(0) { $0 + $1.skeletonPairs - $1.finalPairs }
            #expect(extra == used, "\(name): \(extra) extra bonds, \(used) pairs used")
            for (index, atom) in molecule.atoms.enumerated() {
                let wanted = atom.symbol == "H" ? 2 : (atom.symbol == "B" ? 6 : 8)
                #expect(molecule.electronsAround(index) == wanted, "\(name) \(atom.symbol): \(molecule.electronsAround(index)) electrons")
                #expect(molecule.formalCharge(index) == 0, "\(name) \(atom.symbol) is not neutral")
                // Before the bonds are completed no atom has more than an octet either.
                #expect(molecule.electronsAround(index, final: false) <= 8)
                #expect(atom.skeletonPairs >= atom.finalPairs)
            }
            // The bonds join atoms that exist, and no two atoms stand on one another.
            for bond in molecule.bonds { #expect(bond.a != bond.b && molecule.atoms.indices.contains(bond.a) && molecule.atoms.indices.contains(bond.b)) }
            for first in molecule.atoms.indices {
                for second in molecule.atoms.indices where second > first {
                    let a = molecule.atoms[first], b = molecule.atoms[second]
                    #expect(hypot(a.x - b.x, a.y - b.y) > 0.9, "\(name): atoms \(first) and \(second) overlap")
                }
            }
        }
    }

    @Test func lewisBondOrdersAndSharedFacts() throws {
        func molecule(_ name: String) throws -> PremadeFigure.LewisMolecule { try #require(PremadeFigure.lewisMolecule(named: name)) }
        #expect(try molecule("H2O").valenceElectrons == 8 && molecule("CO2").valenceElectrons == 16 && molecule("N2").valenceElectrons == 10)
        #expect(try molecule("HCN").valenceElectrons == 10 && molecule("C2H4").valenceElectrons == 12 && molecule("BF3").valenceElectrons == 24)
        #expect(try molecule("CO2").bonds.map(\.order) == [2, 2])
        #expect(try molecule("N2").bonds.map(\.order) == [3])
        #expect(try molecule("O2").bonds.map(\.order) == [2])
        #expect(try molecule("HCN").bonds.map(\.order) == [1, 3])
        #expect(try molecule("C2H2").bonds.map(\.order).sorted() == [1, 1, 3])
        #expect(try molecule("CH2O").bonds.map(\.order).sorted() == [1, 1, 2])
        // Boron stays at six electrons: the exception to the octet rule.
        let boron = try molecule("BF3")
        #expect(boron.electronsAround(0) == 6 && boron.atoms[0].symbol == "B")
        // Formulas are accepted as written in the exam, subscripts or not, in any case.
        #expect(try molecule("h2o") == molecule("H₂O") && molecule(" CO 2 ") == molecule("CO₂"))
        #expect(PremadeFigure.lewisMolecule(named: "XeF4") == nil)
    }

    @Test func lonePairsSpreadInTheWidestGapAndFinalOnesAreAmongTheSkeletonsPositions() throws {
        let water = try #require(PremadeFigure.lewisMolecule(named: "H2O"))
        let pairs = PremadeFigure.lonePairAngles(of: 0, pairs: 2, in: water)
        // Both pairs of the oxygen sit above it, mirror images about the vertical, clear of the bonds (below).
        #expect(pairs.count == 2 && pairs.allSatisfy { sin($0 * Double.pi / 180) > 0.5 })
        #expect(abs(cos(pairs[0] * Double.pi / 180) + cos(pairs[1] * Double.pi / 180)) < 1e-9)
        let oxygen = try #require(PremadeFigure.lewisMolecule(named: "CO2"))
        let skeleton = PremadeFigure.lonePairAngles(of: 0, pairs: 3, in: oxygen)
        #expect(skeleton.count == 3)
        // Of the three skeleton pairs on the left oxygen, the two that stay are above and below it; the one pointing away goes into the bond.
        let kept = PremadeFigure.finalPairIndices(of: 0, in: oxygen)
        #expect(kept.count == 2)
        let angles = kept.map { skeleton[$0] }
        #expect(angles.contains { abs(sin($0 * Double.pi / 180)) > 0.99 } && abs(sin(angles[0] * Double.pi / 180) + sin(angles[1] * Double.pi / 180)) < 1e-9)
        // A molecule whose bonds stay single keeps every pair.
        let hydrogenFluoride = try #require(PremadeFigure.lewisMolecule(named: "HF"))
        #expect(PremadeFigure.finalPairIndices(of: 1, in: hydrogenFluoride) == [0, 1, 2])
        // The pairs never point at a neighbour.
        for molecule in PremadeFigure.lewisMolecules {
            for (index, atom) in molecule.atoms.enumerated() where atom.skeletonPairs > 0 {
                let angles = PremadeFigure.lonePairAngles(of: index, pairs: atom.skeletonPairs, in: molecule)
                for bond in molecule.bonds where bond.a == index || bond.b == index {
                    let other = molecule.atoms[bond.a == index ? bond.b : bond.a]
                    let towards = atan2(other.y - atom.y, other.x - atom.x) * 180 / Double.pi
                    for angle in angles {
                        let gap = abs((angle - towards).truncatingRemainder(dividingBy: 360))
                        #expect(min(gap, 360 - gap) > 40, "\(molecule.formula): a pair points at a bond")
                    }
                }
            }
        }
    }

    @Test func lewisFigureBuildsUpElectronByElectron() throws {
        let built = try scene("lewisStructure", #"{"molecule": "CO2"}"#)
        let compiled = CompiledIllustration(built)
        func at(_ step: Int) -> Double { Teach.start(step) + 0.7 }
        // The words follow the steps: valence electrons, then single bonds, then lone pairs, then multiple bonds.
        #expect(AnimatedFigureCheck.labels(built, at: at(0)).contains("Eletrões de valência: 2×6 + 4 = 16 e⁻"), "\(AnimatedFigureCheck.labels(built, at: at(0)))")
        #expect(AnimatedFigureCheck.labels(built, at: at(1)).contains("Esqueleto: 2 ligações simples (4 e⁻), restam 12 e⁻"))
        #expect(AnimatedFigureCheck.labels(built, at: at(2)).contains("6 pares isolados (12 e⁻): restam 0 e⁻"))
        let final = AnimatedFigureCheck.finalLabels(built)
        #expect(final.contains { $0.contains("ligações múltiplas") } && final.contains("CO₂: dióxido de carbono"), "\(final)")
        // Dots are lone pairs: 12 at step 3, 8 at the end (each O keeps two pairs, one goes into each double bond).
        func dots(_ time: Double) -> Int {
            let values = AnimatedFigureCheck.values(at: time)
            return built.elements.filter { $0.kind == .point && (compiled.value($0.visible, values) ?? 0) > 0 }.count
        }
        #expect(dots(at(1)) == 0 && dots(at(2)) == 12 && dots(0.95 * (built.duration ?? 0)) == 8)
        // Lines: two single bonds at step 2; at the end each bond is two lines (the double bond), and the single ones are gone.
        func bondLines(_ time: Double) -> Int {
            let values = AnimatedFigureCheck.values(at: time)
            return built.elements.filter { $0.kind == .line && (compiled.value($0.visible, values) ?? 0) > 0 }.count
        }
        #expect(bondLines(at(1)) == 2 && bondLines(at(2)) == 2 && bondLines(0.95 * (built.duration ?? 0)) == 4)
        // N₂ ends with a triple bond (three lines) and one pair on each atom.
        let nitrogen = try scene("lewisStructure", #"{"molecule": "N2"}"#)
        let nitrogenCompiled = CompiledIllustration(nitrogen)
        let end = AnimatedFigureCheck.values(at: 0.95 * (nitrogen.duration ?? 0))
        #expect(nitrogen.elements.filter { $0.kind == .line && (nitrogenCompiled.value($0.visible, end) ?? 0) > 0 }.count == 3)
        #expect(nitrogen.elements.filter { $0.kind == .point && (nitrogenCompiled.value($0.visible, end) ?? 0) > 0 }.count == 4)
        // Water: no multiple bonds, so the last step is the octet check, with the oxygen's 4 lone-pair dots drawn.
        let water = try scene("lewisStructure", #"{"molecule": "H2O"}"#)
        #expect(AnimatedFigureCheck.finalLabels(water).contains { $0.contains("octeto") })
        let boron = AnimatedFigureCheck.finalLabels(try scene("lewisStructure", #"{"molecule": "BF3"}"#))
        #expect(boron.contains { $0.contains("6 e⁻") && $0.contains("exceção") }, "\(boron)")
    }

    @Test func lewisRejectsUnknownMolecules() throws {
        for json in [#"{"molecule": "XeF4"}"#, #"{}"#, #"{"molecule": ""}"#] {
            #expect(figure("lewisStructure", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
        // The same figure in English.
        let english = try #require(figure("lewisStructure", #"{"molecule": "H2O"}"#).compile(title: "t", language: "English"))
        #expect(AnimatedFigureCheck.finalLabels(english).contains("H₂O: water"))
    }
}
