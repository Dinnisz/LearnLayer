import Foundation
import Testing
@testable import LearnLayer

/// Reading a scene the way the renderer does, for the batch 2 tests.
@MainActor enum SceneReading {
    static func number(_ text: String?) -> Double? { text.flatMap { Double($0) } }

    static func value(_ text: String?, _ scene: Illustration, at time: Double = 0) -> Double? {
        CompiledIllustration(scene).value(text, AnimatedFigureCheck.values(at: time))
    }

    /// Both ends of a line or arrow at `time`, from its expressions.
    static func ends(_ element: Illustration.Element, _ scene: Illustration, at time: Double = 0) -> (Point2D, Point2D)? {
        guard let x1 = value(element.x, scene, at: time), let y1 = value(element.y, scene, at: time),
              let x2 = value(element.x2, scene, at: time), let y2 = value(element.y2, scene, at: time) else { return nil }
        return (Point2D(x: x1, y: y1), Point2D(x: x2, y: y2))
    }

    /// "out" for a ring with a dot, "in" for a ring with a cross, at a given centre.
    static func pageSymbol(_ scene: Illustration, near centre: Point2D) -> String? {
        func close(_ x: String?, _ y: String?) -> Bool {
            guard let x = number(x), let y = number(y) else { return false }
            return abs(x - centre.x) < 0.01 && abs(y - centre.y) < 0.01
        }
        guard scene.elements.contains(where: { $0.kind == .circle && close($0.x, $0.y) }) else { return nil }
        if scene.elements.contains(where: { $0.kind == .point && close($0.x, $0.y) }) { return "out" }
        let crossing = scene.elements.filter { element in
            guard element.kind == .line, let x1 = number(element.x), let y1 = number(element.y),
                  let x2 = number(element.x2), let y2 = number(element.y2) else { return false }
            let middle = Point2D(x: (x1 + x2) / 2, y: (y1 + y2) / 2)
            return abs(middle.x - centre.x) < 0.01 && abs(middle.y - centre.y) < 0.01 && abs(x1 - x2) > 0.01 && abs(y1 - y2) > 0.01
        }
        return crossing.count == 2 ? "in" : nil
    }

    static func segments(of lines: [FieldLine], spacing: Double = 0.15) -> [[Segment2D]] {
        lines.map { line in
            let points = PlaneGeometry.resample(line.points, spacing: spacing)
            guard points.count >= 2 else { return [] }
            return (1..<points.count).map { index in
                Segment2D(x1: points[index - 1].x, y1: points[index - 1].y, x2: points[index].x, y2: points[index].y)
            }
        }
    }
}

// MARK: - Electric field

@Suite @MainActor struct PremadeElectricFieldTests {
    private func charges(_ kind: String, q: Double? = nil, q2: Double? = nil) throws -> [FieldCharge] {
        try #require(PremadeFigure.fieldCharges(kind: kind, first: q, second: q2))
    }

    @Test func linesStartOnPositiveChargesAndEndOnNegativeOnes() throws {
        let dipole = try charges("dipole")
        let lines = ElectricField.lines(charges: dipole)
        #expect(!lines.isEmpty)
        for line in lines {
            if let source = line.source {
                #expect(dipole[source].q > 0)
                let start = try #require(line.points.first)
                #expect(abs(start.distance(to: dipole[source].position) - ElectricField.chargeRadius) < 1e-9)
            } else {
                // Coming from far away: only into a negative charge.
                let start = try #require(line.points.first)
                #expect(abs(start.x - 5) > 30 || abs(start.y - 3) > 30)
                #expect(line.sink != nil)
            }
            if let sink = line.sink {
                #expect(dipole[sink].q < 0)
                let end = try #require(line.points.last)
                #expect(end.distance(to: dipole[sink].position) < ElectricField.chargeRadius + 1e-9)
            }
        }
        // Equal and opposite charges: every line from + lands on −.
        let fromPositive = lines.filter { $0.source == 0 }
        #expect(fromPositive.count == 8)
        #expect(fromPositive.allSatisfy { $0.sink == 1 })
    }

    @Test func linesFollowTheFieldDirection() throws {
        let dipole = try charges("dipole")
        for line in ElectricField.lines(charges: dipole) {
            let points = PlaneGeometry.resample(line.points, spacing: 0.3)
            for index in 1..<points.count {
                let a = points[index - 1], b = points[index]
                let field = ElectricField.vector(at: Point2D(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), charges: dipole)
                let along: Double = field.x * (b.x - a.x) + field.y * (b.y - a.y)
                #expect(along > 0)
            }
        }
    }

    @Test func lineCountIsProportionalToTheSizeOfTheCharge() throws {
        let unequal = try charges("dipole", q: 2, q2: 1)
        #expect(ElectricField.lineCounts(unequal) == [8, 4])
        let lines = ElectricField.lines(charges: unequal)
        #expect(lines.filter { $0.source == 0 }.count == 8)
        // Gauss: no more lines end on the small negative charge than its share, and the rest escape.
        let endingOnNegative = lines.filter { $0.sink == 1 }.count
        #expect(endingOnNegative >= 3 && endingOnNegative <= 5)
        let triple = try charges("like", q: 3, q2: 1)
        let counts = ElectricField.lineCounts(triple)
        #expect(abs(Double(counts[0]) / Double(counts[1]) - 3) < 0.5)
        // A negative charge twice the positive one takes in lines from far away as well.
        let heavy = try charges("dipole", q: 1, q2: 2)
        let heavyLines = ElectricField.lines(charges: heavy)
        #expect(heavyLines.filter { $0.sink == 1 }.count >= 7)
        #expect(heavyLines.contains { $0.source == nil })
    }

    @Test func fieldLinesNeverCross() throws {
        for kind in ["dipole", "like", "negative"] {
            let set = try charges(kind)
            let lines = ElectricField.lines(charges: set)
            let all = SceneReading.segments(of: lines)
            for first in all.indices {
                for second in all.indices where second > first {
                    for a in all[first] {
                        for b in all[second] {
                            if PlaneGeometry.properlyCross(a, b) {
                                Issue.record("\(kind): lines \(first) and \(second) cross")
                                return
                            }
                        }
                    }
                }
            }
        }
        let unequal = try charges("dipole", q: 2, q2: 1)
        let all = SceneReading.segments(of: ElectricField.lines(charges: unequal))
        var crossings = 0
        for first in all.indices {
            for second in all.indices where second > first {
                for a in all[first] { for b in all[second] where PlaneGeometry.properlyCross(a, b) { crossings += 1 } }
            }
        }
        #expect(crossings == 0)
    }

    @Test func likeChargesRepelAndLeaveToInfinity() throws {
        let pair = try charges("like")
        let lines = ElectricField.lines(charges: pair)
        #expect(lines.count == 16)
        #expect(lines.allSatisfy { $0.sink == nil })
        // Midway between equal charges the field is zero, and the lines from each side stay on that side.
        let middle = ElectricField.vector(at: Point2D(x: 5, y: 3), charges: pair)
        #expect(hypot(middle.x, middle.y) < 1e-9)
        for line in lines.filter({ $0.source == 0 }) {
            #expect(line.points.allSatisfy { $0.x < 5 + 1e-6 })
        }
    }

    @Test func drawnArrowsPointTheWayTheFieldDoes() throws {
        let dipole = try charges("dipole")
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("electricFieldLines", #"{"kind": "dipole"}"#)))
        let arrows = scene.elements.filter { $0.kind == .arrow }
        #expect(arrows.count >= 8)
        for arrow in arrows {
            let (a, b) = try #require(SceneReading.ends(arrow, scene))
            let field = ElectricField.vector(at: Point2D(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), charges: dipole)
            #expect(field.x * (b.x - a.x) + field.y * (b.y - a.y) > 0)
        }
        // A lone positive charge: away from it. A lone negative one: towards it.
        for (kind, away) in [("positive", true), ("negative", false)] {
            let single = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("electricFieldLines", "{\"kind\": \"\(kind)\"}")))
            for arrow in single.elements.filter({ $0.kind == .arrow }) {
                let (a, b) = try #require(SceneReading.ends(arrow, single))
                let outward: Double = (b.x - a.x) * ((a.x + b.x) / 2 - 5) + (b.y - a.y) * ((a.y + b.y) / 2 - 3)
                #expect(away ? outward > 0 : outward < 0)
            }
        }
    }

    @Test func chargesAreLabelledWithTheirSigns() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("electricFieldLines", #"{"kind": "dipole", "q": 2, "q2": 1}"#)))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("+2q"))
        #expect(labels.contains("−q"))
        let positive = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("electricFieldLines", #"{"kind": "positive"}"#)))
        #expect(AnimatedFigureCheck.finalLabels(positive).contains("+q"))
    }
}

// MARK: - Equipotentials and plates

@Suite @MainActor struct PremadeEquipotentialTests {
    private func charges(_ kind: String, q: Double? = nil, q2: Double? = nil) throws -> [FieldCharge] {
        try #require(PremadeFigure.fieldCharges(kind: kind, first: q, second: q2))
    }

    private func contours(_ set: [FieldCharge]) -> [EquipotentialContour] {
        let step = 0.42 * (set.map { abs($0.q) }.max() ?? 1)
        return ElectricField.contours(charges: set, levels: (-4...4).map { step * Double($0) },
                                      minX: 0.6, maxX: 9.4, minY: 1.0, maxY: 5.0)
    }

    @Test func contoursAreLevelSetsOfThePotential() throws {
        for set in [try charges("dipole"), try charges("like"), try charges("dipole", q: 2, q2: 1)] {
            let found = contours(set)
            let scale = set.map { abs($0.q) }.max() ?? 1
            #expect(found.contains { !$0.segments.isEmpty })
            for contour in found {
                for segment in contour.segments {
                    let middle = Point2D(x: (segment.x1 + segment.x2) / 2, y: (segment.y1 + segment.y2) / 2)
                    let potential = ElectricField.potential(at: middle, charges: set)
                    #expect(abs(potential - contour.level) <= 0.06 * max(abs(contour.level), 0.3 * scale))
                }
            }
        }
    }

    @Test func contoursMeetTheFieldAtRightAngles() throws {
        for set in [try charges("dipole"), try charges("like"), try charges("dipole", q: 2, q2: 1)] {
            for contour in contours(set) {
                for segment in contour.segments where segment.length > 1e-9 {
                    let middle = Point2D(x: (segment.x1 + segment.x2) / 2, y: (segment.y1 + segment.y2) / 2)
                    let field = ElectricField.vector(at: middle, charges: set)
                    let size = hypot(field.x, field.y)
                    guard size > 0.25 else { continue }
                    let along: Double = abs((segment.x2 - segment.x1) * field.x + (segment.y2 - segment.y1) * field.y)
                    #expect(along / (size * segment.length) < 0.4)
                }
            }
        }
    }

    @Test func zeroPotentialOfEqualAndOppositeChargesIsTheirBisector() throws {
        let dipole = try charges("dipole")
        let zero = try #require(contours(dipole).first { abs($0.level) < 1e-9 })
        #expect(zero.segments.count > 20)
        for segment in zero.segments {
            #expect(abs(segment.x1 - 5) < 0.12 && abs(segment.x2 - 5) < 0.12)
        }
        // Same-sign charges never reach V = 0.
        let like = try charges("like")
        let none = try #require(contours(like).first { abs($0.level) < 1e-9 })
        #expect(none.segments.isEmpty)
    }

    @Test func circlesRoundASingleChargeStepV() throws {
        let radii = PremadeFigure.equipotentialRadii()
        #expect(radii.count == 4)
        let charge = FieldCharge(x: 5, y: 3, q: 1)
        let potentials = radii.map { ElectricField.potential(at: Point2D(x: 5 + $0, y: 3), charges: [charge]) }
        for (index, potential) in potentials.enumerated() {
            #expect(abs(potential - Double(index + 1) * potentials[0]) < 1e-9)
        }
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("equipotentials", #"{"kind": "positive"}"#)))
        let drawn = scene.elements.filter { $0.kind == .circle }.compactMap { SceneReading.number($0.r) }.filter { $0 > 0.3 }
        #expect(drawn.count == 4)
        for (shown, expected) in zip(drawn.sorted(by: >), radii) { #expect(abs(shown - expected) < 1e-4) }
        // Negative charge: the same circles, in the other colour.
        let negative = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("equipotentials", #"{"kind": "negative"}"#)))
        #expect(negative.elements.contains { $0.kind == .circle && $0.color == "second" && (SceneReading.number($0.r) ?? 0) > 0.3 })
    }
}

@Suite @MainActor struct PremadePlatesTests {
    private func scene(_ json: String) throws -> Illustration {
        try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("parallelPlates", json)))
    }

    @Test func fieldIsUniformFromPositiveToNegativePlate() throws {
        let scene = try scene(#"{"voltage": 100, "distance": 0.02}"#)
        let arrows = scene.elements.filter { $0.kind == .arrow && $0.color == "white" }
        #expect(arrows.count == PremadeFigure.plateColumns.count)
        var vectors: [Point2D] = []
        var columns: [Double] = []
        for arrow in arrows {
            let (a, b) = try #require(SceneReading.ends(arrow, scene))
            vectors.append(Point2D(x: b.x - a.x, y: b.y - a.y))
            columns.append(a.x)
        }
        // Parallel, equal, pointing down from the positive plate on top.
        #expect(vectors.allSatisfy { abs($0.x) < 1e-9 && $0.y < 0 })
        #expect(vectors.allSatisfy { abs($0.y - vectors[0].y) < 1e-9 })
        let gaps = zip(columns.dropFirst(), columns).map { $0 - $1 }
        #expect(gaps.allSatisfy { abs($0 - gaps[0]) < 1e-9 })
        // E = V/d.
        let expected = "E = V/d = \(AnimatedFigureCheck.pt(100))/\(AnimatedFigureCheck.pt(0.02)) = \(AnimatedFigureCheck.pt(5000)) V/m"
        #expect(AnimatedFigureCheck.finalLabels(scene).contains(expected))
    }

    @Test func potentialFallsLinearlyAcrossTheGap() throws {
        let scene = try scene(#"{"voltage": 100, "distance": 0.02}"#)
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: 0.95 * (scene.duration ?? 0))
        func height(_ text: String) -> Double? {
            scene.elements.first { $0.kind == .label && $0.text == text }.flatMap { compiled.value($0.y, values) }
        }
        let low = try #require(height("0 V")), high = try #require(height("100 V"))
        #expect(high > low)
        for volts in [25.0, 50.0, 75.0] {
            let y = try #require(height("\(AnimatedFigureCheck.pt(volts)) V"))
            #expect(abs((y - low) / (high - low) - volts / 100) < 1e-9)
        }
    }

    @Test func testChargeStartsFromRestAndAcceleratesUniformly() throws {
        let scene = try scene(#"{"voltage": 100, "distance": 0.02}"#)
        let charge = try #require(scene.elements.first { $0.kind == .point && $0.text == "+q" })
        func y(at time: Double) -> Double { SceneReading.value(charge.y, scene, at: time) ?? .nan }
        // The motion runs from t = 1.6 s to t = 4.4 s: displacement grows as the square of the time.
        let start = y(at: 1.0), half = y(at: 3.0), end = y(at: 4.4)
        #expect(start > end)
        #expect(abs((start - half) / (start - end) - 0.25) < 1e-9)
        #expect(abs(y(at: 1.6) - start) < 1e-9)
        // It moves with E (down), and F = qE points the same way.
        let force = try #require(scene.elements.first { $0.kind == .arrow && $0.text == "F" })
        let (a, b) = try #require(SceneReading.ends(force, scene, at: 3.0))
        #expect(b.y < a.y)
        // v grows with time while F stays the same.
        let speed = try #require(scene.elements.first { $0.kind == .arrow && $0.text == "v" })
        let early = try #require(SceneReading.ends(speed, scene, at: 2.4))
        let late = try #require(SceneReading.ends(speed, scene, at: 4.0))
        #expect(abs(late.1.y - late.0.y) > abs(early.1.y - early.0.y))
        let early2 = try #require(SceneReading.ends(force, scene, at: 2.4))
        let late2 = try #require(SceneReading.ends(force, scene, at: 4.0))
        #expect(abs((early2.1.y - early2.0.y) - (late2.1.y - late2.0.y)) < 1e-9)
    }

    @Test func aNegativeChargeIsPushedAgainstTheField() throws {
        let scene = try scene(#"{"voltage": 100, "distance": 0.02, "charge": "negative"}"#)
        let charge = try #require(scene.elements.first { $0.kind == .point && $0.text == "−q" })
        let start = try #require(SceneReading.value(charge.y, scene, at: 1.0)), end = try #require(SceneReading.value(charge.y, scene, at: 4.4))
        #expect(end > start)
        let force = try #require(scene.elements.first { $0.kind == .arrow && $0.text == "F" })
        let (a, b) = try #require(SceneReading.ends(force, scene, at: 3.0))
        #expect(b.y > a.y)
        // The field arrows still point down: only the force flipped.
        let field = try #require(scene.elements.first { $0.kind == .arrow && $0.color == "white" })
        let (fa, fb) = try #require(SceneReading.ends(field, scene))
        #expect(fb.y < fa.y)
    }

    @Test func swappingThePlatesReversesTheField() throws {
        let scene = try scene(#"{"voltage": 100, "distance": 0.02, "positivePlate": "bottom"}"#)
        let field = try #require(scene.elements.first { $0.kind == .arrow && $0.color == "white" })
        let (a, b) = try #require(SceneReading.ends(field, scene))
        #expect(b.y > a.y)
    }
}

// MARK: - Magnetic field

@Suite @MainActor struct PremadeMagneticFieldTests {
    @Test func wireFieldIsTangentAndFollowsTheRightHandRule() throws {
        for (current, counterClockwise) in [("out", true), ("in", false)] {
            let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("magneticField", "{\"kind\": \"wire\", \"current\": \"\(current)\"}")))
            let arrows = scene.elements.filter { $0.kind == .arrow }
            #expect(arrows.count == 2 * PremadeFigure.wireRadii.count)
            var scales: [Double] = []
            for arrow in arrows {
                let (a, b) = try #require(SceneReading.ends(arrow, scene))
                let middle = Point2D(x: (a.x + b.x) / 2 - 5, y: (a.y + b.y) / 2 - 3)
                let field = Point2D(x: b.x - a.x, y: b.y - a.y)
                let radius = hypot(middle.x, middle.y)
                // Tangent: no component along the radius.
                #expect(abs(middle.x * field.x + middle.y * field.y) / (radius * hypot(field.x, field.y)) < 1e-5)
                // Right-hand rule: out of the page is counter-clockwise, into it clockwise.
                let turn: Double = middle.x * field.y - middle.y * field.x
                #expect(counterClockwise ? turn > 0 : turn < 0)
                // |B| ∝ 1/r.
                scales.append(hypot(field.x, field.y) * radius)
            }
            #expect(scales.allSatisfy { abs($0 - scales[0]) < 1e-4 })
            // The wire's own symbol.
            #expect(SceneReading.pageSymbol(scene, near: Point2D(x: 5, y: 3)) == current)
        }
    }

    @Test func wireFunctionMatchesTheFigure() {
        let point = Point2D(x: 2, y: 0)
        let out = MagneticField.wire(at: point, out: true)
        #expect(out.x == 0 && out.y > 0)        // counter-clockwise: up on the right of the wire
        let into = MagneticField.wire(at: point, out: false)
        #expect(into.y < 0)
        let near = MagneticField.wire(at: Point2D(x: 1, y: 0), out: true), far = MagneticField.wire(at: Point2D(x: 2, y: 0), out: true)
        #expect(abs(near.y / far.y - 2) < 1e-12)
    }

    @Test func aLoopMakesMuOIOver2RAtItsCentre() {
        let radius = 1.1
        let centre = MagneticField.rings(at: Point2D(x: 0, y: 0), positions: [0], radius: radius, samples: 64)
        #expect(abs(centre.x - 2 * Double.pi / radius) < 1e-9)
        #expect(abs(centre.y) < 1e-9)
        // On the axis: B = 2πR²/(x² + R²)^{3/2}.
        for x in [0.5, 1.0, 2.5] {
            let onAxis = MagneticField.rings(at: Point2D(x: x, y: 0), positions: [0], radius: radius, samples: 64)
            let expected: Double = 2 * Double.pi * radius * radius / pow(x * x + radius * radius, 1.5)
            #expect(abs(onAxis.x - expected) < 1e-9)
        }
    }

    @Test func loopFieldRunsOneWayInsideAndTheOtherOutside() {
        let lines = PremadeFigure.magneticLines(kind: "loop", turns: 1, towardRight: true)
        let heights: [Double] = [0, 0.55, -0.55, 1.8, -1.8]
        #expect(lines.count == heights.count)
        for (line, height) in zip(lines, heights) {
            let seed = Point2D(x: 5, y: 3 + height)
            guard let nearest = line.indices.min(by: { line[$0].distance(to: seed) < line[$1].distance(to: seed) }),
                  nearest + 1 < line.count else {
                Issue.record("line at \(height) is too short")
                continue
            }
            let step = line[nearest + 1].x - line[nearest].x
            // Inside the loop B points along the axis (right), outside it returns the other way.
            #expect(abs(height) < 1.1 ? step > 0 : step < 0)
        }
        // Mirrored when the current is reversed.
        let flipped = PremadeFigure.magneticLines(kind: "loop", turns: 1, towardRight: false)
        let seed = Point2D(x: 5, y: 3)
        if let nearest = flipped[0].indices.min(by: { flipped[0][$0].distance(to: seed) < flipped[0][$1].distance(to: seed) }), nearest + 1 < flipped[0].count {
            #expect(flipped[0][nearest + 1].x < flipped[0][nearest].x)
        } else {
            Issue.record("no flipped axis line")
        }
    }

    @Test func solenoidFieldIsUniformInsideAndWeakOutside() {
        let radius = 0.75, length = 3.6, turns = 9
        let positions = (0..<turns).map { -length / 2 + length * Double($0) / Double(turns - 1) }
        let centre = MagneticField.rings(at: Point2D(x: 0, y: 0), positions: positions, radius: radius, samples: 32)
        #expect(centre.x > 0)
        for y in [0.0, 0.2, -0.2, 0.375, -0.375] {
            let inside = MagneticField.rings(at: Point2D(x: 0, y: y), positions: positions, radius: radius, samples: 32)
            #expect(abs(inside.x / centre.x - 1) < 0.03)
            #expect(abs(inside.y / centre.x) < 0.01)
        }
        for x in [-0.5, 0.5] {
            let along = MagneticField.rings(at: Point2D(x: x, y: 0), positions: positions, radius: radius, samples: 32)
            #expect(abs(along.x / centre.x - 1) < 0.03)
        }
        for y in [1.5, 2.0] {
            let outside = MagneticField.rings(at: Point2D(x: 0, y: y), positions: positions, radius: radius, samples: 32)
            #expect(abs(outside.x / centre.x) < 0.06)
        }
    }

    @Test func solenoidLinesInsideAreStraightAndParallelToTheAxis() {
        let lines = PremadeFigure.magneticLines(kind: "solenoid", turns: 9, towardRight: true)
        let heights: [Double] = [0, 0.28, -0.28, 0.5, -0.5]
        for (line, height) in zip(lines, heights).prefix(3) {
            let inside = line.filter { abs($0.x - 5) < 1.0 }
            #expect(inside.count > 5)
            #expect(inside.allSatisfy { abs($0.y - (3 + height)) < 0.03 })
            // And the direction is to the right.
            #expect(inside.first.map { first in inside.last.map { $0.x > first.x } ?? false } ?? false)
        }
    }

    @Test func loopAndSolenoidSymbolsFollowTheRightHandRule() throws {
        // B to the right on the axis: the current comes out of the page on top, goes into it below.
        let loop = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("magneticField", #"{"kind": "loop"}"#)))
        #expect(SceneReading.pageSymbol(loop, near: Point2D(x: 5, y: 4.1)) == "out")
        #expect(SceneReading.pageSymbol(loop, near: Point2D(x: 5, y: 1.9)) == "in")
        let left = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("magneticField", #"{"kind": "loop", "axis": "left"}"#)))
        #expect(SceneReading.pageSymbol(left, near: Point2D(x: 5, y: 4.1)) == "in")
        let solenoid = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("magneticField", #"{"kind": "solenoid", "turns": 9}"#)))
        #expect(SceneReading.pageSymbol(solenoid, near: Point2D(x: 3.2, y: 3.75)) == "out")
        #expect(SceneReading.pageSymbol(solenoid, near: Point2D(x: 6.8, y: 2.25)) == "in")
        // Field leaves the right end: that end is the north pole.
        let labels = AnimatedFigureCheck.finalLabels(solenoid)
        #expect(labels.contains("N") && labels.contains("S"))
        let north = try #require(solenoid.elements.first { $0.kind == .label && $0.text == "N" })
        #expect((SceneReading.number(north.x) ?? 0) > 5)
    }

    @Test func solenoidSceneArrowsFollowTheFieldDirection() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("magneticField", #"{"kind": "solenoid", "turns": 9}"#)))
        let positions = (0..<9).map { -1.8 + 3.6 * Double($0) / 8 }
        for arrow in scene.elements.filter({ $0.kind == .arrow }) {
            let (a, b) = try #require(SceneReading.ends(arrow, scene))
            let middle = Point2D(x: (a.x + b.x) / 2 - 5, y: (a.y + b.y) / 2 - 3)
            // Skip arrows that sit very close to a winding, where the field changes quickly.
            if positions.contains(where: { hypot(middle.x - $0, abs(middle.y) - 0.75) < 0.3 }) { continue }
            let field = MagneticField.rings(at: middle, positions: positions, radius: 0.75, samples: 32)
            #expect(field.x * (b.x - a.x) + field.y * (b.y - a.y) > 0)
        }
    }
}

// MARK: - Lorentz force

@Suite @MainActor struct PremadeLorentzTests {
    @Test func forceIsPerpendicularToVelocityAndEqualsQvCrossB() throws {
        for (charge, field) in [("positive", "into"), ("negative", "into"), ("positive", "out"), ("negative", "out")] {
            let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("lorentzForce", "{\"charge\": \"\(charge)\", \"field\": \"\(field)\"}")))
            let velocity = try #require(scene.elements.first { $0.kind == .arrow && $0.text == "v" })
            let force = try #require(scene.elements.first { $0.kind == .arrow && $0.text == "F" })
            let q: Double = charge == "positive" ? 1 : -1
            let bz: Double = field == "into" ? -1 : 1
            for time in [0.0, 1.5, 2.5, 3.5, 5.0] {
                let (va, vb) = try #require(SceneReading.ends(velocity, scene, at: time))
                let (fa, fb) = try #require(SceneReading.ends(force, scene, at: time))
                let v = Point2D(x: vb.x - va.x, y: vb.y - va.y), f = Point2D(x: fb.x - fa.x, y: fb.y - fa.y)
                // F ⟂ v.
                #expect(abs(v.x * f.x + v.y * f.y) / (hypot(v.x, v.y) * hypot(f.x, f.y)) < 1e-9)
                // F ∥ q (v × B), with B along ±z: (vy·Bz, −vx·Bz).
                let expected = Point2D(x: q * v.y * bz, y: -q * v.x * bz)
                let cosine: Double = (expected.x * f.x + expected.y * f.y) / (hypot(expected.x, expected.y) * hypot(f.x, f.y))
                #expect(cosine > 1 - 1e-9, "\(charge) \(field) t = \(time)")
                // F points to the centre of the path, and the charge stays on the circle.
                let toCentre = Point2D(x: 5 - va.x, y: 3 - va.y)
                #expect(abs(hypot(toCentre.x, toCentre.y) - 1.5) < 1e-6)
                #expect(f.x * toCentre.x + f.y * toCentre.y > 0)
            }
        }
    }

    @Test func spinFollowsTheSignOfTheChargeAndTheField() {
        #expect(PremadeFigure.lorentzSpin(positive: true, into: true) == 1)
        #expect(PremadeFigure.lorentzSpin(positive: false, into: true) == -1)
        #expect(PremadeFigure.lorentzSpin(positive: true, into: false) == -1)
        #expect(PremadeFigure.lorentzSpin(positive: false, into: false) == 1)
    }

    @Test func fieldSymbolsMatchTheDirectionOfB() throws {
        let into = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("lorentzForce", #"{"field": "into"}"#)))
        #expect(SceneReading.pageSymbol(into, near: Point2D(x: 1.0, y: 1.35)) == "in")
        let out = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("lorentzForce", #"{"field": "out"}"#)))
        #expect(SceneReading.pageSymbol(out, near: Point2D(x: 1.0, y: 1.35)) == "out")
    }
}

// MARK: - Faraday and Lenz

@Suite @MainActor struct PremadeLenzTests {
    /// The induced field from Faraday's law with signs, not from the rule of thumb:
    /// the flux along +x is Φ ∝ s / d³ (s = +1 when the N pole faces the coil), ε = −dΦ/dt,
    /// and a positive ε drives a current whose field on the axis points to +x.
    private func inducedFromFlux(pole: String, approaching: Bool) -> Int {
        let s: Double = pole == "N" ? 1 : -1
        func flux(_ distance: Double) -> Double { s / pow(distance, 3) }
        let before = approaching ? 2.0 : 1.0, after = approaching ? 1.0 : 2.0
        let emf: Double = -(flux(after) - flux(before))
        return emf > 0 ? 1 : -1
    }

    @Test func inducedFieldOpposesTheChangeInFlux() {
        for pole in ["N", "S"] {
            for approaching in [true, false] {
                #expect(Lenz.inducedAxialDirection(pole: pole, approaching: approaching) == inducedFromFlux(pole: pole, approaching: approaching),
                        "\(pole) \(approaching)")
            }
        }
        // The textbook cases: N pole coming in is repelled, so the coil's face towards it is also N.
        #expect(Lenz.inducedAxialDirection(pole: "N", approaching: true) == -1)
        #expect(Lenz.inducedAxialDirection(pole: "N", approaching: false) == 1)
        #expect(Lenz.inducedAxialDirection(pole: "S", approaching: true) == 1)
    }

    @Test func aTopWireOutOfThePageGivesAFieldAlongPlusX() {
        let field = MagneticField.rings(at: Point2D(x: 0, y: 0), positions: [0], radius: 1, samples: 64)
        #expect(field.x > 0)
    }

    @Test func theDrawnCurrentMakesTheInducedFieldTheFigureShows() throws {
        for (pole, motion) in [("N", "approach"), ("N", "recede"), ("S", "approach"), ("S", "recede")] {
            let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("faradayLenz", "{\"pole\": \"\(pole)\", \"motion\": \"\(motion)\"}")))
            let induced = Double(Lenz.inducedAxialDirection(pole: pole, approaching: motion == "approach"))
            let time = 3.0
            let compiled = CompiledIllustration(scene)
            let values = AnimatedFigureCheck.values(at: time)
            // The current symbols at the top and bottom of the coil are drawn while the magnet moves.
            let rings = scene.elements.filter { $0.kind == .circle && $0.color == "second" }
            #expect(rings.count == 2)
            #expect(rings.allSatisfy { (compiled.value($0.visible, values) ?? 0) > 0 })
            // Top out of the page <=> B along +x inside the coil.
            let top = SceneReading.pageSymbol(scene, near: Point2D(x: 6.6, y: 4.25))
            let bottom = SceneReading.pageSymbol(scene, near: Point2D(x: 6.6, y: 1.75))
            #expect(top == (induced > 0 ? "out" : "in"), "\(pole) \(motion)")
            #expect(bottom == (induced > 0 ? "in" : "out"))
            // The arrow for B induced agrees with those wires.
            let arrow = try #require(scene.elements.first { $0.kind == .arrow && $0.text == "B induzido" })
            let (a, b) = try #require(SceneReading.ends(arrow, scene, at: time))
            #expect((b.x - a.x) * induced > 0)
            // The magnet's own field at the coil points away from N, towards S.
            let external = try #require(scene.elements.first { $0.kind == .arrow && $0.text == "B" })
            let (ea, eb) = try #require(SceneReading.ends(external, scene, at: time))
            #expect((eb.x - ea.x) * (pole == "N" ? 1 : -1) > 0)
        }
    }

    @Test func theMagnetMovesTowardsOrAwayFromTheCoil() throws {
        let coming = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("faradayLenz", #"{"pole": "N", "motion": "approach"}"#)))
        let leaving = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("faradayLenz", #"{"pole": "N", "motion": "recede"}"#)))
        let magnetComing = try #require(coming.elements.first { $0.kind == .rect && $0.text == "N" })
        let magnetLeaving = try #require(leaving.elements.first { $0.kind == .rect && $0.text == "N" })
        let before = try #require(SceneReading.value(magnetComing.x, coming, at: 0.5)), after = try #require(SceneReading.value(magnetComing.x, coming, at: 5.5))
        #expect(after > before)
        let goes = try #require(SceneReading.value(magnetLeaving.x, leaving, at: 0.5)), gone = try #require(SceneReading.value(magnetLeaving.x, leaving, at: 5.5))
        #expect(gone < goes)
        // The magnet's N pole is the side facing the coil (to its right).
        let north = try #require(coming.elements.first { $0.kind == .rect && $0.text == "N" })
        let south = try #require(coming.elements.first { $0.kind == .rect && $0.text == "S" })
        #expect((SceneReading.value(north.x, coming, at: 2) ?? 0) > (SceneReading.value(south.x, coming, at: 2) ?? 0))
    }

    @Test func noCurrentIsInducedOnceTheMagnetStops() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("faradayLenz", #"{"pole": "N", "motion": "approach"}"#)))
        let compiled = CompiledIllustration(scene)
        let ring = try #require(scene.elements.first { $0.kind == .circle && $0.color == "second" })
        #expect((compiled.value(ring.visible, AnimatedFigureCheck.values(at: 3.0)) ?? 0) > 0)
        #expect((compiled.value(ring.visible, AnimatedFigureCheck.values(at: 5.5)) ?? 0) <= 0)
        #expect((compiled.value(ring.visible, AnimatedFigureCheck.values(at: 0.5)) ?? 0) <= 0)
    }
}

// MARK: - RC and AC

@Suite @MainActor struct PremadeCircuitSignalTests {
    @Test func rcCurvesPassThroughTheTimeConstantValues() {
        #expect(abs(CircuitSignals.charging(time: 2, tau: 2) - (1 - exp(-1.0))) < 1e-12)
        #expect(abs(CircuitSignals.charging(time: 2, tau: 2) - 0.6321) < 1e-4)
        #expect(abs(CircuitSignals.discharging(time: 2, tau: 2) - 0.3679) < 1e-4)
        #expect(CircuitSignals.charging(time: 0, tau: 3) == 0)
        #expect(CircuitSignals.discharging(time: 0, tau: 3) == 1)
        #expect(CircuitSignals.charging(time: 5 * 3, tau: 3) > 0.99)
        // The two curves add to the supply at every time, and both obey dV/dt = ±(V₀ − V)/τ.
        for time in [0.3, 1.0, 4.0] {
            #expect(abs(CircuitSignals.charging(time: time, tau: 1.5) + CircuitSignals.discharging(time: time, tau: 1.5) - 1) < 1e-12)
            let h = 1e-6
            let slope = (CircuitSignals.charging(time: time + h, tau: 1.5) - CircuitSignals.charging(time: time - h, tau: 1.5)) / (2 * h)
            #expect(abs(slope - (1 - CircuitSignals.charging(time: time, tau: 1.5)) / 1.5) < 1e-6)
        }
    }

    @Test func rcFigureMarksTheValuesAtOneTau() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("rcCircuitCurve", #"{"mode": "both"}"#)))
        let frame = PremadeFigure.rcFrame(tau: nil, v0: nil)
        let charge = try #require(scene.elements.first { $0.kind == .point && $0.color == "accent" })
        let discharge = try #require(scene.elements.first { $0.kind == .point && $0.color == "second" })
        #expect(abs((SceneReading.number(charge.x) ?? 0) - frame.x(1)) < 1e-4)
        #expect(abs((SceneReading.number(charge.y) ?? 0) - frame.y(1 - exp(-1.0))) < 1e-4)
        #expect(abs((SceneReading.number(discharge.y) ?? 0) - frame.y(exp(-1.0))) < 1e-4)
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("0,63 V₀") && labels.contains("0,37 V₀"))
        #expect(labels.contains("τ = RC"))
        // The curves drawn go through those dots.
        let curves = scene.elements.filter { $0.kind == .curve && $0.color == "white" }
        #expect(curves.count == 2)
        let finish = 0.95 * (scene.duration ?? 0)
        let heights = curves.map { curve in
            AnimatedFigureCheck.curvePoints(curve, scene, at: finish, samples: 400)
                .min { abs($0.x - frame.x(1)) < abs($1.x - frame.x(1)) }?.y ?? .nan
        }
        #expect(heights.contains { abs($0 - frame.y(1 - exp(-1.0))) < 0.02 })
        #expect(heights.contains { abs($0 - frame.y(exp(-1.0))) < 0.02 })
    }

    @Test func rcWithValuesStatesTheTimeConstantAndTheVoltages() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("rcCircuitCurve", #"{"mode": "charge", "tau": 2, "V0": 10}"#)))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains { $0.contains("τ = RC") && $0.contains("2 s") })
        #expect(labels.contains("6,32 V"))
        #expect(labels.contains("V₀ = 10 V"))
        let frame = PremadeFigure.rcFrame(tau: 2, v0: 10)
        let dot = try #require(scene.elements.first { $0.kind == .point })
        #expect(abs((SceneReading.number(dot.x) ?? 0) - frame.x(2)) < 1e-4)
        #expect(abs((SceneReading.number(dot.y) ?? 0) - frame.y(10 * (1 - exp(-1.0)))) < 1e-4)
    }

    @Test func alternatingVoltageHasRMSOfPeakOverRootTwo() {
        let peak = 325.0, period = 0.02
        let samples = 20_000
        var sumOfSquares = 0.0
        for index in 0..<samples {
            let value = CircuitSignals.alternating(peak: peak, period: period, time: period * (Double(index) + 0.5) / Double(samples))
            sumOfSquares += value * value
        }
        let measured = (sumOfSquares / Double(samples)).squareRoot()
        #expect(abs(measured - CircuitSignals.rms(peak: peak)) < 1e-6 * peak)
        #expect(abs(CircuitSignals.rms(peak: peak) - peak / 2.0.squareRoot()) < 1e-12)
        #expect(abs(CircuitSignals.rms(peak: 325) - 229.8) < 0.1)
    }

    @Test func acFigureDrawsPeakAndRMSLevelsAtTheRightHeights() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("acSignal", #"{"peak": 325, "frequency": 50}"#)))
        let frame = PremadeFigure.acFrame(peak: 325, period: 0.02)
        let peaks = scene.elements.filter { $0.kind == .line && $0.color == "accent" && $0.dashed == true }
        let levels = scene.elements.filter { $0.kind == .line && $0.color == "second" && $0.dashed == true }
        #expect(peaks.count == 2 && levels.count == 2)
        let zero = frame.y(0)
        let top = try #require(peaks.compactMap { SceneReading.number($0.y) }.max())
        let rms = try #require(levels.compactMap { SceneReading.number($0.y) }.max())
        #expect(abs((rms - zero) / (top - zero) - 1 / 2.0.squareRoot()) < 1e-5)
        #expect(abs(top - frame.y(325)) < 1e-5)
        // And below zero, symmetrically.
        let bottom = try #require(peaks.compactMap { SceneReading.number($0.y) }.min())
        #expect(abs((zero - bottom) - (top - zero)) < 1e-5)
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains { $0.contains("CA") })
        #expect(labels.contains("Vp = 325 V"))
        #expect(labels.contains("Vef = Vp/√2 = 230 V"))
        #expect(labels.contains("T = 20 ms"))
        // The curve reaches the peak level and crosses zero.
        let wave = try #require(scene.elements.first { $0.kind == .curve && $0.color == "white" })
        let points = AnimatedFigureCheck.curvePoints(wave, scene, at: 0.95 * (scene.duration ?? 0), samples: 400)
        #expect(abs((points.map(\.y).max() ?? 0) - top) < 0.01)
        #expect(abs((points.map(\.y).min() ?? 0) - bottom) < 0.01)
        // Two periods are drawn: peaks a period apart, troughs half a period after them (t in ms).
        func height(at milliseconds: Double) -> Double {
            points.min { abs($0.x - frame.x(milliseconds)) < abs($1.x - frame.x(milliseconds)) }?.y ?? .nan
        }
        for peakTime in [5.0, 25.0] { #expect(abs(height(at: peakTime) - top) < 0.02) }
        for troughTime in [15.0, 35.0] { #expect(abs(height(at: troughTime) - bottom) < 0.02) }
    }

    @Test func slowSignalsAreLabelledInSeconds() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("acSignal", #"{"peak": 5, "period": 4}"#)))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("T = 4 s"))
        #expect(labels.contains("Vp = 5 V"))
        #expect(labels.contains("t (s)"))
    }
}
