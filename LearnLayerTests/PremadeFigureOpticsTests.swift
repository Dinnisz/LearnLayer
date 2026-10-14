import Foundation
import Testing
@testable import LearnLayer

/// Geometry of rays, for the tests.
@MainActor enum RayChecks {
    /// Where the lines through two segments meet.
    static func meet(_ a: RaySegment, _ b: RaySegment) -> Point2D? {
        let dx1: Double = a.to.x - a.from.x, dy1: Double = a.to.y - a.from.y
        let dx2: Double = b.to.x - b.from.x, dy2: Double = b.to.y - b.from.y
        let denominator: Double = dx1 * dy2 - dy1 * dx2
        guard abs(denominator) > 1e-12 else { return nil }
        let t: Double = ((b.from.x - a.from.x) * dy2 - (b.from.y - a.from.y) * dx2) / denominator
        return Point2D(x: a.from.x + t * dx1, y: a.from.y + t * dy1)
    }

    /// True when the three points lie on one line.
    static func collinear(_ a: Point2D, _ b: Point2D, _ c: Point2D, tolerance: Double = 1e-9) -> Bool {
        let first: Double = (b.x - a.x) * (c.y - a.y)
        let second: Double = (b.y - a.y) * (c.x - a.x)
        return abs(first - second) < tolerance
    }

    static func direction(_ segment: RaySegment) -> Point2D {
        Point2D(x: segment.to.x - segment.from.x, y: segment.to.y - segment.from.y)
    }
}

@Suite @MainActor struct PremadeLensTests {
    private let cases: [(f: Double, d: Double)] = [(2, 5), (2, 3), (2, 1), (-2, 4), (-2, 1), (3, 7), (2, 4)]

    @Test func thinLensEquationAndMagnification() throws {
        for (f, d) in cases {
            let image = RayOptics.lensImage(focal: f, distance: d, height: 1)
            let di = try #require(image.distance)
            #expect(abs(1 / f - (1 / d + 1 / di)) < 1e-12, "f = \(f), d = \(d)")
            #expect(abs((image.magnification ?? .nan) - (-di / d)) < 1e-12)
            #expect(abs((image.height ?? .nan) - (-di / d)) < 1e-12)
            #expect(image.real == (di > 0))
            #expect(image.upright == ((image.magnification ?? 0) > 0))
        }
        // The classical cases.
        let beyond = RayOptics.lensImage(focal: 2, distance: 5, height: 1)
        #expect(beyond.real && !beyond.upright && abs(beyond.magnification ?? 0) < 1)
        let between = RayOptics.lensImage(focal: 2, distance: 3, height: 1)
        #expect(between.real && !between.upright && abs(between.magnification ?? 0) > 1)
        let twice = RayOptics.lensImage(focal: 2, distance: 4, height: 1)
        #expect(abs((twice.magnification ?? 0) + 1) < 1e-12 && abs((twice.distance ?? 0) - 4) < 1e-12)
        let inside = RayOptics.lensImage(focal: 2, distance: 1, height: 1)
        #expect(!inside.real && inside.upright && (inside.magnification ?? 0) > 1)
        let diverging = RayOptics.lensImage(focal: -2, distance: 4, height: 1)
        #expect(!diverging.real && diverging.upright && abs(diverging.magnification ?? 9) < 1)
        let atFocus = RayOptics.lensImage(focal: 2, distance: 2, height: 1)
        #expect(atFocus.x == nil && atFocus.distance == nil)
    }

    @Test func threePrincipalRaysAllMeetAtTheImage() throws {
        for (f, d) in cases {
            let rays = RayOptics.lensRays(focal: f, distance: d, height: 1, reach: 12)
            #expect(rays.count == 3)
            let image = RayOptics.lensImage(focal: f, distance: d, height: 1)
            let tip = Point2D(x: try #require(image.x), y: try #require(image.height))
            let refracted = rays.map { $0[1] }
            for (a, b) in [(0, 1), (0, 2), (1, 2)] {
                let meeting = try #require(RayChecks.meet(refracted[a], refracted[b]))
                #expect(meeting.distance(to: tip) < 1e-9, "f = \(f), d = \(d), rays \(a) and \(b)")
            }
            // A virtual image is reached by the dashed extensions, a real one by the rays themselves.
            for ray in rays {
                if image.real {
                    #expect(ray.count == 2)
                } else {
                    #expect(ray.count == 3 && ray[2].virtual && ray[2].to.distance(to: tip) < 1e-9)
                }
            }
        }
    }

    @Test func eachPrincipalRayFollowsItsRule() throws {
        for (f, d) in cases {
            let rays = RayOptics.lensRays(focal: f, distance: d, height: 1, reach: 12)
            let tip = Point2D(x: -d, y: 1)
            // 1. Parallel to the axis in, through the far focus out (as if from the near one for a diverging lens).
            #expect(rays[0][0].from.y == 1 && rays[0][0].to.y == 1)
            #expect(RayChecks.collinear(rays[0][1].from, rays[0][1].to, Point2D(x: f, y: 0)))
            // 2. Through the centre without deviation.
            #expect(rays[1][0].to.x == 0 && rays[1][0].to.y == 0)
            #expect(RayChecks.collinear(tip, Point2D(x: 0, y: 0), rays[1][1].to))
            // 3. Aimed at the focus on the object side, out parallel to the axis.
            #expect(RayChecks.collinear(tip, rays[2][0].to, Point2D(x: -f, y: 0)))
            #expect(abs(rays[2][1].from.y - rays[2][1].to.y) < 1e-12)
            // Every ray starts at the tip and reaches the lens plane.
            for ray in rays {
                #expect(ray[0].from == tip && ray[0].to.x == 0)
                #expect(ray[1].to.x == 12)
            }
        }
    }

    @Test func anObjectAtTheFocusSendsParallelRaysAndNoImage() {
        let rays = RayOptics.lensRays(focal: 2, distance: 2, height: 1, reach: 12)
        #expect(rays.count == 2)
        let first = RayChecks.direction(rays[0][1]), second = RayChecks.direction(rays[1][1])
        #expect(abs(first.x * second.y - first.y * second.x) < 1e-12)
    }

    private func tip(of element: Illustration.Element, in scene: Illustration) -> Double? {
        let time = 0.95 * (scene.duration ?? 0)
        return SceneReading.value(element.y2, scene, at: time)
    }

    @Test func lensFigureDrawsAndStatesTheImage() throws {
        struct Case { var json: String; var name: String; var sentence: String; var object: Double; var distance: Double; var magnification: Double }
        let m1 = -(10.0 / 3) / 5
        let table: [Case] = [
            Case(json: #"{"kind": "converging", "focal": 2, "objectDistance": 5}"#, name: "imagem real",
                 sentence: "Imagem real, invertida, reduzida (m = \(AnimatedFigureCheck.pt(m1)))", object: 5, distance: 10.0 / 3, magnification: m1),
            Case(json: #"{"kind": "converging", "focal": 2, "objectDistance": 3}"#, name: "imagem real",
                 sentence: "Imagem real, invertida, ampliada (m = −2)", object: 3, distance: 6, magnification: -2),
            Case(json: #"{"kind": "converging", "focal": 2, "objectDistance": 1}"#, name: "imagem virtual",
                 sentence: "Imagem virtual, direita, ampliada (m = 2)", object: 1, distance: -2, magnification: 2),
            Case(json: #"{"kind": "diverging", "focal": 2, "objectDistance": 4}"#, name: "imagem virtual",
                 sentence: "Imagem virtual, direita, reduzida (m = \(AnimatedFigureCheck.pt(1.0 / 3)))", object: 4, distance: -4.0 / 3, magnification: 1.0 / 3),
        ]
        for item in table {
            let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("lensRays", item.json)))
            let labels = AnimatedFigureCheck.finalLabels(scene)
            #expect(labels.contains(item.sentence), "\(item.json): \(labels)")
            #expect(labels.contains { $0.contains("dᵢ = \(AnimatedFigureCheck.pt(item.distance)) cm") }, "\(item.json): \(labels)")
            // Geometry: the lens is the long vertical line; object and image are measured from it.
            let lens = try #require(scene.elements.first { element in
                guard element.kind == .line, element.color == "white", let x = SceneReading.number(element.x), let x2 = SceneReading.number(element.x2),
                      let y = SceneReading.number(element.y), let y2 = SceneReading.number(element.y2) else { return false }
                return abs(x - x2) < 1e-9 && abs(y2 - y) > 2.5
            })
            let lensX = try #require(SceneReading.number(lens.x))
            let object = try #require(scene.elements.first { $0.kind == .arrow && $0.text == "objeto" })
            let image = try #require(scene.elements.first { $0.text == item.name })
            let objectX = try #require(SceneReading.number(object.x)), imageX = try #require(SceneReading.number(image.x))
            let objectTip = try #require(tip(of: object, in: scene)), imageTip = try #require(tip(of: image, in: scene))
            // dᵢ/d₀ read off the picture, whatever its scale.
            let ratio: Double = (imageX - lensX) / (lensX - objectX)
            #expect(abs(ratio - item.distance / item.object) < 1e-4, "\(item.json)")
            #expect(abs((imageTip - 3) / (objectTip - 3) - item.magnification) < 1e-4, "\(item.json)")
            if item.distance > 0 { #expect(imageX > lensX) } else { #expect(imageX < lensX) }
            if item.name == "imagem real" { #expect(image.kind == .arrow) } else { #expect(image.kind == .line && image.dashed == true) }
        }
    }

    @Test func lensSymbolShowsTheKind() throws {
        let converging = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("lensRays", #"{"kind": "converging", "focal": 2}"#)))
        let diverging = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("lensRays", #"{"kind": "diverging", "focal": 2}"#)))
        #expect(AnimatedFigureCheck.finalLabels(converging).filter { $0 == "F" || $0 == "F′" }.count == 2)
        // Converging: F on the object side; diverging: the object-side focus is F′.
        func name(_ scene: Illustration, left: Bool) -> String? {
            let labels = scene.elements.filter { $0.kind == .label && ($0.text == "F" || $0.text == "F′") }
            let sorted = labels.sorted { (SceneReading.number($0.x) ?? 0) < (SceneReading.number($1.x) ?? 0) }
            return (left ? sorted.first : sorted.last)?.text
        }
        #expect(name(converging, left: true) == "F" && name(converging, left: false) == "F′")
        #expect(name(diverging, left: true) == "F′" && name(diverging, left: false) == "F")
    }
}

@Suite @MainActor struct PremadeMirrorTests {
    private let cases: [(f: Double, d: Double)] = [(2, 5), (2, 3), (2, 1), (-2, 4), (-2, 1), (3, 7), (2, 4)]

    @Test func mirrorEquationAndImageNature() throws {
        for (f, d) in cases {
            let image = RayOptics.mirrorImage(focal: f, distance: d, height: 1)
            let di = try #require(image.distance)
            #expect(abs(1 / f - (1 / d + 1 / di)) < 1e-12)
            #expect(abs((image.magnification ?? .nan) + di / d) < 1e-12)
            // Real images are in front of the mirror (x < 0), virtual ones behind it.
            let x = try #require(image.x)
            #expect(image.real == (x < 0))
        }
        let far = RayOptics.mirrorImage(focal: 2, distance: 5, height: 1)
        #expect(far.real && !far.upright && abs(far.magnification ?? 0) < 1)
        let near = RayOptics.mirrorImage(focal: 2, distance: 3, height: 1)
        #expect(near.real && !near.upright && abs(near.magnification ?? 0) > 1)
        let close = RayOptics.mirrorImage(focal: 2, distance: 1, height: 1)
        #expect(!close.real && close.upright && (close.magnification ?? 0) > 1)
        let convex = RayOptics.mirrorImage(focal: -2, distance: 4, height: 1)
        #expect(!convex.real && convex.upright && abs(convex.magnification ?? 9) < 1)
        #expect(RayOptics.mirrorImage(focal: 2, distance: 2, height: 1).x == nil)
    }

    @Test func principalRaysReflectAsTheRulesSay() throws {
        for (f, d) in cases {
            let rays = RayOptics.mirrorRays(focal: f, distance: d, height: 1, reach: -12)
            let image = RayOptics.mirrorImage(focal: f, distance: d, height: 1)
            let tip = Point2D(x: try #require(image.x), y: try #require(image.height))
            let expectedCount = abs(d - 2 * f) < 1e-9 ? 2 : 3
            #expect(rays.count == expectedCount, "f = \(f), d = \(d)")
            // 1. Parallel to the axis in, through the focus out.
            let first = rays[0]
            #expect(first[0].from.y == 1 && first[0].to.y == 1)
            #expect(RayChecks.collinear(first[1].from, first[1].to, Point2D(x: -f, y: 0)))
            // 2. Through the focus in, parallel to the axis out.
            let second = rays[1]
            #expect(RayChecks.collinear(second[0].from, second[0].to, Point2D(x: -f, y: 0)))
            #expect(abs(second[1].from.y - second[1].to.y) < 1e-12)
            // Reflected rays leave to the left (towards the object side).
            for ray in rays { #expect(ray[1].to.x < ray[1].from.x) }
            // All reflected rays pass through the image (their extensions do, for a virtual one).
            let meeting = try #require(RayChecks.meet(first[1], second[1]))
            #expect(meeting.distance(to: tip) < 1e-9, "f = \(f), d = \(d)")
            if rays.count == 3 {
                let third = rays[2]
                // 3. Aimed at the centre of curvature, back along itself.
                #expect(RayChecks.collinear(third[0].from, third[0].to, Point2D(x: -2 * f, y: 0)))
                let incoming = RayChecks.direction(third[0]), outgoing = RayChecks.direction(third[1])
                #expect(abs(incoming.x * outgoing.y - incoming.y * outgoing.x) < 1e-9)
                #expect(incoming.x * outgoing.x + incoming.y * outgoing.y < 0)
                #expect(RayChecks.collinear(third[1].from, third[1].to, tip))
            }
            if !image.real { for ray in rays { #expect(ray.count == 3 && ray[2].virtual && ray[2].to.distance(to: tip) < 1e-9) } }
        }
    }

    @Test func planeMirrorFollowsTheLawOfReflection() throws {
        let tip = Point2D(x: -3, y: 1)
        for hit in [-0.5, 0.4, 1.6, 3.0] {
            let ray = RayOptics.planeMirrorRay(source: tip, hitHeight: hit, reach: -6)
            let incident = RayChecks.direction(ray[0]), reflected = RayChecks.direction(ray[1])
            // Angles to the normal (horizontal) are equal and the ray turns back.
            #expect(abs(atan(incident.y / incident.x) - atan(reflected.y / -reflected.x)) < 1e-12)
            #expect(reflected.x < 0 && incident.x > 0)
            // The image is behind the mirror at the same distance and height, on the extension.
            #expect(ray[2].virtual && ray[2].to == Point2D(x: 3, y: 1))
            #expect(RayChecks.collinear(ray[1].from, ray[1].to, ray[2].to))
        }
    }

    @Test func mirrorFiguresStateTheImage() throws {
        struct Case { var json: String; var name: String; var sentence: String; var ratio: Double }
        let m = -(10.0 / 3) / 5
        let table: [Case] = [
            Case(json: #"{"kind": "concave", "focal": 2, "objectDistance": 5}"#, name: "imagem real",
                 sentence: "Imagem real, invertida, reduzida (m = \(AnimatedFigureCheck.pt(m)))", ratio: m),
            Case(json: #"{"kind": "concave", "focal": 2, "objectDistance": 3}"#, name: "imagem real",
                 sentence: "Imagem real, invertida, ampliada (m = −2)", ratio: -2),
            Case(json: #"{"kind": "concave", "focal": 2, "objectDistance": 1}"#, name: "imagem virtual",
                 sentence: "Imagem virtual, direita, ampliada (m = 2)", ratio: 2),
            Case(json: #"{"kind": "convex", "focal": 2, "objectDistance": 4}"#, name: "imagem virtual",
                 sentence: "Imagem virtual, direita, reduzida (m = \(AnimatedFigureCheck.pt(1.0 / 3)))", ratio: 1.0 / 3),
            Case(json: #"{"kind": "plane", "objectDistance": 3}"#, name: "imagem virtual",
                 sentence: "Imagem virtual, direita, do mesmo tamanho, à mesma distância do espelho", ratio: 1),
        ]
        for item in table {
            let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("mirrorRays", item.json)))
            let labels = AnimatedFigureCheck.finalLabels(scene)
            #expect(labels.contains(item.sentence), "\(item.json): \(labels)")
            let object = try #require(scene.elements.first { $0.kind == .arrow && $0.text == "objeto" })
            let image = try #require(scene.elements.first { $0.text == item.name })
            let time = 0.95 * (scene.duration ?? 0)
            let objectTip = try #require(SceneReading.value(object.y2, scene, at: time)), imageTip = try #require(SceneReading.value(image.y2, scene, at: time))
            #expect(abs((imageTip - 3) / (objectTip - 3) - item.ratio) < 1e-4, "\(item.json)")
            // A real image is in front of the mirror, with the object; a virtual one is behind it.
            let objectX = try #require(SceneReading.number(object.x)), imageX = try #require(SceneReading.number(image.x))
            let mirrorX = try mirrorPosition(scene)
            #expect(objectX < mirrorX)
            if item.name == "imagem real" { #expect(imageX < mirrorX) } else { #expect(imageX > mirrorX) }
            // (image − mirror) / (mirror − object) = −dᵢ/d₀ = m, whatever the scale.
            let ratio: Double = (imageX - mirrorX) / (mirrorX - objectX)
            #expect(abs(ratio - item.ratio) < 1e-4, "\(item.json)")
        }
    }

    /// The x of the mirror's surface on the axis.
    private func mirrorPosition(_ scene: Illustration) throws -> Double {
        if let curve = scene.elements.first(where: { $0.kind == .curve && $0.color == "white" }) {
            return try #require(CompiledIllustration(scene).value(curve.curveX, ["s": 3, "t": 0]))
        }
        let line = try #require(scene.elements.first { element in
            guard element.kind == .line, element.color == "white", let x = SceneReading.number(element.x), let x2 = SceneReading.number(element.x2),
                  let y = SceneReading.number(element.y), let y2 = SceneReading.number(element.y2) else { return false }
            return abs(x - x2) < 1e-9 && abs(y2 - y) > 2.5
        })
        return try #require(SceneReading.number(line.x))
    }
}

@Suite @MainActor struct PremadeRefractionTests {
    @Test func snellsLawAndTheCriticalAngle() throws {
        for (n1, n2, degrees) in [(1.0, 1.5, 40.0), (1.5, 1.0, 30.0), (1.33, 1.0, 20.0), (1.0, 2.4, 70.0), (1.5, 1.33, 50.0)] {
            let theta1 = degrees * Double.pi / 180
            let theta2 = try #require(Refraction.refractedAngle(n1: n1, n2: n2, incidence: theta1))
            #expect(abs(n1 * sin(theta1) - n2 * sin(theta2)) < 1e-12)
            // Into a denser medium the ray bends towards the normal; into a rarer one, away from it.
            #expect(n2 > n1 ? theta2 < theta1 : theta2 > theta1)
        }
        let critical = try #require(Refraction.criticalAngle(n1: 1.5, n2: 1))
        #expect(abs(critical * 180 / Double.pi - 41.81) < 0.01)
        #expect(abs(sin(critical) - 1 / 1.5) < 1e-12)
        #expect(Refraction.criticalAngle(n1: 1, n2: 1.5) == nil)
        // Beyond the critical angle nothing is refracted; just inside it, something is.
        #expect(Refraction.refractedAngle(n1: 1.5, n2: 1, incidence: critical + 0.01) == nil)
        let grazing = try #require(Refraction.refractedAngle(n1: 1.5, n2: 1, incidence: critical - 0.001))
        #expect(grazing > 80 * Double.pi / 180)
        #expect(Refraction.refractedAngle(n1: 1, n2: 1.5, incidence: 89.9 * Double.pi / 180) != nil)
    }

    private func angle(_ element: Illustration.Element, _ scene: Illustration, from origin: Point2D) throws -> Double {
        let time = 0.95 * (scene.duration ?? 0)
        let (a, b) = try #require(SceneReading.ends(element, scene, at: time))
        let tip = a.distance(to: origin) < 1e-9 ? b : a
        return atan2(abs(tip.x - origin.x), abs(tip.y - origin.y)) * 180 / Double.pi
    }

    @Test func refractionIsDrawnWithTheRightAngles() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("refraction", #"{"n1": 1, "n2": 1.5, "angle": 40}"#)))
        let origin = Point2D(x: 5, y: 3)
        let time = 0.95 * (scene.duration ?? 0)
        let incident = try #require(scene.elements.first { element in
            guard element.kind == .line, element.color == "white", let (_, b) = SceneReading.ends(element, scene, at: time) else { return false }
            return b.distance(to: origin) < 1e-9
        })
        let refracted = try #require(scene.elements.first { $0.kind == .line && $0.color == "accent" })
        let reflected = try #require(scene.elements.first { $0.kind == .line && $0.color == "muted" && $0.dashed == true && $0.x == "5.00000" && $0.y == "3.00000" && $0.x2 != "5.00000" })
        let theta1 = try angle(incident, scene, from: origin), theta2 = try angle(refracted, scene, from: origin)
        #expect(abs(theta1 - 40) < 1e-5)
        #expect(abs(1 * sin(theta1 * Double.pi / 180) - 1.5 * sin(theta2 * Double.pi / 180)) < 1e-5)
        // The refracted ray goes below the surface, on the far side of the normal; the reflected one stays above.
        let (_, refractedTip) = try #require(SceneReading.ends(refracted, scene, at: time))
        #expect(refractedTip.y < 3 && refractedTip.x > 5)
        let (_, reflectedTip) = try #require(SceneReading.ends(reflected, scene, at: time))
        #expect(reflectedTip.y > 3 && reflectedTip.x > 5)
        #expect(abs(atan2(reflectedTip.x - 5, reflectedTip.y - 3) * 180 / Double.pi - 40) < 1e-5)
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("θ₁ = 40°"))
        #expect(labels.contains("θ₂ = \(AnimatedFigureCheck.pt(asin(sin(40 * Double.pi / 180) / 1.5) * 180 / Double.pi))°"))
        #expect(!labels.contains { $0.contains("θc") })
    }

    @Test func fromGlassToAirTheCriticalAngleIsMarked() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("refraction", #"{"n1": 1.5, "n2": 1, "angle": 30}"#)))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("θc = 41,8°"))
        #expect(labels.contains("θ₂ = 48,6°"))
        // The marked critical ray makes sin θc = n₂/n₁ with the normal.
        let time = 0.95 * (scene.duration ?? 0)
        let critical = try #require(scene.elements.first { $0.kind == .line && $0.color == "second" && $0.dashed == true })
        let (a, b) = try #require(SceneReading.ends(critical, scene, at: time))
        let tip = a.distance(to: Point2D(x: 5, y: 3)) < 1e-9 ? b : a
        let degrees = atan2(abs(tip.x - 5), abs(tip.y - 3)) * 180 / Double.pi
        #expect(abs(sin(degrees * Double.pi / 180) - 1 / 1.5) < 1e-6)
    }

    @Test func pastTheCriticalAngleTheLightIsTotallyReflected() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("refraction", #"{"n1": 1.5, "n2": 1, "angle": 60}"#)))
        // No refracted ray at all; the reflected ray is a full one at the same angle.
        #expect(!scene.elements.contains { $0.kind == .line && $0.color == "accent" })
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("reflexão total interna"))
        #expect(labels.contains { $0.contains("θ₁ = 60°") && $0.contains("θc = 41,8°") && $0.contains("não há raio refratado") })
        let time = 0.95 * (scene.duration ?? 0)
        let reflected = try #require(scene.elements.first { element in
            guard element.kind == .line, element.color == "white", let (a, b) = SceneReading.ends(element, scene, at: time) else { return false }
            return a.distance(to: Point2D(x: 5, y: 3)) < 1e-9 && b.y > 3
        })
        let (_, tip) = try #require(SceneReading.ends(reflected, scene, at: time))
        #expect(abs(atan2(tip.x - 5, tip.y - 3) * 180 / Double.pi - 60) < 1e-5)
        #expect(!labels.contains { $0.hasPrefix("θ₂") })
    }

    @Test func englishUsesTheDecimalPoint() throws {
        let scene = try #require(PremadeFigure.sample("refraction", #"{"n1": 1, "n2": 1.5, "angle": 40}"#).compile(title: "t", language: "English"))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("θ₂ = 25.4°"))
        #expect(labels.contains("n₂ = 1.5"))
    }
}

@Suite @MainActor struct PremadePrismTests {
    @Test func deviationFollowsTheFormulaAndGrowsWithTheIndex() throws {
        let vertices = PrismOptics.vertices(centreX: 5, baseY: 1.5, side: PremadeFigure.prismSide)
        let aim = Point2D(x: (vertices.left.x + vertices.apex.x) / 2, y: (vertices.left.y + vertices.apex.y) / 2)
        let apex = 60.0 * Double.pi / 180
        for degrees in [56.0, 60.0, 70.0] {
            let theta1 = degrees * Double.pi / 180
            var deviations: [Double] = []
            for color in PrismOptics.colors {
                let passage = try #require(PrismOptics.trace(index: color.index, incidence: theta1, vertices: vertices, aimAt: aim))
                let theta2 = asin(sin(theta1) / color.index)
                let theta3 = apex - theta2
                let theta4 = asin(color.index * sin(theta3))
                let expected: Double = theta1 + theta4 - apex
                #expect(abs(abs(passage.deviation) - expected) < 1e-9, "\(color.name) at \(degrees)°")
                deviations.append(abs(passage.deviation))
                // Enters on the left face and leaves on the right one.
                #expect(passage.enter.x < 5 && passage.exit.x > 5)
            }
            #expect(deviations == deviations.sorted())
            #expect(deviations.last! - deviations.first! > 0.05)
        }
        let indices = PrismOptics.colors.map(\.index)
        #expect(indices == indices.sorted() && Set(indices).count == indices.count)
        #expect(PrismOptics.colors.first?.element == "red" && PrismOptics.colors.last?.element == "violet")
    }

    @Test func tooShallowARayIsTotallyReflectedInsideThePrism() {
        let vertices = PrismOptics.vertices(centreX: 5, baseY: 1.5, side: PremadeFigure.prismSide)
        let aim = Point2D(x: (vertices.left.x + vertices.apex.x) / 2, y: (vertices.left.y + vertices.apex.y) / 2)
        #expect(PrismOptics.trace(index: 1.8075, incidence: 45 * Double.pi / 180, vertices: vertices, aimAt: aim) == nil)
        #expect(PremadeFigure.sample("prismDispersion", #"{"incidence": 45}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func theDrawnRaysFanOutWithVioletBentMost() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("prismDispersion", #"{"incidence": 60}"#)))
        let time = 0.95 * (scene.duration ?? 0)
        let incident = try #require(scene.elements.first { element in
            guard element.kind == .line, element.color == "white", let (a, b) = SceneReading.ends(element, scene, at: time) else { return false }
            return b.x < 5 && a.x < b.x && abs(b.x - a.x) > 1
        })
        let (start, enter) = try #require(SceneReading.ends(incident, scene, at: time))
        let inAngle = atan2(enter.y - start.y, enter.x - start.x)
        var turns: [Double] = []
        for color in PrismOptics.colors {
            let lines = scene.elements.filter { $0.kind == .line && $0.color == color.element }
            #expect(lines.count == 2, Comment(rawValue: color.element))
            let outside = try #require(lines.max { (SceneReading.number($0.x) ?? 0) < (SceneReading.number($1.x) ?? 0) })
            let (a, b) = try #require(SceneReading.ends(outside, scene, at: time))
            #expect(a.x > 5 && b.x > a.x)
            // Turned towards the base of the prism by the deviation of the formula.
            turns.append(inAngle - atan2(b.y - a.y, b.x - a.x))
        }
        #expect(turns.allSatisfy { $0 > 0 })
        #expect(turns == turns.sorted())
        let theta1 = 60.0 * Double.pi / 180, apex = 60.0 * Double.pi / 180
        for (color, turn) in zip(PrismOptics.colors, turns) {
            let expected: Double = theta1 + asin(color.index * sin(apex - asin(sin(theta1) / color.index))) - apex
            #expect(abs(turn - expected) < 2e-3, Comment(rawValue: color.element))
        }
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("luz branca"))
        #expect(labels.contains("vermelho") && labels.contains("violeta"))
    }
}

@Suite @MainActor struct PremadeDoubleSlitTests {
    @Test func fringeSpacingIsLambdaLOverD() {
        #expect(abs(Interference.fringeSpacing(wavelength: 600e-9, distance: 2, separation: 0.5e-3) - 2.4e-3) < 1e-12)
        // Doubling d halves the spacing; doubling λ or L doubles it.
        let base = Interference.fringeSpacing(wavelength: 500e-9, distance: 1, separation: 1e-3)
        #expect(abs(Interference.fringeSpacing(wavelength: 500e-9, distance: 1, separation: 2e-3) - base / 2) < 1e-15)
        #expect(abs(Interference.fringeSpacing(wavelength: 1000e-9, distance: 1, separation: 1e-3) - 2 * base) < 1e-15)
        #expect(abs(Interference.fringeSpacing(wavelength: 500e-9, distance: 2, separation: 1e-3) - 2 * base) < 1e-15)
    }

    @Test func intensityPeaksAtWholeWavelengthsOfPathDifference() {
        for m in [-3.0, -1.0, 0.0, 1.0, 2.0] { #expect(abs(Interference.intensity(pathDifferenceInWavelengths: m) - 1) < 1e-12) }
        for m in [-2.5, -0.5, 0.5, 1.5] { #expect(Interference.intensity(pathDifferenceInWavelengths: m) < 1e-12) }
        #expect(abs(Interference.intensity(pathDifferenceInWavelengths: 0.25) - 0.5) < 1e-12)
        // On the screen the path difference in wavelengths is y/Δy, so the maxima are at y = mΔy.
        let spacing = Interference.fringeSpacing(wavelength: 600e-9, distance: 2, separation: 0.5e-3)
        for m in -3...3 { #expect(abs(Interference.intensity(pathDifferenceInWavelengths: Double(m) * spacing / spacing) - 1) < 1e-12) }
    }

    @Test func theDrawnPatternPeaksAtTheBrightFringes() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("doubleSlit", #"{"wavelength": 600, "separation": 0.5, "screenDistance": 2}"#)))
        let curve = try #require(scene.elements.first { $0.kind == .curve && $0.color == "second" })
        let compiled = CompiledIllustration(scene)
        func plotted(_ y: Double) -> Double { compiled.value(curve.curveX, ["s": y, "t": 0]) ?? .nan }
        let marks = scene.elements.filter { $0.kind == .rect && $0.color == "accent" }
        #expect(marks.count == 7)
        let centres = marks.compactMap { mark -> Double? in
            guard let y = SceneReading.number(mark.y), let h = SceneReading.number(mark.h) else { return nil }
            return y + h / 2
        }.sorted()
        let gaps = zip(centres.dropFirst(), centres).map { $0 - $1 }
        #expect(gaps.allSatisfy { abs($0 - PremadeFigure.fringeSpacingOnPage) < 1e-4 })
        let peak = PremadeFigure.slitScreenX + PremadeFigure.slitPlotWidth
        for centre in centres {
            #expect(abs(plotted(centre) - peak) < 1e-3)
            #expect(abs(plotted(centre + PremadeFigure.fringeSpacingOnPage / 2) - PremadeFigure.slitScreenX) < 1e-3)
        }
        #expect(abs(centres[3] - 3) < 1e-4)
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains { $0.contains("Δy = λL/d = 2,4 mm") })
        for order in ["−3", "−2", "−1", "0", "1", "2", "3"] { #expect(labels.contains(order), Comment(rawValue: order)) }
        // Both rays go to the same point of the screen, one from each slit.
        let rays = scene.elements.filter { $0.kind == .line && $0.color == "accent" }
        #expect(rays.count == 2)
        let time = 0.95 * (scene.duration ?? 0)
        let ends = rays.compactMap { SceneReading.ends($0, scene, at: time) }
        #expect(Set(ends.map { $0.0.y }) == [2.5, 3.5])
        #expect(ends.allSatisfy { $0.1.distance(to: ends[0].1) < 1e-9 })
    }

    @Test func spacingInTheCaptionFollowsTheParameters() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("doubleSlit", #"{"wavelength": 500, "separation": 1, "screenDistance": 3}"#)))
        // 500 nm × 3 m / 1 mm = 1.5 mm.
        #expect(AnimatedFigureCheck.finalLabels(scene).contains { $0.contains("Δy = λL/d = 1,5 mm") })
    }
}

@Suite @MainActor struct PremadeSpectrumTests {
    @Test func bandsFillTheSpectrumWithoutGapsOrOverlaps() {
        let bands = ElectromagneticSpectrum.bands
        #expect(bands.map(\.en) == ["Radio", "Microwaves", "Infrared", "Visible", "Ultraviolet", "X-rays", "Gamma rays"])
        for band in bands { #expect(band.longest > band.shortest) }
        for (before, after) in zip(bands, bands.dropFirst()) { #expect(before.shortest == after.longest, "\(before.en) / \(after.en)") }
        // Frequency grows as the wavelength shrinks: c = λf.
        for band in bands {
            let low = ElectromagneticSpectrum.frequency(wavelength: band.longest), high = ElectromagneticSpectrum.frequency(wavelength: band.shortest)
            #expect(low < high)
            #expect(abs(low * band.longest - ElectromagneticSpectrum.lightSpeed) < 1)
        }
        let visible = bands[3]
        #expect(visible.longest == 700e-9 && visible.shortest == 400e-9)
        #expect(abs(ElectromagneticSpectrum.frequency(wavelength: visible.longest) - 4.28e14) < 0.01e14)
        #expect(abs(ElectromagneticSpectrum.frequency(wavelength: visible.shortest) - 7.49e14) < 0.01e14)
    }

    @Test func theBarListsTheBandsFromRadioToGamma() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("emSpectrum", "{}")))
        let names = ["Rádio", "Micro-ondas", "Infravermelho", "Visível", "Ultravioleta", "Raios X", "Raios gama"]
        let positions = names.compactMap { name in scene.elements.first { $0.kind == .label && $0.text == name }.flatMap { SceneReading.number($0.x) } }
        #expect(positions.count == names.count)
        #expect(positions == positions.sorted())
        let labels = AnimatedFigureCheck.finalLabels(scene)
        for text in ["1 m", "1 mm", "700 nm", "400 nm", "10 nm", "10 pm"] { #expect(labels.contains(text), Comment(rawValue: text)) }
        #expect(labels.contains("4,3×10¹⁴ Hz") && labels.contains("7,5×10¹⁴ Hz"))
        #expect(labels.contains("3×10⁸ Hz") && labels.contains("3×10¹¹ Hz") && labels.contains("3×10¹⁶ Hz") && labels.contains("3×10¹⁹ Hz"))
    }

    @Test func visibleLightSitsBetweenInfraredAndUltravioletRedFirst() throws {
        let scene = try #require(AnimatedFigureCheck.scene(PremadeFigure.sample("emSpectrum", "{}")))
        func labelX(_ text: String) -> Double? { scene.elements.first { $0.kind == .label && $0.text == text }.flatMap { SceneReading.number($0.x) } }
        let from = try #require(labelX("700 nm")), to = try #require(labelX("400 nm"))
        var previous = -Double.infinity
        for color in PremadeFigure.visibleColors {
            let piece = try #require(scene.elements.first { $0.kind == .rect && $0.color == color })
            let x = try #require(SceneReading.number(piece.x))
            #expect(x > previous && x >= from - 1e-9 && x < to)
            previous = x
        }
    }

    @Test func englishNamesTheBands() throws {
        let scene = try #require(PremadeFigure.sample("emSpectrum", "{}").compile(title: "t", language: "English"))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("Microwaves") && labels.contains("Gamma rays") && labels.contains("4.3×10¹⁴ Hz"))
    }
}
