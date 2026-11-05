import Foundation
import Testing
import simd
@testable import LearnLayer

/// The app's own DC analysis of a drawn circuit and its check against the solution.
@Suite
struct Circuit3DSolveTests {

    private func circuit(_ json: String) throws -> CircuitSpec {
        let premade = PremadeFigure.sample(CircuitSpec.generic, json)
        return try #require(CircuitSpec(premade: premade))
    }

    /// ICSE 25/26 MAP45 Q1: a–1.5 kΩ–bottom, a–1 kΩ–2 kΩ–bottom, bottom–2 kΩ–b.
    private let icseQ1 = #"""
    {"netlist": {"terminals": ["a", "b"], "components": [
      {"id": "R1", "kind": "resistor", "from": "a", "to": "n1", "value": 1000},
      {"id": "R2", "kind": "resistor", "from": "n1", "to": "n2", "value": 2000},
      {"id": "R3", "kind": "resistor", "from": "a", "to": "n2", "value": 1500},
      {"id": "R4", "kind": "resistor", "from": "n2", "to": "b", "value": 2000}]}}
    """#

    @Test func theIcseQ1ResistanceIsThreeKilohms() throws {
        let spec = try circuit(icseQ1)
        #expect(spec.terminals == ["a", "b"])
        let r = try #require(CircuitSolver.equivalentResistance(spec, between: "a", and: "b"))
        #expect(abs(r - 3000) < 0.01)
    }

    @Test func theAnswerAgreesOrTheFigureIsRefused() throws {
        let spec = try circuit(icseQ1)
        #expect(CircuitCheck.verdict(spec, answer: "(C) R_ab = 3 kΩ") == .keep)
        #expect(CircuitCheck.verdict(spec, answer: "R_{ab} = 3\\,\\text{k}\\Omega") == .keep)
        #expect(CircuitCheck.verdict(spec, answer: "𝑅𝑎𝑏 = 3 𝑘Ω") == .keep)
        #expect(CircuitCheck.verdict(spec, answer: "R_ab = 21/13 kΩ") == .refuse)
        #expect(CircuitCheck.verdict(spec, answer: "C") == .keep)
    }

    @Test func valuesWrittenInKilohmsAreRescaled() throws {
        let inKilohms = icseQ1.replacingOccurrences(of: "000", with: "").replacingOccurrences(of: "1500", with: "1.5")
        let spec = try circuit(inKilohms)
        #expect(CircuitCheck.verdict(spec, answer: "R_ab = 3 kΩ") == .rescaled(1000))
        let premade = try #require(CircuitCheck.reconcile(PremadeFigure.sample(CircuitSpec.generic, inKilohms), answer: "R_ab = 3 kΩ"))
        let fixed = try #require(CircuitSpec(premade: premade))
        #expect(fixed.components.first { $0.id == "R3" }?.value == 1500)
        #expect(fixed.terminals == ["a", "b"])
    }

    @Test func ohmsAreReadFromAnswers() {
        #expect(CircuitCheck.ohms(in: "R = 21/13 kΩ").first.map { abs($0 - 21000.0 / 13) < 1e-6 } == true)
        #expect(CircuitCheck.ohms(in: "6,5 kΩ") == [6500])
        #expect(CircuitCheck.ohms(in: "470 ohms") == [470])
        #expect(CircuitCheck.ohms(in: "I = 3 mA").isEmpty)
    }

    @Test func theAppSolvesTheCurrents() throws {
        // 9 V across 100 Ω and 200 Ω in parallel, with 100 Ω in series: I = 9 / (100 + 66.7) = 54 mA.
        let spec = try circuit(#"""
        {"components": [
          {"id": "B1", "kind": "battery", "from": "d", "to": "a", "value": 9, "current": 5},
          {"id": "R1", "kind": "resistor", "from": "a", "to": "b", "value": 100},
          {"id": "R2", "kind": "resistor", "from": "b", "to": "d", "value": 100},
          {"id": "R3", "kind": "resistor", "from": "b", "to": "d", "value": 200}]}
        """#)
        let total = 9 / (100 + 200.0 / 3)
        #expect(abs(spec.current(of: "B1") - total) < 1e-6)
        #expect(abs(spec.current(of: "R1") - total) < 1e-6)
        #expect(abs(spec.current(of: "R2") - total * 2 / 3) < 1e-6)
        #expect(abs(spec.current(of: "R3") - total / 3) < 1e-6)
    }

    @Test func aCurrentSourceAndACoilAreUnderstood() throws {
        // ICSE Q2: 2 kΩ ∥ 3 mA ∥ 2 kΩ, then 1 kΩ to a; b at the bottom. R_th = 1 kΩ + 1 kΩ = 2 kΩ.
        let spec = try circuit(#"""
        {"netlist": {"terminals": ["a", "b"], "components": [
          {"id": "R1", "kind": "resistor", "from": "t", "to": "b", "value": 2000},
          {"id": "I1", "kind": "current_source", "from": "t", "to": "b", "value": 0.003},
          {"id": "R2", "kind": "resistor", "from": "t", "to": "b", "value": 2000},
          {"id": "R3", "kind": "resistor", "from": "t", "to": "a", "value": 1000}]}}
        """#)
        #expect(spec.components.contains { $0.kind == .currentSource })
        let r = try #require(CircuitSolver.equivalentResistance(spec, between: "a", and: "b"))
        #expect(abs(r - 2000) < 0.01)
        let coil = try circuit(#"{"components": [{"id": "L1", "kind": "coil", "from": "a", "to": "b", "value": 0.01}]}"#)
        #expect(coil.components.first?.kind == .inductor)
    }

    @Test func unjoinedTerminalsHaveNoResistance() throws {
        let spec = try circuit(#"{"netlist": {"terminals": ["a", "b"], "components": [{"id": "R1", "kind": "resistor", "from": "a", "to": "c", "value": 10}, {"id": "R2", "kind": "resistor", "from": "b", "to": "d", "value": 10}]}}"#)
        #expect(CircuitSolver.equivalentResistance(spec, between: "a", and: "b") == nil)
        #expect(CircuitCheck.verdict(spec, answer: "R = 20 Ω") == .refuse)
    }

    /// ICSE Q2 as Haiku drew it, its source pointing up: the answer's V_Th = −3 V turns it round.
    @Test func theTheveninVoltageIsCheckedAndTheOneSourceTurned() throws {
        let json = #"""
        {"netlist": {"terminals": ["a", "b"], "components": [
          {"id": "R1", "kind": "resistor", "from": "a", "to": "t", "value": 1000},
          {"id": "R2", "kind": "resistor", "from": "t", "to": "b", "value": 2000},
          {"id": "R3", "kind": "resistor", "from": "t", "to": "b", "value": 2000},
          {"id": "I1", "kind": "current_source", "from": "b", "to": "t", "value": 0.003}]}}
        """#
        let spec = try circuit(json)
        let open = try #require(CircuitSolver.openCircuitVoltage(spec, between: "a", and: "b"))
        #expect(abs(open - 3) < 1e-9)
        #expect(CircuitCheck.verdict(spec, answer: "(B) R_Th = 2 kΩ e V_Th = 3 V") == .keep)
        #expect(CircuitCheck.verdict(spec, answer: "(B) R_Th = 2 kΩ e V_Th = −3 V") == .flipSource)
        #expect(CircuitCheck.verdict(spec, answer: "R_Th = 2 kΩ e V_Th = 9 V") == .refuse)
        let fixed = try #require(CircuitCheck.reconcile(PremadeFigure.sample(CircuitSpec.generic, json), answer: "V_Th = −3 V, R_Th = 2 kΩ"))
        let turned = try #require(CircuitSpec(premade: fixed))
        #expect(abs((CircuitSolver.openCircuitVoltage(turned, between: "a", and: "b") ?? 0) + 3) < 1e-9)
        #expect(CircuitCheck.volts(in: "V_{Th} = -3\\,\\text{V}") == [-3])
    }

    /// Round 12: the ring put 1 kΩ on top of 1.5 kΩ and ran a wire from a to b.
    @Test func theIcseQ1BoardHasNoPartOnAnotherAndNoWireThroughANode() throws {
        let spec = try circuit(#"""
        {"netlist": {"terminals": ["a", "b"], "components": [
          {"id": "R1", "kind": "resistor", "from": "a", "to": "n2", "value": 1500},
          {"id": "R2", "kind": "resistor", "from": "a", "to": "m", "value": 1000},
          {"id": "R3", "kind": "resistor", "from": "m", "to": "n2", "value": 2000},
          {"id": "R4", "kind": "resistor", "from": "n2", "to": "b", "value": 2000}]}}
        """#)
        let start = Date()
        let placement = CircuitPlacement.best(spec)
        #expect(Date().timeIntervalSince(start) < 0.1)
        var edges: [Set<String>] = []
        for part in spec.components { edges.append([part.from, part.to]) }
        let score = try #require(CircuitPlacement.score(placement.cells, edges: edges, terminals: ["a", "b"]))
        #expect(score.0 < 100)
        let layout = CircuitLayout(spec)
        // Bodies apart from one another.
        let centres = layout.bodies.values.map(\.center)
        for (i, c) in centres.enumerated() {
            for d in centres[(i + 1)...] { #expect(simd_distance(c, d) > 0.5) }
        }
    }

    @Test func sixNodesAreLaidOutQuickly() throws {
        let spec = try circuit(#"""
        {"components": [
          {"id": "B1", "kind": "battery", "from": "f", "to": "a", "value": 9},
          {"id": "R1", "kind": "resistor", "from": "a", "to": "b", "value": 100},
          {"id": "R2", "kind": "resistor", "from": "b", "to": "c", "value": 100},
          {"id": "R3", "kind": "resistor", "from": "c", "to": "d", "value": 100},
          {"id": "R4", "kind": "resistor", "from": "d", "to": "e", "value": 100},
          {"id": "R5", "kind": "resistor", "from": "e", "to": "f", "value": 100},
          {"id": "R6", "kind": "resistor", "from": "b", "to": "e", "value": 100}]}
        """#)
        let start = Date()
        _ = CircuitLayout(spec)
        #expect(Date().timeIntervalSince(start) < 0.1)
    }

    /// Round 12, ICSE Q3: the ground node joins three branches; no wire may end on the battery.
    @Test func theIcseQ3BoardHasNoWireOnAnotherPart() throws {
        let spec = try circuit(#"""
        {"components": [
          {"id": "V1", "kind": "battery", "from": "0", "to": "n1", "value": 20},
          {"id": "R2", "kind": "resistor", "from": "n1", "to": "n2", "value": 75000},
          {"id": "R4", "kind": "resistor", "from": "n2", "to": "0", "value": 50000},
          {"id": "R3", "kind": "resistor", "from": "n2", "to": "n3", "value": 50000},
          {"id": "L5", "kind": "inductor", "from": "n3", "to": "0", "value": 0.01}]}
        """#)
        let placement = CircuitPlacement.best(spec)
        let edges = spec.components.map { Set([$0.from, $0.to]) }
        let score = try #require(CircuitPlacement.score(placement.cells, edges: edges, terminals: []))
        #expect(score.0 < 100)
    }

    /// Round 12, ICSE Q2: three parts in parallel between t and b sit between aligned nodes.
    @Test func parallelBranchesAreBetweenAlignedNodes() throws {
        let spec = try circuit(#"""
        {"netlist": {"terminals": ["a", "b"], "components": [
          {"id": "R1", "kind": "resistor", "from": "t", "to": "a", "value": 1000},
          {"id": "R2", "kind": "resistor", "from": "t", "to": "b", "value": 2000},
          {"id": "I1", "kind": "current_source", "from": "t", "to": "b", "value": 0.003},
          {"id": "R3", "kind": "resistor", "from": "t", "to": "b", "value": 2000}]}}
        """#)
        let layout = CircuitLayout(spec)
        let t = try #require(layout.nodes["t"]), b = try #require(layout.nodes["b"])
        #expect(abs(t.x - b.x) < 1e-9 || abs(t.y - b.y) < 1e-9)
        #expect(Set(layout.bodies.keys) == ["R1", "R2", "I1", "R3"])
    }

    /// A lesson beat that joins resistors: the app works out the equivalent between the two nodes
    /// where the group meets the rest (ICSE Q1: 1 kΩ + 2 kΩ in series, then ∥ 1.5 kΩ).
    @Test func joinedResistorsShowTheirEquivalent() throws {
        let spec = try circuit(icseQ1)
        #expect(CircuitMerge.ids(in: "R1, R2") == ["R1", "R2"])
        #expect(CircuitMerge.ids(in: "R1+R2+R1") == ["R1", "R2"])
        let series = try #require(CircuitMerge(spec: spec, ids: ["R1", "R2"]))
        #expect(abs(series.ohms - 3000) < 1e-6)
        let block = try #require(CircuitMerge(spec: spec, ids: ["R1", "R2", "R3"]))
        #expect(abs(block.ohms - 1000) < 1e-6)
        let all = try #require(CircuitMerge(spec: spec, ids: ["R1", "R2", "R3", "R4"]))
        #expect(abs(all.ohms - 3000) < 1e-6)
        // R1 and R4 do not meet the rest at two nodes: no join, only a highlight.
        #expect(CircuitMerge(spec: spec, ids: ["R1", "R4"]) == nil)
        let state = Circuit3DState(spec: spec, hooks: .init(highlight: "R1,R2"))
        #expect(state.highlighted == ["R1", "R2"] && state.merge?.ids == ["R1", "R2"])
        #expect(state.flowing == (spec.components.count == state.visible.count))
    }
}
