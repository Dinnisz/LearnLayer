//
//  PremadeFigureOptics.swift
//  LearnLayer
//

import Foundation

extension PremadeFigure {
    // MARK: Layout shared by lenses and mirrors

    /// One scale for x and y, so angles in the rays are the angles on the page, and the
    /// x of the lens or mirror, chosen to centre what has to be seen.
    static func opticsLayout(xs: [Double], ys: [Double]) -> (scale: Double, centre: Double)? {
        let left = max(-(xs.min() ?? 0), 0), right = max(xs.max() ?? 0, 0)
        let height = max(ys.map { abs($0) }.max() ?? 1, 1e-6)
        let span = max(left + right, 1e-6)
        let scale = min(8.6 / span, 2.0 / height, 2.4)
        guard scale.isFinite, scale > 0 else { return nil }
        let slack = (8.6 - span * scale) / 2
        return (scale, 0.7 + slack + left * scale)
    }

    static let opticsBox: PictureBox = (0.4, 9.6, 0.9, 5.1)

    /// Draws the segments one after the other from `start`, each ray taking `perRay` seconds.
    private func drawRays(_ rays: [[RaySegment]], toWorld: (Point2D) -> Point2D, canvas: inout FigureCanvas, start: Double, perRay: Double) -> Double {
        let colors = ["white", "accent", "second"]
        var clock = start
        for (index, ray) in rays.enumerated() {
            let color = colors[index % colors.count]
            var local = clock
            for (position, segment) in ray.enumerated() {
                let a = toWorld(segment.from), b = toWorld(segment.to)
                let box = Self.opticsBox
                guard let piece = PlaneGeometry.clip(Segment2D(x1: a.x, y1: a.y, x2: b.x, y2: b.y),
                                                     minX: box.minX, maxX: box.maxX, minY: box.minY, maxY: box.maxY),
                      piece.length > 1e-6 else { continue }
                let from = Point2D(x: piece.x1, y: piece.y1), to = Point2D(x: piece.x2, y: piece.y2)
                let take = [0.6, 0.8, 0.4][min(position, 2)]
                canvas.growingLine(from, to, start: local, end: local + take, color: segment.virtual ? "muted" : color, dashed: segment.virtual)
                local += take
            }
            clock += perRay
        }
        return clock
    }

    private func imageSentence(_ image: OpticalImage, _ canvas: FigureCanvas) -> String {
        guard let m = image.magnification else {
            return canvas.say("Imagem no infinito: os raios saem paralelos", "Image at infinity: the rays leave parallel")
        }
        let size: String
        if abs(abs(m) - 1) < 5e-4 {
            size = canvas.say("do mesmo tamanho", "same size")
        } else if abs(m) > 1 {
            size = canvas.say("ampliada", "magnified")
        } else {
            size = canvas.say("reduzida", "reduced")
        }
        let kind = image.real ? canvas.say("real", "real") : canvas.say("virtual", "virtual")
        let way = image.upright ? canvas.say("direita", "upright") : canvas.say("invertida", "inverted")
        return canvas.say("Imagem \(kind), \(way), \(size) (m = \(canvas.number(m)))", "\(kind.capitalized) image, \(way), \(size) (m = \(canvas.number(m)))")
    }

    // MARK: Lens

    func compileLensRays(title: String, language: String) -> Illustration? {
        let kind = textParam("kind") ?? "converging"
        guard ["converging", "diverging"].contains(kind), let magnitude = numberParam("focal"), magnitude > 0 else { return nil }
        let distance = numberParam("objectDistance") ?? 2.5 * magnitude
        let height = numberParam("objectHeight") ?? 0.4 * magnitude
        guard distance > 0, height > 0 else { return nil }
        let focal = kind == "converging" ? magnitude : -magnitude
        let image = RayOptics.lensImage(focal: focal, distance: distance, height: height)
        let probe = RayOptics.lensRays(focal: focal, distance: distance, height: height, reach: 0)
        var xs: [Double] = [-distance, -magnitude, magnitude, 0]
        var ys: [Double] = [height]
        if let ix = image.x, let ih = image.height {
            xs.append(ix)
            ys.append(ih)
        }
        for ray in probe { if let hit = ray.first?.to { ys.append(hit.y) } }
        guard let layout = Self.opticsLayout(xs: xs, ys: ys), layout.scale * magnitude >= 0.4 else { return nil }
        let s = layout.scale, cx = layout.centre
        func world(_ p: Point2D) -> Point2D { Point2D(x: cx + s * p.x, y: 3 + s * p.y) }
        let reach = (9.3 - cx) / s
        let rays = RayOptics.lensRays(focal: focal, distance: distance, height: height, reach: reach)
        var canvas = FigureCanvas(language: language)
        // Axis, lens and its focal points.
        canvas.line(0.6, 3, 9.4, 3, color: "muted")
        let half = min(2.1, max(1.4, 1.15 * s * (ys.map { abs($0) }.max() ?? 1)))
        canvas.line(cx, 3 - half, cx, 3 + half, color: "white")
        for sign in [1.0, -1.0] {
            let end = 3 + sign * half
            if kind == "converging" {
                canvas.line(cx - 0.17, end - sign * 0.22, cx, end, color: "white")
                canvas.line(cx + 0.17, end - sign * 0.22, cx, end, color: "white")
            } else {
                canvas.line(cx - 0.17, end + sign * 0.22, cx, end, color: "white")
                canvas.line(cx + 0.17, end + sign * 0.22, cx, end, color: "white")
            }
        }
        let leftName = kind == "converging" ? "F" : "F′", rightName = kind == "converging" ? "F′" : "F"
        for (x, name) in [(cx - s * magnitude, leftName), (cx + s * magnitude, rightName)] {
            canvas.dot(x, 3, color: "muted")
            canvas.label(name, x, 3 - 0.38, anchor: "center", color: "muted")
        }
        // The object.
        let objectX = cx - s * distance
        canvas.namedArrow(objectX, 3, objectX, 3 + s * height, text: canvas.say("objeto", "object"), color: "accent")
        let clock = drawRays(rays, toWorld: world, canvas: &canvas, start: 0.8, perRay: 1.8)
        // The image.
        if let ix = image.x, let ih = image.height {
            let x = cx + s * ix, tip = 3 + s * ih
            let name = image.real ? canvas.say("imagem real", "real image") : canvas.say("imagem virtual", "virtual image")
            if image.real {
                canvas.namedArrow(x, 3, x, "\(Anim.n(3)) + \(Anim.lit(s * ih))*\(Anim.ramp(clock, clock + 0.5))", text: name, color: "second", visible: Anim.after(clock))
            } else {
                canvas.elements.append(.init(kind: .line, x: Anim.n(x), y: Anim.n(3), x2: Anim.n(x), y2: Anim.n(tip), text: name, color: "second", dashed: true,
                                             visible: Anim.after(clock)))
            }
        } else {
            canvas.label(canvas.say("imagem no infinito", "image at infinity"), 7.6, 2.5, anchor: "center", color: "second", visible: Anim.after(clock))
        }
        let unit = textParam("unit") ?? "cm"
        var numbers = "f = \(canvas.number(focal)) \(unit) · d₀ = \(canvas.number(distance)) \(unit)"
        if let di = image.distance { numbers += " · dᵢ = \(canvas.number(di)) \(unit)" } else { numbers += " · dᵢ → ∞" }
        canvas.caption(numbers, row: 0, color: "white", visible: Anim.after(0.3))
        canvas.caption(imageSentence(image, canvas), row: 1, color: "second", visible: Anim.after(clock))
        let dMin = max(magnitude * 0.55, 0.5), dMax = magnitude * 4
        let parameters = [Self.slider("objectDistance", label: "d₀", value: distance, min: dMin, max: dMax)]
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: clock + 0.8), parameters: parameters))
    }

    // MARK: Mirrors

    func compileMirrorRays(title: String, language: String) -> Illustration? {
        let kind = textParam("kind") ?? "concave"
        guard ["plane", "concave", "convex"].contains(kind) else { return nil }
        let distance = numberParam("objectDistance") ?? 3
        let magnitude = numberParam("focal") ?? 2
        let height = numberParam("objectHeight") ?? 0.4 * (kind == "plane" ? 3 : magnitude)
        guard distance > 0, height > 0, kind == "plane" || magnitude > 0 else { return nil }
        if kind == "plane" { return compilePlaneMirror(title: title, language: language, distance: distance, height: height) }
        let focal = kind == "concave" ? magnitude : -magnitude
        let image = RayOptics.mirrorImage(focal: focal, distance: distance, height: height)
        let probe = RayOptics.mirrorRays(focal: focal, distance: distance, height: height, reach: -1)
        var xs: [Double] = [-distance, -focal, -2 * focal, 0]
        var ys: [Double] = [height]
        if let ix = image.x, let ih = image.height {
            xs.append(ix)
            ys.append(ih)
        }
        for ray in probe { if let hit = ray.first?.to { ys.append(hit.y) } }
        guard let layout = Self.opticsLayout(xs: xs, ys: ys), layout.scale * magnitude >= 0.4 else { return nil }
        let s = layout.scale, mx = layout.centre
        func world(_ p: Point2D) -> Point2D { Point2D(x: mx + s * p.x, y: 3 + s * p.y) }
        let reach = -(mx - 0.7) / s
        let rays = RayOptics.mirrorRays(focal: focal, distance: distance, height: height, reach: reach)
        var canvas = FigureCanvas(language: language)
        canvas.line(0.6, 3, 9.4, 3, color: "muted")
        // The mirror, with its back hatched; the curve is exaggerated for the eye, the rays are paraxial.
        let half = min(2.1, max(1.4, 1.15 * s * (ys.map { abs($0) }.max() ?? 1)))
        let bulge = kind == "concave" ? -0.28 : 0.28
        canvas.curve(x: "\(Anim.n(mx)) + \(Anim.lit(bulge))*((s-3)/\(Anim.n(half)))^2", y: "s", from: Anim.n(3 - half), to: Anim.n(3 + half), color: "white")
        var offset = -half
        while offset <= half + 1e-9 {
            let x = mx + bulge * (offset / half) * (offset / half), y = 3 + offset
            canvas.line(x, y, x + 0.2, y - 0.2, color: "muted")
            offset += 0.3
        }
        for (x, name) in [(mx - s * focal, "F"), (mx - 2 * s * focal, "C")] {
            canvas.dot(x, 3, color: "muted")
            canvas.label(name, x, 3 - 0.38, anchor: "center", color: "muted")
        }
        let objectX = mx - s * distance
        canvas.namedArrow(objectX, 3, objectX, 3 + s * height, text: canvas.say("objeto", "object"), color: "accent")
        let clock = drawRays(rays, toWorld: world, canvas: &canvas, start: 0.8, perRay: 1.8)
        if let ix = image.x, let ih = image.height {
            let x = mx + s * ix, tip = 3 + s * ih
            let name = image.real ? canvas.say("imagem real", "real image") : canvas.say("imagem virtual", "virtual image")
            if image.real {
                canvas.namedArrow(x, 3, x, "\(Anim.n(3)) + \(Anim.lit(s * ih))*\(Anim.ramp(clock, clock + 0.5))", text: name, color: "second", visible: Anim.after(clock))
            } else {
                canvas.elements.append(.init(kind: .line, x: Anim.n(x), y: Anim.n(3), x2: Anim.n(x), y2: Anim.n(tip), text: name, color: "second", dashed: true,
                                             visible: Anim.after(clock)))
            }
        } else {
            canvas.label(canvas.say("imagem no infinito", "image at infinity"), 3.0, 2.4, anchor: "center", color: "second", visible: Anim.after(clock))
        }
        let unit = textParam("unit") ?? "cm"
        var numbers = "f = \(canvas.number(focal)) \(unit) · d₀ = \(canvas.number(distance)) \(unit)"
        if let di = image.distance { numbers += " · dᵢ = \(canvas.number(di)) \(unit)" } else { numbers += " · dᵢ → ∞" }
        canvas.caption(numbers, row: 0, color: "white", visible: Anim.after(0.3))
        canvas.caption(imageSentence(image, canvas), row: 1, color: "second", visible: Anim.after(clock))
        let dMin = max(magnitude * 0.55, 0.5), dMax = magnitude * 4
        let parameters = [Self.slider("objectDistance", label: "d₀", value: distance, min: dMin, max: dMax)]
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: clock + 0.8), parameters: parameters))
    }

    private func compilePlaneMirror(title: String, language: String, distance: Double, height: Double) -> Illustration? {
        let hits = [0.4 * height, 1.6 * height]
        guard let layout = Self.opticsLayout(xs: [-distance, distance, 0], ys: [height] + hits) else { return nil }
        let s = layout.scale, mx = layout.centre
        func world(_ p: Point2D) -> Point2D { Point2D(x: mx + s * p.x, y: 3 + s * p.y) }
        let reach = -(mx - 0.7) / s
        let tip = Point2D(x: -distance, y: height)
        let rays = hits.map { RayOptics.planeMirrorRay(source: tip, hitHeight: $0, reach: reach) }
        var canvas = FigureCanvas(language: language)
        canvas.line(0.6, 3, 9.4, 3, color: "muted")
        let half = min(2.1, max(1.4, 1.15 * s * (hits.map { abs($0) }.max() ?? 1)))
        canvas.line(mx, 3 - half, mx, 3 + half, color: "white")
        var offset = -half
        while offset <= half + 1e-9 {
            canvas.line(mx, 3 + offset, mx + 0.2, 3 + offset - 0.2, color: "muted")
            offset += 0.3
        }
        let objectX = mx - s * distance
        canvas.namedArrow(objectX, 3, objectX, 3 + s * height, text: canvas.say("objeto", "object"), color: "accent")
        // The normal at the first point of incidence: both angles are measured from it.
        let normalY = world(Point2D(x: 0, y: hits[0])).y
        canvas.line(mx - 1.3, normalY, mx, normalY, color: "muted", dashed: true, visible: Anim.after(0.6))
        let clock = drawRays(rays, toWorld: world, canvas: &canvas, start: 0.8, perRay: 1.8)
        let imageX = mx + s * distance
        canvas.elements.append(.init(kind: .line, x: Anim.n(imageX), y: Anim.n(3), x2: Anim.n(imageX), y2: Anim.n(3 + s * height),
                                     text: canvas.say("imagem virtual", "virtual image"), color: "second", dashed: true, visible: Anim.after(clock)))
        canvas.caption(canvas.say("Lei da reflexão: θᵢ = θᵣ (medidos a partir da normal)", "Law of reflection: θᵢ = θᵣ (from the normal)"),
                       row: 0, color: "white", visible: Anim.after(0.3))
        let planeSummary = canvas.say("Imagem virtual, direita, do mesmo tamanho, à mesma distância do espelho",
                                      "Virtual image, upright, same size, as far behind the mirror")
        let summaryVisible = Anim.after(0.3)
        let summarySeeds: [(Double, Double)] = [(0.28, 0.58), (0.28, 0.88), (8.6, 0.58), (5.0, 0.72)]
        var placedSummary = false
        for (sx, sy) in summarySeeds where !placedSummary {
            placedSummary = canvas.labelBeside(planeSummary, sx, sy, color: "second", visible: summaryVisible)
        }
        if !placedSummary {
            canvas.label(planeSummary, 0.22, 0.55, anchor: "leading", color: "second", visible: summaryVisible, claim: false)
        }
        let parameters = [Self.slider("objectDistance", label: "d₀", value: distance, min: 0.5, max: 5)]
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: clock + 0.8), parameters: parameters))
    }

    // MARK: Refraction

    func compileRefraction(title: String, language: String) -> Illustration? {
        let n1 = numberParam("n1") ?? 1, n2 = numberParam("n2") ?? 1.5
        let degrees = numberParam("angle") ?? 40
        guard n1 >= 1, n2 >= 1, n1 <= 4, n2 <= 4, degrees > 0, degrees < 90 else { return nil }
        let theta1 = degrees * Double.pi / 180
        let theta2 = Refraction.refractedAngle(n1: n1, n2: n2, incidence: theta1)
        let critical = Refraction.criticalAngle(n1: n1, n2: n2)
        var canvas = FigureCanvas(language: language)
        let o = Point2D(x: 5, y: 3), length = 2.1
        let words = TemplateWords(language: language)
        func deg(_ radians: Double) -> String { words.number(radians * 180 / Double.pi) + "°" }
        canvas.box(1.2, 0.95, width: 7.6, height: 2.05, color: "muted")
        canvas.line(1.2, 3, 8.8, 3, color: "white")
        canvas.line(5, 0.95, 5, 5.05, color: "muted", dashed: true)
        canvas.label(canvas.say("normal", "normal"), 5.45, 4.9, anchor: "leading", color: "muted")
        canvas.label("n₁ = \(canvas.number(n1))", 1.4, 3.35, anchor: "leading", color: "white")
        canvas.label("n₂ = \(canvas.number(n2))", 1.4, 2.65, anchor: "leading", color: "white")
        // The incident ray arrives from the upper left.
        let from = Point2D(x: o.x - length * sin(theta1), y: o.y + length * cos(theta1))
        canvas.growingLine(from, o, start: 0.5, end: 1.5, color: "white")
        var end = 2.6
        let reflectedTo = Point2D(x: o.x + length * sin(theta1), y: o.y + length * cos(theta1))
        if let theta2 {
            let refractedTo = Point2D(x: o.x + length * sin(theta2), y: o.y - length * cos(theta2))
            canvas.growingLine(o, refractedTo, start: 1.5, end: 2.5, color: "accent")
            canvas.growingLine(o, reflectedTo, start: 1.5, end: 2.5, color: "muted", dashed: true)
            canvas.curve(x: "5 + 0.8*sin(s)", y: "3 - 0.8*cos(s)", from: "0", to: Anim.n(theta2), color: "accent", visible: Anim.after(2.5))
            canvas.label("θ₂ = \(deg(theta2))", o.x + 1.15 * sin(theta2 / 2) + 0.12, o.y - 1.15 * cos(theta2 / 2), anchor: "leading", color: "accent", visible: Anim.after(2.5))
        } else {
            canvas.growingLine(o, reflectedTo, start: 1.5, end: 2.5, color: "white")
            canvas.label(canvas.say("reflexão total interna", "total internal reflection"), 6.9, 1.8, anchor: "center", color: "accent", visible: Anim.after(2.5))
        }
        canvas.curve(x: "5 - 0.8*sin(s)", y: "3 + 0.8*cos(s)", from: "0", to: Anim.n(theta1), color: "white", visible: Anim.after(1.5))
        canvas.label("θ₁ = \(deg(theta1))", o.x - 1.15 * sin(theta1 / 2) - 0.12, o.y + 1.15 * cos(theta1 / 2), anchor: "trailing", color: "white", visible: Anim.after(1.5))
        if let critical {
            // The incidence at which the refracted ray would just graze the surface.
            let tip = Point2D(x: o.x - length * sin(critical), y: o.y + length * cos(critical))
            canvas.growingLine(o, tip, start: 2.6, end: 3.2, color: "second", dashed: true)
            canvas.label("θc = \(deg(critical))", tip.x - 0.1, tip.y + 0.3, anchor: "trailing", color: "second", visible: Anim.after(3.2))
            end = 3.4
        }
        if let theta2 {
            let ratio = canvas.number(n1 * sin(theta1) / n2)
            canvas.caption(canvas.say("sen θ₂ = \(ratio) → θ₂ = \(deg(theta2))", "sin θ₂ = \(ratio) → θ₂ = \(deg(theta2))"), row: 0, color: "white", visible: Anim.after(1.5))
        } else if let critical {
            canvas.caption(canvas.say("θ₁ = \(deg(theta1)) > θc = \(deg(critical)): não há raio refratado", "θ₁ = \(deg(theta1)) > θc = \(deg(critical)): no refracted ray"),
                           row: 0, color: "white", visible: Anim.after(1.5))
        }
        canvas.caption(canvas.say("n₁ sen θ₁ = n₂ sen θ₂", "n₁ sin θ₁ = n₂ sin θ₂"), row: 1, color: "white", visible: Anim.after(0.3))
        let parameters = [
            Self.slider("angle", label: "θ₁", value: degrees, min: 10, max: 85),
            Self.slider("n2", label: "n₂", value: n2, min: 1, max: 4),
        ]
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6), parameters: parameters))
    }

    // MARK: Prism

    static let prismSide = 2.6

    func compilePrismDispersion(title: String, language: String) -> Illustration? {
        let degrees = numberParam("incidence") ?? 60
        guard degrees >= 56, degrees <= 75 else { return nil }
        let incidence = degrees * Double.pi / 180
        let v = PrismOptics.vertices(centreX: 5, baseY: 1.5, side: Self.prismSide)
        let aim = Point2D(x: (v.left.x + v.apex.x) / 2, y: (v.left.y + v.apex.y) / 2)
        var passages: [(PrismColor, PrismOptics.Passage)] = []
        for color in PrismOptics.colors {
            guard let passage = PrismOptics.trace(index: color.index, incidence: incidence, vertices: v, aimAt: aim) else { return nil }
            passages.append((color, passage))
        }
        var canvas = FigureCanvas(language: language)
        let box = Self.opticsBox
        canvas.line(v.left.x, v.left.y, v.right.x, v.right.y, color: "white")
        canvas.line(v.left.x, v.left.y, v.apex.x, v.apex.y, color: "white")
        canvas.line(v.apex.x, v.apex.y, v.right.x, v.right.y, color: "white")
        // White light in: one ray towards the entry point.
        guard let first = passages.first?.1 else { return nil }
        let incoming = PrismOptics.incomingDirection(incidence: incidence)
        let backTo = Point2D(x: first.enter.x - incoming.x * 10, y: first.enter.y - incoming.y * 10)
        guard let entering = PlaneGeometry.clip(Segment2D(x1: backTo.x, y1: backTo.y, x2: first.enter.x, y2: first.enter.y),
                                                minX: box.minX, maxX: box.maxX, minY: box.minY, maxY: box.maxY) else { return nil }
        let start = Point2D(x: entering.x1, y: entering.y1)
        canvas.growingLine(start, first.enter, start: 0.4, end: 1.4, color: "white")
        canvas.label(canvas.say("luz branca", "white light"), start.x + 0.1, start.y + 0.4, anchor: "leading", color: "white")
        for (index, entry) in passages.enumerated() {
            let (color, passage) = entry
            let begin = 1.4 + 0.25 * Double(index)
            canvas.growingLine(passage.enter, passage.exit, start: begin, end: begin + 0.4, color: color.element)
            let far = Point2D(x: passage.exit.x + passage.exitDirection.x * 12, y: passage.exit.y + passage.exitDirection.y * 12)
            if let piece = PlaneGeometry.clip(Segment2D(x1: passage.exit.x, y1: passage.exit.y, x2: far.x, y2: far.y),
                                              minX: box.minX, maxX: box.maxX, minY: box.minY, maxY: box.maxY) {
                canvas.growingLine(Point2D(x: piece.x1, y: piece.y1), Point2D(x: piece.x2, y: piece.y2), start: begin + 0.4, end: begin + 1.2, color: color.element)
                if index == 0 || index == passages.count - 1 {
                    canvas.labelBeside(canvas.say(color.name, color.element), piece.x2, piece.y2, color: color.element, visible: Anim.after(begin + 1.2))
                }
            }
        }
        canvas.caption(canvas.say("Dispersão: o índice de refração depende da cor", "Dispersion: the refractive index depends on colour"),
                       row: 0, color: "white", visible: Anim.after(0.3))
        canvas.caption(canvas.say("Violeta (n maior) desvia-se mais do que o vermelho", "Violet (larger n) is deviated more than red"),
                       row: 1, color: "white", visible: Anim.after(3.2))
        let parameters = [Self.slider("incidence", label: "θᵢ", value: degrees, min: 56, max: 75)]
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: 4.0), parameters: parameters))
    }

    // MARK: Double slit

    /// Screen distance between neighbouring fringes in the picture.
    static let fringeSpacingOnPage = 0.55
    static let slitScreenX = 6.4
    static let slitPlotWidth = 2.5

    func compileDoubleSlit(title: String, language: String) -> Illustration? {
        let wavelength = numberParam("wavelength") ?? 600          // nm
        let separation = numberParam("separation") ?? 0.5          // mm
        let screen = numberParam("screenDistance") ?? 2            // m
        guard wavelength > 0, separation > 0, screen > 0 else { return nil }
        let spacingMillimetres = Interference.fringeSpacing(wavelength: wavelength * 1e-9, distance: screen, separation: separation * 1e-3) * 1000
        var canvas = FigureCanvas(language: language)
        let barrierX = 2.4, screenX = Self.slitScreenX
        canvas.line(barrierX, 0.85, barrierX, 2.45, color: "white")
        canvas.line(barrierX, 2.55, barrierX, 3.45, color: "white")
        canvas.line(barrierX, 3.55, barrierX, 5.15, color: "white")
        canvas.line(screenX, 0.85, screenX, 5.15, color: "white")
        // Plane wave arriving from the left.
        for y in [2.3, 3.0, 3.7] { canvas.arrow(0.8, y, 1.8, y, color: "muted", visible: Anim.after(0.2)) }
        canvas.label(canvas.say("fendas", "slits"), barrierX, 5.45, anchor: "center", color: "white")
        canvas.label(canvas.say("ecrã", "screen"), screenX, 5.45, anchor: "center", color: "white")
        // Rays from each slit to the first-order maximum (schematic, not to scale).
        let target = 3 + Self.fringeSpacingOnPage
        for slitY in [2.5, 3.5] {
            canvas.growingLine(Point2D(x: barrierX, y: slitY), Point2D(x: screenX, y: target), start: 0.8, end: 1.8, color: "accent")
        }
        // The pattern: I = I₀ cos²(π y / Δy).
        let k = Self.fringeSpacingOnPage
        canvas.curve(x: "\(Anim.n(screenX)) + \(Anim.n(Self.slitPlotWidth))*cos(pi*(s-3)/\(Anim.n(k)))^2", y: "s", from: Anim.n(0.95),
                     to: "\(Anim.n(0.95)) + \(Anim.n(4.1))*\(Anim.ramp(1.8, 3.4))", color: "second")
        for order in -3...3 {
            let y = 3 + Double(order) * k
            canvas.box(screenX - 0.12, y - 0.05, width: 0.12, height: 0.1, color: "accent", visible: Anim.after(3.4))
            canvas.label(order == 0 ? "0" : "\(order < 0 ? "−" : "")\(abs(order))", 9.2, y, anchor: "center", color: "muted", visible: Anim.after(3.4))
        }
        canvas.label("m", 9.2, 4.95, anchor: "center", color: "muted", visible: Anim.after(3.4))
        let setup = "λ = \(canvas.number(wavelength)) nm · d = \(canvas.number(separation)) mm · L = \(canvas.number(screen)) m"
        canvas.caption("\(setup) → Δy = λL/d = \(canvas.number(spacingMillimetres)) mm", row: 1, color: "white", visible: Anim.after(0.3))
        let parameters = [
            Self.slider("wavelength", label: "λ (nm)", value: wavelength, min: 400, max: 700),
            Self.slider("separation", label: "d (mm)", value: separation, min: 0.2, max: 2),
        ]
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: 4.0), parameters: parameters))
    }

    // MARK: Electromagnetic spectrum

    static func superscript(_ digits: Int) -> String {
        let map: [Character: Character] = ["0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹"]
        return String(String(digits).map { map[$0] ?? $0 })
    }

    static func wavelengthText(_ metres: Double, _ canvas: FigureCanvas) -> String {
        if metres >= 1 { return "\(canvas.number(metres)) m" }
        if metres >= 1e-3 { return "\(canvas.number(metres * 1e3)) mm" }
        if metres >= 1e-9 { return "\(canvas.number(metres * 1e9)) nm" }
        return "\(canvas.number(metres * 1e12)) pm"
    }

    static func frequencyText(wavelength: Double, _ canvas: FigureCanvas) -> String {
        let frequency = ElectromagneticSpectrum.frequency(wavelength: wavelength)
        var exponent = Int(floor(log10(frequency)))
        var mantissa = frequency / pow(10, Double(exponent))
        if mantissa >= 9.95 { mantissa = 1; exponent += 1 }
        return "\(canvas.number(mantissa, digits: 2))×10\(superscript(exponent)) Hz"
    }

    static let visibleColors = ["red", "orange", "yellow", "green", "blue", "violet"]

    func compileEMSpectrum(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        let bands = ElectromagneticSpectrum.bands
        let left = 0.8, width = 1.2, barY = 2.9, barHeight = 0.8
        for (index, band) in bands.enumerated() {
            let x = left + width * Double(index)
            let shown = Anim.after(0.3 + 0.35 * Double(index))
            if band.en == "Visible" {
                let piece = width / Double(Self.visibleColors.count)
                for (shade, color) in Self.visibleColors.enumerated() {
                    canvas.box(x + piece * Double(shade), barY, width: piece, height: barHeight, color: color, visible: shown)
                }
            } else {
                canvas.box(x, barY, width: width, height: barHeight, color: "muted", visible: shown)
            }
            canvas.label(canvas.say(band.pt, band.en), x + width / 2, index.isMultiple(of: 2) ? 4.15 : 4.7, anchor: "center", color: "white", visible: shown)
        }
        // Where one band ends and the next begins: the wavelength and the frequency c/λ.
        for index in 1..<bands.count {
            let x = left + width * Double(index)
            let limit = bands[index].longest
            let shown = Anim.after(0.3 + 0.35 * Double(bands.count))
            canvas.label(Self.wavelengthText(limit, canvas), x, 2.5, anchor: "center", color: "white", visible: shown)
            canvas.label(Self.frequencyText(wavelength: limit, canvas), x, index.isMultiple(of: 2) ? 1.95 : 1.45, anchor: "center", color: "second", visible: shown)
        }
        let after = Anim.after(0.3 + 0.35 * Double(bands.count) + 0.4)
        canvas.arrow(left, 1.05, left + width * Double(bands.count), 1.05, color: "muted", visible: after)
        canvas.caption(canvas.say("frequência ↑ · energia ↑ · comprimento de onda ↓ · c = λf",
                                  "frequency ↑ · energy ↑ · wavelength ↓ · c = λf"), row: 1, color: "white", visible: after)
        canvas.caption(canvas.say("Espectro eletromagnético", "Electromagnetic spectrum"), row: 0, color: "white", visible: Anim.after(0.1))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: 0.3 + 0.35 * Double(bands.count) + 1.0))
    }
}
