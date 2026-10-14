import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor struct PremadeFigureMultivariableTests {
    private func figure(_ type: String, _ json: String) -> PremadeFigure { PremadeFigure.sample(type, json) }
    private let centre = Point2D(x: 5.3, y: 3.175)

    private func segmentEnds(_ scene: Illustration, color: String) -> [Segment2D] {
        let compiled = CompiledIllustration(scene)
        return scene.elements.filter { $0.kind == .line && $0.color == color }.compactMap { element in
            guard let x1 = compiled.value(element.x, [:]), let y1 = compiled.value(element.y, [:]),
                  let x2 = compiled.value(element.x2, [:]), let y2 = compiled.value(element.y2, [:]) else { return nil }
            return Segment2D(x1: x1, y1: y1, x2: x2, y2: y2)
        }
    }

    @Test func contourOfACircleLiesOnTheCircle() throws {
        let field = try #require(PlottedField("x^2+y^2"))
        let segments = PremadeFigure.contourSegments(field, level: 4, xLow: -3, xHigh: 3, yLow: -3, yHigh: 3)
        #expect(segments.count > 40)
        for segment in segments {
            #expect(abs(hypot(segment.x1, segment.y1) - 2) < 0.02)
            #expect(abs(hypot(segment.x2, segment.y2) - 2) < 0.02)
        }
        #expect(PremadeFigure.contourSegments(field, level: 100, xLow: -3, xHigh: 3, yLow: -3, yHigh: 3).isEmpty)
        // The zero level of x² − y² is the two diagonals, through the saddle.
        let saddle = try #require(PlottedField("x*y"))
        let cross = PremadeFigure.contourSegments(saddle, level: 0.5, xLow: -3, xHigh: 3, yLow: -3, yHigh: 3)
        for segment in cross { #expect(abs(segment.x1 * segment.y1 - 0.5) < 0.03) }
    }

    @Test func levelCurvesAreRevealedOneLevelAtATime() throws {
        let scene = try #require(AnimatedFigureCheck.scene(figure("levelCurves", #"{"f": "x^2-y^2", "levels": [-4, -1, 0, 1, 4]}"#)))
        #expect(AnimatedFigureCheck.finalLabels(scene).contains("f(x, y) = −4; −1; 0; 1; 4"))
        let compiled = CompiledIllustration(scene)
        let duration = scene.duration ?? 0
        func visibleStrokes(_ fraction: Double) -> Int {
            scene.elements.filter { $0.kind == .line && $0.color == "accent" && (compiled.value($0.visible, AnimatedFigureCheck.values(at: fraction * duration)) ?? 0) > 0 }.count
        }
        #expect(visibleStrokes(0.1) < visibleStrokes(0.4))
        #expect(visibleStrokes(0.4) < visibleStrokes(0.8))
        #expect(PremadeFigure.sample("levelCurves", #"{"f": "5"}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func gradientPointsUphillAndAcrossTheLevelCurves() throws {
        let paraboloid = try #require(PlottedField("x^2+y^2"))
        #expect(PremadeFigure.gradient(paraboloid, at: 1, 2) == Point2D(x: 2, y: 4))
        #expect(PremadeFigure.gradient(try #require(PlottedField("x*y")), at: 3, 4) == Point2D(x: 4, y: 3))
        let bowl = try #require(PlottedField("-(x^2+y^2)/4"))
        let path = PremadeFigure.gradientAscent(bowl, from: Point2D(x: 2.5, y: -2), length: 0.2, steps: 40, xLow: -3, xHigh: 3, yLow: -3, yHigh: 3)
        #expect(path.count > 10)
        let heights = path.map { bowl.value($0.x, $0.y) }
        #expect(heights == heights.sorted())
        // Arrows are parallel to the radius: ∇(x² + y²) = 2(x, y).
        let scene = try #require(AnimatedFigureCheck.scene(figure("gradientField", #"{"f": "x^2+y^2"}"#)))
        let compiled = CompiledIllustration(scene)
        let arrows = scene.elements.filter { $0.kind == .arrow && $0.color == "second" }
        #expect(arrows.count == 54)
        for arrow in arrows {
            guard let x1 = compiled.value(arrow.x, [:]), let y1 = compiled.value(arrow.y, [:]),
                  let x2 = compiled.value(arrow.x2, [:]), let y2 = compiled.value(arrow.y2, [:]) else { continue }
            let ux = x2 - x1, uy = y2 - y1
            let mx = (x1 + x2) / 2 - centre.x, my = (y1 + y2) / 2 - centre.y
            let cross = abs(ux * my - uy * mx) / (hypot(ux, uy) * hypot(mx, my))
            #expect(cross < 0.01)
            #expect(ux * mx + uy * my > 0)
        }
    }

    @Test func rotationFieldIsTangentAndItsFlowCircles() throws {
        let p = try #require(PlottedField("-y")), q = try #require(PlottedField("x"))
        let samples = PremadeFigure.vectorSamples(p, q, xLow: -3, xHigh: 3, yLow: -3, yHigh: 3, columns: 11, rows: 5)
        #expect(samples.count == 55)
        for sample in samples {
            #expect(abs(sample.x * sample.dx + sample.y * sample.dy) < 1e-12)
            #expect(abs(hypot(sample.dx, sample.dy) - hypot(sample.x, sample.y)) < 1e-12)
        }
        #expect(samples.contains(VectorSample(x: 0, y: 0, dx: 0, dy: 0)))
        let path = PremadeFigure.flowPath(p, q, from: Point2D(x: 1, y: 0), length: 0.1, steps: 70, xLow: -3, xHigh: 3, yLow: -3, yHigh: 3)
        #expect(path.count == 71)
        #expect(path.allSatisfy { abs(hypot($0.x, $0.y) - 1) < 1e-3 })
        let scene = try #require(AnimatedFigureCheck.scene(figure("vectorField2D", #"{"P": "-y", "Q": "x"}"#)))
        #expect(scene.elements.filter { $0.kind == .arrow && $0.color == "white" }.count == 54)
        // The moving dot keeps its distance from the centre, to within the polygon's sagitta.
        let compiled = CompiledIllustration(scene)
        let dot = try #require(scene.elements.first { $0.kind == .point })
        var radii: [Double] = []
        for fraction in [0.2, 0.35, 0.5, 0.65, 0.8] {
            let values = AnimatedFigureCheck.values(at: fraction * (scene.duration ?? 0))
            if let x = compiled.value(dot.x, values), let y = compiled.value(dot.y, values) { radii.append(hypot(x - centre.x, y - centre.y)) }
        }
        let widest = radii.max() ?? 0
        #expect(radii.count == 5 && (radii.min() ?? 0) > widest * 0.98)
    }

    @Test func doubleIntegralsOfSimpleRegions() throws {
        let one = try #require(PlottedField("1"))
        let square = try #require(PlottedFunction("x^2")), line = try #require(PlottedFunction("x"))
        let area = try #require(PremadeFigure.doubleIntegral(one, lower: square, upper: line, a: 0, b: 1))
        #expect(abs(area - 1.0 / 6) < 1e-9)
        let sum = try #require(PlottedField("x+y"))
        let zero = try #require(PlottedFunction("0")), unit = try #require(PlottedFunction("1"))
        #expect(abs((PremadeFigure.doubleIntegral(sum, lower: zero, upper: unit, a: 0, b: 1) ?? 0) - 1) < 1e-9)
        let product = try #require(PlottedField("x*y"))
        #expect(abs((PremadeFigure.doubleIntegral(product, lower: zero, upper: line, a: 0, b: 1) ?? 0) - 0.125) < 1e-9)
        let scene = try #require(AnimatedFigureCheck.scene(figure("doubleIntegralRegion", #"{"lower": "x^2", "upper": "x", "a": 0, "b": 1}"#)))
        #expect(AnimatedFigureCheck.finalLabels(scene).contains("Área = 0,167"))
        let weighted = try #require(AnimatedFigureCheck.scene(figure("doubleIntegralRegion", #"{"lower": "x^2", "upper": "x", "a": 0, "b": 1, "integrand": "x+y"}"#)))
        #expect(AnimatedFigureCheck.finalLabels(weighted).contains("∬ f dA = 0,15"))
        #expect(PremadeFigure.sample("doubleIntegralRegion", #"{"lower": "x", "upper": "x^2", "a": 0, "b": 1}"#).compile(title: "t", language: "English") == nil)
        // The strips sweep from left to right.
        let strips = scene.elements.filter { $0.kind == .rect }
        let compiled = CompiledIllustration(scene)
        let shown = [0.3, 0.5, 0.8].map { fraction in
            strips.filter { (compiled.value($0.visible, AnimatedFigureCheck.values(at: fraction * (scene.duration ?? 0))) ?? 0) > 0 }.count
        }
        #expect(shown[0] < shown[1] && shown[1] < shown[2])
    }

    @Test func surfaceHeightsAndProjection() throws {
        let saddle = try #require(PlottedField("x^2-y^2"))
        let grid = PremadeFigure.surfaceGrid(saddle, xLow: -2, xHigh: 2, yLow: -2, yHigh: 2, n: 4)
        #expect(grid.count == 5 && grid.allSatisfy { $0.count == 5 })
        #expect(grid[0][0] == 0 && grid[4][2] == 4 && grid[2][4] == -4 && grid[2][2] == 0)
        let front = Projection3D(azimuth: 0, elevation: 0)
        #expect(front.project(1, 2, 3) == Point2D(x: 1, y: 3))
        let top = Projection3D(azimuth: 0, elevation: Double.pi / 2)
        let seen = top.project(1, 2, 3)
        #expect(abs(seen.x - 1) < 1e-12 && abs(seen.y - 2) < 1e-12)
        let scene = try #require(AnimatedFigureCheck.scene(figure("surface3D", #"{"f": "x^2-y^2"}"#)))
        #expect(scene.elements.filter { $0.kind == .curve }.count == 22)
        // However it turns, the wireframe stays inside the picture.
        let duration = scene.duration ?? 0
        for step in 0..<40 {
            let problems = AnimatedFigureCheck.boundsProblems(scene, at: duration * Double(step) / 40)
            #expect(problems.isEmpty, "\(problems.prefix(2))")
        }
        #expect(PremadeFigure.sample("surface3D", #"{"f": "1/(x-x)"}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func coordinateConversions() {
        let onX = PremadeFigure.sphericalToCartesian(r: 2, theta: Double.pi / 2, phi: 0)
        #expect(abs(onX.x - 2) < 1e-12 && abs(onX.y) < 1e-12 && abs(onX.z) < 1e-12)
        let up = PremadeFigure.sphericalToCartesian(r: 2, theta: 0, phi: 1)
        #expect(abs(up.x) < 1e-12 && abs(up.y) < 1e-12 && abs(up.z - 2) < 1e-12)
        let onY = PremadeFigure.cylindricalToCartesian(rho: 1, phi: Double.pi / 2, z: 1)
        #expect(abs(onY.x) < 1e-12 && abs(onY.y - 1) < 1e-12 && onY.z == 1)
        let diagonal = PremadeFigure.sphericalToCartesian(r: 1, theta: Double.pi / 2, phi: Double.pi / 4)
        #expect(abs(diagonal.x - diagonal.y) < 1e-12)
    }

    @Test func coordinateFiguresPlaceThePointWhereTheMathsPutsIt() throws {
        // θ = 90°, φ = 0: on the x axis. ρ = 2, φ = 90°, z = 0: on the y axis.
        for (json, axis) in [
            (#"{"system": "spherical", "r": 2, "theta": 90, "phi": 0}"#, 0),
            (#"{"system": "cylindrical", "rho": 2, "phi": 90, "z": 0}"#, 1),
        ] {
            let scene = try #require(AnimatedFigureCheck.scene(figure("cylindricalSpherical", json)))
            let compiled = CompiledIllustration(scene)
            let values = AnimatedFigureCheck.values(at: 0.95 * (scene.duration ?? 0))
            let arrows = scene.elements.filter { $0.kind == .arrow }
            let tip = arrows[axis]
            let dot = try #require(scene.elements.first { $0.kind == .point })
            let ox = try #require(compiled.value(tip.x, values)), oy = try #require(compiled.value(tip.y, values))
            let ax = try #require(compiled.value(tip.x2, values)) - ox, ay = try #require(compiled.value(tip.y2, values)) - oy
            let px = try #require(compiled.value(dot.x, values)) - ox, py = try #require(compiled.value(dot.y, values)) - oy
            #expect(abs(ax * py - ay * px) < 1e-3 * hypot(ax, ay) * hypot(px, py))
            #expect(ax * px + ay * py > 0)
        }
        let spherical = try #require(AnimatedFigureCheck.scene(figure("cylindricalSpherical", #"{"system": "spherical", "r": 3, "theta": 50, "phi": 40}"#)))
        let labels = AnimatedFigureCheck.finalLabels(spherical)
        for name in ["r", "θ", "φ", "P", "x", "y", "z"] { #expect(labels.contains(name), "missing \(name)") }
        #expect(labels.contains("P = (3; 50°; 40°)  =  (1,76; 1,48; 1,93)"))
        let cylindrical = try #require(AnimatedFigureCheck.scene(figure("cylindricalSpherical", #"{"system": "cylindrical", "rho": 2, "phi": 30, "z": 1.5}"#)))
        for name in ["ρ", "φ", "z", "P"] { #expect(AnimatedFigureCheck.finalLabels(cylindrical).contains(name), "missing \(name)") }
        #expect(PremadeFigure.sample("cylindricalSpherical", #"{"system": "spherical", "r": 3, "theta": 200, "phi": 0}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("cylindricalSpherical", #"{"system": "polar", "r": 3}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func characteristicsCarryTheProfile() throws {
        let segments = PremadeFigure.characteristicSegments(a: 2, b: 1, starts: [-3, -2, -1, 0, 1, 2, 3], yMax: 3, xLow: -3, xHigh: 3)
        // The line from x = 3 leaves the box at once.
        #expect(segments.count == 6)
        for segment in segments {
            #expect(abs(1 * (segment.x2 - segment.x1) - 2 * (segment.y2 - segment.y1)) < 1e-9)
            #expect(segment.x2 <= 3 + 1e-9 && segment.y2 <= 3 + 1e-9)
            // u is constant along it: φ(x − (a/b) y) is the same at both ends.
            let atStart = exp(-pow(segment.x1 - 2 * segment.y1, 2)), atEnd = exp(-pow(segment.x2 - 2 * segment.y2, 2))
            #expect(abs(atStart - atEnd) < 1e-9)
        }
        #expect(PremadeFigure.characteristicSegments(a: 1, b: 0, starts: [0], yMax: 1, xLow: -1, xHigh: 1).isEmpty)
        let scene = try #require(AnimatedFigureCheck.scene(figure("characteristicsPDE", #"{"a": 2, "b": 1, "phi": "exp(-x^2)"}"#)))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("2 ∂u/∂x + 1 ∂u/∂y = 0"))
        #expect(labels.contains("u(x, y₁) = u(x − 2·y₁, 0)"))
        // The carried profile's peak is the original's, moved right by (a/b)·y₁ = 2.1, in the plot's scale (3.5 for 6 units).
        let curves = scene.elements.filter { $0.kind == .curve }
        let time = 0.95 * (scene.duration ?? 0)
        func peak(_ colour: String) -> Double? {
            let points = curves.filter { $0.color == colour }.flatMap { AnimatedFigureCheck.curvePoints($0, scene, at: time, samples: 160) }
            return points.max { $0.y < $1.y }?.x
        }
        let original = try #require(peak("white")), carried = try #require(peak("second"))
        #expect(abs((carried - original) - 2.1 * 3.5 / 6) < 0.03)
        #expect(PremadeFigure.sample("characteristicsPDE", #"{"a": 1, "b": 0}"#).compile(title: "t", language: "English") == nil)
    }
}
