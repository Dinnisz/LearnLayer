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

    // MARK: Reaction energy profile

    @Test func reactionProfileCurveHasTheGivenPeakAndEnds() {
        for (deltaH, activation) in [(-60.0, 100.0), (40.0, 120.0), (0.0, 80.0), (-100.0, 90.0), (50.0, 70.0)] {
            let profile = PremadeFigure.ReactionProfile(deltaH: deltaH, activation: activation)
            let samples = (0...1000).map { profile.energy(at: Double($0) / 1000) }
            #expect(abs((samples.max() ?? 0) - activation) < 1e-2, "peak of \(deltaH), \(activation): \(samples.max() ?? 0)")
            #expect(abs(samples[0]) < 1e-2, "starts at the reactants' level")
            #expect(abs(samples[1000] - deltaH) < 1e-2, "ends at the products' level")
            // One hill: it goes up to the peak and comes down, never dipping below both levels.
            let peakIndex = samples.indices.max { samples[$0] < samples[$1] } ?? 0
            #expect((0..<peakIndex).allSatisfy { samples[$0] <= samples[$0 + 1] + 1e-9 || samples[$0] < 1e-6 + max(0, min(deltaH, 0))})
            #expect(samples.min() ?? 0 >= min(0, deltaH) - 1e-2)
            #expect(abs(profile.reverseActivation - (activation - deltaH)) < 1e-12)
        }
        #expect(PremadeFigure.ReactionProfile(deltaH: -60, activation: 100).exothermic && !PremadeFigure.ReactionProfile(deltaH: 40, activation: 100).exothermic)
        // The expression the renderer draws agrees with the Swift function.
        let profile = PremadeFigure.ReactionProfile(deltaH: -60, activation: 100)
        let drawn = PlottedFunction(PremadeFigure.profileExpression(deltaH: -60, bump: profile.bumpHeight))
        for x in stride(from: 0.0, through: 1.0, by: 0.05) { #expect(abs((drawn?.value(x) ?? .nan) - profile.energy(at: x)) < 1e-3) }
    }

    @Test func reactionProfileDrawsLevelsBarriersAndTheCatalystEffect() throws {
        let built = try scene("reactionProfile", #"{"Ea": 100, "deltaH": -60, "catalystEa": 60}"#)
        let time = 0.95 * (built.duration ?? 0)
        let curves = built.elements.filter { $0.kind == .curve }
        #expect(curves.count == 2)
        let plain = try #require(curves.first { $0.color == "white" }), lowered = try #require(curves.first { $0.color == "accent" })
        let plainPoints = AnimatedFigureCheck.curvePoints(plain, built, at: time, samples: 400)
        let loweredPoints = AnimatedFigureCheck.curvePoints(lowered, built, at: time, samples: 400)
        let start = try #require(plainPoints.first), finish = try #require(plainPoints.last)
        // World heights above the reactants' level, in proportion to energies: peak 100, products −60, catalysed peak 60.
        let scale = ((plainPoints.map(\.y).max() ?? 0) - start.y) / 100
        #expect(scale > 0.01)
        #expect(abs((finish.y - start.y) / scale + 60) < 0.5, "the products lie 60 below the reactants")
        #expect(abs(((loweredPoints.map(\.y).max() ?? 0) - start.y) / scale - 60) < 0.5, "the catalysed peak is 60 above")
        // A catalyst does not change where the reaction starts or ends (ΔH is the same).
        #expect(abs((loweredPoints.first?.y ?? 0) - start.y) < 1e-2 && abs((loweredPoints.last?.y ?? 0) - finish.y) < 1e-2)
        // The arrows: Ea runs from the reactants' level to the peak, ΔH down to the products, the catalysed Ea to its lower peak.
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: time)
        let arrows = try built.elements.filter { $0.kind == .arrow && $0.color != "muted" }.map { arrow -> (color: String, rise: Double) in
            let y = try #require(compiled.value(arrow.y, values)), y2 = try #require(compiled.value(arrow.y2, values))
            return (arrow.color ?? "", (y2 - y) / scale)
        }
        #expect(arrows.count == 3)
        #expect(abs(arrows[0].rise - 100) < 0.5 && abs(arrows[1].rise + 60) < 0.5 && abs(arrows[2].rise - 60) < 0.5, "\(arrows)")
        let labels = AnimatedFigureCheck.finalLabels(built)
        for text in ["Ea = 100 kJ/mol", "ΔH = −60 kJ/mol", "Ea = 60", "reagentes", "produtos"] { #expect(labels.contains(text), "\(text) missing in \(labels)") }
        #expect(labels.contains { $0.contains("Com catalisador") && $0.contains("ΔH não muda") })
        // The explanations come with their steps.
        let barrier = AnimatedFigureCheck.labels(built, at: Teach.start(2) + 0.9)
        #expect(barrier.contains("Ea (direta) = 100 kJ/mol  ·  Ea (inversa) = Ea − ΔH = 160 kJ/mol"), "\(barrier)")
        #expect(AnimatedFigureCheck.labels(built, at: Teach.start(3) + 0.9).contains { $0.contains("exotérmica") })
        let endothermic = AnimatedFigureCheck.finalLabels(try scene("reactionProfile", #"{"Ea": 120, "deltaH": 40}"#))
        #expect(endothermic.contains { $0.contains("ΔH = 40 kJ/mol > 0: endotérmica") }, "\(endothermic)")
    }

    @Test func theCatalystArrowDoesNotCrossTheUncatalysedCurve() throws {
        for json in [#"{"Ea": 100, "deltaH": -60, "catalystEa": 60}"#, #"{"Ea": 120, "deltaH": 40, "catalystEa": 70}"#,
                     #"{"Ea": 100, "deltaH": 0, "catalystEa": 50}"#, #"{"Ea": 90, "deltaH": -100, "catalystEa": 30}"#] {
            let built = try scene("reactionProfile", json)
            let time = 0.95 * (built.duration ?? 0)
            let compiled = CompiledIllustration(built)
            let values = AnimatedFigureCheck.values(at: time)
            let plain = try #require(built.elements.first { $0.kind == .curve && $0.color == "white" })
            let points = AnimatedFigureCheck.curvePoints(plain, built, at: time, samples: 400)
            // The catalyst's Ea arrow is the last coloured arrow drawn.
            let arrow = try #require(built.elements.last { $0.kind == .arrow && $0.color == "accent" })
            let x = try #require(compiled.value(arrow.x, values)), y = try #require(compiled.value(arrow.y, values))
            let y2 = try #require(compiled.value(arrow.y2, values))
            for point in points {
                let crosses = abs(point.x - x) < 0.1 && point.y > min(y, y2) && point.y < max(y, y2)
                #expect(!crosses, "\(json): the arrow at x = \(x) crosses the solid curve at (\(point.x), \(point.y))")
            }
        }
    }

    @Test func reactionProfileSlidersStayValidAtEveryCorner() throws {
        let base = figure("reactionProfile", #"{"Ea": 100, "deltaH": -60}"#)
        #expect(base.needsParameterRecompile)
        let built = try #require(base.compile(title: "t", language: AnimatedFigureCheck.language))
        let ea = try #require(built.parameters?.first { $0.name == "Ea" }), dh = try #require(built.parameters?.first { $0.name == "deltaH" })
        #expect(ea.min - dh.max >= 20, "the lowest peak still stands above the highest products")
        for activation in [ea.min, ea.max] {
            for enthalpy in [dh.min, dh.max] {
                #expect(base.mergingParameters(["Ea": activation, "deltaH": enthalpy]).compile(title: "t", language: "English") != nil, "\(activation), \(enthalpy)")
            }
        }
        // With a catalyst the one slider keeps its peak between the reactants' and the plain peak.
        let catalysed = try #require(figure("reactionProfile", #"{"Ea": 100, "deltaH": -60, "catalystEa": 60}"#).compile(title: "t", language: "English"))
        let slider = try #require(catalysed.parameters?.first)
        #expect(catalysed.parameters?.count == 1 && slider.name == "catalystEa" && slider.min >= 10 && slider.max <= 90)
        // Ea below ΔH + 20 offers no sliders (their corners would be impossible), but still draws.
        let tight = try #require(figure("reactionProfile", #"{"Ea": 40, "deltaH": -20}"#).compile(title: "t", language: "English"))
        #expect(tight.parameters == nil || tight.parameters?.isEmpty == true)
        for json in [#"{"Ea": 100}"#, #"{"deltaH": -60}"#, #"{"Ea": 30, "deltaH": 40}"#, #"{"Ea": -5, "deltaH": -1}"#, #"{"Ea": 50, "deltaH": 45}"#,
                     #"{"Ea": 100, "deltaH": -60, "catalystEa": 120}"#, #"{"Ea": 100, "deltaH": 40, "catalystEa": 30}"#] {
            #expect(figure("reactionProfile", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }

    // MARK: Titration curve

    @Test func titrationPHMatchesTheClassicalValues() throws {
        let strong = PremadeFigure.Titration(pKa: nil, acidConcentration: 0.1, acidVolume: 25, baseConcentration: 0.1)
        #expect(abs(strong.equivalenceVolume - 25) < 1e-12)
        #expect(abs(strong.pH(addingBase: 0) - 1) < 1e-6, "0.1 mol/L strong acid: pH 1")
        #expect(abs(strong.pH(addingBase: 10) - 1.368) < 2e-3, "excess H⁺ = (2.5 − 1.0)/35 = 0.0429 mol/L")
        #expect(abs(strong.pH(addingBase: 25) - 7) < 1e-6, "equivalence of a strong acid: pH 7")
        #expect(abs(strong.pH(addingBase: 30) - 11.96) < 1e-2, "excess OH⁻ = 0.5/55 mmol/mL: pOH 2.04")
        let weak = PremadeFigure.Titration(pKa: 4.76, acidConcentration: 0.1, acidVolume: 25, baseConcentration: 0.1)
        #expect(abs(weak.pH(addingBase: 0) - 2.883) < 5e-3, "x²/(0.1 − x) = Ka")
        #expect(abs(weak.pH(addingBase: 12.5) - 4.76) < 1e-2, "half-equivalence: pH = pKa")
        #expect(abs(weak.pH(addingBase: 25) - 8.73) < 1e-2, "acetate: pH = 7 + (pKa + log C)/2")
        #expect(abs(weak.pH(addingBase: 30) - strong.pH(addingBase: 30)) < 2e-2, "past equivalence both are governed by the excess base")
        // pH only rises with the base added, and climbs fastest at equivalence.
        for titration in [strong, weak] {
            let volumes = stride(from: 0.0, through: 50.0, by: 0.25).map { $0 }
            let values = volumes.map { titration.pH(addingBase: $0) }
            for index in 1..<values.count { #expect(values[index] >= values[index - 1] - 1e-9) }
            let slopes = (1..<values.count).map { values[$0] - values[$0 - 1] }
            let steepest = volumes[(slopes.indices.max { slopes[$0] < slopes[$1] } ?? 0) + 1]
            #expect(abs(steepest - 25) < 0.5, "the jump is at the equivalence volume")
        }
        // A more dilute acid needs less base: 0.05 mol/L gives 12.5 mL.
        #expect(PremadeFigure.Titration(pKa: nil, acidConcentration: 0.05, acidVolume: 25, baseConcentration: 0.1).equivalenceVolume == 12.5)
        // A weaker acid starts at a higher pH.
        #expect(PremadeFigure.Titration(pKa: 6, acidConcentration: 0.1, acidVolume: 25, baseConcentration: 0.1).pH(addingBase: 0) > weak.pH(addingBase: 0))
    }

    @Test func titrationFigureMarksTheEquivalenceAndHalfEquivalencePointsOnTheCurve() throws {
        let built = try scene("titrationCurve", #"{"acid": "weak", "Ca": 0.1, "Va": 25, "Cb": 0.1, "pKa": 4.76}"#)
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        // The curve is a chain of short white lines, rising to the right.
        let segments = try built.elements.filter { $0.kind == .line && $0.color == "white" && $0.dashed != true }.compactMap { line -> (Point2D, Point2D)? in
            guard (compiled.value(line.visible, values) ?? 0) > 0 else { return nil }
            return (Point2D(x: try #require(compiled.value(line.x, values)), y: try #require(compiled.value(line.y, values))),
                    Point2D(x: try #require(compiled.value(line.x2, values)), y: try #require(compiled.value(line.y2, values))))
        }
        #expect(segments.count > 50)
        for (a, b) in segments { #expect(b.x >= a.x - 1e-9 && b.y >= a.y - 1e-9, "the pH never falls") }
        func onTheCurve(_ spot: Point2D) -> Bool {
            segments.contains { a, b in
                let dx = b.x - a.x, dy = b.y - a.y, length2 = dx * dx + dy * dy
                let t = length2 < 1e-12 ? 0 : max(0, min(1, ((spot.x - a.x) * dx + (spot.y - a.y) * dy) / length2))
                return hypot(spot.x - (a.x + t * dx), spot.y - (a.y + t * dy)) < 0.05
            }
        }
        let dots = try built.elements.filter { $0.kind == .point }.map { Point2D(x: try #require(compiled.value($0.x, values)), y: try #require(compiled.value($0.y, values))) }
        #expect(dots.count == 3, "start, equivalence, half-equivalence")
        for dot in dots { #expect(onTheCurve(dot), "the point (\(dot.x), \(dot.y)) is not on the curve") }
        // The half-equivalence point is at half the equivalence volume, and its pH is the pKa (4.76 on the pH axis).
        let equivalence = try #require(built.elements.first { $0.kind == .point && $0.color == "accent" })
        let half = try #require(built.elements.first { $0.kind == .point && $0.color == "second" })
        let start = try #require(built.elements.first { $0.kind == .point && $0.color == "white" })
        let x0 = try #require(compiled.value(start.x, values))
        let xe = try #require(compiled.value(equivalence.x, values)), xh = try #require(compiled.value(half.x, values))
        #expect(abs((xh - x0) * 2 - (xe - x0)) < 1e-3, "half of the equivalence volume")
        let pHAxis = built.elements.filter { $0.kind == .label && $0.color == "muted" && $0.anchor == "trailing" }
            .compactMap { label -> (Double, Double)? in
                guard let text = label.text, let value = Double(text.replacingOccurrences(of: ",", with: ".")), let y = compiled.value(label.y, values) else { return nil }
                return (value, y)
            }
        let five = try #require(pHAxis.first { $0.0 == 5 }), ten = try #require(pHAxis.first { $0.0 == 10 })
        let pHAt = { (y: Double) in 5 + (y - five.1) / (ten.1 - five.1) * 5 }
        #expect(abs(pHAt(try #require(compiled.value(half.y, values))) - 4.76) < 0.02)
        #expect(abs(pHAt(try #require(compiled.value(equivalence.y, values))) - 8.73) < 0.02)
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("pH = 8,73") && labels.contains("pH = pKa") && labels.contains { $0.hasPrefix("pH₀ = 2,88") }, "\(labels)")
        #expect(labels.contains("Meia-equivalência: [HA] = [A⁻], logo pH = pKa = 4,76"), "\(labels)")
        #expect(AnimatedFigureCheck.labels(built, at: Teach.start(2) + 0.2).contains { $0.contains("Ve = Ca·Va/Cb = 25 mL") && $0.contains("pH = 8,73") })
        // A strong acid has no half-equivalence step and ends at pH 7.
        let strong = try scene("titrationCurve", #"{"acid": "strong", "Ca": 0.1, "Va": 25}"#)
        #expect(strong.stepPlayback?.stepCount == 4 && built.stepPlayback?.stepCount == 5)
        #expect(AnimatedFigureCheck.finalLabels(strong).contains { $0.contains("pH = 7") && $0.contains("sal neutro") })
    }

    @Test func titrationSlidersAndRefusals() throws {
        let base = figure("titrationCurve", #"{"acid": "weak", "Ca": 0.1, "Va": 25, "Cb": 0.1, "pKa": 4.76}"#)
        #expect(base.needsParameterRecompile)
        let moved = try #require(base.mergingParameters(["Ca": 0.2, "pKa": 6]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.labels(moved, at: Teach.start(2) + 0.2).contains { $0.contains("Ve = Ca·Va/Cb = 50 mL") }, "\(AnimatedFigureCheck.labels(moved, at: Teach.start(2) + 0.2))")
        #expect(AnimatedFigureCheck.finalLabels(moved).contains("Meia-equivalência: [HA] = [A⁻], logo pH = pKa = 6"))
        #expect(moved.parameters?.map(\.name) == ["Ca", "pKa"])
        for json in [#"{"acid": "medium"}"#, #"{"acid": "weak", "pKa": 1}"#, #"{"acid": "weak", "pKa": 14}"#, #"{"acid": "strong", "Ca": -1}"#, #"{"acid": "strong", "Va": 0}"#] {
            #expect(figure("titrationCurve", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }

    // MARK: ICE table

    private func equilibrium(_ json: String) throws -> PremadeFigure.Equilibrium { try #require(figure("iceTable", json).equilibrium()) }

    @Test func iceExtentSolvesTheEquilibriumConstant() throws {
        // H₂ + I₂ ⇌ 2HI, K = 50, starting from 1 mol/L of each: 2x/(1 − x) = √50, x = 0.7796.
        let hydrogenIodide = try equilibrium(#"{"reactants": [{"name": "H", "coeff": 1, "c0": 1}, {"name": "I", "coeff": 1, "c0": 1}], "products": [{"name": "HI", "coeff": 2}], "K": 50}"#)
        let x = try #require(hydrogenIodide.extent)
        #expect(abs(x - 50.0.squareRoot() / (2 + 50.0.squareRoot())) < 1e-9)
        #expect(abs(hydrogenIodide.concentration(hydrogenIodide.products[0], isReactant: false, at: x) - 1.5592) < 1e-3)
        #expect(abs(hydrogenIodide.concentration(hydrogenIodide.reactants[0], isReactant: true, at: x) - 0.2204) < 1e-3)
        #expect(abs(hydrogenIodide.quotient(at: x) - 50) < 1e-6)
        // A weak acid: x²/(0.1 − x) = Ka, the quadratic's root.
        let acid = try equilibrium(#"{"reactants": [{"name": "HA", "c0": 0.1}], "products": [{"name": "H", "coeff": 1}, {"name": "A", "coeff": 1}], "K": 0.000018}"#)
        let ka = 1.8e-5
        #expect(abs(try #require(acid.extent) - (-ka + (ka * ka + 4 * ka * 0.1).squareRoot()) / 2) < 1e-9)
        // Ammonia: Q rises with x, so the answer is unique and every concentration is positive.
        let ammonia = try equilibrium(#"{"reactants": [{"name": "N", "coeff": 1, "c0": 1}, {"name": "H", "coeff": 3, "c0": 3}], "products": [{"name": "NH", "coeff": 2}], "K": 0.5}"#)
        let extent = try #require(ammonia.extent)
        #expect(abs(ammonia.quotient(at: extent) - 0.5) < 1e-6 && extent > 0 && extent < 1)
        // Starting from the products alone, the reaction runs backwards: x < 0. A ⇌ B, K = 4, B = 1 → A = 0.2, B = 0.8.
        let backwards = try equilibrium(#"{"reactants": [{"name": "A", "coeff": 1, "c0": 0}], "products": [{"name": "B", "coeff": 1, "c0": 1}], "K": 4}"#)
        let back = try #require(backwards.extent)
        #expect(abs(back + 0.2) < 1e-9)
        #expect(abs(backwards.concentration(backwards.reactants[0], isReactant: true, at: back) - 0.2) < 1e-9)
        #expect(abs(backwards.concentration(backwards.products[0], isReactant: false, at: back) - 0.8) < 1e-9)
        // A larger K pushes the equilibrium towards the products.
        let weak = try equilibrium(#"{"reactants": [{"name": "A", "c0": 1}], "products": [{"name": "B"}], "K": 0.1}"#)
        let strong = try equilibrium(#"{"reactants": [{"name": "A", "c0": 1}], "products": [{"name": "B"}], "K": 10}"#)
        let weakExtent = try #require(weak.extent), strongExtent = try #require(strong.extent)
        #expect(weakExtent < 0.2 && strongExtent > 0.8)
        // Nothing to react: no solution.
        #expect(figure("iceTable", #"{"reactants": [{"name": "A"}], "products": [{"name": "B"}], "K": 1}"#).equilibrium()?.extent == nil)
    }

    @Test func iceTableIsBuiltRowByRowAndValuesMatchTheSolution() throws {
        let built = try scene("iceTable", #"{"reactants": [{"name": "N₂", "coeff": 1, "c0": 1}, {"name": "H₂", "coeff": 3, "c0": 3}], "products": [{"name": "NH₃", "coeff": 2, "c0": 0}], "K": 0.5}"#)
        let compiled = CompiledIllustration(built)
        func labels(_ step: Int) -> [String] { AnimatedFigureCheck.labels(built, at: Teach.start(step) + 0.2) }
        #expect(labels(0).contains("N₂ + 3H₂ ⇌ 2NH₃") && labels(0).contains("1") && labels(0).contains("3") && labels(0).contains("0"), "\(labels(0))")
        #expect(labels(1).contains("−x") && labels(1).contains("−3x") && labels(1).contains("+2x"), "\(labels(1))")
        #expect(labels(2).contains("1 − x") && labels(2).contains("3 − 3x") && labels(2).contains("2x"), "\(labels(2))")
        #expect(labels(3).contains("Kc = [NH₃]²/([N₂][H₂]³) = 0,5"), "\(labels(3))")
        let final = AnimatedFigureCheck.finalLabels(built)
        // x = 0.486: N₂ 0.514, H₂ 1.54, NH₃ 0.972, and the check Kc comes back as 0.5.
        for text in ["0,514", "1,54", "0,972"] { #expect(final.contains(text), "\(text) missing in \(final)") }
        #expect(final.contains("x = 0,486 mol/L  ·  Kc = 0,5"), "\(final)")
        // Layout: each species is a column (every cell of one species shares its x), each stage a row.
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        let cells = built.elements.filter { $0.kind == .label && $0.anchor == "center" && ["1", "3", "0", "−x", "−3x", "+2x", "1 − x", "3 − 3x", "2x", "0,514", "1,54", "0,972"].contains($0.text ?? "") }
        #expect(cells.count == 12)
        func position(_ text: String) throws -> Point2D {
            let cell = try #require(cells.first { $0.text == text })
            return Point2D(x: try #require(compiled.value(cell.x, values)), y: try #require(compiled.value(cell.y, values)))
        }
        for column in [["1", "−x", "1 − x", "0,514"], ["3", "−3x", "3 − 3x", "1,54"], ["0", "+2x", "2x", "0,972"]] {
            let xs = try column.map { try position($0).x }
            #expect(xs.allSatisfy { abs($0 - xs[0]) < 1e-9 }, "\(column) are not in one column")
            let ys = try column.map { try position($0).y }
            #expect(ys == ys.sorted(by: >), "each stage is under the one before")
        }
        // The values are what the equilibrium gives: ratio of the extents is 1 : 3 : 2 in the changes.
        let extent = try #require(figure("iceTable", #"{"reactants": [{"name": "N₂", "coeff": 1, "c0": 1}, {"name": "H₂", "coeff": 3, "c0": 3}], "products": [{"name": "NH₃", "coeff": 2}], "K": 0.5}"#).equilibrium()?.extent)
        #expect(abs((1 - 0.514) - extent) < 1e-3 && abs((3 - 1.54) - 3 * extent) < 5e-3 && abs(0.972 - 2 * extent) < 1e-3)
    }

    @Test func iceTableSaysWhenTheReactionRunsBackwardsAndTakesASlider() throws {
        let back = try scene("iceTable", #"{"reactants": [{"name": "A", "coeff": 1, "c0": 0}], "products": [{"name": "B", "coeff": 1, "c0": 1}], "K": 4}"#)
        #expect(AnimatedFigureCheck.finalLabels(back).contains { $0.contains("x = −0,2 mol/L") && $0.contains("sentido inverso") }, "\(AnimatedFigureCheck.finalLabels(back))")
        #expect(AnimatedFigureCheck.finalLabels(back).contains("0,2") && AnimatedFigureCheck.finalLabels(back).contains("0,8"))
        let base = figure("iceTable", #"{"reactants": [{"name": "HA", "c0": 0.1}], "products": [{"name": "H", "coeff": 1}, {"name": "A", "coeff": 1}], "K": 0.0001}"#)
        #expect(base.needsParameterRecompile)
        let moved = try #require(base.mergingParameters(["K": 0.0004]).compile(title: "t", language: AnimatedFigureCheck.language))
        // x²/(0.1 − x) = 4·10⁻⁴: x = (−4·10⁻⁴ + √(1.6·10⁻⁷ + 1.6·10⁻⁴))/2 = 0.006128.
        #expect(AnimatedFigureCheck.finalLabels(moved).contains { $0.hasPrefix("x = 0,00613") }, "\(AnimatedFigureCheck.finalLabels(moved))")
        let slider = try #require(moved.parameters?.first)
        #expect(slider.name == "K" && abs(slider.value - 0.0004) < 1e-12 && slider.min < slider.value && slider.value < slider.max)
        let a = #""reactants": [{"name": "A", "c0": 1}]"#
        for json in [#"{"products": [{"name": "B"}], "K": 1}"#, "{\(a), \"products\": [{\"name\": \"B\"}]}", "{\(a), \"products\": [{\"name\": \"B\"}], \"K\": -2}",
                     "{\(a), \"products\": [{\"name\": \"A\"}], \"K\": 1}", "{\(a), \"products\": [{\"name\": \"B\", \"coeff\": 0.5}], \"K\": 1}",
                     "{\(a), \"products\": [{\"name\": \"B\", \"c0\": -1}], \"K\": 1}", #"{"reactants": [], "products": [{"name": "B"}], "K": 1}"#,
                     "{\(a), \"products\": [{\"name\": \"VeryLongName\"}], \"K\": 1}"] {
            #expect(figure("iceTable", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }

    // MARK: Periodic trends

    @Test func periodicValuesAreTheMeasuredOnes() throws {
        #expect(PremadeFigure.PeriodicData.ionization["Li"] == 520.2 && PremadeFigure.PeriodicData.ionization["Ne"] == 2080.7)
        #expect(PremadeFigure.PeriodicData.electronegativity["F"] == 3.98 && PremadeFigure.PeriodicData.electronegativity["Cs"] == 0.79)
        #expect(PremadeFigure.PeriodicData.radius["Cs"] == 298 && PremadeFigure.PeriodicData.radius["F"] == 42)
        // Every element of every series has a radius and an ionization energy; the noble gases have no electronegativity.
        for (name, symbols) in PremadeFigure.PeriodicData.series {
            for symbol in symbols {
                #expect(PremadeFigure.PeriodicData.radius[symbol] != nil && PremadeFigure.PeriodicData.ionization[symbol] != nil, "\(name) \(symbol)")
            }
        }
        #expect(PremadeFigure.PeriodicData.electronegativity["Ne"] == nil && PremadeFigure.PeriodicData.electronegativity["Ar"] == nil)
        // Fluorine is the most electronegative, caesium the largest atom, helium-like Ne the hardest to ionize in period 2.
        let electronegativities = PremadeFigure.PeriodicData.electronegativity
        #expect(electronegativities.max { $0.value < $1.value }?.key == "F")
        #expect(PremadeFigure.PeriodicData.radius.max { $0.value < $1.value }?.key == "Cs")
        #expect(PremadeFigure.PeriodicData.ionization.filter { PremadeFigure.PeriodicData.series["period2"]?.contains($0.key) == true }.max { $0.value < $1.value }?.key == "Ne")
    }

    @Test func periodicTrendsHaveTheTextbookDirectionsAndExceptions() throws {
        func trend(_ series: String, _ property: String) throws -> PremadeFigure.PeriodicTrend { try #require(PremadeFigure.periodicTrend(series: series, property: property)) }
        // Across a period: radius falls, ionization energy and electronegativity rise.
        for series in ["period2", "period3"] {
            #expect(try !trend(series, "radius").rises && trend(series, "ionization").rises && trend(series, "electronegativity").rises)
            #expect(try trend(series, "radius").exceptions.isEmpty && trend(series, "electronegativity").exceptions.isEmpty)
        }
        // Down a group: radius grows (alkali metals and halogens), ionization energy and electronegativity fall.
        for series in ["group1", "group17"] {
            #expect(try trend(series, "radius").rises && !trend(series, "ionization").rises && !trend(series, "electronegativity").rises)
            for property in ["radius", "ionization", "electronegativity"] { #expect(try trend(series, property).exceptions.isEmpty, "\(series) \(property)") }
        }
        // The two famous dips of the first ionization energy: B and O after Be and N in period 2, Al and S after Mg and P in period 3.
        let period2 = try trend("period2", "ionization"), period3 = try trend("period3", "ionization")
        #expect(period2.exceptions.map { period2.symbols[$0] } == ["B", "O"])
        #expect(period3.exceptions.map { period3.symbols[$0] } == ["Al", "S"])
        #expect(period2.values[2] < period2.values[1] && period2.values[5] < period2.values[4])
        // Noble gases are left out of the electronegativity charts.
        #expect(try trend("period2", "electronegativity").symbols == ["Li", "Be", "B", "C", "N", "O", "F"])
        #expect(try trend("period3", "electronegativity").symbols.last == "Cl")
        #expect(PremadeFigure.periodicTrend(series: "period9", property: "radius") == nil && PremadeFigure.periodicTrend(series: "period2", property: "mass") == nil)
    }

    @Test func periodicChartDrawsHeightsInProportionAndCirclesTheDips() throws {
        let built = try scene("periodicTrends", #"{"series": "period2", "property": "ionization"}"#)
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        let axis = try #require(built.elements.first { $0.kind == .arrow }.flatMap { Double($0.y ?? "") })
        let dots = try built.elements.filter { $0.kind == .point }.map { Point2D(x: try #require(compiled.value($0.x, values)), y: try #require(compiled.value($0.y, values))) }
        let wanted = try #require(PremadeFigure.periodicTrend(series: "period2", property: "ionization")).values
        #expect(dots.count == 8 && wanted.count == 8)
        // Heights above the axis are proportional to the energies, and the elements are evenly spaced left to right.
        let scale = (dots[0].y - axis) / wanted[0]
        for (dot, value) in zip(dots, wanted) { #expect(abs((dot.y - axis) / value - scale) < 1e-3, "\(value)") }
        for index in 1..<dots.count { #expect(abs((dots[index].x - dots[index - 1].x) - (dots[1].x - dots[0].x)) < 1e-6) }
        // Circles are on B and O, nowhere else.
        let rings = try built.elements.filter { $0.kind == .circle }.map { Point2D(x: try #require(compiled.value($0.x, values)), y: try #require(compiled.value($0.y, values))) }
        #expect(rings.count == 2)
        for ring in rings { #expect(dots.contains { $0.distance(to: ring) < 1e-6 }) }
        #expect(rings.contains { $0.distance(to: dots[2]) < 1e-6 } && rings.contains { $0.distance(to: dots[5]) < 1e-6 })
        let labels = AnimatedFigureCheck.finalLabels(built)
        for text in ["Li", "Be", "B", "C", "N", "O", "F", "Ne", "520,2", "899,5", "800,6", "1086", "1402", "1314", "2081"] { #expect(labels.contains(text), "\(text) missing in \(labels)") }
        #expect(labels.contains("1.ª energia de ionização ao longo do período") && labels.contains("1.ª energia de ionização (kJ/mol)"), "\(labels)")
        #expect(labels.contains { $0.hasPrefix("Quedas (círculos)") })
        // The order of the steps: the points come one at a time.
        let early = AnimatedFigureCheck.labels(built, at: Teach.start(1) + 0.45 * 2 + 0.1)
        #expect(early.contains("520,2") && early.contains("899,5") && early.contains("800,6") && !early.contains("1086"), "\(early)")
        // A chart without dips has one step fewer, and says why the value goes the way it does.
        let radius = try scene("periodicTrends", #"{"series": "group1", "property": "radius"}"#)
        #expect(radius.stepPlayback?.stepCount == 4 && built.stepPlayback?.stepCount == 5)
        #expect(AnimatedFigureCheck.finalLabels(radius).contains { $0.contains("aumenta") && $0.contains("níveis de energia") })
        #expect(AnimatedFigureCheck.finalLabels(radius).contains("Cs") && AnimatedFigureCheck.finalLabels(radius).contains("298"))
        let english = try #require(figure("periodicTrends", #"{"series": "period3", "property": "radius"}"#).compile(title: "t", language: "English"))
        #expect(AnimatedFigureCheck.finalLabels(english).contains { $0.contains("decreases") && $0.contains("effective nuclear charge") })
    }

    @Test func periodicTrendsRefuseWhatTheyHaveNoDataFor() {
        for json in [#"{"series": "period4", "property": "radius"}"#, #"{"series": "period2", "property": "density"}"#, #"{"series": "halogens"}"#] {
            #expect(figure("periodicTrends", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
        // Defaults: period 2 and the first ionization energy.
        #expect(figure("periodicTrends", "{}").compile(title: "t", language: "English") != nil)
    }

    // MARK: Concentration against time

    @Test func integratedRateLawsGiveTheRightHalfLives() {
        let zero = PremadeFigure.Kinetics(order: 0, rate: 0.05, initial: 1)
        let first = PremadeFigure.Kinetics(order: 1, rate: 0.1, initial: 1)
        let second = PremadeFigure.Kinetics(order: 2, rate: 0.1, initial: 1)
        // [A] has halved at the first half-life, whatever the order: t½ = [A]₀/2k, ln 2/k, 1/(k[A]₀).
        #expect(abs(zero.time(whenHalvedTimes: 1) - 10) < 1e-12 && abs(zero.concentration(at: 10) - 0.5) < 1e-12)
        #expect(abs(first.time(whenHalvedTimes: 1) - log(2) / 0.1) < 1e-12 && abs(first.concentration(at: log(2) / 0.1) - 0.5) < 1e-12)
        #expect(abs(second.time(whenHalvedTimes: 1) - 10) < 1e-12 && abs(second.concentration(at: 10) - 0.5) < 1e-12)
        // Successive half-lives: first order constant; second order doubles each time; zero order halves each time.
        for n in 1...3 {
            #expect(abs(first.halfLife(n) - log(2) / 0.1) < 1e-9, "first order: t½ is constant")
            #expect(abs(first.concentration(at: first.time(whenHalvedTimes: n)) - 1 / pow(2, Double(n))) < 1e-9)
            #expect(abs(second.concentration(at: second.time(whenHalvedTimes: n)) - 1 / pow(2, Double(n))) < 1e-9)
            #expect(abs(zero.concentration(at: zero.time(whenHalvedTimes: n)) - 1 / pow(2, Double(n))) < 1e-9)
        }
        #expect(abs(second.halfLife(2) - 2 * second.halfLife(1)) < 1e-9 && abs(second.halfLife(3) - 2 * second.halfLife(2)) < 1e-9)
        #expect(abs(zero.halfLife(2) - zero.halfLife(1) / 2) < 1e-9 && abs(zero.halfLife(3) - zero.halfLife(2) / 2) < 1e-9)
        // The straight-line forms have slope −k (orders 0 and 1) and +k (order 2).
        for kinetics in [zero, first, second] {
            let slope = (kinetics.linearized(at: 10) - kinetics.linearized(at: 0)) / 10
            #expect(abs(slope - kinetics.slope) < 1e-12)
            #expect(abs((kinetics.linearized(at: 20) - kinetics.linearized(at: 10)) / 10 - kinetics.slope) < 1e-12, "a line has one slope")
        }
        #expect(zero.slope == -0.05 && first.slope == -0.1 && second.slope == 0.1)
        // Zero order runs out at [A]₀/k; the others are shown for four half-lives.
        #expect(zero.duration == 20 && abs(first.duration - 4 * log(2) / 0.1) < 1e-9 && abs(second.duration - 150) < 1e-9)
        #expect(zero.concentration(at: 25) == 0, "never below zero")
    }

    @Test func concentrationGraphsFollowTheLawsAndTheLineIsStraight() throws {
        for (order, json) in [(0, #"{"order": 0, "k": 0.05, "A0": 1}"#), (1, #"{"order": 1, "k": 0.1, "A0": 1}"#), (2, #"{"order": 2, "k": 0.1, "A0": 1}"#)] {
            let built = try scene("concentrationTime", json)
            let kinetics = try #require(figure("concentrationTime", json).kinetics())
            let frames = PremadeFigure.kineticsFrames(kinetics)
            let time = 0.95 * (built.duration ?? 0)
            let curves = built.elements.filter { $0.kind == .curve }
            #expect(curves.count == 2, "order \(order): the curve and the line")
            let concentration = AnimatedFigureCheck.curvePoints(curves[0], built, at: time, samples: 120)
            let line = AnimatedFigureCheck.curvePoints(curves[1], built, at: time, samples: 120)
            // Each point is where the law says: back from world to chemistry through the frames.
            for point in concentration {
                let t = (point.x - frames.concentration.left) / frames.concentration.kx
                let value = frames.concentration.yLow + (point.y - frames.concentration.bottom) / frames.concentration.ky
                #expect(abs(value - kinetics.concentration(at: t)) < 2e-3 * max(1, kinetics.initial), "order \(order) at t = \(t)")
            }
            for point in line {
                let t = (point.x - frames.line.left) / frames.line.kx
                let value = frames.line.yLow + (point.y - frames.line.bottom) / frames.line.ky
                #expect(abs(value - kinetics.linearized(at: t)) < 2e-3 * max(1, abs(value)), "order \(order) line at t = \(t)")
            }
            // The right-hand graph is straight: all its segments have the same slope.
            let slopes = zip(line, line.dropFirst()).map { ($1.y - $0.y) / ($1.x - $0.x) }
            #expect(slopes.allSatisfy { abs($0 - slopes[0]) < 1e-3 }, "order \(order)")
            #expect((slopes[0] < 0) == (kinetics.slope < 0))
            // Three half-life marks, each dot at [A]₀/2, /4, /8 above its time.
            let dots = try built.elements.filter { $0.kind == .point }.map { Point2D(x: try #require(CompiledIllustration(built).value($0.x, AnimatedFigureCheck.values(at: time))),
                                                                                       y: try #require(CompiledIllustration(built).value($0.y, AnimatedFigureCheck.values(at: time)))) }
            #expect(dots.count == 3)
            for (index, dot) in dots.enumerated() {
                let t = (dot.x - frames.concentration.left) / frames.concentration.kx
                let value = frames.concentration.yLow + (dot.y - frames.concentration.bottom) / frames.concentration.ky
                #expect(abs(t - kinetics.time(whenHalvedTimes: index + 1)) < 1e-2 * kinetics.duration && abs(value - 1 / pow(2, Double(index + 1))) < 5e-3)
            }
        }
    }

    @Test func concentrationFigureWritesTheLawAndTheHalfLives() throws {
        let first = try scene("concentrationTime", #"{"order": 1, "k": 0.1, "A0": 1}"#)
        let labels = AnimatedFigureCheck.finalLabels(first)
        #expect(labels.contains("Ordem 1: v = k[A]  ·  [A] = [A]₀·e⁻ᵏᵗ"), "\(labels)")
        #expect(labels.contains { $0.contains("ln [A] em função de t é uma reta de declive −k = −0,1 s⁻¹") }, "\(labels)")
        let halves = AnimatedFigureCheck.labels(first, at: Teach.start(2) + 1.0)
        #expect(halves.contains("Meias-vidas: 6,93; 6,93; 6,93 s (meias-vidas iguais)"), "\(halves)")
        let second = try scene("concentrationTime", #"{"order": 2, "k": 0.1, "A0": 1}"#)
        #expect(AnimatedFigureCheck.labels(second, at: Teach.start(2) + 1.0).contains("Meias-vidas: 10; 20; 40 s (cada meia-vida é o dobro da anterior)"))
        #expect(AnimatedFigureCheck.finalLabels(second).contains { $0.contains("1/[A] em função de t é uma reta de declive +k = 0,1 L·mol⁻¹·s⁻¹") })
        let zero = try scene("concentrationTime", #"{"order": 0}"#)
        #expect(AnimatedFigureCheck.labels(zero, at: Teach.start(2) + 1.0).contains("Meias-vidas: 10; 5; 2,5 s (cada meia-vida é metade da anterior)"))
        #expect(AnimatedFigureCheck.finalLabels(zero).contains("Ordem 0: v = k  ·  [A] = [A]₀ − kt"))
        // Three steps, one for each thing the figure shows: the curve, the half-lives, the line.
        #expect(first.stepPlayback?.stepCount == 4)
    }

    @Test func concentrationSlidersAndRefusals() throws {
        let base = figure("concentrationTime", #"{"order": 1, "k": 0.1, "A0": 1}"#)
        #expect(base.needsParameterRecompile)
        let faster = try #require(base.mergingParameters(["k": 0.2, "A0": 1]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.labels(faster, at: Teach.start(2) + 1.0).contains("Meias-vidas: 3,47; 3,47; 3,47 s (meias-vidas iguais)"), "\(AnimatedFigureCheck.labels(faster, at: Teach.start(2) + 1.0))")
        // For a second-order reaction a bigger [A]₀ makes the half-life shorter: t½ = 1/(k[A]₀).
        let dilute = try #require(figure("concentrationTime", #"{"order": 2, "k": 0.1, "A0": 0.5}"#).kinetics()), concentrated = try #require(figure("concentrationTime", #"{"order": 2, "k": 0.1, "A0": 2}"#).kinetics())
        #expect(concentrated.halfLife(1) < dilute.halfLife(1))
        for json in [#"{}"#, #"{"order": 3}"#, #"{"order": 1, "k": -1}"#, #"{"order": 1, "A0": 0}"#, #"{"order": 1.5}"#] {
            #expect(figure("concentrationTime", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }

    // MARK: Punnett square

    @Test func gametesAndCrossesFollowMendel() throws {
        #expect(PremadeFigure.gametes(of: "Aa") == ["A", "a"] && PremadeFigure.gametes(of: "AA") == ["A", "A"])
        #expect(PremadeFigure.gametes(of: "AaBb") == ["AB", "Ab", "aB", "ab"])
        #expect(PremadeFigure.gametes(of: "aabb") == ["ab", "ab", "ab", "ab"])
        #expect(PremadeFigure.gametes(of: "Ab") == nil && PremadeFigure.gametes(of: "A") == nil && PremadeFigure.gametes(of: "AaBbCc") == nil && PremadeFigure.gametes(of: "A1") == nil)
        // Aa × Aa: 1 AA : 2 Aa : 1 aa, three dominant for one recessive.
        let monohybrid = try #require(PremadeFigure.punnettSquare(parent1: "Aa", parent2: "Aa"))
        #expect(monohybrid.cells == [["AA", "Aa"], ["Aa", "aa"]])
        #expect(monohybrid.genotypeCounts.map(\.genotype) == ["AA", "Aa", "aa"] && monohybrid.genotypeCounts.map(\.count) == [1, 2, 1])
        #expect(monohybrid.phenotypeCounts.map(\.phenotype) == ["A_", "aa"] && monohybrid.phenotypeCounts.map(\.count) == [3, 1])
        // Test cross Aa × aa: 1 : 1. AA × aa: all heterozygous.
        let testCross = try #require(PremadeFigure.punnettSquare(parent1: "Aa", parent2: "aa"))
        #expect(testCross.genotypeCounts.map(\.count) == [2, 2] && testCross.phenotypeCounts.map(\.count) == [2, 2])
        let uniform = try #require(PremadeFigure.punnettSquare(parent1: "AA", parent2: "aa"))
        #expect(uniform.genotypeCounts.map(\.genotype) == ["Aa"] && uniform.genotypeCounts.map(\.count) == [4] && uniform.phenotypeCounts.map(\.phenotype) == ["A_"])
        // Dihybrid AaBb × AaBb: nine genotypes 1 : 2 : 1 : 2 : 4 : 2 : 1 : 2 : 1 and the classical 9 : 3 : 3 : 1.
        let dihybrid = try #require(PremadeFigure.punnettSquare(parent1: "AaBb", parent2: "AaBb"))
        #expect(dihybrid.cells.count == 4 && dihybrid.cells.allSatisfy { $0.count == 4 })
        #expect(dihybrid.genotypeCounts.map(\.genotype) == ["AABB", "AABb", "AAbb", "AaBB", "AaBb", "Aabb", "aaBB", "aaBb", "aabb"])
        #expect(dihybrid.genotypeCounts.map(\.count) == [1, 2, 1, 2, 4, 2, 1, 2, 1])
        #expect(dihybrid.phenotypeCounts.map(\.phenotype) == ["A_B_", "A_bb", "aaB_", "aabb"] && dihybrid.phenotypeCounts.map(\.count) == [9, 3, 3, 1])
        #expect(dihybrid.genotypeCounts.map(\.count).reduce(0, +) == 16)
        // Every genotype has its alleles written dominant first, and the first parent supplies one allele of each gene.
        for row in dihybrid.cells.indices {
            for column in dihybrid.cells.indices {
                let cell = dihybrid.cells[row][column]
                #expect(cell.count == 4 && Array(cell)[0].lowercased() == "a" && Array(cell)[2].lowercased() == "b")
                for gene in 0..<2 {
                    let alleles = [Array(dihybrid.gametes1[row])[gene], Array(dihybrid.gametes2[column])[gene]]
                    #expect(Set(alleles.map(String.init)) == Set([String(Array(cell)[2 * gene]), String(Array(cell)[2 * gene + 1])]))
                }
            }
        }
        // Different genes in the two parents cannot be crossed.
        #expect(PremadeFigure.punnettSquare(parent1: "Aa", parent2: "Bb") == nil && PremadeFigure.punnettSquare(parent1: "Aa", parent2: "AaBb") == nil)
        // A recessive-by-recessive cross breeds true.
        let pure = try #require(PremadeFigure.punnettSquare(parent1: "aabb", parent2: "aabb"))
        #expect(pure.phenotypeCounts.map(\.phenotype) == ["aabb"] && pure.phenotypeCounts.map(\.count) == [16])
    }

    @Test func punnettFigureFillsTheGridCellByCellAndCountsTheClasses() throws {
        let built = try scene("punnettSquare", #"{"parent1": "AaBb", "parent2": "AaBb"}"#)
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("Cruzamento AaBb × AaBb  ·  gâmetas AB Ab aB ab × AB Ab aB ab"), "\(labels)")
        // The 16 genotypes in the grid are in the right cells: positions follow the gametes (row = first parent, column = second).
        let square = try #require(PremadeFigure.punnettSquare(parent1: "AaBb", parent2: "AaBb"))
        let gridLines = built.elements.filter { $0.kind == .line }
        #expect(gridLines.count == 10, "five horizontal and five vertical lines")
        let verticals = try gridLines.filter { $0.x == $0.x2 }.map { try #require(compiled.value($0.x, values)) }.sorted()
        let horizontals = try gridLines.filter { $0.y == $0.y2 }.map { try #require(compiled.value($0.y, values)) }.sorted(by: >)
        #expect(verticals.count == 5 && horizontals.count == 5)
        for row in 0..<4 {
            for column in 0..<4 {
                let x = (verticals[column] + verticals[column + 1]) / 2, y = (horizontals[row] + horizontals[row + 1]) / 2
                _ = try #require(built.elements.first { element in
                    guard element.kind == .label, element.text == square.cells[row][column], let ex = compiled.value(element.x, values), let ey = compiled.value(element.y, values) else { return false }
                    return abs(ex - x) < 1e-6 && abs(ey - y) < 1e-6
                }, "\(square.cells[row][column]) is not in cell (\(row), \(column))")
            }
        }
        // The cells come one after another, in reading order.
        func shownCells(_ time: Double) -> Int {
            let at = AnimatedFigureCheck.values(at: time)
            return built.elements.filter { $0.kind == .label && square.cells.joined().contains($0.text ?? "#") && !(["AB", "Ab", "aB", "ab"].contains($0.text ?? "")) && (compiled.value($0.visible, at) ?? 0) > 0 }.count
        }
        #expect(shownCells(Teach.start(1) - 0.1) == 0 && shownCells(Teach.start(1) + 0.19 + 1.5 * 0.15) == 3 && shownCells(0.95 * (built.duration ?? 0)) == 16)
        // The lists: every genotype and class with its fraction of the 16 cells.
        for text in ["1/16 AABB", "1/8 AABb", "1/16 AAbb", "1/8 AaBB", "1/4 AaBb", "1/8 Aabb", "1/16 aaBB", "1/8 aaBb", "1/16 aabb", "9/16 A_B_", "3/16 A_bb", "3/16 aaB_"] {
            #expect(labels.contains(text), "\(text) missing in \(labels)")
        }
        #expect(labels.contains("Genótipos") && labels.contains("Fenótipos"))
        // Cells are coloured by class: blue where every gene shows the dominant trait (9 cells), orange for aabb (1 cell), grey for the rest.
        let boxes = built.elements.filter { $0.kind == .rect }
        #expect(boxes.count == 16 && boxes.filter { $0.color == "accent" }.count == 9 && boxes.filter { $0.color == "second" }.count == 1 && boxes.filter { $0.color == "muted" }.count == 6)
        // Monohybrid: a bigger 2 × 2 grid.
        let single = try scene("punnettSquare", #"{"parent1": "Aa", "parent2": "Aa"}"#)
        let singleLabels = AnimatedFigureCheck.finalLabels(single)
        for text in ["1/4 AA", "1/2 Aa", "1/4 aa", "3/4 A_", "1/4 aa"] { #expect(singleLabels.contains(text), "\(text) missing in \(singleLabels)") }
        #expect(single.elements.filter { $0.kind == .line }.count == 6)
        // Order of the steps: grid and gametes first, then the cells, then the genotypes, finally the phenotypes.
        let early = AnimatedFigureCheck.labels(single, at: Teach.start(0) + 0.2)
        #expect(early.contains("A") && early.contains("a") && !early.contains("AA") && !early.contains("Genótipos"), "\(early)")
        #expect(single.stepPlayback?.stepCount == 5)
        let english = try #require(figure("punnettSquare", #"{"parent1": "Aa", "parent2": "aa"}"#).compile(title: "t", language: "English"))
        #expect(AnimatedFigureCheck.finalLabels(english).contains("Cross Aa × aa  ·  gametes A a × a a") && AnimatedFigureCheck.finalLabels(english).contains("Genotypes"))
    }

    @Test func punnettRefusesGenotypesItCannotCross() {
        for json in [#"{"parent1": "Aa"}"#, #"{"parent1": "Aa", "parent2": "Bb"}"#, #"{"parent1": "Ab", "parent2": "Aa"}"#, #"{"parent1": "A", "parent2": "a"}"#,
                     #"{"parent1": "AaBbCc", "parent2": "AaBbCc"}"#, #"{"parent1": "Aa", "parent2": "AaBb"}"#, #"{}"#] {
            #expect(figure("punnettSquare", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }

    // MARK: Layout: Lewis circles and Punnett lists

    @Test func lewisCirclesStandApartAndLonePairsKeepClear() throws {
        for molecule in PremadeFigure.lewisMolecules {
            let built = try scene("lewisStructure", #"{"molecule": "\#(molecule.formula)"}"#)
            let compiled = CompiledIllustration(built)
            let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
            func shown(_ element: Illustration.Element) -> Bool { (compiled.value(element.visible, values) ?? 1) > 0 }
            let circles = built.elements.filter { $0.kind == .circle && shown($0) }.compactMap { element -> (x: Double, y: Double, r: Double)? in
                guard let x = compiled.value(element.x, values), let y = compiled.value(element.y, values), let r = compiled.value(element.r, values) else { return nil }
                return (x, y, r)
            }
            #expect(circles.count == molecule.atoms.count, "\(molecule.formula): one circle per atom")
            for first in circles.indices {
                for second in circles.indices where second > first {
                    let gap = hypot(circles[first].x - circles[second].x, circles[first].y - circles[second].y) - circles[first].r - circles[second].r
                    #expect(gap >= -1e-6, "\(molecule.formula): circles \(first) and \(second) overlap by \(-gap)")
                }
                // Clear of the captions above and below.
                #expect(circles[first].y + circles[first].r <= 5.2 && circles[first].y - circles[first].r >= 0.8, "\(molecule.formula): circle \(first) reaches a caption")
            }
            // Every lone-pair dot lies well between its atom's symbol and its circle's outline.
            let dots = built.elements.filter { $0.kind == .point && shown($0) }.compactMap { element -> Point2D? in
                guard let x = compiled.value(element.x, values), let y = compiled.value(element.y, values) else { return nil }
                return Point2D(x: x, y: y)
            }
            for dot in dots {
                guard let own = circles.min(by: { hypot($0.x - dot.x, $0.y - dot.y) < hypot($1.x - dot.x, $1.y - dot.y) }) else { continue }
                let distance = hypot(own.x - dot.x, own.y - dot.y)
                #expect(distance >= 0.35, "\(molecule.formula): a lone pair touches its symbol (\(distance))")
                #expect(own.r - distance >= 0.15, "\(molecule.formula): a lone pair touches the circle (\(own.r - distance))")
            }
        }
    }

    @Test func punnettListsStandOnePerLineClearOfTheGrid() throws {
        let samples = [#"{"parent1": "AaBb", "parent2": "AaBb"}"#, #"{"parent1": "Aa", "parent2": "Aa"}"#, #"{"parent1": "Aa", "parent2": "aa"}"#, #"{"parent1": "AaBb", "parent2": "aabb"}"#]
        for json in samples {
            let built = try scene("punnettSquare", json)
            let compiled = CompiledIllustration(built)
            let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
            let grid = built.elements.filter { $0.kind == .line }
            let right = grid.compactMap { compiled.value($0.x, values) }.max() ?? 0
            // Everything of the lists: the entries (a fraction and a genotype or class) and their titles.
            var lists: [(text: String, box: LabelBoard.Box, x: Double, y: Double)] = []
            for element in built.elements where element.kind == .label {
                guard let text = element.text, (compiled.value(element.visible, values) ?? 1) > 0, let box = AnimatedFigureCheck.labelBox(element, compiled, values),
                      let x = compiled.value(element.x, values), let y = compiled.value(element.y, values) else { continue }
                if text.range(of: #"^\d+(/\d+)? "#, options: .regularExpression) != nil || ["Genótipos", "Fenótipos"].contains(text) { lists.append((text, box, x, y)) }
            }
            #expect(!lists.isEmpty, "\(json)")
            for first in lists.indices {
                #expect(lists[first].box.minX > right + 0.2, "\(json): “\(lists[first].text)” is too close to the grid (\(lists[first].box.minX) vs \(right))")
                for second in lists.indices where second > first {
                    let a = lists[first].box, b = lists[second].box
                    let shrunk = LabelBoard.Box(minX: b.minX + 0.02, maxX: b.maxX - 0.02, minY: b.minY + 0.02, maxY: b.maxY - 0.02)
                    #expect(!a.overlaps(shrunk), "\(json): “\(lists[first].text)” and “\(lists[second].text)” overlap")
                }
            }
        }
        // The dihybrid cross: one genotype and one phenotype a line, each list in order from the top.
        let built = try scene("punnettSquare", #"{"parent1": "AaBb", "parent2": "AaBb"}"#)
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        // "1/16 aabb" is both a genotype and a class, so each list is read from its own side of the picture.
        func column(_ texts: [String], from low: Double, to high: Double) throws -> [(x: Double, y: Double)] {
            try texts.map { text in
                let element = try #require(built.elements.first { element in
                    guard element.kind == .label, element.text == text, let x = compiled.value(element.x, values) else { return false }
                    return x >= low && x < high
                }, "\(text) missing")
                return (try #require(compiled.value(element.x, values)), try #require(compiled.value(element.y, values)))
            }
        }
        for (texts, low, high) in [(["1/16 AABB", "1/8 AABb", "1/16 AAbb", "1/8 AaBB", "1/4 AaBb", "1/8 Aabb", "1/16 aaBB", "1/8 aaBb", "1/16 aabb"], 6.0, 8.0),
                                   (["9/16 A_B_", "3/16 A_bb", "3/16 aaB_", "1/16 aabb"], 8.0, 10.0)] {
            let spots = try column(texts, from: low, to: high)
            #expect(Set(spots.map(\.x)).count == 1, "one column: \(spots)")
            for index in 1..<spots.count { #expect(spots[index - 1].y - spots[index].y >= 0.46, "one result a line, in order: \(texts[index])") }
        }
    }
}
