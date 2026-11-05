import Foundation
import Testing
import simd
@testable import LearnLayer

/// The 3D circuit: its colour code, layout, assembly, current dots, the capacitor's charge,
/// the routing of its ids, and the step hooks that drive it.
@Suite @MainActor
struct Circuit3DTests {

    private func circuit(_ id: String, _ params: [String: PremadeFigure.PremadeValue] = [:]) throws -> CircuitSpec {
        let spec = try #require(Figure3DSpec(premade: PremadeFigure(type: id, params: params)))
        guard case .circuit(let circuit) = spec.shape else { throw CircuitError.notACircuit }
        return circuit
    }

    private enum CircuitError: Error { case notACircuit }

    @Test func resistorBandsFollowTheColourCode() {
        #expect(ResistorBand.bands(ohms: 470) == [.yellow, .violet, .brown])
        #expect(ResistorBand.bands(ohms: 100) == [.brown, .black, .brown])
        #expect(ResistorBand.bands(ohms: 4700) == [.yellow, .violet, .red])
        #expect(ResistorBand.bands(ohms: 220) == [.red, .red, .brown])
        #expect(ResistorBand.bands(ohms: 10) == [.brown, .black, .black])
        #expect(ResistorBand.bands(ohms: 4.7) == [.yellow, .violet, .gold])
        #expect(ResistorBand.bands(ohms: 1_000_000) == [.brown, .black, .green])
        #expect(ResistorBand.bands(ohms: 0) == nil)
        #expect(ResistorBand.bands(ohms: .nan) == nil)
        #expect(ResistorBand(name: "Gray") == .grey)
    }

    @Test func theLayoutIsDeterministicAndOrthogonal() throws {
        for id in [CircuitSpec.seriesRC, CircuitSpec.parallelResistors, CircuitSpec.seriesLampSwitch] {
            let spec = try circuit(id)
            let layout = CircuitLayout(spec)
            #expect(layout == CircuitLayout(spec), "\(id)")
            #expect(layout.routes.count == spec.components.count, "\(id)")
            for (part, route) in layout.routes {
                for (a, b) in zip(route, route.dropFirst()) {
                    #expect(abs(a.x - b.x) < 1e-9 || abs(a.y - b.y) < 1e-9, "\(id) \(part)")
                }
            }
            // Every part but a wire has a body on its path.
            #expect(Set(layout.bodies.keys) == Set(spec.components.filter { $0.kind != .wire }.map(\.id)), "\(id)")
        }
        let rc = CircuitLayout(try circuit(CircuitSpec.seriesRC))
        let s = CircuitLayout.spacing
        #expect(rc.nodes == ["a": SIMD2(0, 0), "b": SIMD2(s, 0), "c": SIMD2(s, s), "d": SIMD2(0, s)])
        // Parallel resistors take different paths, the second stepped outward.
        let parallel = CircuitLayout(try circuit(CircuitSpec.parallelResistors))
        let r1 = try #require(parallel.routes["R1"]), r2 = try #require(parallel.routes["R2"])
        #expect(r1 != r2)
        #expect(r2.map(\.x).max()! > r1.map(\.x).max()!)
    }

    @Test func assemblyShowsOnlyTheFirstParts() throws {
        let spec = try circuit(CircuitSpec.seriesRC)
        let two = Circuit3DState(spec: spec, hooks: .init(assembleUpTo: 2))
        #expect(two.visible == ["B1", "R1"])
        #expect(!two.flowing && !two.charging)
        #expect(Circuit3DState(spec: spec, hooks: .init(assembleUpTo: 0)).visible.isEmpty)
        #expect(Circuit3DState(spec: spec, hooks: .init(assembleUpTo: 99)).visible == spec.components.map(\.id))
        #expect(Circuit3DState(spec: spec, hooks: nil).visible == spec.components.map(\.id))
        // A highlight only names a part already on the board.
        #expect(Circuit3DState(spec: spec, hooks: .init(highlight: "C1", assembleUpTo: 2)).highlight == nil)
        let resistor = Circuit3DState(spec: spec, hooks: .init(highlight: "R1"))
        // The current runs while a part is explained too: it is what the step is about.
        #expect(resistor.highlight == "R1" && resistor.flowing)
        let capacitor = Circuit3DState(spec: spec, hooks: .init(highlight: "C1"))
        #expect(capacitor.flowing && capacitor.charging && !capacitor.loopsCharging)
        let flow = Circuit3DState(spec: spec, hooks: .init())
        #expect(flow.flowing && !flow.charging)
        let panel = Circuit3DState(spec: spec, hooks: nil)
        #expect(panel.flowing && panel.charging && panel.loopsCharging)
    }

    @Test func dotsRunFasterWithMoreCurrent() {
        let currents = [0.001, 0.01, 0.019, 0.1, 0.3, 1, 5, 20]
        let speeds = currents.map { CircuitFlow.speed(current: $0) }
        #expect(zip(speeds, speeds.dropFirst()).allSatisfy { $0 < $1 })
        #expect(CircuitFlow.speed(current: -0.3) == CircuitFlow.speed(current: 0.3))
        let levels = currents.map { CircuitFlow.level(current: $0) }
        #expect(zip(levels, levels.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(levels.allSatisfy { (0...1).contains($0) })
    }

    @Test func noCurrentOrAnOpenSwitchMeansNoDots() throws {
        #expect(CircuitFlow.speed(current: 0) == 0)
        #expect(CircuitFlow.dotCount(length: 5, current: 0) == 0)
        #expect(CircuitFlow.dotCount(length: 5, current: 0.3) > 0)
        let closed = try circuit(CircuitSpec.seriesLampSwitch)
        #expect(closed.current(of: "L1") == 0.3)
        let open = try circuit(CircuitSpec.seriesLampSwitch, ["closed": .bool(false)])
        for part in open.components {
            #expect(open.current(of: part.id) == 0, "\(part.id)")
            #expect(CircuitFlow.dotCount(length: 5, current: open.current(of: part.id)) == 0)
        }
        // Direction is by sign, the pace by size.
        #expect(CircuitFlow.dotCount(length: 5, current: -0.3) == CircuitFlow.dotCount(length: 5, current: 0.3))
    }

    @Test func theCapacitorChargesAsOneMinusEToTheMinusTOverTau() throws {
        let tau = 2.5
        for t in [0.0, 0.5, 2.5, 5, 12.5] {
            #expect(abs(CircuitFlow.chargeFraction(time: t, tau: tau) - (1 - exp(-t / tau))) < 1e-12)
        }
        #expect(CircuitFlow.chargeFraction(time: 0, tau: tau) == 0)
        #expect(CircuitFlow.chargeFraction(time: 1, tau: 0) == 1)
        // The current dies away with the charge, so the dots slow.
        let spec = try circuit(CircuitSpec.seriesRC)
        let start = spec.current(of: "R1", chargeFraction: 0)
        let later = spec.current(of: "R1", chargeFraction: CircuitFlow.chargeFraction(time: tau, tau: tau))
        #expect(abs(later - start * exp(-1)) < 1e-12)
        #expect(CircuitFlow.speed(current: later) < CircuitFlow.speed(current: start))
        #expect(spec.current(of: "W1", chargeFraction: 1) == 0)
    }

    @Test func circuitIdsRouteToTheThreeDFigure() throws {
        for id in [CircuitSpec.seriesRC, CircuitSpec.parallelResistors, CircuitSpec.seriesLampSwitch] {
            let scene = PremadeFigure(type: id, params: [:]).compile(title: "Circuit", language: "English")
            #expect(scene != nil, "\(id)")
            #expect(Figure3DSpec(premade: scene?.premade)?.id == id)
            #expect(scene.map { CompiledIllustration($0).isDrawable } == true, "\(id)")
        }
        // The solids' ids stay as they were.
        #expect(Figure3DSpec.ids.count == 9)
        // The generic id needs a netlist.
        #expect(Figure3DSpec(premade: PremadeFigure(type: CircuitSpec.generic, params: [:])) == nil)
        let netlist = #"""
        {"nodes":["p","q"],"components":[
          {"id":"B","kind":"battery","from":"q","to":"p","value":5,"current":0.5},
          {"id":"R","kind":"resistor","from":"p","to":"q","value":10,"current":0.5,"bands":["brown","black","black"]},
          {"id":"X","kind":"diode","from":"p","to":"q"}
        ],"tau":3}
        """#
        let generic = try circuit(CircuitSpec.generic, ["netlist": .string(netlist)])
        #expect(generic.components.map(\.id) == ["B", "R"])
        #expect(generic.components[1].bands == ["brown", "black", "black"])
        #expect(generic.chargeTau == nil)
        #expect(generic.nodes == ["p", "q"])
        let object = try circuit(CircuitSpec.generic, ["components": .array([
            .object(["kind": .string("capacitor"), "from": .string("a"), "to": .string("b"), "value": .number(1e-6)]),
            .object(["kind": .string("switch"), "from": .string("b"), "to": .string("a"), "state": .string("open")]),
        ]), "charging": .bool(true)])
        #expect(object.components.map(\.id) == ["capacitor1", "switch2"])
        #expect(object.components[1].isClosed == false)
        #expect(object.chargeTau == 2.5)
        #expect(Figure3DSpec(premade: PremadeFigure(type: CircuitSpec.generic, params: ["netlist": .string("not json")])) == nil)
    }

    @Test func aCardsFigureHighlightAndAssembleStepAreParsedWhenPresent() throws {
        func card(_ json: String) throws -> ProblemSolution.Card {
            try JSONDecoder().decode(ProblemSolution.Card.self, from: Data(json.utf8))
        }
        let both = try card(#"{"title":"R","latex":"","figureHighlight":"R1","assembleStep":2,"highlight":["resistor"]}"#)
        #expect(both.figureHighlight == "R1" && both.assembleStep == 2 && both.highlight == ["resistor"])
        #expect(try card(#"{"title":"R","latex":"","assembleStep":"3"}"#).assembleStep == 3)
        #expect(try card(#"{"title":"R","latex":"","assembleStep":-1}"#).assembleStep == nil)
        #expect(try card(#"{"title":"R","latex":"","assembleStep":1.5}"#).assembleStep == nil)
        #expect(try card(#"{"title":"R","latex":"","figureHighlight":"  "}"#).figureHighlight == nil)
        let none = try card(#"{"title":"R","latex":""}"#)
        #expect(none.figureHighlight == nil && none.assembleStep == nil)
        let encoded = try JSONEncoder().encode(ProblemSolution.Card(title: "R", figureHighlight: "C1", assembleStep: 4))
        let decoded = try JSONDecoder().decode(ProblemSolution.Card.self, from: encoded)
        #expect(decoded.figureHighlight == "C1" && decoded.assembleStep == 4)
    }

    @Test func theHooksFlowThroughTheMascotsFocus() {
        let controller = MascotController()
        controller.focus(step: 0, text: "resistor", yaw: 30, highlight: "R1", assembleStep: 2)
        #expect(controller.figure3DFocus.hooks == Figure3DStepHooks(highlight: "R1", assembleUpTo: 2))
        controller.focus(step: 1)
        #expect(controller.figure3DFocus.hooks == Figure3DStepHooks())
        controller.focus(step: nil, highlight: "R1", assembleStep: 2)
        #expect(controller.figure3DFocus.hooks == nil)
        #expect(controller.focusHighlight == nil && controller.focusAssembleStep == nil)
    }
}
