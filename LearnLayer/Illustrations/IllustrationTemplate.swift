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
        case function, series, unitCircle, complexPlane, inclinedPlane, timeline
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
}

// Read tolerantly: numbers may come as strings, fields may be missing.
extension IllustrationTemplate {
    private enum CodingKeys: String, CodingKey {
        case kind, f, g, xMin, xMax, marks, tangent, points, xName, xUnit, yName, yUnit, connect, fit
        case angles, showSinCos, radius, angle, forces, motion, events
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
    func compile(language: String) -> (elements: [Illustration.Element], parameters: [Illustration.Parameter]) {
        var builder = TemplateBuilder(words: TemplateWords(language: language))
        let ok: Bool
        switch kind {
        case .function: ok = builder.function(self)
        case .series: ok = builder.series(self)
        case .unitCircle: ok = builder.unitCircle(self)
        case .complexPlane: ok = builder.complexPlane(self)
        case .inclinedPlane: ok = builder.inclinedPlane(self)
        case .timeline: ok = builder.timeline(self)
        }
        return ok ? (builder.elements, builder.parameters) : ([], [])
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

    init(language: String) {
        let language = language.lowercased()
        decimalComma = ["portug", "french", "spanish", "german", "italian"].contains { language.contains($0) }
        if language.contains("portug") {
            pointOfTangency = "a (ponto de tangência)"
        } else if language.contains("french") {
            pointOfTangency = "a (point de tangence)"
        } else if language.contains("spanish") {
            pointOfTangency = "a (punto de tangencia)"
        } else {
            pointOfTangency = "a (point of tangency)"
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

private struct TemplateBuilder {
    let words: TemplateWords
    var elements: [Illustration.Element] = []
    var parameters: [Illustration.Parameter] = []
    /// Labels written so far (axis ticks don't count): at most six.
    private var labelCount = 0

    init(words: TemplateWords) { self.words = words }

    // The plot area inside the 10 × 6 world.
    let left = 1.1, right = 9.3, bottom = 0.8, top = 5.4
    /// Approximate width of a character, in world units, for placing labels.
    let charWidth = 0.13

    // MARK: Pieces

    static func n(_ value: Double) -> String { String(format: "%.5f", value) }

    mutating func line(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double, color: String? = nil, dashed: Bool = false, visible: String? = nil) {
        elements.append(.init(kind: .line, x: Self.n(x), y: Self.n(y), x2: Self.n(x2), y2: Self.n(y2), color: color, dashed: dashed ? true : nil, visible: visible))
    }

    mutating func arrow(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double, text: String?, color: String? = nil, visible: String? = nil) {
        if text != nil, !takeLabel() { return arrow(x, y, x2, y2, text: nil, color: color, visible: visible) }
        elements.append(.init(kind: .arrow, x: Self.n(x), y: Self.n(y), x2: Self.n(x2), y2: Self.n(y2), text: text, color: color, visible: visible))
    }

    /// An axis: a muted arrow, its name above the end of a horizontal one and
    /// right of the tip of a vertical one (not counted as a label).
    mutating func axis(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double, name: String) {
        elements.append(.init(kind: .arrow, x: Self.n(x), y: Self.n(y), x2: Self.n(x2), y2: Self.n(y2), color: "muted"))
        guard !name.isEmpty else { return }
        if abs(y2 - y) < abs(x2 - x) {
            label(Self.n(min(x2 - width(of: name), 9.9 - width(of: name))), Self.n(y + 0.3), name, color: "muted", counted: false)
        } else {
            label(Self.n(x + 0.2), Self.n(y2 - 0.1), name, color: "muted", counted: false)
        }
    }

    /// Where a label of `text` beside the point (x, y) covers the least of
    /// `avoid` (world points of curves, other marks): above or below, right or left.
    func bestPlace(for text: String, at x: Double, _ y: Double, avoiding avoid: [(Double, Double)]) -> (Double, Double) {
        let w = width(of: text)
        let candidates = [(x + 0.2, y + 0.35), (x - 0.2 - w, y + 0.35), (x + 0.2, y - 0.4), (x - 0.2 - w, y - 0.4)]
        func cost(_ place: (Double, Double)) -> Int {
            let box = (minX: place.0 - 0.08, maxX: place.0 + w + 0.08, minY: place.1 - 0.26, maxY: place.1 + 0.26)
            var cost = avoid.filter { $0.0 >= box.minX && $0.0 <= box.maxX && $0.1 >= box.minY && $0.1 <= box.maxY }.count
            if box.minX < 0.05 || box.maxX > 9.95 || box.minY < 0.05 || box.maxY > 5.95 { cost += 1000 }
            return cost
        }
        return candidates.min { cost($0) < cost($1) } ?? candidates[0]
    }

    mutating func point(_ x: String, _ y: String, text: String? = nil, color: String? = "accent", visible: String? = nil) {
        let text = text.flatMap { takeLabel() ? $0 : nil }
        elements.append(.init(kind: .point, x: x, y: y, text: text, color: color, visible: visible))
    }

    /// Text starting at (x, y). Ticks pass `counted: false`.
    mutating func label(_ x: String, _ y: String, _ text: String, color: String? = nil, visible: String? = nil, counted: Bool = true) {
        if counted, !takeLabel() { return }
        elements.append(.init(kind: .label, x: x, y: y, text: text, color: color, visible: visible))
    }

    mutating func takeLabel() -> Bool {
        guard labelCount < 6 else { return false }
        labelCount += 1
        return true
    }

    func width(of text: String) -> Double { Double(text.count) * charWidth }

    /// Round steps (1, 2, 5 × 10ⁿ) about a quarter of the span.
    static func step(for span: Double) -> Double {
        guard span > 0, span.isFinite else { return 1 }
        let raw = span / 4, magnitude = pow(10, floor(log10(raw)))
        let fraction = raw / magnitude
        return (fraction < 1.5 ? 1 : fraction < 3.5 ? 2 : fraction < 7.5 ? 5 : 10) * magnitude
    }

    /// Ticks with numbers along both axes of a plot.
    mutating func ticks(x xRange: ClosedRange<Double>, y yRange: ClosedRange<Double>, axisX: Double, axisY: Double,
                        wx: (Double) -> Double, wy: (Double) -> Double) {
        let xStep = Self.step(for: xRange.upperBound - xRange.lowerBound)
        var value = (xRange.lowerBound / xStep).rounded(.up) * xStep
        while value <= xRange.upperBound + 1e-9 {
            if abs(value) > xStep * 1e-6 {
                let text = words.number(value)
                line(wx(value), axisY - 0.07, wx(value), axisY + 0.07, color: "muted")
                label(Self.n(wx(value) - width(of: text) / 2), Self.n(axisY - 0.3), text, color: "muted", counted: false)
            }
            value += xStep
        }
        let yStep = Self.step(for: yRange.upperBound - yRange.lowerBound)
        value = (yRange.lowerBound / yStep).rounded(.up) * yStep
        while value <= yRange.upperBound + 1e-9 {
            if abs(value) > yStep * 1e-6 {
                let text = words.number(value)
                line(axisX - 0.07, wy(value), axisX + 0.07, wy(value), color: "muted")
                label(Self.n(axisX - 0.2 - width(of: text)), Self.n(wy(value)), text, color: "muted", counted: false)
            }
            value += yStep
        }
    }

    /// `expression` with the name `x` replaced by `replacement` ("exp" etc. untouched).
    static func substitute(_ expression: String, _ name: String, with replacement: String) -> String {
        let pattern = "(?<![A-Za-z0-9_])" + NSRegularExpression.escapedPattern(for: name) + "(?![A-Za-z0-9_])"
        return expression.replacingOccurrences(of: pattern, with: "(\(replacement))", options: .regularExpression)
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
        // The heights: most samples (asymptotes and outliers clipped), the marks, and 0 when near.
        var samples: [Double] = []
        for index in 0...240 {
            let x = xLow + (xHigh - xLow) * Double(index) / 240
            for curve in [f, g].compactMap({ $0 }) {
                let y = curve.evaluate(["x": x])
                if y.isFinite { samples.append(y) }
            }
        }
        guard samples.count >= 20 else { return false }
        samples.sort()
        var yLow = samples[Int(Double(samples.count - 1) * 0.04)]
        var yHigh = samples[Int(Double(samples.count - 1) * 0.96)]
        let marks = markXs.compactMap { x, text -> (x: Double, y: Double, text: String?)? in
            let y = f.evaluate(["x": x])
            return y.isFinite ? (x, y, text) : nil
        }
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
        axis(left - 0.2, axisY, right + 0.3, axisY, name: "x")
        axis(axisX, bottom - 0.2, axisX, top + 0.3, name: "y")
        ticks(x: xLow...xHigh, y: yLow...yHigh, axisX: axisX, axisY: axisY, wx: wx, wy: wy)

        /// World y of a height expression, NaN (a gap) outside the plot.
        func worldY(_ height: String) -> String {
            "\(Self.n(bottom)) + ((\(height)) - (\(Self.n(yLow))))*\(Self.n(sy)) + 0*sqrt(((\(Self.n(yHigh))) - (\(height)))*((\(height)) - (\(Self.n(yLow)))))"
        }
        let worldX = "\(Self.n(left)) + (s - (\(Self.n(xLow))))*\(Self.n(sx))"
        elements.append(.init(kind: .curve, color: "white", curveX: worldX, curveY: worldY(Self.substitute(fText, "x", with: "s")),
                              from: Self.n(xLow), to: Self.n(xHigh)))
        if let gText {
            elements.append(.init(kind: .curve, color: "second", curveX: worldX, curveY: worldY(Self.substitute(gText, "x", with: "s")),
                                  from: Self.n(xLow), to: Self.n(xHigh)))
        }

        // The marks: the point always, its words once the answer is revealed,
        // beside it where the curves and the other marks leave room.
        var avoid: [(Double, Double)] = []
        for index in 0...200 {
            let x = xLow + (xHigh - xLow) * Double(index) / 200
            for curve in [f, g].compactMap({ $0 }) {
                let y = curve.evaluate(["x": x])
                if y.isFinite, y >= yLow, y <= yHigh { avoid.append((wx(x), wy(y))) }
            }
        }
        let shown = Array(marks.prefix(4))
        avoid += shown.map { (wx($0.x), wy($0.y)) }
        // The axes' names, by their tips.
        for step in 0...3 { avoid += [(axisX + 0.1 * Double(step), top + 0.2), (right + 0.3 - 0.1 * Double(step), axisY + 0.3)] }
        for mark in shown {
            point(Self.n(wx(mark.x)), Self.n(wy(mark.y)))
            guard let text = mark.text, !text.isEmpty else { continue }
            let place = bestPlace(for: text, at: wx(mark.x), wy(mark.y), avoiding: avoid)
            label(Self.n(place.0), Self.n(place.1), text, color: "accent", visible: "revealed")
            // Later labels keep clear of this one too.
            for step in 0...4 { avoid.append((place.0 + width(of: text) * Double(step) / 4, place.1)) }
        }

        if template.tangent == true {
            let start = marks.first?.x ?? (xLow + xHigh) / 2
            parameters.append(.init(name: "a", label: words.pointOfTangency, value: start, min: xLow, max: xHigh))
            let h = Self.n((xHigh - xLow) * 1e-4)
            let fa = Self.substitute(fText, "x", with: "a")
            let slope = "((\(Self.substitute(fText, "x", with: "a + \(h)"))) - (\(Self.substitute(fText, "x", with: "a - \(h)"))))/(2*\(h))"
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
        if xLow > 0, xLow < 0.5 * (xHigh - xLow) || template.fit == "throughOrigin" { xLow = 0 }
        if yLow > 0, yLow < 0.5 * (yHigh - yLow) || template.fit == "throughOrigin" { yLow = 0 }
        xHigh += 0.08 * (xHigh - xLow); yHigh += 0.1 * (yHigh - yLow)
        if xLow < 0 { xLow -= 0.08 * (xHigh - xLow) }
        if yLow < 0 { yLow -= 0.1 * (yHigh - yLow) }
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
        ticks(x: xLow...xHigh, y: yLow...yHigh, axisX: axisX, axisY: axisY, wx: wx, wy: wy)

        if template.connect == true {
            for (a, b) in zip(points, points.dropFirst()) { line(wx(a.x), wy(a.y), wx(b.x), wy(b.y)) }
        }
        for point in points {
            self.point(Self.n(wx(point.x)), Self.n(wy(point.y)), text: point.text, color: "white",
                       visible: point.answer == true ? "revealed" : nil)
        }
        if let fitted {
            // The line across the window, cut where it leaves the plot.
            var ends: [(Double, Double)] = []
            for x in stride(from: xLow, through: xHigh, by: (xHigh - xLow) / 200) {
                let y = fitted.slope * x + fitted.intercept
                if y >= yLow, y <= yHigh { ends.append((x, y)) }
            }
            if let first = ends.first, let last = ends.last {
                line(wx(first.0), wy(first.1), wx(last.0), wy(last.1), color: "accent", dashed: true)
            }
            let x = shortName(template.xName, fallback: "x"), y = shortName(template.yName, fallback: "y")
            var equation = "\(y) = \(words.number(fitted.slope))\(x)"
            if template.fit != "throughOrigin", fitted.intercept != 0 {
                let intercept = words.number(abs(fitted.intercept))
                equation += fitted.intercept < 0 ? " − \(intercept)" : " + \(intercept)"
            }
            // Top left when the line rises (it ends top right), else top right.
            let place = fitted.slope >= 0 ? left + 0.3 : right - width(of: equation)
            label(Self.n(place), Self.n(top - 0.1), equation, color: "accent", visible: "revealed")
        }
        return true
    }

    /// A symbol short enough to write in an equation ("d", "t"), else the fallback.
    private func shortName(_ name: String?, fallback: String) -> String {
        guard let name, !name.isEmpty, name.count <= 3 else { return fallback }
        return name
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
            if let text = angle.text, !text.isEmpty {
                // Outside the circle, to the left of points on the left half.
                let w = Self.n(width(of: text))
                label("\(Self.n(cx)) + \(Self.n(r + 0.25))*cos(\(value)) - \(w)*(1 - sign(cos(\(value))))/2",
                      "\(Self.n(cy)) + \(Self.n(r + 0.25))*sin(\(value))", text, color: color)
            }
            if index == 0, template.showSinCos == true {
                elements.append(.init(kind: .line, x: px, y: Self.n(cy), x2: px, y2: py, color: "accent", dashed: true))
                elements.append(.init(kind: .line, x: Self.n(cx), y: py, x2: px, y2: py, color: "second", dashed: true))
                label("\(px) + 0.1", "\(Self.n(cy)) + \(Self.n(r * 0.5))*sin(\(value))", "sin", color: "accent")
                label("\(Self.n(cx)) + \(Self.n(r * 0.5))*cos(\(value)) - 0.2", "\(py) + 0.3*sign(sin(\(value))) + 0.01", "cos", color: "second")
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
            self.point(Self.n(cx + point.x * k), Self.n(cy + point.y * k), text: point.text,
                       color: point.answer == true ? "accent" : "white", visible: point.answer == true ? "revealed" : nil)
        }
        return true
    }

    // MARK: Inclined plane

    mutating func inclinedPlane(_ template: IllustrationTemplate) -> Bool {
        let degrees = min(max(template.angle ?? 30, 5), 75)
        let theta = degrees * .pi / 180
        let base = min(7.4, 4.0 / tan(theta)), height = base * tan(theta)
        let ax = 1.3, ay = 0.8, bx = ax + base, cy = ay + height
        line(0.5, ay, 9.6, ay, color: "muted")
        line(bx, ay, bx, cy, color: "muted")
        line(ax, ay, bx, cy)
        label(Self.n(ax + 0.9), Self.n(ay + 0.12), "\(words.number(degrees))°", color: "muted", counted: false)
        // The block on the slope, its centre P.
        let ux = cos(theta), uy = sin(theta), nx = -sin(theta), ny = cos(theta)
        let along = 0.55 * base / cos(theta), w = 1.1, h = 0.7
        let footX = ax + ux * along, footY = ay + uy * along
        let corners = [
            (footX - ux * w / 2, footY - uy * w / 2), (footX + ux * w / 2, footY + uy * w / 2),
            (footX + ux * w / 2 + nx * h, footY + uy * w / 2 + ny * h), (footX - ux * w / 2 + nx * h, footY - uy * w / 2 + ny * h),
        ]
        for index in 0..<4 {
            let a = corners[index], b = corners[(index + 1) % 4]
            line(a.0, a.1, b.0, b.1, color: "second")
        }
        let px = footX + nx * h / 2, py = footY + ny * h / 2
        let weight = 1.7
        for force in (template.forces ?? []).prefix(5) {
            let direction: (Double, Double)
            var length = 1.2
            switch force.kind {
            case "weight":
                direction = (0, -1); length = weight
            case "normal":
                direction = (nx, ny); length = weight * cos(theta)
            default:
                switch force.direction {
                case "up-the-plane": direction = (ux, uy)
                case "down-the-plane": direction = (-ux, -uy)
                case "perpendicular": direction = (nx, ny)
                case "vertical": direction = (0, 1)
                case "angle":
                    let a = (force.degrees ?? 0) * .pi / 180
                    direction = (cos(a), sin(a))
                default: continue
                }
                if force.kind == "friction" { length = 0.9 }
            }
            arrow(px, py, px + direction.0 * length, py + direction.1 * length, text: force.text,
                  color: force.asked == true ? "accent" : nil, visible: force.asked == true ? "revealed" : nil)
        }
        if let motion = template.motion, motion == "up" || motion == "down" {
            // Above the slope, low down, clear of the block and its forces.
            let sign = motion == "up" ? 1.0 : -1.0
            let start = 0.12 * base / cos(theta) + (motion == "up" ? 0 : 1.0)
            let sx = ax + ux * start + nx * 0.3, sy = ay + uy * start + ny * 0.3
            arrow(sx, sy, sx + sign * ux * 1.0, sy + sign * uy * 1.0, text: "v", color: "muted")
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
