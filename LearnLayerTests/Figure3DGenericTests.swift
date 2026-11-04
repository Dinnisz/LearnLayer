import Foundation
import Testing
import simd
@testable import LearnLayer

/// The 3D figures the model describes by their equations (premade `solid3d`): the safe
/// formula reader, each kind's geometry, the checks that send a figure back to 2D, and the
/// parts the mascot points at.
@Suite @MainActor
struct Figure3DGenericTests {

    private func solid(_ json: String) -> GenericSolid? {
        let premade = PremadeFigure.sample(GenericSolid.premadeType, json)
        guard case .generic(let solid)? = Figure3DSpec(premade: premade)?.shape else { return nil }
        return solid
    }

    private func built(_ json: String) throws -> GenericSolidBuilder.Built {
        let found = try #require(solid(json))
        return try #require(GenericSolidBuilder.build(found))
    }

    // MARK: Formulas

    @Test func precedenceAndPowers() throws {
        let f = try #require(SafeFormula("1 + 2*x^2 - -3", variables: ["x"]))
        #expect(f.value(x: 2) == 12)
        let g = try #require(SafeFormula("2^3^2", variables: []))
        #expect(g.value([:]) == 512)
        let h = try #require(SafeFormula("-x^2", variables: ["x"]))
        #expect(h.value(x: 3) == -9)
    }

    @Test func functionsAndConstants() throws {
        let f = try #require(SafeFormula("sqrt(x) + sin(pi/2) + ln(e) + abs(-2) + exp(0) + cos(0) + tan(0) + log(100)", variables: ["x"]))
        #expect(abs(f.value(x: 4) - (2 + 1 + 1 + 2 + 1 + 1 + 0 + 2)) < 1e-12)
    }

    @Test func aPortugueseDecimalCommaReadsAsAPoint() throws {
        #expect(try #require(SafeFormula("0,5x^2", variables: ["x"])).value(x: 2) == 2)
        #expect(try #require(SafeFormula("y = 1,25", variables: [])).value([:]) == 1.25)
    }

    @Test func anythingButMathsIsRejected() {
        for text in ["system(x)", "x; rm -rf /", "`ls`", "x\"", "$(x)", "x[0]", "x == 1", "a + x", "{x}",
                     "import Foundation", String(repeating: "x+", count: 100) + "x", String(repeating: "(", count: 20) + "x" + String(repeating: ")", count: 20)] {
            #expect(SafeFormula(text, variables: ["x"]) == nil, "\(text)")
        }
        #expect(SafeFormula("x + y", variables: ["x"]) == nil)
        #expect(SafeFormula("", variables: ["x"]) == nil)
        #expect(SafeFormula("2 +", variables: ["x"]) == nil)
    }

    @Test func undefinedValuesAreNaNNeverInfinite() throws {
        let f = try #require(SafeFormula("1/x", variables: ["x"]))
        #expect(f.value(x: 0).isNaN)
        #expect(try #require(SafeFormula("sqrt(x)", variables: ["x"])).value(x: -1).isNaN)
    }

    // MARK: Kinds

    @Test func revolutionAboutOxHasTheRightRadius() throws {
        let figure = try built(#"{"kind":"revolution","f":"sqrt(x)","axis":"x","a":0,"b":4}"#)
        #expect(figure.order == ["region", "curve", "axis", "surface", "ends", "section"])
        let surface = try #require(figure.pieces.first { $0.name == "surface" }?.mesh)
        #expect(surface.rows == GenericSolidBuilder.curveSamples + 1)
        #expect(surface.columns == GenericSolidBuilder.turnSamples + 1)
        // Radius 2 at x = 4 on a length of 4: as tall (−2…2) as it is long, same scale on both.
        let xs = surface.positions.map(\.x), ys = surface.positions.map(\.y)
        let length = xs.max()! - xs.min()!, height = ys.max()! - ys.min()!
        #expect(abs(height / length - 1) < 0.01)
    }

    @Test func aWasherAboutALineHasAHole() throws {
        let figure = try built(#"{"kind":"revolution","f":"x","g":"x^2","axis":"x","k":-1,"a":0,"b":1}"#)
        #expect(figure.order.contains("inner"))
        #expect(figure.order.contains("curve2"))
    }

    @Test func aShellAboutOyIsUpright() throws {
        let figure = try built(#"{"kind":"revolution","f":"x^2","axis":"y","a":0,"b":2}"#)
        let surface = try #require(figure.pieces.first { $0.name == "surface" }?.mesh)
        // Every ring is level (same scene y).
        for i in 0..<surface.rows {
            let row = surface.positions[(i * surface.columns)..<((i + 1) * surface.columns)]
            #expect(row.allSatisfy { abs($0.y - row.first!.y) < 1e-4 })
        }
    }

    @Test func aRegionCrossingItsAxisFallsBackTo2D() {
        #expect(solid(#"{"kind":"revolution","f":"sin(x)","axis":"x","a":0,"b":6.28}"#) == nil)
        #expect(solid(#"{"kind":"revolution","f":"x","axis":"y","k":1,"a":0,"b":2}"#) == nil)
    }

    @Test func surfaceGridIsBoundedAndCentred() throws {
        let figure = try built(#"{"kind":"surface","z":"x^2+y^2","x":[-2,2],"y":[-2,2]}"#)
        let mesh = try #require(figure.pieces.first { $0.name == "surface" }?.mesh)
        #expect(mesh.rows * mesh.columns <= 200 * 200)
        #expect(mesh.finiteFraction == 1)
        #expect(mesh.positions.allSatisfy { simd_reduce_max(simd_abs($0)) <= 2.01 })
    }

    @Test func aPoleIsLeftOutNotDrawnAsASpike() throws {
        let figure = try built(#"{"kind":"surface","z":"1/(x^2+y^2)","x":[-1,1],"y":[-1,1]}"#)
        let mesh = try #require(figure.pieces.first { $0.name == "surface" }?.mesh)
        #expect(mesh.finiteFraction < 1)
        #expect(mesh.finiteFraction >= GenericSolidBuilder.minimumDefined)
    }

    @Test func parametricTorusAndBoundedAndSections() throws {
        _ = try built(#"{"kind":"parametric","x":"(2+0.7cos(v))cos(u)","y":"(2+0.7cos(v))sin(u)","z":"0.7sin(v)","u":[0,6.2832],"v":[0,6.2832]}"#)
        let tetra = try built(#"{"kind":"bounded","top":"6-2x-3y","x":[0,3],"ylow":"0","yhigh":"2-2x/3"}"#)
        #expect(tetra.order == ["region", "surface", "inner", "ends"])
        let sections = try built(#"{"kind":"sections","f":"sqrt(x)","g":"-sqrt(x)","a":0,"b":4,"section":"semicircle"}"#)
        #expect(sections.order == ["region", "curve", "curve2", "surface", "section"])
    }

    @Test func topUnderBottomFallsBackTo2D() {
        #expect(solid(#"{"kind":"bounded","top":"x","bottom":"1","x":[0,2],"y":[0,1]}"#) == nil)
    }

    @Test func boundsAndBadParamsFallBack() {
        #expect(solid(#"{"kind":"surface","z":"x","x":[0,1e9],"y":[0,1]}"#) == nil)
        #expect(solid(#"{"kind":"surface","z":"x","x":[1,1],"y":[0,1]}"#) == nil)
        #expect(solid(#"{"kind":"blob","z":"x"}"#) == nil)
        #expect(solid(#"{"kind":"surface","z":"exec(x)","x":[0,1],"y":[0,1]}"#) == nil)
        #expect(solid(#"{"kind":"revolution","f":"1/(x-x)","a":0,"b":1}"#) == nil)
    }

    @Test func planesAreCutPlanes() throws {
        let figure = try built(#"{"kind":"parametric","x":"2sin(v)cos(u)","y":"2sin(v)sin(u)","z":"2cos(v)","u":[0,6.2832],"v":[0,3.1416],"planes":[{"z":1}]}"#)
        #expect(figure.order.last == "cutPlane")
    }

    @Test func buildingIsFast() throws {
        let start = Date()
        _ = try built(#"{"kind":"surface","z":"sin(x)*cos(y)+sqrt(x^2+y^2)","x":[-3,3],"y":[-3,3]}"#)
        #expect(Date().timeIntervalSince(start) < 0.1 * 3) // init builds once to check, then again here
    }

    // MARK: Mascot hooks

    @Test func theMascotHighlightsAndAssemblesNamedParts() throws {
        let washer = try #require(solid(#"{"kind":"revolution","f":"x","g":"x^2","axis":"x","a":0,"b":1}"#))
        let controller = GenericFigure3DController(solid: washer)
        #expect(!controller.isEmpty)
        #expect(controller.part(named: "washer") == "section")
        #expect(controller.part(named: "disc") == "section")
        #expect(controller.part(named: "R1") == nil)
        controller.apply(hooks: Figure3DStepHooks(highlight: "washer", assembleUpTo: 2), reduceMotion: true)
        controller.apply(hooks: nil, reduceMotion: true)
    }

    @Test func theFixedIdsStillWork() {
        #expect(Figure3DSpec(premade: PremadeFigure(type: "solid_cone", params: [:])) != nil)
        #expect(Figure3DSpec(premade: PremadeFigure(type: GenericSolid.premadeType, params: [:])) == nil)
    }

    // MARK: Volume against the answer

    @Test func theVolumeOfEachRound10SolidMatchesItsAnswer() throws {
        let washer = try #require(solid(#"{"kind":"revolution","f":"x","g":"x^2","axis":"x","k":-1,"a":0,"b":1}"#))
        #expect(abs((SolidCheck.volume(washer) ?? 0) - 7 * .pi / 15) < 1e-6)
        #expect(SolidCheck.agrees(washer, answer: "V = 7π/15 (unidades de volume)") == true)
        let shell = try #require(solid(#"{"kind":"revolution","f":"x^2","axis":"y","a":0,"b":2}"#))
        #expect(SolidCheck.agrees(shell, answer: "V = 8π (≈ 25,13 unidades de volume)") == true)
        let tetra = try #require(solid(#"{"kind":"bounded","top":"6-2x-3y","x":[0,3],"ylow":"0","yhigh":"(6-2x)/3"}"#))
        #expect(abs((SolidCheck.volume(tetra) ?? 0) - 6) < 1e-3)
        let semicircles = try #require(solid(#"{"kind":"sections","f":"sqrt(x)","g":"-sqrt(x)","a":0,"b":4,"section":"semicircle"}"#))
        #expect(SolidCheck.agrees(semicircles, answer: "V = 4\\pi") == true)
    }

    @Test func aSolidTurnedAboutTheWrongAxisOrMissingACurveIsRefused() throws {
        // Round 10: y = x² about Oy drawn about Ox (32π/5), and the washer drawn without g or its line.
        let aboutOx = try #require(solid(#"{"kind":"revolution","f":"x^2","axis":"x","a":0,"b":2}"#))
        #expect(SolidCheck.agrees(aboutOx, answer: "V = 8π") == false)
        let noWasher = try #require(solid(#"{"kind":"revolution","f":"x","axis":"x","a":0,"b":1}"#))
        #expect(SolidCheck.agrees(noWasher, answer: "V = 7π/15") == false)
        #expect(SolidCheck.agrees(noWasher, answer: "Ver os passos") == nil)
    }

    @Test func answerValuesAreRead() {
        #expect(SolidCheck.values(in: "V = 8π ≈ 25,13 unidades de volume").contains { abs($0 - 8 * .pi) < 1e-9 })
        #expect(SolidCheck.values(in: "V = \\frac{7\\pi}{15}").contains { abs($0 - 7 * .pi / 15) < 1e-9 })
        #expect(SolidCheck.values(in: "V = 6 cubic units.") == [6])
    }

    @Test func theStatementsAxisRepairsARevolution() throws {
        #expect(SolidCheck.axis(in: "Calcule o volume do sólido obtido pela rotação, em torno do eixo Oy, da região") == .vertical(0))
        #expect(SolidCheck.axis(in: "obtido pela rotação, em torno da reta y = −1, da região") == .horizontal(-1))
        #expect(SolidCheck.axis(in: "rotating the region about the line x = 2") == .vertical(2))
        #expect(SolidCheck.axis(in: "em torno do eixo Ox") == .horizontal(0))
        #expect(SolidCheck.axis(in: "Calcule a área.") == nil)
        let aboutOx = try #require(solid(#"{"kind":"revolution","f":"x^2","a":0,"b":2}"#))
        let statement = "Calcule o volume do sólido obtido pela rotação, em torno do eixo Oy, da região limitada por y = x^2, pelo eixo Ox e pela reta x = 2."
        let fixed = try #require(SolidCheck.repaired(aboutOx, statement: statement, answer: "V = 8π"))
        #expect(fixed.kind == .revolution(f: SafeFormula("x^2", variables: ["x"])!, g: nil, axis: .vertical(0), a: 0, b: 2))
        #expect(fixed.premade.flatMap { GenericSolid(params: $0.params) } == fixed)
        // Turning it does not make 5π: no repair.
        #expect(SolidCheck.repaired(aboutOx, statement: statement, answer: "V = 5π") == nil)
    }
}
