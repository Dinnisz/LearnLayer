import Foundation
import Testing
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
}
