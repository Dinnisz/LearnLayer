import Foundation
import Testing
@testable import LearnLayer

/// The 3D figure following the written solution: a circuit reduced as its steps reduce it,
/// read from the steps' own numbers, for any circuit (no script from a model).
@Suite
struct Figure3DStepsTests {

    private func circuit(_ json: String) throws -> CircuitSpec {
        try #require(CircuitSpec(premade: PremadeFigure.sample(CircuitSpec.generic, json)))
    }

    /// ICSE 25/26 Q1 as the app drew it (R1 = 1.5 kΩ a→n2, R2 = 1 kΩ a→m, R3 = 2 kΩ m→n2, R4 = 2 kΩ n2→b)
    /// and the three steps its solution wrote.
    @Test func theIcseQ1StepsReduceTheCircuitStepByStep() throws {
        let spec = try circuit(#"""
        {"netlist": {"terminals": ["a", "b"], "components": [
          {"id": "R1", "kind": "resistor", "from": "a", "to": "n2", "value": 1500},
          {"id": "R2", "kind": "resistor", "from": "a", "to": "m", "value": 1000},
          {"id": "R3", "kind": "resistor", "from": "m", "to": "n2", "value": 2000},
          {"id": "R4", "kind": "resistor", "from": "n2", "to": "b", "value": 2000}]}}
        """#)
        let steps = [
            #"R_{\text{série}} = 1\text{ k}\Omega + 2\text{ k}\Omega = 3\text{ k}\Omega"#,
            #"R_p = \frac{3 \times 1{,}5}{3 + 1{,}5} = \frac{4{,}5}{4{,}5} = 1\text{ k}\Omega"#,
            #"R_{ab} = R_p + 2\text{ k}\Omega = 1\text{ k}\Omega + 2\text{ k}\Omega = 3\text{ k}\Omega"#,
        ]
        let plan = CircuitReduction.plan(spec, steps: steps)
        #expect(plan == [["R2", "R3"], ["R1", "R2", "R3"], ["R1", "R2", "R3", "R4"]])
    }

    /// ICSE Q2 (Thévenin): the source is turned off, so 2 kΩ ∥ 2 kΩ then the 1 kΩ in series.
    @Test func aTheveninStepReducesWithTheSourceOff() throws {
        let spec = try circuit(#"""
        {"netlist": {"terminals": ["a", "b"], "components": [
          {"id": "R1", "kind": "resistor", "from": "t", "to": "a", "value": 1000},
          {"id": "R2", "kind": "resistor", "from": "t", "to": "b", "value": 2000},
          {"id": "I1", "kind": "current_source", "from": "t", "to": "b", "value": 0.003},
          {"id": "R3", "kind": "resistor", "from": "t", "to": "b", "value": 2000}]}}
        """#)
        let plan = CircuitReduction.plan(spec, steps: [
            #"R_{Th} = 1\text{ k}\Omega + (2\text{ k}\Omega \parallel 2\text{ k}\Omega) = 1\text{ k}\Omega + 1\text{ k}\Omega = 2\text{ k}\Omega"#,
            #"V_{Th} = -3\text{ V}"#,
        ])
        #expect(plan == [["R1", "R2", "R3"], ["R1", "R2", "R3"]])
    }

    @Test func numbersThatCombineNothingLeaveTheFigureAlone() throws {
        let spec = try circuit(#"{"components": [{"id": "R1", "kind": "resistor", "from": "a", "to": "b", "value": 100}, {"id": "R2", "kind": "resistor", "from": "b", "to": "c", "value": 200}]}"#)
        #expect(CircuitReduction.plan(spec, steps: ["I = 12 / 300 = 0,04 A", "R = 100 + 200 = 300 Ω"]) == [nil, ["R1", "R2"]])
        #expect(CircuitReduction.values(in: #"\frac{21}{13} = 1{,}6"#).contains { abs($0 - 21.0 / 13) < 1e-9 })
    }

    @Test func aSolidsStepLightsThePartItWorksWith() {
        let parts = ["region", "curve", "axis", "surface", "section"]
        #expect(Figure3DSteps.solidPart(for: "Raio de cada disco: r = √x", among: parts) == "section")
        #expect(Figure3DSteps.solidPart(for: "Rotação em torno do eixo Ox", among: parts) == "axis")
        #expect(Figure3DSteps.solidPart(for: "V = 8π", among: parts) == nil)
    }

    /// A step's join comes in two moves: the new parts lit beside the block already joined, then all joined.
    @Test func aJoinStartsFromTheStepBefore() throws {
        let spec = try circuit(#"""
        {"netlist": {"terminals": ["a", "b"], "components": [
          {"id": "R1", "kind": "resistor", "from": "a", "to": "n2", "value": 1500},
          {"id": "R2", "kind": "resistor", "from": "a", "to": "m", "value": 1000},
          {"id": "R3", "kind": "resistor", "from": "m", "to": "n2", "value": 2000},
          {"id": "R4", "kind": "resistor", "from": "n2", "to": "b", "value": 2000}]}}
        """#)
        let start = Circuit3DState(spec: spec, hooks: .init(highlight: "R1,R2,R3", join: "R2,R3"))
        #expect(start.highlighted == ["R1", "R2", "R3"] && start.merge?.ids == ["R2", "R3"])
        let lit = Circuit3DState(spec: spec, hooks: .init(highlight: "R2,R3", join: ""))
        #expect(lit.highlighted == ["R2", "R3"] && lit.merge == nil)
        let end = Circuit3DState(spec: spec, hooks: .init(highlight: "R1,R2,R3"))
        #expect(end.merge.map { abs($0.ohms - 1000) < 1e-6 } == true)
    }

    // MARK: Volumes

    @Test func integralsAreReadFromLatexAndWorkedOut() throws {
        let disc = try #require(LatexIntegral(#"V = \pi \int_{0}^{4} \left(\sqrt{x}\right)^2 \, dx = 8\pi"#))
        #expect(abs((disc.value ?? 0) - 8 * .pi) < 1e-6)
        let washer = try #require(LatexIntegral(#"V = \pi\int_0^1 \left[(x+1)^2 - (x^2+1)^2\right] dx"#))
        #expect(abs((washer.value ?? 0) - 7 * .pi / 15) < 1e-6)
        let shell = try #require(LatexIntegral(#"V = 2\pi \int_{0}^{2} x \cdot x^{2} \, dx"#))
        #expect(abs((shell.value ?? 0) - 8 * .pi) < 1e-6)
        let section = try #require(LatexIntegral(#"V = \int_0^4 \frac{\pi}{2} x \, dx"#))
        #expect(abs((section.value ?? 0) - 4 * .pi) < 1e-6)
        #expect(LatexIntegral("x = 2") == nil)
    }

    @Test func theStepThatWritesTheVolumeSendsTheSliceAlong() throws {
        let premade = PremadeFigure.sample(GenericSolid.premadeType, #"{"kind":"revolution","f":"x^2","axis":"y","a":0,"b":2}"#)
        let spec = try #require(Figure3DSpec(premade: premade))
        let plan = Figure3DSteps.plan(for: spec, steps: [
            (#"\text{Método das cascas}"#, "Escolha do método: cascas cilíndricas"),
            (#"V = 2\pi \int_{0}^{2} x \cdot x^{2} \, dx"#, "Montar a integral"),
            (#"V = 2\pi \int_{0}^{2} x^{2} \, dx"#, "Um integral errado não move nada"),
        ])
        #expect(plan[0] == "section")
        #expect(plan[1] == "sweep,section")
        #expect(plan[2] != "sweep,section")
    }
}
