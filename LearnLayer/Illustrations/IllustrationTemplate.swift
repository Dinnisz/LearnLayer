//
//  IllustrationTemplate.swift
//  LearnLayer
//

import Foundation

/// A drawing the app lays out itself from the solution's facts: the model
/// names a kind (a function, a data series, the unit circle…) and fills in
/// only what it means (the expression, the measured points, the forces); the
/// app picks ranges, scales, ticks, arrowheads and where labels go, so no
/// coordinate is invented. Compiles to ordinary elements for the renderer.
struct IllustrationTemplate: Codable {
    enum Kind: String, Codable {
        case function, series, unitCircle, complexPlane, inclinedPlane, timeline, geometry
    }

    var kind: Kind
    // function
    var f: String?
    var g: String?
    var xMin: Double?
    var xMax: Double?
    var marks: [Mark]?
    var tangent: Bool?
    // series, complexPlane (x = real part, y = imaginary part)
    var points: [Point]?
    var xName: String?
    var xUnit: String?
    var yName: String?
    var yUnit: String?
    var connect: Bool?
    /// none, linear or throughOrigin.
    var fit: String?
    // unitCircle
    var angles: [Angle]?
    var showSinCos: Bool?
    // complexPlane
    var radius: Double?
    // inclinedPlane
    var angle: Double?
    var forces: [Force]?
    /// up, down or none.
    var motion: String?
    /// The weight's components along and across the slope, drawn by the app.
    var components: Bool?
    // geometry (analytic geometry in the problem's own coordinates)
    var figurePoints: [FigurePoint]?
    /// One value the figure depends on (α, a), dragged by the student.
    var parameter: Illustration.Parameter?
    var segments: [Segment]?
    var polygons: [Polygon]?
    var circles: [Circle]?
    var angleMarks: [AngleMark]?
    var curves: [Curve]?
    var axes: Bool?
    // timeline
    var events: [Event]?

    /// A point of a function worth marking: a zero, an extremum, an intersection.
    struct Mark: Codable {
        /// The x, as an expression ("0", "ln(2)", "pi/3").
        var x: String
        var text: String?
    }

    struct Point: Codable {
        var x: Double
        var y: Double
        var text: String?
        /// Shown only once the solution is revealed (it is the answer).
        var answer: Bool?
    }

    struct Angle: Codable {
        /// Radians, as an expression ("pi/6"); a name ("x") makes it draggable.
        var value: String
        var text: String?
    }

    struct Force: Codable {
        /// weight, normal, friction, applied or tension.
        var kind: String
        var text: String?
        /// up-the-plane, down-the-plane, perpendicular, vertical or angle.
        var direction: String?
        /// For "angle": degrees from the horizontal.
        var degrees: Double?
        /// Its direction is what the question asks: shown once revealed.
        var asked: Bool?
    }

    struct Event: Codable {
        var year: Double
        var text: String
    }

    struct FigurePoint: Codable {
        var name: String
        /// Expressions in the problem's coordinates, maybe using the parameter.
        var x: String
        var y: String
        /// The answer depends on it: shown once revealed.
        var answer: Bool?
    }

    struct Segment: Codable {
        var from: String
        var to: String
    }

    struct Polygon: Codable {
        var vertices: [String]
        /// The quantity asked about (an area): outlined in the accent once revealed.
        var asked: Bool?
    }

    struct Circle: Codable {
        var centre: String
        /// An expression, or nil when it passes `through` a named point.
        var radius: String?
        var through: String?
    }

    /// The angle at `vertex` from the ray to `from` to the ray to `to`.
    struct AngleMark: Codable {
        var vertex: String
        var from: String
        var to: String
        var text: String?
    }

    struct Curve: Codable {
        /// In x (and the parameter).
        var f: String
        var xMin: Double?
        var xMax: Double?
    }
}

// Read tolerantly: numbers may come as strings, fields may be missing.
extension IllustrationTemplate {
    private enum CodingKeys: String, CodingKey {
        case kind, f, g, xMin, xMax, marks, tangent, points, xName, xUnit, yName, yUnit, connect, fit
        case angles, showSinCos, radius, angle, forces, motion, events, components
        case figurePoints, parameter, segments, polygons, circles, angleMarks, curves, axes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        func number(_ key: CodingKeys) -> Double? {
            if let value = try? c.decodeIfPresent(Double.self, forKey: key) { return value }
            if let text = try? c.decodeIfPresent(String.self, forKey: key) {
                return Double(text.replacingOccurrences(of: ",", with: "."))
            }
            return nil
        }
        func text(_ key: CodingKeys) -> String? {
            if let value = try? c.decodeIfPresent(String.self, forKey: key) { return value }
            if let value = try? c.decodeIfPresent(Double.self, forKey: key) { return String(value) }
            return nil
        }
        f = text(.f)
        g = text(.g)
        xMin = number(.xMin)
        xMax = number(.xMax)
        marks = try? c.decodeIfPresent([Mark].self, forKey: .marks)
        tangent = try? c.decodeIfPresent(Bool.self, forKey: .tangent)
        points = try? c.decodeIfPresent([Point].self, forKey: .points)
        xName = text(.xName)
        xUnit = text(.xUnit)
        yName = text(.yName)
        yUnit = text(.yUnit)
        connect = try? c.decodeIfPresent(Bool.self, forKey: .connect)
        fit = text(.fit)
        angles = try? c.decodeIfPresent([Angle].self, forKey: .angles)
        showSinCos = try? c.decodeIfPresent(Bool.self, forKey: .showSinCos)
        radius = number(.radius)
        angle = number(.angle)
        forces = try? c.decodeIfPresent([Force].self, forKey: .forces)
        motion = text(.motion)
        events = try? c.decodeIfPresent([Event].self, forKey: .events)
        components = try? c.decodeIfPresent(Bool.self, forKey: .components)
        figurePoints = try? c.decodeIfPresent([FigurePoint].self, forKey: .figurePoints)
        parameter = try? c.decodeIfPresent(Illustration.Parameter.self, forKey: .parameter)
        segments = try? c.decodeIfPresent([Segment].self, forKey: .segments)
        polygons = try? c.decodeIfPresent([Polygon].self, forKey: .polygons)
        circles = try? c.decodeIfPresent([Circle].self, forKey: .circles)
        angleMarks = try? c.decodeIfPresent([AngleMark].self, forKey: .angleMarks)
        curves = try? c.decodeIfPresent([Curve].self, forKey: .curves)
        axes = try? c.decodeIfPresent(Bool.self, forKey: .axes)
    }
}

extension IllustrationTemplate.Mark {
    private enum CodingKeys: String, CodingKey { case x, text }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try? c.decode(String.self, forKey: .x) { x = value } else { x = String(try c.decode(Double.self, forKey: .x)) }
        text = try? c.decodeIfPresent(String.self, forKey: .text)
    }
}

extension IllustrationTemplate.Angle {
    private enum CodingKeys: String, CodingKey { case value, text }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let v = try? c.decode(String.self, forKey: .value) { value = v } else { value = String(try c.decode(Double.self, forKey: .value)) }
        text = try? c.decodeIfPresent(String.self, forKey: .text)
    }
}

// MARK: - Compiling

extension IllustrationTemplate {
    /// The template as elements in a 10 × 6 world, with its draggable
    /// parameters. Empty when its data doesn't make a picture (a broken
    /// expression, nothing finite), so the app says it couldn't draw rather
    /// than drawing something wrong.
    /// `disagreements`: marks whose coordinates, as the model wrote them, aren't
    /// where the curve is (a sign the solution is wrong).
    func compile(language: String) -> (elements: [Illustration.Element], parameters: [Illustration.Parameter], disagreements: [String]) {
        var builder = TemplateBuilder(words: TemplateWords(language: language))
        let ok: Bool
        switch kind {
        case .function: ok = builder.function(self)
        case .series: ok = builder.series(self)
        case .unitCircle: ok = builder.unitCircle(self)
        case .complexPlane: ok = builder.complexPlane(self)
        case .inclinedPlane: ok = builder.inclinedPlane(self)
        case .timeline: ok = builder.timeline(self)
        case .geometry: ok = builder.geometry(self)
        }
        return ok ? (builder.elements, builder.parameters, builder.disagreements) : ([], [], builder.disagreements)
    }

    /// The fitted line of a series, for checking ("y = 4.53x − 0.00100, r² = 0.999").
    var fitDescription: String? {
        guard kind == .series, let fitted = Self.fitted(self) else { return nil }
        return String(format: "y = %.4g·x + %.4g (r² = %.4f)", fitted.slope, fitted.intercept, fitted.r2)
    }

    static func fitted(_ template: IllustrationTemplate) -> (slope: Double, intercept: Double, r2: Double)? {
        let points = (template.points ?? []).filter { $0.x.isFinite && $0.y.isFinite }
        guard points.count >= 2, let fit = template.fit, fit == "linear" || fit == "throughOrigin" else { return nil }
        let n = Double(points.count)
        let sx = points.reduce(0) { $0 + $1.x }, sy = points.reduce(0) { $0 + $1.y }
        let sxx = points.reduce(0) { $0 + $1.x * $1.x }, sxy = points.reduce(0) { $0 + $1.x * $1.y }
        let slope: Double, intercept: Double
        if fit == "throughOrigin" {
            guard sxx > 0 else { return nil }
            slope = sxy / sxx
            intercept = 0
        } else {
            let denominator = n * sxx - sx * sx
            guard denominator != 0 else { return nil }
            slope = (n * sxy - sx * sy) / denominator
            intercept = (sy - slope * sx) / n
        }
        let mean = sy / n
        let total = points.reduce(0) { $0 + pow($1.y - mean, 2) }
        let residual = points.reduce(0) { $0 + pow($1.y - (slope * $1.x + intercept), 2) }
        return (slope, intercept, total > 0 ? 1 - residual / total : 1)
    }
}

/// The few words the app writes into a drawing itself, in the exam's language.
struct TemplateWords {
    let decimalComma: Bool
    let pointOfTangency: String
    let slopeAngle: String
    let circleName: String
    let parabolaName: String

    init(language: String) {
        let language = language.lowercased()
        decimalComma = ["portug", "french", "spanish", "german", "italian"].contains { language.contains($0) }
        if language.contains("portug") {
            pointOfTangency = "a (ponto de tangência)"; slopeAngle = "inclinação θ (°)"
            circleName = "circunferência"; parabolaName = "parábola"
        } else if language.contains("french") {
            pointOfTangency = "a (point de tangence)"; slopeAngle = "inclinaison θ (°)"
            circleName = "cercle"; parabolaName = "parabole"
        } else if language.contains("spanish") {
            pointOfTangency = "a (punto de tangencia)"; slopeAngle = "inclinación θ (°)"
            circleName = "circunferencia"; parabolaName = "parábola"
        } else {
            pointOfTangency = "a (point of tangency)"; slopeAngle = "slope θ (°)"
            circleName = "circle"; parabolaName = "parabola"
        }
    }

    /// A number as printed in the exam: three significant figures, its decimal mark.
    func number(_ value: Double, digits: Int = 3) -> String {
        var text = String(format: "%.\(digits)g", value)
        // Whole numbers in full ("18 000"), not "1.8e+04".
        if value == value.rounded(), abs(value) >= 1000, abs(value) < 1e9 {
            text = String(format: "%.0f", value)
            var grouped = ""
            for (index, character) in text.reversed().enumerated() {
                if index > 0, index.isMultiple(of: 3), character != "-" { grouped.append(" ") }
                grouped.append(character)
            }
            text = String(grouped.reversed())
        }
        if text.contains("e") { text = String(format: "%.2e", value) }
        if text == "-0" { text = "0" }
        text = text.replacingOccurrences(of: "-", with: "−")
        return decimalComma ? text.replacingOccurrences(of: ".", with: ",") : text
    }
}

struct TemplateBuilder {
    let words: TemplateWords
    var elements: [Illustration.Element] = []
    var parameters: [Illustration.Parameter] = []
    /// Labels written so far (axis ticks don't count): at most six.
    private var labelCount = 0
    /// The box of every label written so far, ticks included.
    private(set) var taken: [LabelPlacer.Rect] = []
    /// X-axis tick numbers: marks must not sit on them.
    private(set) var tickObstacles: [LabelPlacer.Rect] = []
    var disagreements: [String] = []

    init(words: TemplateWords) { self.words = words }

    // The plot area inside the 10 × 6 world.
    let left = 1.1, right = 9.3, bottom = 0.8, top = 5.4
    /// Approximate width of a character, in world units, for placing labels.
    let charWidth = 0.13

    // MARK: Pieces

    static func n(_ value: Double) -> String { String(format: "%.5f", value) }

    mutating func line(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double, color: String? = nil, dashed: Bool = false, visible: String? = nil) {
        line(Self.n(x), Self.n(y), Self.n(x2), Self.n(y2), color: color, dashed: dashed, visible: visible)
    }

    mutating func line(_ x: String, _ y: String, _ x2: String, _ y2: String, color: String? = nil, dashed: Bool = false, visible: String? = nil) {
        elements.append(.init(kind: .line, x: x, y: y, x2: x2, y2: y2, color: color, dashed: dashed ? true : nil, visible: visible))
    }

    mutating func arrow(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double, text: String?, color: String? = nil, visible: String? = nil) {
        arrow(Self.n(x), Self.n(y), Self.n(x2), Self.n(y2), text: text, color: color, visible: visible)
    }

    mutating func arrow(_ x: String, _ y: String, _ x2: String, _ y2: String, text: String?, color: String? = nil, visible: String? = nil) {
        let text = text.flatMap { takeLabel() ? $0 : nil }
        elements.append(.init(kind: .arrow, x: x, y: y, x2: x2, y2: y2, text: text, color: color, visible: visible))
    }

    /// An axis: a muted arrow, its name at the tip (above a horizontal one,
    /// beside a vertical one). Not counted as a label.
    mutating func axis(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double, name: String) {
        elements.append(.init(kind: .arrow, x: Self.n(x), y: Self.n(y), x2: Self.n(x2), y2: Self.n(y2), color: "muted"))
        guard !name.isEmpty else { return }
        if abs(y2 - y) < abs(x2 - x) {
            // Ending at the tip, above it. When the axis itself is near the top, that spot is
            // the vertical axis's name, so the letter sits under the tip instead.
            let end = max(0.12 + width(of: name), min(x2, 9.88))
            let above = y + 0.62
            let placeY = above <= 5.05 ? above : max(0.36, y - 0.7)
            label(Self.n(end), Self.n(placeY), name, color: "muted", counted: false, anchor: "trailing")
        } else {
            // Below the tip, and inside the picture: a name at the top edge gets clipped.
            label(Self.n(x + 0.28), Self.n(min(y2 - 0.42, 5.32)), name, color: "muted", counted: false, anchor: "leading")
        }
    }

    /// A label's box. `y` is the vertical centre; `x` is the text's leading
    /// edge, or its trailing edge or centre as `anchor` says.
    static func labelBox(
        x: Double, y: Double, text: String, charWidth: Double = 0.13, height: Double = 0.62, anchor: String? = nil
    ) -> (minX: Double, maxX: Double, minY: Double, maxY: Double) {
        let width = Double(text.count) * charWidth
        let minX = anchor == "trailing" ? x - width : anchor == "center" ? x - width / 2 : x
        return (minX, minX + width, y - height / 2, y + height / 2)
    }

    /// The box of a label element whose position is a number.
    static func labelBox(of element: Illustration.Element, height: Double = 0.62) -> (minX: Double, maxX: Double, minY: Double, maxY: Double)? {
        guard element.kind == .label, let text = element.text,
              let x = Double(element.x ?? ""), let y = Double(element.y ?? "") else { return nil }
        return labelBox(x: x, y: y, text: text, height: height, anchor: element.anchor)
    }

    /// Room for labels: the picture less a small margin.
    static let labelBounds = LabelPlacer.Rect(minX: 0.12, minY: 0.22, maxX: 9.88, maxY: 5.72)

    /// A placer that already holds every label written so far, the given
    /// strokes (curves, lines, axes) and dots (marked points).
    func placer(strokes: [[(Double, Double)]], dots: [(Double, Double)]) -> LabelPlacer {
        var placer = LabelPlacer(bounds: Self.labelBounds, padding: 0.04)
        placer.labels = taken
        for stroke in strokes { placer.addStroke(stroke.map { (x: $0.0, y: $0.1) }) }
        placer.dots = dots.map { LabelPlacer.Rect(centreX: $0.0, centreY: $0.1, width: 0.2, height: 0.2) }
        return placer
    }

    /// Tick numbers already on the picture; marks must not cover them.
    func plotObstacles(axisX: Double, axisY: Double) -> [LabelPlacer.Rect] { tickObstacles }

    /// Extra room a mark label keeps from curves and other labels, beyond the placer's padding: text is drawn wider than its estimate.
    static let markHalo = 0.07

    /// The nearest clear spot for a mark beside its point, trying several bearings.
    func placeMark(
        _ text: String, at x: Double, _ y: Double, axisX: Double, axisY: Double, in room: inout LabelPlacer,
        preferred: [Double] = []
    ) -> (Double, Double) {
        let owner = (x: x, y: y)
        let width = self.width(of: text)
        let height = 0.62
        var bearings: [Double] = preferred
        if abs(x - axisX) < 0.4 { bearings += [0, 90, -90] }
        if abs(y - axisY) < 0.35 { bearings += [-90, 90, 0, 180] }
        bearings += [45, -45, 135, -135, 180, 0]
        var seen: Set<Int> = []
        var best: (box: LabelPlacer.Rect, cost: Int)?
        for bearing in bearings {
            let key = Int((bearing * 10).rounded())
            guard seen.insert(key).inserted else { continue }
            let candidates = LabelPlacer.beside(
                owner, width: width, height: height, gap: 0.2, step: 0.15, reach: 1.2, towards: bearing, yUp: true
            ).map { $0.kept(inside: Self.labelBounds) }
            for box in candidates {
                guard box.distance(to: owner) <= 0.65 else { continue }
                let cost = room.cost(of: box.padded(Self.markHalo), owner: owner)
                if best == nil || cost < best!.cost || (cost == best!.cost && box.distance(to: owner) < best!.box.distance(to: owner)) {
                    best = (box, cost)
                }
                if cost == 0 { break }
            }
            if best?.cost == 0 { break }
        }
        let box = best?.box ?? LabelPlacer.beside(
            owner, width: width, height: height, gap: 0.2, step: 0.15, reach: 1.2, towards: preferred.first, yUp: true
        ).first?.kept(inside: Self.labelBounds) ?? LabelPlacer.Rect(centreX: x + 0.4, centreY: y, width: width, height: height)
        room.labels.append(box)
        return (box.minX, box.midY)
    }

    /// Drops axis tick numbers that would sit under a revealed mark label.
    mutating func suppressTickLabels(under markBoxes: [LabelPlacer.Rect]) {
        guard !markBoxes.isEmpty else { return }
        var remove: [Int] = []
        for index in elements.indices {
            let element = elements[index]
            guard element.kind == .label, element.color == "muted", element.anchor != nil else { continue }
            guard let box = Self.labelBox(of: element) else { continue }
            let rect = LabelPlacer.Rect(minX: box.minX, minY: box.minY, maxX: box.maxX, maxY: box.maxY)
            if markBoxes.contains(where: { $0.intersects(rect.padded(0.1)) }) { remove.append(index) }
        }
        for index in remove.reversed() { elements.remove(at: index) }
    }

    /// Where a label of `text` beside the point (x, y) goes: the nearest spot
    /// that covers no label, dot or stroke in `placer`, which then holds it.
    /// Returns the label's leading edge and vertical centre.
    func bestPlace(for text: String, at x: Double, _ y: Double, in placer: inout LabelPlacer, towards: Double? = nil) -> (Double, Double) {
        let candidates = LabelPlacer.beside(
            (x: x, y: y), width: width(of: text), height: 0.62, gap: 0.2, step: 0.15, reach: 4.5, towards: towards, yUp: true
        )
        let box = placer.place(candidates, for: (x: x, y: y))
        return (box.minX, box.midY)
    }

    /// The plot's axes as strokes, for a placer.
    static func axisStrokes(axisX: Double, axisY: Double, left: Double, right: Double, bottom: Double, top: Double) -> [[(Double, Double)]] {
        [[(left - 0.2, axisY), (right + 0.3, axisY)], [(axisX, bottom - 0.2), (axisX, top + 0.3)]]
    }

    /// A curve's samples as strokes, broken where it leaves the window.
    static func curveStrokes(_ points: [(Double, Double)?]) -> [[(Double, Double)]] {
        var strokes: [[(Double, Double)]] = [[]]
        for point in points {
            if let point { strokes[strokes.count - 1].append(point) } else if !strokes[strokes.count - 1].isEmpty { strokes.append([]) }
        }
        return strokes.filter { $0.count >= 2 }
    }

    mutating func point(_ x: String, _ y: String, text: String? = nil, color: String? = "accent", visible: String? = nil) {
        let text = text.flatMap { takeLabel() ? $0 : nil }
        elements.append(.init(kind: .point, x: x, y: y, text: text, color: color, visible: visible))
    }

    /// Text at (x, y), from its leading edge unless `anchor` says otherwise,
    /// naming the point `naming` when it is a point's. Ticks pass
    /// `counted: false`. Later labels keep clear of it.
    mutating func label(
        _ x: String, _ y: String, _ text: String, color: String? = nil, visible: String? = nil, counted: Bool = true, anchor: String? = nil,
        naming point: (Double, Double)? = nil
    ) {
        if counted, !takeLabel() { return }
        elements.append(.init(
            kind: .label, x: x, y: y, x2: point.map { Self.n($0.0) }, y2: point.map { Self.n($0.1) },
            text: text, color: color, visible: visible, anchor: anchor
        ))
        if let box = Self.labelBox(of: elements[elements.count - 1]) {
            taken.append(LabelPlacer.Rect(minX: box.minX, minY: box.minY, maxX: box.maxX, maxY: box.maxY))
        }
    }

    mutating func takeLabel() -> Bool {
        guard labelCount < 6 else { return false }
        labelCount += 1
        return true
    }

    func width(of text: String) -> Double { Double(text.count) * charWidth }

    /// A mark's words with coordinates the app computed. The model's own
    /// text stays when its coordinates match the point within 1 % ("4−e³"
    /// for −16.09); when they don't, it is dropped and noted as a
    /// disagreement. Words alone ("mínimo") get the computed point when
    /// `addingCoordinates`.
    mutating func markText(_ text: String?, x: Double, y: Double, addingCoordinates: Bool) -> String? {
        let separator = words.decimalComma ? "; " : ", "
        let computed = "(\(words.number(x))\(separator)\(words.number(y)))"
        guard let text = text?.trimmingCharacters(in: .whitespaces), !text.isEmpty else {
            return addingCoordinates ? computed : nil
        }
        if let pair = Self.coordinates(in: text) {
            if Self.agrees(pair.0, x), Self.agrees(pair.1, y) { return text }
            disagreements.append("\(text) vs \(computed)")
            return nil
        }
        // "g(-1) = 5/2" already states the height. A computed point that
        // disagrees with it is not added beside the words.
        if addingCoordinates, let stated = Self.statedValue(text), !Self.agrees(stated, y) {
            disagreements.append("\(text) vs \(computed)")
            return text
        }
        return addingCoordinates ? "\(text) \(computed)" : text
    }

    static func agrees(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) <= max(0.01 * abs(b), 1e-6)
    }

    /// The pair in "mín (0; 4−e³)" or "(1,5, −2)", evaluated.
    static func coordinates(in text: String) -> (Double, Double)? {
        guard let open = text.firstIndex(of: "("), let close = text.lastIndex(of: ")"), open < close else { return nil }
        let inside = String(text[text.index(after: open)..<close])
        let parts = inside.contains(";") ? inside.components(separatedBy: ";") : inside.components(separatedBy: ", ")
        guard parts.count == 2, let a = value(of: parts[0]), let b = value(of: parts[1]) else { return nil }
        return (a, b)
    }

    /// A number written as an exam would ("4−e³", "−9/2", "1,375", "√3/2"), or nil.
    static func value(of written: String) -> Double? {
        var text = written.trimmingCharacters(in: .whitespaces)
        for (from, to) in [("−", "-"), ("×", "*"), ("·", "*"), ("π", "pi"), ("²", "^2"), ("³", "^3"), ("≈", ""), (" ", "")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        text = text.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
        text = text.replacingOccurrences(of: #"√(\d+(?:\.\d+)?|[a-z]+)"#, with: "sqrt($1)", options: .regularExpression)
        guard !text.isEmpty, let expression = try? Expression(text), expression.variables.isEmpty else { return nil }
        let value = expression.evaluate([:])
        return value.isFinite ? value : nil
    }

    /// Round steps (1, 2, 5 × 10ⁿ) about a quarter of the span.
    static func step(for span: Double) -> Double {
        guard span > 0, span.isFinite else { return 1 }
        let raw = span / 4, magnitude = pow(10, floor(log10(raw)))
        let fraction = raw / magnitude
        return (fraction < 1.5 ? 1 : fraction < 3.5 ? 2 : fraction < 7.5 ? 5 : 10) * magnitude
    }

    /// Ticks with numbers along both axes of a plot. `clearance` is the gap
    /// between a tick label and the axis, in world units; a small picture
    /// needs more, or a y number sits on an x number and on the curve.
    /// `curves`: every curve drawn (`curveY`, the main one, when not given); an x number the
    /// curve runs through goes above the axis instead, or is left out when it would sit on ink there too.
    mutating func ticks(x xRange: ClosedRange<Double>, y yRange: ClosedRange<Double>, axisX: Double, axisY: Double,
                        wx: (Double) -> Double, wy: (Double) -> Double, clearance: Double = 0.55,
                        curveY: ((Double) -> Double)? = nil, curves: [(Double) -> Double]? = nil) {
        struct Box {
            var minX, maxX, minY, maxY: Double
            func hits(_ other: Box) -> Bool {
                minX < other.maxX && maxX > other.minX && minY < other.maxY && maxY > other.minY
            }
        }
        var occupied: [Box] = []
        tickObstacles.removeAll()
        let lineHeight = 0.58
        let ink = curves ?? curveY.map { [$0] } ?? []
        /// Whether a drawn curve passes through `box` (world units), sampled across its width.
        func inkCrosses(_ box: Box) -> Bool {
            let span = xRange.upperBound - xRange.lowerBound
            let worldSpan = wx(xRange.upperBound) - wx(xRange.lowerBound)
            guard span > 0, worldSpan > 0, !ink.isEmpty else { return false }
            let low = box.minY - 0.04, high = box.maxY + 0.04
            for curve in ink {
                /// The drawn height at a world x, nil where nothing is drawn (the plot cuts the curve at its window).
                func drawn(_ sx: Double) -> Double? {
                    let x = xRange.lowerBound + (sx - wx(xRange.lowerBound)) / worldSpan * span
                    guard x >= xRange.lowerBound, x <= xRange.upperBound else { return nil }
                    let height = curve(x)
                    guard height.isFinite, height >= yRange.lowerBound, height <= yRange.upperBound else { return nil }
                    return wy(height)
                }
                var previous: (sx: Double, sy: Double)?
                for index in 0...24 {
                    let sx = box.minX - 0.04 + (box.maxX - box.minX + 0.08) * Double(index) / 24
                    guard let sy = drawn(sx) else { previous = nil; continue }
                    if sy >= low, sy <= high { return true }
                    // From under the box to over it between two samples: a steep stretch crosses it, a
                    // jump (a branch ending at the point) does not. Halving the gap tells them apart.
                    if var a = previous, (a.sy < low) != (sy < low) {
                        var b = (sx: sx, sy: sy)
                        for _ in 0..<12 {
                            let mid = (a.sx + b.sx) / 2
                            guard let my = drawn(mid) else { break }
                            if my >= low, my <= high { return true }
                            if (my < low) == (a.sy < low) { a = (mid, my) } else { b = (mid, my) }
                        }
                    }
                    previous = (sx, sy)
                }
            }
            return false
        }
        let xStep = Self.step(for: xRange.upperBound - xRange.lowerBound)
        var value = (xRange.lowerBound / xStep).rounded(.up) * xStep
        while value <= xRange.upperBound + 1e-9 {
            if abs(value) > xStep * 1e-6 {
                let text = words.number(value)
                let width = width(of: text)
                line(wx(value), axisY - 0.07, wx(value), axisY + 0.07, color: "muted")
                let x = min(max(0.08, wx(value) - width / 2), 9.9 - width)
                func box(at y: Double) -> Box {
                    Box(minX: x - 0.06, maxX: x + width + 0.06, minY: y - lineHeight / 2, maxY: y + lineHeight / 2)
                }
                // Under the axis, but not off the bottom of a short picture; above it where the
                // curve runs under the axis there; no number where it runs on both sides.
                let below = max(0.36, axisY - clearance)
                let above = axisY + clearance
                guard let y = [below, above].first(where: { !inkCrosses(box(at: $0)) }) else {
                    value += xStep
                    continue
                }
                // Centred on its tick, so a number drawn wider than estimated stays under it.
                label(Self.n(x + width / 2), Self.n(y), text, color: "muted", counted: false, anchor: "center")
                let box = box(at: y)
                occupied.append(box)
                tickObstacles.append(LabelPlacer.Rect(minX: box.minX, minY: box.minY, maxX: box.maxX, maxY: box.maxY))
            }
            value += xStep
        }
        let yStep = Self.step(for: yRange.upperBound - yRange.lowerBound)
        value = (yRange.lowerBound / yStep).rounded(.up) * yStep
        while value <= yRange.upperBound + 1e-9 {
            if abs(value) > yStep * 1e-6 {
                let text = words.number(value)
                let width = width(of: text)
                line(axisX - 0.07, wy(value), axisX + 0.07, wy(value), color: "muted")
                var y = wy(value)
                let leftEdge = max(0.08, axisX - clearance - width)
                var box = Box(minX: leftEdge - 0.04, maxX: leftEdge + width + 0.08, minY: y - lineHeight / 2, maxY: y + lineHeight / 2)
                if let curveY {
                    let span = xRange.upperBound - xRange.lowerBound
                    if span > 0 {
                        var hitsInk = false
                        let bandMin = leftEdge - 0.15, bandMax = leftEdge + width + 0.2
                        for index in 0...80 {
                            let x = xRange.lowerBound + span * Double(index) / 80
                            let sx = wx(x)
                            guard sx >= bandMin, sx <= bandMax else { continue }
                            let height = curveY(x)
                            guard height.isFinite, abs(height - value) < yStep * 0.08 else { continue }
                            let sy = wy(height)
                            if abs(sy - y) <= lineHeight * 0.55 { hitsInk = true; break }
                        }
                        if hitsInk {
                            value += yStep
                            continue
                        }
                    }
                }
                if occupied.contains(where: { $0.hits(box) }) {
                    let direction = y >= axisY ? 1.0 : -1.0
                    y += direction * (lineHeight + 0.08)
                    box = Box(minX: box.minX, maxX: box.maxX, minY: y - lineHeight / 2, maxY: y + lineHeight / 2)
                }
                // Ending a gap from the axis, however wide it is drawn.
                label(Self.n(leftEdge + width), Self.n(y), text, color: "muted", counted: false, anchor: "trailing")
                occupied.append(box)
            }
            value += yStep
        }
    }

    /// The parameter is a height in the figure (a point's y, a radius, a curve), so y = a is part of the drawing.
    static func levelUses(_ name: String, template: IllustrationTemplate) -> Bool {
        func uses(_ expression: String) -> Bool {
            let pattern = "(?<![A-Za-z0-9_])" + NSRegularExpression.escapedPattern(for: name) + "(?![A-Za-z0-9_])"
            return expression.range(of: pattern, options: .regularExpression) != nil
        }
        if (template.figurePoints ?? []).contains(where: { uses($0.y) }) { return true }
        if (template.circles ?? []).contains(where: { uses($0.radius ?? "") }) { return true }
        if (template.curves ?? []).contains(where: { uses($0.f) }) { return true }
        return false
    }

    static func isParabola(_ expression: String) -> Bool {
        let folded = expression.replacingOccurrences(of: " ", with: "")
        return folded.contains("x^2") || folded.contains("x*x") || folded.contains("^2")
    }

    /// "1+a/2" as the student reads it.
    static func pretty(_ expression: String) -> String {
        expression.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "+", with: " + ")
    }

    /// `expression` with the name `x` replaced by `replacement` ("exp" etc. untouched).
    static func substitute(_ expression: String, _ name: String, with replacement: String) -> String {
        let pattern = "(?<![A-Za-z0-9_])" + NSRegularExpression.escapedPattern(for: name) + "(?![A-Za-z0-9_])"
        return expression.replacingOccurrences(of: pattern, with: "(\(replacement))", options: .regularExpression)
    }

    // MARK: Which curve a mark belongs to

    private struct PlottedCurve {
        var name: String
        var expression: Expression
        var text: String
    }

    private static func plottedCurves(f: Expression, fText: String, g: Expression?, gText: String?) -> [PlottedCurve] {
        var curves = [PlottedCurve(name: "f", expression: f, text: fText)]
        if let g, let gText { curves.append(PlottedCurve(name: "g", expression: g, text: gText)) }
        return curves
    }

    /// The letter a mark names: "g(-1) = 5/2" is g. A function word ("exp") is not one.
    static func calledFunction(_ text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"(?<![A-Za-z])([A-Za-z])\s*\("#),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges == 2, let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    /// The number after "=" in a mark, before a comparison: "5/2" in "g(-1) = 5/2 > 0".
    static func statedValue(_ text: String) -> Double? {
        guard let equals = text.range(of: "=") else { return nil }
        var tail = text[equals.upperBound...].trimmingCharacters(in: .whitespaces)
        if let stop = tail.range(of: #"[<>≤≥≠]"#, options: .regularExpression) {
            tail = String(tail[..<stop.lowerBound])
        }
        let written = tail.trimmingCharacters(in: .whitespaces)
        guard !written.isEmpty else { return nil }
        return value(of: written)
    }

    /// The curve the mark is about: the one it names when that value matches,
    /// otherwise whichever curve actually passes through the stated height.
    private static func curve(for text: String?, at x: Double, among curves: [PlottedCurve]) -> (y: Double, text: String)? {
        let named = text.flatMap(calledFunction)
        let stated = text.flatMap(statedValue)
        let values = curves.compactMap { curve -> (PlottedCurve, Double)? in
            let y = curve.expression.evaluate(["x": x])
            return y.isFinite ? (curve, y) : nil
        }
        if let stated {
            let agreeing = values.filter { agrees($0.1, stated) }
            if let named, let match = agreeing.first(where: { $0.0.name == named }) { return (match.1, match.0.text) }
            if let match = agreeing.first { return (match.1, match.0.text) }
        }
        if let named, let match = values.first(where: { $0.0.name == named }) { return (match.1, match.0.text) }
        if let match = values.first { return (match.1, match.0.text) }
        return nil
    }

    static func primaryCurve(_ texts: [String], fallback: String) -> String {
        var counts: [String: Int] = [:]
        for text in texts { counts[text, default: 0] += 1 }
        return counts.max { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key != fallback && rhs.key == fallback
        }?.key ?? fallback
    }

    /// Where `expression` changes sign on [from, to], by bisection.
    static func signChange(of expression: Expression, from low: Double, to high: Double) -> Double? {
        guard high > low else { return nil }
        let left = expression.evaluate(["x": low]), right = expression.evaluate(["x": high])
        guard left.isFinite, right.isFinite, left * right < 0 else { return nil }
        var a = low, b = high, fa = left
        for _ in 0..<50 {
            let mid = (a + b) / 2
            let fm = expression.evaluate(["x": mid])
            if !fm.isFinite { return nil }
            if abs(fm) < 1e-7 || abs(b - a) < 1e-5 { return mid }
            if fa * fm <= 0 { b = mid } else { a = mid; fa = fm }
        }
        return (a + b) / 2
    }

    // MARK: Function

    mutating func function(_ template: IllustrationTemplate) -> Bool {
        guard let fText = template.f, let f = try? Expression(fText), f.variables.isSubset(of: ["x"]) else { return false }
        let g = template.g.flatMap { try? Expression($0) }.flatMap { $0.variables.isSubset(of: ["x"]) ? $0 : nil }
        let gText = g == nil ? nil : template.g
        let markXs = (template.marks ?? []).compactMap { mark -> (Double, String?)? in
            guard let x = try? Expression(mark.x), x.variables.isEmpty else { return nil }
            let value = x.evaluate([:])
            return value.isFinite ? (value, mark.text) : nil
        }
        // The window: as given, else around the marks, always containing them.
        var xLow: Double, xHigh: Double
        if let low = template.xMin, let high = template.xMax, low < high, low.isFinite, high.isFinite {
            (xLow, xHigh) = (low, high)
        } else if let low = markXs.map(\.0).min(), let high = markXs.map(\.0).max() {
            let span = max(high - low, 2)
            (xLow, xHigh) = (low - 0.4 * span, high + 0.4 * span)
        } else {
            (xLow, xHigh) = (-5, 5)
        }
        for (x, _) in markXs {
            if x < xLow { xLow = x - 0.1 * (xHigh - xLow) }
            if x > xHigh { xHigh = x + 0.1 * (xHigh - xLow) }
        }
        // Each mark sits on the function it names, or on the one whose value
        // matches the number in the label. The picture is that function.
        let curves = Self.plottedCurves(f: f, fText: fText, g: g, gText: gText)
        let placed = markXs.compactMap { x, text -> (x: Double, y: Double, text: String?, curve: String)? in
            guard let hit = Self.curve(for: text, at: x, among: curves) else { return nil }
            return (x, hit.y, text, hit.text)
        }
        let primaryText = Self.primaryCurve(placed.map(\.curve), fallback: fText)
        let primary = curves.first { $0.text == primaryText }?.expression ?? f
        let secondary = curves.first { $0.text != primaryText }
        let drawSecondary = secondary != nil && (placed.isEmpty || placed.contains { $0.curve != primaryText })
        // The heights: most samples of the curves actually drawn (outliers clipped).
        var samples: [Double] = []
        let drawn = [primary] + (drawSecondary ? [secondary!.expression] : [])
        for index in 0...240 {
            let x = xLow + (xHigh - xLow) * Double(index) / 240
            for curve in drawn {
                let y = curve.evaluate(["x": x])
                if y.isFinite { samples.append(y) }
            }
        }
        guard samples.count >= 20 else { return false }
        samples.sort()
        var yLow = samples[Int(Double(samples.count - 1) * 0.04)]
        var yHigh = samples[Int(Double(samples.count - 1) * 0.96)]
        let marks = placed.filter { $0.curve == primaryText }.map { (x: $0.x, y: $0.y, text: $0.text) }
        for mark in marks { yLow = min(yLow, mark.y); yHigh = max(yHigh, mark.y) }
        // A curve that shoots far beyond the marks would flatten them: keep a
        // window about the marks instead (the rest of the curve is cut).
        if let markLow = marks.map(\.y).min(), let markHigh = marks.map(\.y).max() {
            let scale = max(1, markHigh - markLow, abs(markLow), abs(markHigh))
            if yHigh - yLow > 8 * scale {
                yLow = max(yLow, markLow - 2 * scale)
                yHigh = min(yHigh, markHigh + 4 * scale)
            }
        }
        if yHigh - yLow < 1e-9 { yLow -= 1; yHigh += 1 }
        if yLow > 0, yLow < 0.6 * (yHigh - yLow) { yLow = 0 }
        if yHigh < 0, -yHigh < 0.6 * (yHigh - yLow) { yHigh = 0 }
        let pad = 0.1 * (yHigh - yLow)
        yLow -= pad; yHigh += pad

        let left = self.left, bottom = self.bottom
        let sx = (right - left) / (xHigh - xLow), sy = (top - bottom) / (yHigh - yLow)
        let wx = { (x: Double) in left + (x - xLow) * sx }
        let wy = { (y: Double) in bottom + (y - yLow) * sy }
        let axisY = (yLow...yHigh).contains(0) ? wy(0) : bottom
        let axisX = (xLow...xHigh).contains(0) ? wx(0) : left
        let xAxis = template.xName?.isEmpty == false ? template.xName! : "x"
        let yAxis = template.yName?.isEmpty == false ? template.yName! : "y"
        axis(left - 0.2, axisY, right + 0.3, axisY, name: xAxis)
        axis(axisX, bottom - 0.2, axisX, top + 0.3, name: yAxis)
        let curveAtX = { (x: Double) in primary.evaluate(["x": x]) }
        let drawnCurves = drawn.map { curve in { (x: Double) in curve.evaluate(["x": x]) } }
        ticks(x: xLow...xHigh, y: yLow...yHigh, axisX: axisX, axisY: axisY, wx: wx, wy: wy, curveY: curveAtX, curves: drawnCurves)

        /// World y of a height expression, NaN (a gap) outside the plot.
        func worldY(_ height: String) -> String {
            "\(Self.n(bottom)) + ((\(height)) - (\(Self.n(yLow))))*\(Self.n(sy)) + 0*sqrt(((\(Self.n(yHigh))) - (\(height)))*((\(height)) - (\(Self.n(yLow)))))"
        }
        let worldX = "\(Self.n(left)) + (s - (\(Self.n(xLow))))*\(Self.n(sx))"
        elements.append(.init(kind: .curve, color: "white", curveX: worldX, curveY: worldY(Self.substitute(primaryText, "x", with: "s")),
                              from: Self.n(xLow), to: Self.n(xHigh)))
        if drawSecondary, let other = secondary {
            elements.append(.init(kind: .curve, color: "second", curveX: worldX, curveY: worldY(Self.substitute(other.text, "x", with: "s")),
                                  from: Self.n(xLow), to: Self.n(xHigh)))
        }

        // The marks: the point always, its words once the answer is revealed,
        // in the nearest spot clear of the curves, the axes, the numbers and the other marks.
        var strokes = Self.axisStrokes(axisX: axisX, axisY: axisY, left: left, right: right, bottom: bottom, top: top)
        for curve in drawn {
            strokes += Self.curveStrokes((0...200).map { index in
                let x = xLow + (xHigh - xLow) * Double(index) / 200
                let y = curve.evaluate(["x": x])
                return y.isFinite && y >= yLow && y <= yHigh ? (wx(x), wy(y)) : nil
            })
        }
        let shown = Array(marks.prefix(4))
        var dots = shown.map { (wx($0.x), wy($0.y)) }
        let crossing = Self.signChange(of: primary, from: shown.map(\.x).min() ?? xLow, to: shown.map(\.x).max() ?? xHigh)
            .flatMap { (yLow...yHigh).contains(0) ? $0 : nil }
        // Two endpoint marks already show the sign change; a third axis dot makes
        // both labels read as naming the same point.
        if let crossing, shown.count < 2 { dots.append((wx(crossing), wy(0))) }
        var room = placer(strokes: strokes, dots: dots)
        room.labels.append(contentsOf: plotObstacles(axisX: axisX, axisY: axisY))
        var markBoxes: [LabelPlacer.Rect] = []
        for mark in shown {
            point(Self.n(wx(mark.x)), Self.n(wy(mark.y)))
            // The numbers are the app's: the curve's own point.
            guard let text = markText(mark.text, x: mark.x, y: mark.y, addingCoordinates: true) else { continue }
            let place = placeMark(text, at: wx(mark.x), wy(mark.y), axisX: axisX, axisY: axisY, in: &room)
            let width = self.width(of: text)
            markBoxes.append(LabelPlacer.Rect(minX: place.0, minY: place.1 - 0.31, maxX: place.0 + width, maxY: place.1 + 0.31))
            label(Self.n(place.0), Self.n(place.1), text, color: "accent", visible: "revealed", naming: (wx(mark.x), wy(mark.y)))
        }
        suppressTickLabels(under: markBoxes)
        if let crossing, shown.count < 2 {
            point(Self.n(wx(crossing)), Self.n(wy(0)), color: "accent")
        }

        if template.tangent == true {
            let start = marks.first?.x ?? (xLow + xHigh) / 2
            parameters.append(.init(name: "a", label: words.pointOfTangency, value: start, min: xLow, max: xHigh))
            let h = Self.n((xHigh - xLow) * 1e-4)
            let fa = Self.substitute(primaryText, "x", with: "a")
            let slope = "((\(Self.substitute(primaryText, "x", with: "a + \(h)"))) - (\(Self.substitute(primaryText, "x", with: "a - \(h)"))))/(2*\(h))"
            elements.append(.init(kind: .curve, color: "accent", dashed: true, curveX: worldX,
                                  curveY: worldY("(\(fa)) + (\(slope))*(s - a)"), from: Self.n(xLow), to: Self.n(xHigh)))
            point("\(Self.n(left)) + (a - (\(Self.n(xLow))))*\(Self.n(sx))", worldY(fa))
        }
        return true
    }

    // MARK: Series

    mutating func series(_ template: IllustrationTemplate) -> Bool {
        let points = (template.points ?? []).filter { $0.x.isFinite && $0.y.isFinite }
        guard points.count >= 2 else { return false }
        let fitted = IllustrationTemplate.fitted(template)
        var xLow = points.map(\.x).min()!, xHigh = points.map(\.x).max()!
        var yLow = points.map(\.y).min()!, yHigh = points.map(\.y).max()!
        if xHigh - xLow < 1e-12 { xLow -= 1; xHigh += 1 }
        if yHigh - yLow < 1e-12 { yLow -= 1; yHigh += 1 }
        // Start the axes at 0 when the data is near it (and always for a fit through it).
        // From 0 when the data start near it (within 30 % of their top) or the
        // fit goes through it; otherwise a margin, so no point sits on an axis.
        let xFromZero = xLow > 0 && (xLow < 0.3 * xHigh || template.fit == "throughOrigin")
        let yFromZero = yLow > 0 && (yLow < 0.3 * yHigh || template.fit == "throughOrigin")
        let xSpan = xHigh - xLow, ySpan = yHigh - yLow
        xLow = xFromZero ? 0 : xLow - 0.08 * xSpan
        yLow = yFromZero ? 0 : yLow - 0.1 * ySpan
        xHigh += 0.08 * xSpan; yHigh += 0.1 * ySpan
        let left = self.left, bottom = self.bottom
        let sx = (right - left) / (xHigh - xLow), sy = (top - bottom) / (yHigh - yLow)
        let wx = { (x: Double) in left + (x - xLow) * sx }
        let wy = { (y: Double) in bottom + (y - yLow) * sy }
        let axisY = (yLow...yHigh).contains(0) ? wy(0) : bottom
        let axisX = (xLow...xHigh).contains(0) ? wx(0) : left
        func name(_ name: String?, _ unit: String?, fallback: String) -> String {
            let name = (name?.isEmpty == false ? name! : fallback)
            guard let unit, !unit.isEmpty else { return name }
            return "\(name) / \(unit)"
        }
        axis(left - 0.2, axisY, right + 0.3, axisY, name: name(template.xName, template.xUnit, fallback: "x"))
        axis(axisX, bottom - 0.2, axisX, top + 0.3, name: name(template.yName, template.yUnit, fallback: "y"))
        // Extra room so a y number clears the fit line and the x name clears the axis.
        ticks(x: xLow...xHigh, y: yLow...yHigh, axisX: axisX, axisY: axisY, wx: wx, wy: wy, clearance: 0.58)

        if template.connect == true {
            for (a, b) in zip(points, points.dropFirst()) { line(wx(a.x), wy(a.y), wx(b.x), wy(b.y)) }
        }
        // The fitted line across the window, cut where it leaves the plot.
        var fitEnds: (from: (Double, Double), to: (Double, Double))?
        if let fitted {
            var ends: [(Double, Double)] = []
            for x in stride(from: xLow, through: xHigh, by: (xHigh - xLow) / 200) {
                let y = fitted.slope * x + fitted.intercept
                if y >= yLow, y <= yHigh { ends.append((wx(x), wy(y))) }
            }
            if let first = ends.first, let last = ends.last { fitEnds = (first, last) }
        }
        // Each point's words, then the fit's equation, in the nearest spot clear
        // of the lines, the axes, their numbers and names, and the points.
        var strokes = Self.axisStrokes(axisX: axisX, axisY: axisY, left: left, right: right, bottom: bottom, top: top)
        if template.connect == true {
            strokes += zip(points, points.dropFirst()).map { [(wx($0.x), wy($0.y)), (wx($1.x), wy($1.y))] }
        }
        if let fitEnds { strokes.append([fitEnds.from, fitEnds.to]) }
        var room = placer(strokes: strokes, dots: points.map { (wx($0.x), wy($0.y)) })
        room.labels.append(contentsOf: plotObstacles(axisX: axisX, axisY: axisY))
        for point in points {
            let visible = point.answer == true ? "revealed" : nil
            self.point(Self.n(wx(point.x)), Self.n(wy(point.y)), color: "white", visible: visible)
            guard let text = markText(point.text, x: point.x, y: point.y, addingCoordinates: false) else { continue }
            let place = bestPlace(for: text, at: wx(point.x), wy(point.y), in: &room)
            label(Self.n(place.0), Self.n(place.1), text, visible: visible, naming: (wx(point.x), wy(point.y)))
        }
        if let fitted, let fitEnds {
            line(fitEnds.from.0, fitEnds.from.1, fitEnds.to.0, fitEnds.to.1, color: "accent", dashed: true)
            let y = shortName(template.yName, fallback: "y")
            var equation = "\(y) = \(words.number(fitted.slope))\(factor(template.xName, fallback: "x"))"
            // The intercept to the slope's last significant figure; none when it rounds to 0.
            let precision = pow(10, floor(log10(max(abs(fitted.slope), 1e-12))) - 2)
            let intercept = (fitted.intercept / precision).rounded() * precision
            if template.fit != "throughOrigin", intercept != 0 {
                let text = words.number(abs(intercept))
                equation += intercept < 0 ? " − \(text)" : " + \(text)"
            }
            // Beside the line near its far end, on its open side: above a rising
            // line (to its left), above a falling one (to its right).
            let along = 0.8
            let anchor = (fitEnds.from.0 + (fitEnds.to.0 - fitEnds.from.0) * along, fitEnds.from.1 + (fitEnds.to.1 - fitEnds.from.1) * along)
            let place = bestPlace(for: equation, at: anchor.0, anchor.1, in: &room, towards: fitted.slope >= 0 ? 135 : 45)
            label(Self.n(place.0), Self.n(place.1), equation, color: "accent", visible: "revealed")
        }
        return true
    }

    /// A symbol short enough to write in an equation ("d", "t"), else the fallback.
    private func shortName(_ name: String?, fallback: String) -> String {
        guard let name, !name.isEmpty, name.count <= 3 else { return fallback }
        return name
    }

    /// The axis's quantity as the factor after a number: "4,53x", or
    /// "4,53 · h/1,50" when it is itself a quotient or longer than a symbol.
    private func factor(_ name: String?, fallback: String) -> String {
        guard let name, !name.isEmpty else { return fallback }
        let symbol = name.count <= 3 && name.allSatisfy { $0.isLetter || $0.isNumber }
        return symbol ? name : " · \(name)"
    }

    // MARK: Unit circle

    mutating func unitCircle(_ template: IllustrationTemplate) -> Bool {
        let cx = 5.0, cy = 3.0, r = 2.3
        axis(cx - r - 0.6, cy, cx + r + 0.6, cy, name: "x")
        axis(cx, cy - r - 0.4, cx, cy + r + 0.5, name: "y")
        elements.append(.init(kind: .circle, x: Self.n(cx), y: Self.n(cy), r: Self.n(r), color: "muted"))
        var drawn = 0
        for (index, angle) in (template.angles ?? []).prefix(4).enumerated() {
            guard let expression = try? Expression(angle.value) else { continue }
            var value = angle.value
            if !expression.variables.isEmpty {
                // A generic angle: dragged by the student.
                if !parameters.contains(where: { $0.name == "theta" }) {
                    parameters.append(.init(name: "theta", label: "θ", value: 0.7, min: 0, max: 2 * .pi))
                }
                for name in expression.variables { value = Self.substitute(value, name, with: "theta") }
            } else if !expression.evaluate([:]).isFinite {
                continue
            }
            let px = "\(Self.n(cx)) + \(Self.n(r))*cos(\(value))", py = "\(Self.n(cy)) + \(Self.n(r))*sin(\(value))"
            let color = index == 0 ? "accent" : "second"
            elements.append(.init(kind: .line, x: Self.n(cx), y: Self.n(cy), x2: px, y2: py, color: color))
            point(px, py, color: color)
            if let text = angle.text, !text.isEmpty, index != 0 {
                // Outside the circle, to the left of points on the left half.
                let w = Self.n(width(of: text))
                label("\(Self.n(cx)) + \(Self.n(r + 0.25))*cos(\(value)) - \(w)*(1 - sign(cos(\(value))))/2",
                      "\(Self.n(cy)) + \(Self.n(r + 0.25))*sin(\(value))", text, color: color)
            }
            if index == 0, template.showSinCos == true {
                elements.append(.init(kind: .curve, color: "accent", curveX: "\(Self.n(cx)) + \(Self.n(r))*cos(s)", curveY: "\(Self.n(cy)) + \(Self.n(r))*sin(s)", from: "0", to: value))
                elements.append(.init(kind: .line, x: px, y: Self.n(cy), x2: px, y2: py, color: "accent", dashed: true))
                elements.append(.init(kind: .line, x: Self.n(cx), y: py, x2: px, y2: py, color: "second", dashed: true))
                label("\(Self.n(cx)) + \(Self.n(r * 0.55))*cos(\(value)/2)", "\(Self.n(cy)) - 0.35", "cos", color: "second", anchor: "center")
                label("\(px) + 0.22", "\(Self.n(cy)) + \(Self.n(r * 0.55))*sin(\(value)/2)", "sin", color: "accent", anchor: "leading")
            }
            if index == 0, let text = angle.text, !text.isEmpty {
                label("\(Self.n(cx)) + \(Self.n(r + 0.35))*cos(\(value)/2)", "\(Self.n(cy)) + \(Self.n(r + 0.35))*sin(\(value)/2)", text, color: color, anchor: "center")
            }
            drawn += 1
        }
        return drawn > 0
    }

    // MARK: Complex plane

    mutating func complexPlane(_ template: IllustrationTemplate) -> Bool {
        let points = (template.points ?? []).filter { $0.x.isFinite && $0.y.isFinite }
        guard !points.isEmpty || (template.radius ?? 0) > 0 else { return false }
        let largest = max(points.map { max(abs($0.x), abs($0.y)) }.max() ?? 0, template.radius ?? 0, 1e-9)
        let extent = largest * 1.25
        let cx = 5.0, cy = 3.0, half = 2.5, k = half / extent
        axis(cx - half - 0.2, cy, cx + half + 0.4, cy, name: "Re")
        axis(cx, cy - half - 0.2, cx, cy + half + 0.4, name: "Im")
        let step = Self.step(for: 2 * extent)
        var value = step
        while value <= extent + 1e-9 {
            for v in [value, -value] {
                let text = words.number(v)
                line(cx + v * k, cy - 0.07, cx + v * k, cy + 0.07, color: "muted")
                label(Self.n(cx + v * k - width(of: text) / 2), Self.n(cy - 0.3), text, color: "muted", counted: false)
                line(cx - 0.07, cy + v * k, cx + 0.07, cy + v * k, color: "muted")
                label(Self.n(cx - 0.15 - width(of: text)), Self.n(cy + v * k), text, color: "muted", counted: false)
            }
            value += step
        }
        if let radius = template.radius, radius > 0 {
            elements.append(.init(kind: .circle, x: Self.n(cx), y: Self.n(cy), r: Self.n(radius * k), color: "muted", dashed: true))
        }
        for point in points {
            let px = cx + point.x * k, py = cy + point.y * k
            let visible = point.answer == true ? "revealed" : nil
            // Dashed guides from the point to the axes, so its real and imaginary parts can be read.
            if abs(point.y) > 1e-9 { line(px, cy, px, py, color: "muted", dashed: true, visible: visible) }
            if abs(point.x) > 1e-9 { line(cx, py, px, py, color: "muted", dashed: true, visible: visible) }
            // The plotted number is named with the coordinates the app computes: "z² (−3; 4)".
            let text = markText(point.text, x: point.x, y: point.y, addingCoordinates: true)
            self.point(Self.n(px), Self.n(py), text: text,
                       color: point.answer == true ? "accent" : "white", visible: visible)
        }
        return true
    }

    // MARK: Inclined plane

    mutating func inclinedPlane(_ template: IllustrationTemplate) -> Bool {
        // Everything follows the slope's angle, which the student can drag.
        let degrees = min(max(template.angle ?? 30, 10), 60)
        parameters.append(.init(name: "ang", label: words.slopeAngle, value: degrees, min: 10, max: 60))
        let c = "cos(ang*pi/180)", s = "sin(ang*pi/180)"
        let ax = 1.0, ay = 0.6, length = 6.0
        /// A point `along` the slope from its foot and `out` from its surface.
        func at(_ along: String, _ out: String) -> (String, String) {
            ("\(Self.n(ax)) + (\(along))*\(c) - (\(out))*\(s)", "\(Self.n(ay)) + (\(along))*\(s) + (\(out))*\(c)")
        }
        let top = at(Self.n(length), "0")
        line(Self.n(0.3), Self.n(ay), Self.n(9.7), Self.n(ay), color: "muted")
        line(top.0, Self.n(ay), top.0, top.1, color: "muted")
        line(Self.n(ax), Self.n(ay), top.0, top.1)
        label(Self.n(ax + 1.2), Self.n(ay + 0.15), "θ", color: "muted", counted: false)
        // The block, its centre P.
        let foot = 0.55 * length, w = 1.1, h = 0.7
        let corners = [at(Self.n(foot - w / 2), "0"), at(Self.n(foot + w / 2), "0"), at(Self.n(foot + w / 2), Self.n(h)), at(Self.n(foot - w / 2), Self.n(h))]
        for index in 0..<4 {
            let a = corners[index], b = corners[(index + 1) % 4]
            line(a.0, a.1, b.0, b.1, color: "second")
        }
        let p = at(Self.n(foot), Self.n(h / 2))
        let weight = 1.7
        /// Directions as expressions: along the slope (up), out of it, or fixed.
        let up = (c, s), out = ("-\(s)", c)
        var weightAsked = false
        for force in (template.forces ?? []).prefix(5) {
            let direction: (String, String)
            var size = "1.2"
            switch force.kind {
            case "weight":
                direction = ("0", "-1"); size = Self.n(weight); weightAsked = force.asked == true
            case "normal":
                direction = out; size = "\(Self.n(weight))*\(c)"
            case "friction":
                switch template.motion {
                case "up": direction = ("-\(c)", "-\(s)")
                case "down": direction = up
                default: direction = ("-\(c)", "-\(s)")
                }
                size = "0.9"
            default:
                switch force.direction {
                case "up-the-plane": direction = up
                case "down-the-plane": direction = ("-\(c)", "-\(s)")
                case "perpendicular": direction = out
                case "vertical": direction = ("0", "1")
                case "angle":
                    let a = (force.degrees ?? 0) * .pi / 180
                    direction = (Self.n(cos(a)), Self.n(sin(a)))
                default: continue
                }
            }
            let tipX = "\(p.0) + (\(direction.0))*(\(size))"
            let tipY = "\(p.1) + (\(direction.1))*(\(size))"
            arrow(p.0, p.1, tipX, tipY, text: nil, color: force.asked == true ? "accent" : nil, visible: force.asked == true ? "revealed" : nil)
            if let text = force.text {
                label(
                    "(\(p.0))+(\(direction.0))*(\(size))*0.55+(\(out.0))*0.35",
                    "(\(p.1))+(\(direction.1))*(\(size))*0.55+(\(out.1))*0.35",
                    text, color: force.asked == true ? "accent" : nil, visible: force.asked == true ? "revealed" : nil, counted: false
                )
            }
        }
        if template.components == true {
            // The weight's components, always along and across the slope.
            let visible = weightAsked ? "revealed" : nil
            let parallelX = "\(p.0) - \(c)*\(Self.n(weight))*\(s)", parallelY = "\(p.1) - \(s)*\(Self.n(weight))*\(s)"
            let normalX = "\(p.0) + \(s)*\(Self.n(weight))*\(c)", normalY = "\(p.1) - \(c)*\(Self.n(weight))*\(c)"
            arrow(p.0, p.1, parallelX, parallelY, text: nil, color: "muted", visible: visible)
            arrow(p.0, p.1, normalX, normalY, text: nil, color: "muted", visible: visible)
            label("((\(p.0))+(\(parallelX)))*0.5+(\(out.0))*0.45", "((\(p.1))+(\(parallelY)))*0.5+(\(out.1))*0.45", "P∥", color: "muted", visible: visible, counted: false)
            label("((\(p.0))+(\(normalX)))*0.5+(\(out.0))*0.45", "((\(p.1))+(\(normalY)))*0.5+(\(out.1))*0.45", "P⊥", color: "muted", visible: visible, counted: false)
        }
        if let motion = template.motion, motion == "up" || motion == "down" {
            // Parallel to the slope, lifted above the surface.
            let from = motion == "up" ? 0.6 : 1.9, to = motion == "up" ? 1.9 : 0.6
            let a = at(Self.n(from), "0.62"), b = at(Self.n(to), "0.62")
            arrow(a.0, a.1, b.0, b.1, text: nil, color: "muted")
            label("((\(a.0))+(\(b.0)))*0.5+(\(out.0))*0.35", "((\(a.1))+(\(b.1)))*0.5+(\(out.1))*0.35", "v", color: "muted", counted: false)
        }
        return true
    }

    // MARK: Geometry

    mutating func geometry(_ template: IllustrationTemplate) -> Bool {
        let figurePoints = (template.figurePoints ?? []).prefix(12)
        guard !figurePoints.isEmpty else { return false }
        let parameter = template.parameter.flatMap { $0.min < $0.max ? $0 : nil }
        let allowed: Set<String> = parameter.map { [$0.name] } ?? []
        var parsed: [String: (x: Expression, y: Expression, xText: String, yText: String)] = [:]
        for point in figurePoints {
            guard let x = try? Expression(point.x), let y = try? Expression(point.y),
                  x.variables.isSubset(of: allowed), y.variables.isSubset(of: allowed) else { return false }
            parsed[point.name] = (x, y, point.x, point.y)
        }
        // The extent over the parameter's range, so dragging stays in view.
        var samples: [Double] = [0]
        if let p = parameter { samples = (0...8).map { p.min + (p.max - p.min) * Double($0) / 8 } + [p.value] }
        var xs: [Double] = [], ys: [Double] = []
        func values(_ v: Double) -> [String: Double] { parameter.map { [$0.name: v] } ?? [:] }
        for v in samples {
            for point in parsed.values {
                let x = point.x.evaluate(values(v)), y = point.y.evaluate(values(v))
                if x.isFinite, y.isFinite { xs.append(x); ys.append(y) }
            }
            for circle in template.circles ?? [] {
                guard let centre = parsed[circle.centre] else { continue }
                let cx = centre.x.evaluate(values(v)), cy = centre.y.evaluate(values(v))
                var r = Double.nan
                if let radius = circle.radius, let e = try? Expression(radius), e.variables.isSubset(of: allowed) { r = e.evaluate(values(v)) }
                if let through = circle.through.flatMap({ parsed[$0] }) {
                    r = hypot(through.x.evaluate(values(v)) - cx, through.y.evaluate(values(v)) - cy)
                }
                if r.isFinite, cx.isFinite, cy.isFinite { xs += [cx - r, cx + r]; ys += [cy - r, cy + r] }
            }
        }
        if template.axes == true { xs.append(0); ys.append(0) }
        guard let xLow0 = xs.min(), let xHigh0 = xs.max(), let yLow0 = ys.min(), let yHigh0 = ys.max() else { return false }
        let spanX = max(xHigh0 - xLow0, 1e-6), spanY = max(yHigh0 - yLow0, 1e-6)
        let xLow = xLow0 - 0.1 * max(spanX, spanY), xHigh = xHigh0 + 0.1 * max(spanX, spanY)
        let yLow = yLow0 - 0.1 * max(spanX, spanY), yHigh = yHigh0 + 0.1 * max(spanX, spanY)
        // One scale for both axes, centred in the picture.
        let k = min(8.8 / (xHigh - xLow), 5.2 / (yHigh - yLow))
        let x0 = 5 - (xLow + xHigh) / 2 * k, y0 = 3 - (yLow + yHigh) / 2 * k
        func wx(_ e: String) -> String { "\(Self.n(x0)) + (\(e))*\(Self.n(k))" }
        func wy(_ e: String) -> String { "\(Self.n(y0)) + (\(e))*\(Self.n(k))" }
        if let parameter { parameters.append(parameter) }

        if template.axes == true {
            if (yLow...yHigh).contains(0) { axis(x0 + xLow * k, y0, x0 + xHigh * k, y0, name: "x") }
            if (xLow...xHigh).contains(0) { axis(x0, y0 + yLow * k, x0, y0 + yHigh * k, name: "y") }
        }
        for curve in (template.curves ?? []).prefix(2) {
            guard let f = try? Expression(curve.f), f.variables.isSubset(of: allowed.union(["x"])) else { continue }
            let from = max(curve.xMin ?? xLow, xLow), to = min(curve.xMax ?? xHigh, xHigh)
            guard from < to else { continue }
            let height = Self.substitute(curve.f, "x", with: "s")
            elements.append(.init(kind: .curve, color: "muted", curveX: wx("s"),
                                  curveY: "\(wy(height)) + 0*sqrt((\(Self.n(yHigh)) - (\(height)))*((\(height)) - (\(Self.n(yLow)))))",
                                  from: Self.n(from), to: Self.n(to)))
            let name = Self.isParabola(curve.f) ? words.parabolaName : words.circleName
            if Self.isParabola(curve.f) {
                label("\(wx(Self.n(to))) + 0.2", wy(Self.substitute(curve.f, "x", with: Self.n(to))), name, counted: false)
            }
        }
        for circle in (template.circles ?? []).prefix(3) {
            guard let centre = parsed[circle.centre] else { continue }
            var radius: String?
            if let through = circle.through.flatMap({ parsed[$0] }) {
                radius = "sqrt(((\(through.xText)) - (\(centre.xText)))^2 + ((\(through.yText)) - (\(centre.yText)))^2)"
            } else if let text = circle.radius, (try? Expression(text))?.variables.isSubset(of: allowed) == true {
                radius = text
            }
            guard let radius else { continue }
            elements.append(.init(kind: .circle, x: wx(centre.xText), y: wy(centre.yText), r: "(\(radius))*\(Self.n(k))", color: "muted"))
            // The name is part of the figure, on screen before the answer.
            label("\(wx(centre.xText)) + 0.25", "\(wy("(\(centre.yText)) + (\(radius))")) + 0.32", words.circleName, counted: false)
            if radius.contains(where: \.isLetter) {
                label(wx(centre.xText), "\(wy(centre.yText)) - 0.42", "r = \(Self.pretty(radius))", color: "accent", visible: "revealed", counted: false)
            }
        }
        if let parameter, Self.levelUses(parameter.name, template: template) {
            let caption = "y = \(parameter.name)"
            line(wx(Self.n(xLow)), wy(parameter.name), wx(Self.n(xHigh)), wy(parameter.name), color: "second", dashed: true)
            label("\(wx(Self.n(xHigh))) - \(Self.n(width(of: caption) + 0.15))", "\(wy(parameter.name)) + 0.36", caption, color: "second", counted: false)
        }
        // Lines to a point the answer depends on show with it.
        let answers = Set(figurePoints.filter { $0.answer == true }.map(\.name))
        func visibility(_ names: String...) -> String? { names.contains(where: answers.contains) ? "revealed" : nil }
        for segment in (template.segments ?? []).prefix(12) {
            guard let a = parsed[segment.from], let b = parsed[segment.to] else { continue }
            elements.append(.init(kind: .line, x: wx(a.xText), y: wy(a.yText), x2: wx(b.xText), y2: wy(b.yText),
                                  visible: visibility(segment.from, segment.to)))
        }
        for polygon in (template.polygons ?? []).prefix(3) {
            let names = polygon.vertices.filter { parsed[$0] != nil }
            guard names.count >= 3 else { continue }
            for (nameA, nameB) in zip(names, names.dropFirst() + [names[0]]) {
                let a = parsed[nameA]!, b = parsed[nameB]!
                elements.append(.init(kind: .line, x: wx(a.xText), y: wy(a.yText), x2: wx(b.xText), y2: wy(b.yText),
                                      visible: visibility(nameA, nameB)))
                if polygon.asked == true {
                    elements.append(.init(kind: .line, x: wx(a.xText), y: wy(a.yText), x2: wx(b.xText), y2: wy(b.yText),
                                          color: "accent", visible: "revealed"))
                }
            }
        }
        for mark in (template.angleMarks ?? []).prefix(2) {
            guard let v = parsed[mark.vertex], let a = parsed[mark.from], let b = parsed[mark.to] else { continue }
            // Unit vectors from the vertex to each side, in the problem's coordinates.
            func unit(_ p: (x: Expression, y: Expression, xText: String, yText: String)) -> (String, String) {
                let dx = "((\(p.xText)) - (\(v.xText)))", dy = "((\(p.yText)) - (\(v.yText)))"
                let length = "sqrt(\(dx)^2 + \(dy)^2)"
                return ("\(dx)/\(length)", "\(dy)/\(length)")
            }
            let u = unit(a), w = unit(b)
            let mx = "((1 - s)*\(u.0) + s*\(w.0))", my = "((1 - s)*\(u.1) + s*\(w.1))"
            let norm = "sqrt(\(mx)^2 + \(my)^2)", radius = Self.n(0.45)
            // Shown with its rays: hidden until revealed when a ray ends at an answer point.
            let shown = visibility(mark.vertex, mark.from, mark.to)
            elements.append(.init(kind: .curve, color: "accent",
                                  curveX: "\(wx(v.xText)) + \(radius)*\(mx)/\(norm)", curveY: "\(wy(v.yText)) + \(radius)*\(my)/\(norm)",
                                  from: "0", to: "1", visible: shown))
            if let text = mark.text, !text.isEmpty {
                let bx = "(\(u.0) + \(w.0))", by = "(\(u.1) + \(w.1))", bn = "sqrt(\(bx)^2 + \(by)^2)"
                label("\(wx(v.xText)) + 0.75*\(bx)/\(bn) - \(Self.n(width(of: text) / 2))", "\(wy(v.yText)) + 0.75*\(by)/\(bn)", text,
                      color: "accent", visible: shown)
            }
        }
        for point in figurePoints {
            guard let p = parsed[point.name] else { continue }
            // Names are the figure's own, not counted among the labels.
            elements.append(.init(kind: .point, x: wx(p.xText), y: wy(p.yText), text: point.name,
                                  color: point.answer == true ? "accent" : "white", visible: point.answer == true ? "revealed" : nil))
        }
        return true
    }

    // MARK: Timeline

    mutating func timeline(_ template: IllustrationTemplate) -> Bool {
        let events = (template.events ?? []).filter { $0.year.isFinite }.prefix(6)
        guard events.count >= 2 else { return false }
        let sorted = events.sorted { $0.year < $1.year }
        let low = sorted.first!.year, high = sorted.last!.year
        let span = max(high - low, 1)
        let axisY = 2.7, x0 = 1.0, x1 = 9.0
        let wx = { (year: Double) in x0 + (year - low) / span * (x1 - x0) }
        axis(0.5, axisY, 9.6, axisY, name: "")
        // Before the answer: the events, in no particular order, to be placed.
        for (index, event) in events.sorted(by: { $0.text < $1.text }).enumerated() {
            let column = Double(index % 2), row = Double(index / 2)
            elements.append(.init(kind: .label, x: Self.n(0.6 + column * 4.6), y: Self.n(5.5 - row * 0.5), text: "• " + event.text, color: "muted", visible: "1 - revealed"))
        }
        // After: each at its year with "year – event", on the first level
        // (above, below, then further out) where it doesn't run into another.
        let levels = [0.75, -0.75, 1.4, -1.4, 2.05, -2.05]
        var ends = Array(repeating: -Double.infinity, count: levels.count)
        for event in sorted {
            let x = wx(event.year)
            point(Self.n(x), Self.n(axisY), visible: "revealed")
            let text = "\(Int(event.year.rounded())) – \(event.text)"
            let textX = min(max(0.2, x - width(of: text) / 2), 9.8 - width(of: text))
            let level = levels.indices.first { ends[$0] < textX - 0.15 } ?? levels.indices.min { ends[$0] < ends[$1] }!
            ends[level] = textX + width(of: text)
            let y = axisY + levels[level]
            line(x, axisY, x, y + (levels[level] > 0 ? -0.2 : 0.2), color: "muted", visible: "revealed")
            elements.append(.init(kind: .label, x: Self.n(textX), y: Self.n(y), text: text, visible: "revealed"))
        }
        return true
    }
}

// MARK: - Continuity at a point

extension IllustrationTemplate {
    /// The two branches of a function near a point, with the lateral limits as
    /// open dots (closed on the side that holds the point) and f(point) as a
    /// closed dot; their values show once the solution is revealed. Nil when
    /// the branches don't evaluate there.
    static func continuityIllustration(_ continuity: Continuity, title: String, language: String) -> Illustration? {
        var builder = TemplateBuilder(words: TemplateWords(language: language))
        guard builder.continuity(continuity) else { return nil }
        return Illustration(title: title, width: 10, height: 6, duration: nil, parameters: [], elements: builder.elements)
    }

    /// A number as an exam writes it: a simple fraction when it is one (−9/2, 1/6).
    static func exactText(_ value: Double, words: TemplateWords) -> String {
        for denominator in 1...12 {
            let numerator = value * Double(denominator)
            if abs(numerator - numerator.rounded()) < 1e-6 * max(1, abs(numerator)) {
                let n = Int(numerator.rounded())
                if denominator == 1 { return words.number(Double(n)) }
                return (n < 0 ? "−" : "") + "\(abs(n))/\(denominator)"
            }
        }
        return words.number(value)
    }
}

extension TemplateBuilder {
    mutating func continuity(_ c: Continuity) -> Bool {
        guard let leftBranch = try? Expression(c.left), let rightBranch = try? Expression(c.right),
              leftBranch.variables.isSubset(of: ["x"]), rightBranch.variables.isSubset(of: ["x"]) else { return false }
        let a = c.point
        let halfWidth = max(2.5, abs(a) * 0.5)
        let xLow = a - halfWidth, xHigh = a + halfWidth
        let leftLimit = leftBranch.evaluate(["x": a - 1e-7]), rightLimit = rightBranch.evaluate(["x": a + 1e-7])
        guard leftLimit.isFinite || rightLimit.isFinite else { return false }
        var samples: [Double] = []
        for index in 0...120 {
            let t = Double(index) / 120
            let yl = leftBranch.evaluate(["x": xLow + (a - xLow) * t * 0.999])
            let yr = rightBranch.evaluate(["x": a + 1e-6 + (xHigh - a) * t])
            for y in [yl, yr] where y.isFinite { samples.append(y) }
        }
        guard samples.count >= 20 else { return false }
        samples.sort()
        let key = [leftLimit, rightLimit, c.value ?? .nan].filter(\.isFinite)
        var yLow = min(samples[Int(Double(samples.count - 1) * 0.1)], key.min() ?? 0)
        var yHigh = max(samples[Int(Double(samples.count - 1) * 0.9)], key.max() ?? 0)
        if yHigh - yLow < 1e-9 { yLow -= 1; yHigh += 1 }
        let pad = 0.18 * (yHigh - yLow)
        yLow -= pad; yHigh += pad
        let left0 = self.left, bottom0 = self.bottom
        let sx = (right - left0) / (xHigh - xLow), sy = (top - bottom0) / (yHigh - yLow)
        let wx = { (x: Double) in left0 + (x - xLow) * sx }
        let wy = { (y: Double) in bottom0 + (y - yLow) * sy }
        let axisY = (yLow...yHigh).contains(0) ? wy(0) : bottom0
        let axisX = (xLow...xHigh).contains(0) ? wx(0) : left0
        axis(left0 - 0.2, axisY, right + 0.3, axisY, name: "x")
        axis(axisX, bottom0 - 0.2, axisX, top + 0.3, name: "y")
        // The numbers stay off the branches: an x number goes above the axis where a branch runs under it.
        let branches = { (x: Double) in x < a ? leftBranch.evaluate(["x": x]) : x > a ? rightBranch.evaluate(["x": x]) : .nan }
        ticks(x: xLow...xHigh, y: yLow...yHigh, axisX: axisX, axisY: axisY, wx: wx, wy: wy, curveY: branches)
        // A guide at the point, broken around the x-axis numbers (the tick "3"
        // sits under the axis) so the dash does not strike that label.
        let tickGap = 1.05
        if axisY - tickGap > bottom0 + 0.05 {
            line(wx(a), bottom0 + 0.05, wx(a), axisY - tickGap, color: "muted", dashed: true)
        }
        // Above the point's own number when it moved above the axis.
        let upperGuide = tickObstacles.first { $0.minX <= wx(a) && $0.maxX >= wx(a) && $0.minY > axisY }.map { $0.maxY + 0.1 } ?? axisY + 0.45
        let guideTop = min(top, 5.45)
        if guideTop - upperGuide > 0.2 {
            line(wx(a), upperGuide, wx(a), guideTop, color: "muted", dashed: true)
        }
        func worldY(_ height: String) -> String {
            "\(Self.n(bottom0)) + ((\(height)) - (\(Self.n(yLow))))*\(Self.n(sy)) + 0*sqrt(((\(Self.n(yHigh))) - (\(height)))*((\(height)) - (\(Self.n(yLow)))))"
        }
        let worldX = "\(Self.n(left0)) + (s - (\(Self.n(xLow))))*\(Self.n(sx))"
        let gap = (xHigh - xLow) * 0.004
        elements.append(.init(kind: .curve, color: "white", curveX: worldX, curveY: worldY(Self.substitute(c.left, "x", with: "s")),
                              from: Self.n(xLow), to: Self.n(a - gap)))
        elements.append(.init(kind: .curve, color: "second", curveX: worldX, curveY: worldY(Self.substitute(c.right, "x", with: "s")),
                              from: Self.n(a + gap), to: Self.n(xHigh)))
        // The ends at the point: closed where the branch holds it, open otherwise.
        // Each limit's words in the nearest spot clear of the branches, the
        // guides, the axes, their numbers and the ends.
        var strokes = Self.axisStrokes(axisX: axisX, axisY: axisY, left: left0, right: right, bottom: bottom0, top: top)
        if guideTop - upperGuide > 0.2 { strokes.append([(wx(a), upperGuide), (wx(a), guideTop)]) }
        if axisY - tickGap > bottom0 + 0.05 { strokes.append([(wx(a), bottom0 + 0.05), (wx(a), axisY - tickGap)]) }
        strokes += Self.curveStrokes((0...160).map { index in
            let x = xLow + (a - xLow) * Double(index) / 160 * 0.999
            let y = leftBranch.evaluate(["x": x])
            return y.isFinite && y >= yLow && y <= yHigh ? (wx(x), wy(y)) : nil
        })
        strokes += Self.curveStrokes((0...160).map { index in
            let x = a + gap + (xHigh - a - gap) * Double(index) / 160
            let y = rightBranch.evaluate(["x": x])
            return y.isFinite && y >= yLow && y <= yHigh ? (wx(x), wy(y)) : nil
        })
        let ends = [leftLimit, rightLimit, c.value ?? .nan].filter { $0.isFinite && $0 >= yLow && $0 <= yHigh }
        var room = placer(strokes: strokes, dots: ends.map { (wx(a), wy($0)) })
        room.labels.append(contentsOf: plotObstacles(axisX: axisX, axisY: axisY))
        let pointText = c.pointText ?? words.number(a)
        for (limit, side, sign, color) in [(leftLimit, "left", "⁻", "white"), (rightLimit, "right", "⁺", "second")] where limit.isFinite {
            let closed = c.closedSide == side
            if closed {
                point(Self.n(wx(a)), Self.n(wy(limit)), color: color)
            } else {
                elements.append(.init(kind: .circle, x: Self.n(wx(a)), y: Self.n(wy(limit)), r: "0.09", color: color))
            }
            let text = "lim x→\(pointText)\(sign) = \(IllustrationTemplate.exactText(limit, words: words))"
            // The left limit's words to the left of the point, the right one's to the right.
            let place = placeMark(
                text, at: wx(a), wy(limit), axisX: axisX, axisY: axisY, in: &room,
                preferred: side == "left" ? [180, -135, 135] : [0, 45, -45]
            )
            let anchorX = side == "left" ? place.0 + width(of: text) : place.0
            label(
                Self.n(anchorX), Self.n(place.1), text, color: color, visible: "revealed",
                anchor: side == "left" ? "trailing" : "leading", naming: (wx(a), wy(limit))
            )
        }
        if let value = c.value, value.isFinite, c.closedSide == nil {
            point(Self.n(wx(a)), Self.n(wy(value)))
        }
        return true
    }
}
