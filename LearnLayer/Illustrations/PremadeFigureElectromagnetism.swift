//
//  PremadeFigureElectromagnetism.swift
//  LearnLayer
//

import Foundation

// MARK: - Drawing helpers

typealias PictureBox = (minX: Double, maxX: Double, minY: Double, maxY: Double)

extension FigureCanvas {
    /// A line drawn from `a` to `b` between two times.
    mutating func growingLine(_ a: Point2D, _ b: Point2D, start: Double, end: Double, color: String? = nil, dashed: Bool = false) {
        let grow = Anim.ramp(start, end)
        line(a.x, a.y, "\(Anim.n(a.x)) + \(Anim.lit(b.x - a.x))*\(grow)", "\(Anim.n(a.y)) + \(Anim.lit(b.y - a.y))*\(grow)",
             color: color, dashed: dashed)
    }

    /// An arrow whose name is written beside its tip.
    mutating func namedArrow(_ x: some WorldValue, _ y: some WorldValue, _ x2: some WorldValue, _ y2: some WorldValue,
                             text: String?, color: String? = nil, visible: String? = nil) {
        elements.append(.init(kind: .arrow, x: x.worldText, y: y.worldText, x2: x2.worldText, y2: y2.worldText,
                              text: text, color: color, visible: visible))
    }

    /// A circle with a dot (a current out of the page) or a cross (into it).
    mutating func pageSymbol(_ x: Double, _ y: Double, out: Bool, radius: Double = 0.18, color: String? = nil, visible: String? = nil) {
        ring(x, y, radius: radius, color: color, visible: visible)
        if out {
            dot(x, y, color: color, visible: visible)
        } else {
            let k = radius * 0.7071
            line(x - k, y - k, x + k, y + k, color: color, visible: visible)
            line(x - k, y + k, x + k, y - k, color: color, visible: visible)
        }
    }

    /// A polyline that grows at `speed` world units per second from its first point.
    mutating func growingPolyline(_ points: [Point2D], start: Double, speed: Double, color: String? = nil, dashed: Bool = false) {
        guard points.count >= 2 else { return }
        var travelled = 0.0
        for index in 1..<points.count {
            let a = points[index - 1], b = points[index]
            line(a.x, a.y, b.x, b.y, color: color, dashed: dashed, visible: Anim.after(start + travelled / speed))
            travelled += a.distance(to: b)
        }
    }

    /// A small arrow along a polyline at `fraction` of its length, shown once the line has grown that far.
    mutating func flowArrow(on points: [Point2D], fraction: Double, start: Double, speed: Double, color: String? = nil) {
        guard let spot = PlaneGeometry.along(points, fraction: fraction) else { return }
        let total = PremadeFigure.length(of: points)
        let half = 0.14
        arrow(spot.point.x - spot.ux * half, spot.point.y - spot.uy * half,
              spot.point.x + spot.ux * half, spot.point.y + spot.uy * half,
              color: color, visible: Anim.after(start + total * fraction / speed))
    }

    /// The charge drawn as a ring with a plus or a minus.
    mutating func chargeSymbol(_ x: Double, _ y: Double, positive: Bool) {
        let color: String = positive ? "accent" : "second"
        ring(x, y, radius: ElectricField.chargeRadius, color: color)
        line(x - 0.09, y, x + 0.09, y, color: color)
        if positive { line(x, y - 0.09, x, y + 0.09, color: color) }
    }
}

extension PremadeFigure {
    static func length(of points: [Point2D]) -> Double {
        guard points.count >= 2 else { return 0 }
        var total = 0.0
        for index in 1..<points.count { total += points[index - 1].distance(to: points[index]) }
        return total
    }

    /// The first stretch of the polyline inside the box, cut exactly at its edge.
    static func visibleRun(of points: [Point2D], in box: PictureBox) -> [Point2D] {
        guard points.count >= 2 else { return [] }
        var run: [Point2D] = []
        for index in 1..<points.count {
            let a = points[index - 1], b = points[index]
            let piece = PlaneGeometry.clip(Segment2D(x1: a.x, y1: a.y, x2: b.x, y2: b.y),
                                           minX: box.minX, maxX: box.maxX, minY: box.minY, maxY: box.maxY)
            guard let piece else {
                if !run.isEmpty { break }
                continue
            }
            if run.isEmpty { run.append(Point2D(x: piece.x1, y: piece.y1)) }
            let end = Point2D(x: piece.x2, y: piece.y2)
            run.append(end)
            if end.distance(to: b) > 1e-9 { break }
        }
        return run
    }

    // MARK: Charges

    /// The charges of a named arrangement. `q` and `q2` are the sizes of the first and second charge.
    static func fieldCharges(kind: String, first: Double?, second: Double?) -> [FieldCharge]? {
        let a = abs(first ?? 1), b = abs(second ?? a)
        guard a > 0, b > 0, a <= 10, b <= 10 else { return nil }
        switch kind {
        case "positive": return [FieldCharge(x: 5, y: 3, q: a)]
        case "negative": return [FieldCharge(x: 5, y: 3, q: -a)]
        case "dipole": return [FieldCharge(x: 3.9, y: 3, q: a), FieldCharge(x: 6.1, y: 3, q: -b)]
        case "like", "likePositive": return [FieldCharge(x: 3.9, y: 3, q: a), FieldCharge(x: 6.1, y: 3, q: b)]
        case "likeNegative": return [FieldCharge(x: 3.9, y: 3, q: -a), FieldCharge(x: 6.1, y: 3, q: -b)]
        default: return nil
        }
    }

    private func chargeLabel(_ q: Double, _ canvas: FigureCanvas) -> String {
        let size = abs(q)
        let body = abs(size - 1) < 1e-9 ? "q" : "\(canvas.number(size))q"
        return (q > 0 ? "+" : "−") + body
    }

    private func chargesFromParams() -> [FieldCharge]? {
        Self.fieldCharges(kind: textParam("kind") ?? "dipole", first: numberParam("q"), second: numberParam("q2"))
    }

    // MARK: Electric field lines

    func compileElectricFieldLines(title: String, language: String) -> Illustration? {
        guard let charges = chargesFromParams() else { return nil }
        var canvas = FigureCanvas(language: language)
        let box: PictureBox = (0.45, 9.55, 0.95, 5.05)
        let speed = 3.0, begin = 0.4
        var end = 1.0
        for line in ElectricField.lines(charges: charges) {
            let shown = Self.visibleRun(of: PlaneGeometry.resample(line.points, spacing: 0.25), in: box)
            guard shown.count >= 2 else { continue }
            canvas.growingPolyline(shown, start: begin, speed: speed, color: "white")
            canvas.flowArrow(on: shown, fraction: 0.5, start: begin, speed: speed, color: "white")
            end = max(end, begin + Self.length(of: shown) / speed)
        }
        for charge in charges {
            canvas.chargeSymbol(charge.x, charge.y, positive: charge.q > 0)
            canvas.label(chargeLabel(charge.q, canvas), charge.x, charge.y - 0.55, anchor: "center", color: charge.q > 0 ? "accent" : "second")
        }
        let kind = textParam("kind") ?? "dipole"
        let unequal = Set(charges.map { abs($0.q) }).count > 1
        let note: String
        switch kind {
        case "positive": note = canvas.say("Carga positiva: as linhas saem da carga", "Positive charge: lines leave the charge")
        case "negative": note = canvas.say("Carga negativa: as linhas entram na carga", "Negative charge: lines enter the charge")
        case "dipole":
            note = unequal ? canvas.say("Nº de linhas proporcional a |q|; nunca se cruzam", "Line count follows |q|; lines never cross")
                : canvas.say("As linhas saem de + e entram em −; nunca se cruzam", "Lines leave + and enter −; they never cross")
        default: note = canvas.say("Cargas do mesmo sinal: as linhas repelem-se", "Like charges: the lines repel each other")
        }
        canvas.caption(note, row: 1, color: "white", visible: Anim.after(0.3))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.8))
    }

    // MARK: Equipotentials

    /// Radii of the circles round a single charge: equal steps of V, so they crowd near the charge.
    static func equipotentialRadii(first: Double = 2.0, count: Int = 4) -> [Double] {
        (1...count).map { first / Double($0) }
    }

    func compileEquipotentials(title: String, language: String) -> Illustration? {
        guard let charges = chargesFromParams() else { return nil }
        var canvas = FigureCanvas(language: language)
        let box: PictureBox = (0.6, 9.4, 1.0, 5.0)
        for line in ElectricField.lines(charges: charges) {
            let shown = Self.visibleRun(of: PlaneGeometry.resample(line.points, spacing: 0.3), in: box)
            canvas.growingPolyline(shown, start: 0.2, speed: 8, color: "muted", dashed: true)
        }
        var end = 1.5
        if charges.count == 1, let only = charges.first {
            let colour: String = only.q > 0 ? "accent" : "second"
            let sign = only.q > 0 ? "" : "−"
            for (index, radius) in Self.equipotentialRadii().enumerated() {
                let n = index + 1
                let shown = Anim.after(0.8 + 0.5 * Double(index))
                canvas.ring(only.x, only.y, radius: radius, color: colour, visible: shown)
                let angle = (20.0 + 32.0 * Double(index)) * Double.pi / 180
                let name = n == 1 ? "V₁" : "\(n)V₁"
                let x = only.x + (radius + 0.14) * cos(angle), y = only.y + (radius + 0.14) * sin(angle)
                canvas.label(sign + name, x, y, anchor: "leading", color: colour, visible: shown)
                end = 0.8 + 0.5 * Double(index) + 0.5
            }
        } else {
            let largest = charges.map { abs($0.q) }.max() ?? 1
            let step = 0.42 * largest
            let levels = (-4...4).map { step * Double($0) }
            let contours = ElectricField.contours(charges: charges, levels: levels, minX: box.minX, maxX: box.maxX, minY: box.minY, maxY: box.maxY)
            var rank = 0
            for contour in contours.sorted(by: { abs($0.level) < abs($1.level) }) where !contour.segments.isEmpty {
                let colour: String = contour.level > 1e-9 ? "accent" : (contour.level < -1e-9 ? "second" : "muted")
                let shown = Anim.after(0.8 + 0.3 * Double(rank))
                for segment in contour.segments {
                    canvas.line(segment.x1, segment.y1, segment.x2, segment.y2, color: colour, visible: shown)
                }
                end = 0.8 + 0.3 * Double(rank) + 0.3
                rank += 1
            }
        }
        for charge in charges { canvas.chargeSymbol(charge.x, charge.y, positive: charge.q > 0) }
        canvas.caption(canvas.say("Equipotenciais (V constante) ⟂ linhas de campo", "Equipotentials (constant V) ⟂ field lines"),
                       row: 1, color: "white", visible: Anim.after(0.3))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.8))
    }

    // MARK: Parallel plates

    static let plateColumns: [Double] = [2.8, 3.8, 4.8, 5.8, 6.8, 7.8]

    func compileParallelPlates(title: String, language: String) -> Illustration? {
        let voltage = numberParam("voltage") ?? 100
        let gap = numberParam("distance") ?? 0.02
        let chargeKind = textParam("charge") ?? "positive"
        let plusOnTop = (textParam("positivePlate") ?? "top") != "bottom"
        guard voltage > 0, gap > 0, ["positive", "negative"].contains(chargeKind),
              ["top", "bottom"].contains(textParam("positivePlate") ?? "top") else { return nil }
        var canvas = FigureCanvas(language: language)
        let topY = 4.15, bottomY = 1.85           // inner faces of the plates
        let plusInner = plusOnTop ? topY : bottomY
        let minusInner = plusOnTop ? bottomY : topY
        let toward = minusInner > plusInner ? 1.0 : -1.0       // direction of E, from + to −
        let field = voltage / gap

        canvas.box(2.2, topY, width: 6.0, height: 0.2, color: plusOnTop ? "accent" : "second", visible: Anim.after(0.1))
        canvas.box(2.2, bottomY - 0.2, width: 6.0, height: 0.2, color: plusOnTop ? "second" : "accent", visible: Anim.after(0.1))
        let plusLabelY = plusOnTop ? topY + 0.6 : bottomY - 0.6, minusLabelY = plusOnTop ? bottomY - 0.6 : topY + 0.6
        for x in Self.plateColumns {
            canvas.label("+", x, plusLabelY, anchor: "center", color: "accent", visible: Anim.after(0.2))
            canvas.label("−", x, minusLabelY, anchor: "center", color: "second", visible: Anim.after(0.2))
        }
        // E: from the positive plate to the negative one, the same everywhere between them.
        for (index, x) in Self.plateColumns.enumerated() {
            canvas.namedArrow(x, plusInner + toward * 0.05, x, minusInner - toward * 0.05, text: index == 0 ? "E" : nil, color: "white",
                              visible: Anim.after(0.5 + 0.12 * Double(index)))
        }
        // Equipotentials: V grows linearly from the negative plate to the positive one.
        for fraction in [0.25, 0.5, 0.75] {
            let y = minusInner + (plusInner - minusInner) * fraction
            canvas.line(2.2, y, 8.2, y, color: "muted", dashed: true, visible: Anim.after(1.4))
            canvas.label("\(canvas.number(voltage * fraction)) V", 8.4, y, anchor: "leading", color: "muted", visible: Anim.after(1.4))
        }
        canvas.label("0 V", 8.4, minusInner, anchor: "leading", color: "muted", visible: Anim.after(1.4))
        canvas.label("\(canvas.number(voltage)) V", 8.4, plusInner, anchor: "leading", color: "muted", visible: Anim.after(1.4))
        // The gap d.
        let mid = (topY + bottomY) / 2
        canvas.arrow(1.6, mid, 1.6, topY, color: "muted")
        canvas.arrow(1.6, mid, 1.6, bottomY, color: "muted")
        canvas.label("d", 1.3, mid, anchor: "center", color: "muted")
        // A test charge: F = qE, so the force is along E for + and against it for −; it starts from rest.
        let positive = chargeKind == "positive"
        let push: Double = positive ? toward : -toward
        let startY = positive ? plusInner + toward * 0.3 : minusInner - toward * 0.3
        let endY = positive ? minusInner - toward * 0.3 : plusInner + toward * 0.3
        let progress = Anim.ramp(1.6, 4.4)
        let column = 5.3
        let position = "\(Anim.n(startY)) + \(Anim.lit(endY - startY))*(\(progress))^2"
        canvas.elements.append(.init(kind: .point, x: Anim.n(column), y: position, text: positive ? "+q" : "−q", color: "white"))
        canvas.namedArrow(column, position, column, "\(position) + \(Anim.lit(push * 0.7))", text: "F", color: "accent")
        canvas.namedArrow(column, position, column, "\(position) + \(Anim.lit(push * 0.9))*(\(progress))", text: "v", color: "second",
                          visible: Anim.after(1.8))
        canvas.caption("E = V/d = \(canvas.number(voltage))/\(canvas.number(gap)) = \(canvas.number(field)) V/m", row: 0, color: "white", visible: Anim.after(0.3))
        canvas.caption(canvas.say("Campo uniforme: F = qE constante, movimento uniformemente acelerado",
                                  "Uniform field: F = qE is constant, so the motion is uniformly accelerated"), row: 1, color: "white", visible: Anim.after(0.3))
        let parameters = [
            Self.slider("voltage", label: "V", value: voltage, min: 20, max: 300),
            Self.slider("distance", label: "d", value: gap, min: 0.01, max: 0.05),
        ]
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: 5.4), parameters: parameters))
    }

    // MARK: Magnetic field

    /// Field lines of a loop or a solenoid, in world coordinates, along B.
    static func magneticLines(kind: String, turns: Int, towardRight: Bool) -> [[Point2D]] {
        let axisY = 3.0, centreX = 5.0
        let radius = kind == "loop" ? 1.1 : 0.75
        let positions: [Double]
        if kind == "loop" {
            positions = [0]
        } else {
            let length = 3.6
            positions = (0..<turns).map { -length / 2 + length * Double($0) / Double(max(turns - 1, 1)) }
        }
        let sign: Double = towardRight ? 1 : -1
        var anchors: [Point2D] = []
        for x in positions {
            anchors.append(Point2D(x: x, y: radius))
            anchors.append(Point2D(x: x, y: -radius))
        }
        var tracer = FieldTracer(
            field: { point in
                let b = MagneticField.rings(at: point, positions: positions, radius: radius, samples: 32)
                return (b.x * sign, b.y * sign)
            },
            anchors: anchors, stopRadius: 0, centre: Point2D(x: 0, y: 0), half: 8
        )
        tracer.stepScale = 0.1
        tracer.minStep = 0.03
        let seeds: [Double] = kind == "loop" ? [0, 0.55, -0.55, 1.8, -1.8] : [0, 0.28, -0.28, 0.5, -0.5]
        var lines: [[Point2D]] = []
        for height in seeds {
            let start = Point2D(x: 0, y: height)
            let forward = tracer.trace(from: start, forward: true)
            var points: [Point2D]
            if forward.closed {
                points = forward.points
            } else {
                let backward = tracer.trace(from: start, forward: false)
                points = Array(backward.points.reversed()) + forward.points.dropFirst()
            }
            lines.append(points.map { Point2D(x: $0.x + centreX, y: $0.y + axisY) })
        }
        return lines
    }

    func compileMagneticFieldFigure(title: String, language: String) -> Illustration? {
        let kind = textParam("kind") ?? "wire"
        var canvas = FigureCanvas(language: language)
        switch kind {
        case "wire":
            let out = (textParam("current") ?? "out") != "in"
            guard ["out", "in"].contains(textParam("current") ?? "out") else { return nil }
            let centre = Point2D(x: 5, y: 3)
            canvas.pageSymbol(centre.x, centre.y, out: out, color: "accent")
            canvas.label("I", 5.5, 2.7, anchor: "center", color: "accent")
            let sense: Double = out ? 1 : -1
            for (index, radius) in Self.wireRadii.enumerated() {
                let start = 0.4 + 0.5 * Double(index)
                let sweep = Anim.n(2 * Double.pi) + "*" + Anim.ramp(start, start + 0.8)
                canvas.curve(x: "5 + \(Anim.n(radius))*cos(s)", y: "3 + \(Anim.n(radius))*sin(s)", from: "0", to: sweep, color: "muted", dashed: true)
                // B is tangent to the circle, shorter the farther the circle: |B| ∝ 1/r.
                let length = Self.wireArrowScale / radius
                let arrowScale = Anim.lit(length)
                for angle in [Double.pi / 3, Double.pi / 3 + Double.pi] {
                    let px = centre.x + radius * cos(angle), py = centre.y + radius * sin(angle)
                    let tx = -sin(angle) * sense, ty = cos(angle) * sense
                    let named = index == Self.wireRadii.count - 1 && angle < Double.pi
                    let mx = Anim.n(px), my = Anim.n(py)
                    canvas.namedArrow("\(mx)-\(arrowScale)*(\(Anim.n(tx)))/2", "\(my)-\(arrowScale)*(\(Anim.n(ty)))/2",
                                      "\(mx)+\(arrowScale)*(\(Anim.n(tx)))/2", "\(my)+\(arrowScale)*(\(Anim.n(ty)))/2",
                                      text: named ? "B" : nil, color: "white", visible: Anim.after(start + 0.8))
                }
            }
            canvas.caption(canvas.say("B = μ₀I/(2πr), tangente às circunferências", "B = μ₀I/(2πr), tangent to the circles"),
                           row: 0, color: "white", visible: Anim.after(0.3))
            canvas.caption(canvas.say("Regra da mão direita: polegar na corrente, dedos no sentido de B",
                                      "Right-hand rule: thumb along the current, fingers along B"), row: 1, color: "white", visible: Anim.after(0.3))
            return canvas.illustration(title: title, duration: Anim.duration(endingAt: 0.4 + 0.5 * Double(Self.wireRadii.count) + 1.2))
        case "loop", "solenoid":
            let axis = textParam("axis") ?? "right"
            guard ["right", "left"].contains(axis) else { return nil }
            let right = axis == "right"
            let turns = Int(numberParam("turns") ?? 9)
            guard (4...14).contains(turns) else { return nil }
            let isLoop = kind == "loop"
            let radius = isLoop ? 1.1 : 0.75
            let positions: [Double] = isLoop ? [0] : (0..<turns).map { -1.8 + 3.6 * Double($0) / Double(turns - 1) }
            let box: PictureBox = (0.45, 9.55, 0.95, 5.05)
            let speed = 3.0, begin = 0.4
            var end = 1.0
            let lines = Self.magneticLines(kind: kind, turns: turns, towardRight: right)
            for points in lines {
                let shown = Self.visibleRun(of: PlaneGeometry.resample(points, spacing: 0.25), in: box)
                guard shown.count >= 2 else { continue }
                canvas.growingPolyline(shown, start: begin, speed: speed, color: "white")
                canvas.flowArrow(on: shown, fraction: 0.5, start: begin, speed: speed, color: "white")
                end = max(end, begin + Self.length(of: shown) / speed)
            }
            // Top wires: out of the page when B on the axis points right; bottom wires the opposite.
            let symbolRadius = isLoop ? 0.18 : 0.11
            for x in positions {
                canvas.pageSymbol(5 + x, 3 + radius, out: right, radius: symbolRadius, color: "accent")
                canvas.pageSymbol(5 + x, 3 - radius, out: !right, radius: symbolRadius, color: "accent")
            }
            if isLoop {
                canvas.line(5, 3 - radius, 5, 3 + radius, color: "muted", dashed: true)
                canvas.label("I", 5.5, 3 + radius, anchor: "center", color: "accent")
                canvas.label("I", 5.5, 3 - radius, anchor: "center", color: "accent")
                canvas.caption(canvas.say("Espira: B no eixo aponta pela regra da mão direita", "Loop: B on the axis follows the right-hand rule"),
                               row: 1, color: "white", visible: Anim.after(0.3))
            } else {
                canvas.box(3.1, 3 - radius, width: 3.8, height: 2 * radius, color: "muted", dashed: true)
                let northX = right ? 6.9 : 3.1, southX = right ? 3.1 : 6.9
                canvas.label("N", northX, 3 - radius - 0.5, anchor: "center", color: "accent")
                canvas.label("S", southX, 3 - radius - 0.5, anchor: "center", color: "second")
                canvas.caption(canvas.say("Solenoide: no interior B é uniforme, B = μ₀nI", "Solenoid: B is uniform inside, B = μ₀nI"),
                               row: 1, color: "white", visible: Anim.after(0.3))
            }
            return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.8))
        default:
            return nil
        }
    }

    static let wireRadii: [Double] = [0.9, 1.5, 2.1]
    /// Arrow length × radius is the same for every circle.
    static let wireArrowScale = 0.9

    // MARK: Lorentz force

    func compileLorentzForce(title: String, language: String) -> Illustration? {
        let chargeKind = textParam("charge") ?? "positive"
        let fieldKind = textParam("field") ?? "into"
        guard ["positive", "negative"].contains(chargeKind), ["into", "out"].contains(fieldKind) else { return nil }
        let speedTuned = params["v"] != nil
        let fieldTuned = params["B"] != nil
        let speed = numberParam("v") ?? 1.5
        let fieldStrength = numberParam("B") ?? 1
        guard speed > 0, speed <= 4, fieldStrength > 0.2, fieldStrength <= 3 else { return nil }
        let into = fieldKind == "into"
        // F = q v × B: a positive charge in a field into the page turns counter-clockwise.
        let spin = Self.lorentzSpin(positive: chargeKind == "positive", into: into)
        var canvas = FigureCanvas(language: language)
        let cx = 5.0, cy = 3.0
        let radius: Double
        if speedTuned || fieldTuned {
            radius = min(2.2, max(0.75, 1.5 * speed / fieldStrength))
        } else {
            radius = 1.5
        }
        for column in 0..<8 {
            for row in 0..<4 {
                let x = 1.0 + 1.1 * Double(column), y = 1.35 + 1.1 * Double(row)
                if abs(hypot(x - cx, y - cy) - radius) < 0.45 { continue }
                canvas.pageSymbol(x, y, out: !into, radius: 0.13, color: "muted")
            }
        }
        canvas.ring(cx, cy, radius: radius, color: "muted", dashed: true)
        let theta0 = Double.pi
        let progress = Anim.ramp(0.9, 5.4)
        let angle = "\(Anim.n(theta0)) + \(Anim.lit(spin * 1.5 * Double.pi))*\(progress)"
        let px = "\(Anim.n(cx)) + \(Anim.n(radius))*cos(\(angle))"
        let py = "\(Anim.n(cy)) + \(Anim.n(radius))*sin(\(angle))"
        canvas.curve(x: "\(Anim.n(cx)) + \(Anim.n(radius))*cos(s)", y: "\(Anim.n(cy)) + \(Anim.n(radius))*sin(s)",
                     from: Anim.n(theta0), to: angle, color: "accent", visible: Anim.after(0.9))
        // v is tangent to the path and F points to its centre, whatever the sense of the turn.
        let vLength = 0.9, fLength = 0.8
        canvas.namedArrow(px, py, "\(px) + \(Anim.lit(-vLength * spin))*sin(\(angle))", "\(py) + \(Anim.lit(vLength * spin))*cos(\(angle))",
                          text: "v", color: "second")
        canvas.namedArrow(px, py, "\(px) + \(Anim.lit(-fLength))*cos(\(angle))", "\(py) + \(Anim.lit(-fLength))*sin(\(angle))",
                          text: "F", color: "accent")
        canvas.elements.append(.init(kind: .point, x: px, y: py, text: chargeKind == "positive" ? "+q" : "−q", color: "white"))
        canvas.caption(into ? canvas.say("B para dentro da página (×)", "B into the page (×)")
                       : canvas.say("B para fora da página (•)", "B out of the page (•)"), row: 0, color: "white", visible: Anim.after(0.3))
        canvas.caption(canvas.say("F = q v × B é ⟂ a v: trajetória circular, r = mv/(|q|B)",
                                  "F = q v × B is ⟂ v: a circular path, r = mv/(|q|B)"), row: 1, color: "white", visible: Anim.after(0.3))
        let parameters = [
            Self.slider("v", label: "v", value: speed, min: 0.5, max: 3),
            Self.slider("B", label: "B", value: fieldStrength, min: 0.3, max: 2.5),
        ]
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: 6.0), parameters: parameters))
    }

    /// +1 for counter-clockwise, −1 for clockwise.
    static func lorentzSpin(positive: Bool, into: Bool) -> Double {
        (positive ? 1.0 : -1.0) * (into ? 1.0 : -1.0)
    }

    // MARK: Faraday and Lenz

    func compileFaradayLenz(title: String, language: String) -> Illustration? {
        let pole = textParam("pole") ?? "N"
        let motion = textParam("motion") ?? "approach"
        guard ["N", "S"].contains(pole), ["approach", "recede"].contains(motion) else { return nil }
        let approaching = motion == "approach"
        var canvas = FigureCanvas(language: language)
        let coilX = 6.6
        let external = pole == "N" ? 1.0 : -1.0                 // B of the magnet at the coil, along x
        let induced = Double(Lenz.inducedAxialDirection(pole: pole, approaching: approaching))
        let move = Anim.ramp(0.8, 4.8)
        let near = 3.9, far = 1.2
        let leftEdge = approaching ? "\(Anim.n(far)) + \(Anim.lit(near - far))*\(move)" : "\(Anim.n(near)) + \(Anim.lit(far - near))*\(move)"
        let rightHalf = "\(leftEdge) + 0.8"
        let farPole = pole == "N" ? "S" : "N"
        canvas.box(leftEdge, 2.6, width: 0.8, height: 0.8, text: farPole, color: farPole == "N" ? "accent" : "second")
        canvas.box(rightHalf, 2.6, width: 0.8, height: 0.8, text: pole, color: pole == "N" ? "accent" : "second")
        let sweep = approaching ? 1.0 : -1.0
        canvas.namedArrow("\(leftEdge) + 0.2", 4.0, "\(leftEdge) + \(Anim.lit(0.2 + 1.2 * sweep))", 4.0,
                          text: "v", color: "white", visible: Anim.window(0.8, 4.8))
        // The coil seen from the side: the wires cross the page at its top and bottom.
        canvas.box(coilX - 0.1, 1.75, width: 0.2, height: 2.5, color: "muted")
        canvas.label(canvas.say("bobina", "coil"), coilX, 1.3, anchor: "center", color: "muted")
        // B of the magnet at the coil: it grows as the magnet comes closer and shrinks as it leaves.
        let closeness = approaching ? move : "(1-\(move))"
        let length = "(0.3 + 0.9*\(closeness))"
        let bx = 5.7
        canvas.namedArrow("\(Anim.n(bx)) - \(Anim.lit(external * 0.5))*\(length)", 3.55, "\(Anim.n(bx)) + \(Anim.lit(external * 0.5))*\(length)", 3.55,
                          text: "B", color: "accent")
        // The induced current exists only while the flux changes, that is, while the magnet moves.
        let moving = Anim.window(1.0, 4.8)
        let topOut = induced > 0
        canvas.pageSymbol(coilX, 4.25, out: topOut, radius: 0.2, color: "second", visible: moving)
        canvas.pageSymbol(coilX, 1.75, out: !topOut, radius: 0.2, color: "second", visible: moving)
        canvas.namedArrow(coilX - induced * 0.5, 2.55, coilX + induced * 0.5, 2.55, text: canvas.say("B induzido", "induced B"),
                          color: "second", visible: moving)
        canvas.label(canvas.say("corrente induzida", "induced current"), 7.0, 4.25, anchor: "leading", color: "second", visible: moving)
        canvas.caption(canvas.say("Lei de Lenz: o campo induzido opõe-se à variação do fluxo", "Lenz's law: the induced field opposes the change in flux"),
                       row: 0, color: "white", visible: Anim.after(0.3))
        let reading = approaching
            ? canvas.say("Fluxo a aumentar: B induzido opõe-se a B", "Flux growing: induced B opposes B")
            : canvas.say("Fluxo a diminuir: B induzido reforça B", "Flux shrinking: induced B supports B")
        canvas.caption(reading, row: 1, color: "second", visible: Anim.after(1.0))
        return canvas.illustration(title: title, duration: 6.0)
    }

    // MARK: RC curves

    static func rcFrame(tau: Double?, v0: Double?) -> PremadeFrame {
        let unit = tau ?? 1, top = v0 ?? 1
        return PremadeFrame(xLow: -0.35 * unit, xHigh: 5.2 * unit, yLow: -0.12 * top, yHigh: 1.18 * top)
    }

    func compileRCCurve(title: String, language: String) -> Illustration? {
        let mode = textParam("mode") ?? "both"
        guard ["charge", "discharge", "both"].contains(mode) else { return nil }
        let v0 = numberParam("V0")
        if let v0, v0 <= 0 { return nil }
        let resistance = numberParam("R") ?? 10          // kΩ
        let capacitance: Double
        if let explicit = numberParam("C") {
            capacitance = explicit
        } else if let fixedTau = numberParam("tau"), params["R"] == nil, params["C"] == nil {
            capacitance = fixedTau / (resistance * 1e-3)
        } else {
            capacitance = 100
        }
        guard resistance > 0, capacitance > 0 else { return nil }
        let tau = numberParam("tau") ?? (resistance * capacitance * 1e-3)
        if tau <= 0 { return nil }
        let unit = tau, top = v0 ?? 1
        let frame = Self.rcFrame(tau: tau, v0: v0)
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame, xName: "t", yName: "u")
        canvas.line(frame.left, frame.y(top), frame.right, frame.y(top), color: "muted", dashed: true)
        let supply = v0 == nil ? "V₀" : "V₀ = \(canvas.number(top)) V"
        canvas.labelBeside(supply, frame.right - 0.05, frame.y(top), color: "muted")
        let charging = PlottedFunction("\(Anim.n(top))*(1-exp(-x/\(Anim.n(unit))))")
        let discharging = PlottedFunction("\(Anim.n(top))*exp(-x/\(Anim.n(unit)))")
        var end = 1.0
        func mark(_ fraction: Double, color: String, labelSide: Double) {
            let x = frame.x(unit), y = frame.y(fraction * top)
            canvas.line(x, frame.axisY, x, y, color: color, dashed: true, visible: Anim.after(end))
            canvas.elements.append(.init(kind: .point, x: Anim.n(x), y: Anim.n(y), color: color, visible: Anim.after(end)))
            let text = v0 == nil ? "\(canvas.number(fraction, digits: 2)) V₀" : "\(canvas.number(fraction * top, digits: 3)) V"
            canvas.labelBeside(text, x + labelSide, y, color: color, visible: Anim.after(end))
        }
        if mode != "discharge", let charging {
            canvas.plot(charging, in: frame, from: 0, to: frame.xHigh, color: "white", start: 0.5, end: 2.5)
            end = 2.6
            mark(1 - exp(-1.0), color: "accent", labelSide: -0.55)
        }
        if mode != "charge", let discharging {
            let begin = mode == "both" ? 2.6 : 0.5
            canvas.plot(discharging, in: frame, from: 0, to: frame.xHigh, color: "white", start: begin, end: begin + 2.0)
            end = begin + 2.1
            mark(exp(-1.0), color: "second", labelSide: 0.55)
        }
        canvas.labelBeside("τ = RC", frame.x(unit), frame.axisY - 0.85, color: "white", visible: Anim.after(2.6))
        let tauText = "τ = RC = \(canvas.number(resistance)) kΩ × \(canvas.number(capacitance)) μF = \(canvas.number(tau)) s"
        canvas.caption(tauText, row: 0, color: "white", visible: Anim.after(0.3))
        canvas.caption(canvas.say("Em t = τ: carga a 63 %, descarga a 37 % de V₀", "At t = τ: 63 % charged, 37 % left when discharging"),
                       row: 1, color: "white", visible: Anim.after(end))
        let parameters = [
            Self.slider("R", label: "R (kΩ)", value: resistance, min: 1, max: 50),
            Self.slider("C", label: "C (μF)", value: capacitance, min: 10, max: 500),
        ]
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6), parameters: parameters))
    }

    // MARK: AC signal

    static func acFrame(peak: Double, period: Double) -> PremadeFrame {
        let scale = period < 1 ? 1000.0 : 1.0
        return PremadeFrame(xLow: -0.15 * period * scale, xHigh: 2.15 * period * scale, yLow: -1.45 * peak, yHigh: 1.45 * peak)
    }

    func compileACSignal(title: String, language: String) -> Illustration? {
        let peak = numberParam("peak") ?? 325
        var period = 0.02
        if let given = numberParam("period") { period = given } else if let frequency = numberParam("frequency") {
            guard frequency > 0 else { return nil }
            period = 1 / frequency
        }
        guard peak > 0, period > 0, period.isFinite else { return nil }
        let scale = period < 1 ? 1000.0 : 1.0
        let unit = period < 1 ? "ms" : "s"
        let shownPeriod = period * scale
        let frame = Self.acFrame(peak: peak, period: period)
        var canvas = FigureCanvas(language: language)
        canvas.caption(canvas.say("Tensão alternada (CA)", "Alternating voltage (AC)"), row: 0, color: "white", visible: Anim.after(0.2))
        canvas.axes(frame, xName: "t (\(unit))", yName: "u (V)")
        let rms = CircuitSignals.rms(peak: peak)
        guard let wave = PlottedFunction("\(Anim.n(peak))*sin(2*pi*x/\(Anim.n(shownPeriod)))") else { return nil }
        canvas.plot(wave, in: frame, from: 0, to: 2 * shownPeriod, color: "white", start: 0.5, end: 3.0)
        let right = frame.right
        for sign in [1.0, -1.0] {
            canvas.line(frame.left, frame.y(sign * peak), right, frame.y(sign * peak), color: "accent", dashed: true, visible: Anim.after(3.0))
            canvas.line(frame.left, frame.y(sign * rms), right, frame.y(sign * rms), color: "second", dashed: true, visible: Anim.after(3.4))
        }
        canvas.labelBeside("Vp = \(canvas.number(peak)) V", frame.right - 0.05, frame.y(peak), color: "accent", visible: Anim.after(3.0))
        let rmsName = canvas.say("Vef", "Vrms")
        canvas.labelBeside("\(rmsName) = Vp/√2 = \(canvas.integer(rms)) V", frame.left + 0.05, frame.y(rms), color: "second", visible: Anim.after(3.4))
        // One period, between two successive peaks.
        let bracketY = frame.y(1.22 * peak)
        let firstPeak = 0.25 * shownPeriod
        canvas.arrow(frame.x(firstPeak), bracketY, frame.x(firstPeak + shownPeriod), bracketY, color: "white", visible: Anim.after(3.8))
        canvas.label("T = \(canvas.number(shownPeriod)) \(unit)", frame.x(firstPeak + shownPeriod / 2), bracketY + 0.3, anchor: "center", color: "white", visible: Anim.after(3.8))
        canvas.caption(canvas.say("f = 1/T = \(canvas.number(1 / period)) Hz · valor eficaz = valor de pico/√2",
                                  "f = 1/T = \(canvas.number(1 / period)) Hz · RMS = peak/√2"), row: 1, color: "white", visible: Anim.after(3.8))
        let frequency = 1 / period
        let parameters = [
            Self.slider("peak", label: "Vp", value: peak, min: 50, max: 400),
            Self.slider("frequency", label: "f (Hz)", value: frequency, min: 0.1, max: 100),
        ]
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: 4.4), parameters: parameters))
    }
}
