//
//  PremadeFigureAnimatedSeries.swift
//  LearnLayer
//

import Foundation

/// The terms of a series, its limit when known, and whether it converges.
struct SeriesSpec {
    var terms: [Double]
    var limit: Double?
    var converges: Bool?
    var name: String
}

extension PremadeFigure {
    // MARK: Series

    /// Partial sums S₁…S_N.
    static func partialSums(_ terms: [Double]) -> [Double] {
        var total = 0.0
        return terms.map { term in
            total += term
            return total
        }
    }

    /// ζ(p) for p > 1: a long sum plus the Euler–Maclaurin tail.
    static func zeta(_ p: Double) -> Double {
        let count = 2000
        var total = 0.0
        for n in 1...count { total += pow(Double(n), -p) }
        let m = Double(count)
        return total + pow(m, 1 - p) / (p - 1) - pow(m, -p) / 2 + p * pow(m, -p - 1) / 12
    }

    func seriesSpec(count: Int, words: TemplateWords) -> SeriesSpec? {
        let kind = textParam("kind") ?? (textParam("terms") != nil ? "formula" : "")
        let indices = (1...count).map(Double.init)
        switch kind {
        case "geometric":
            guard let ratio = numberParam("ratio") else { return nil }
            let converges = abs(ratio) < 1
            return SeriesSpec(terms: indices.map { pow(ratio, $0 - 1) }, limit: converges ? 1 / (1 - ratio) : nil,
                              converges: converges, name: "Σ rⁿ⁻¹, r = \(words.number(ratio))")
        case "harmonic":
            return SeriesSpec(terms: indices.map { 1 / $0 }, limit: nil, converges: false, name: "Σ 1/n")
        case "alternatingHarmonic":
            return SeriesSpec(terms: indices.map { ($0.truncatingRemainder(dividingBy: 2) == 1 ? 1 : -1) / $0 }, limit: log(2),
                              converges: true, name: "Σ (−1)ⁿ⁺¹/n")
        case "basel":
            return SeriesSpec(terms: indices.map { 1 / ($0 * $0) }, limit: Double.pi * Double.pi / 6, converges: true, name: "Σ 1/n²")
        case "pSeries":
            guard let p = numberParam("p"), p > 0 else { return nil }
            return SeriesSpec(terms: indices.map { pow($0, -p) }, limit: p > 1 ? Self.zeta(p) : nil, converges: p > 1,
                              name: "Σ 1/n^\(words.number(p))")
        case "formula":
            guard let text = textParam("terms"), let expression = try? Expression(text),
                  expression.variables.isSubset(of: ["n"]) else { return nil }
            let terms = indices.map { expression.evaluate(["n": $0]) }
            guard terms.allSatisfy(\.isFinite) else { return nil }
            return SeriesSpec(terms: terms, limit: numberParam("limit"), converges: params["converges"]?.bool, name: "Σ " + text)
        default:
            return nil
        }
    }

    func compileSeries(title: String, language: String) -> Illustration? {
        let count = Int(numberParam("count") ?? 12)
        var canvas = FigureCanvas(language: language)
        guard (3...24).contains(count), let spec = seriesSpec(count: count, words: canvas.words) else { return nil }
        let sums = Self.partialSums(spec.terms)
        guard sums.allSatisfy({ $0.isFinite && abs($0) < 1e4 }) else { return nil }
        let low = min(0, sums.min() ?? 0), high = max(sums.max() ?? 1, spec.limit ?? 0, 0.1)
        let pad = (high - low) * 0.12
        let frame = PremadeFrame(xLow: 0, xHigh: Double(count) + 1, yLow: low - (low < 0 ? pad : pad * 0.4), yHigh: high + pad)
        canvas.axes(frame, xName: "n", yName: "Sₙ")
        let step = max(4.0 / Double(count), 0.45)
        for (index, sum) in sums.enumerated() {
            let shown = Anim.after(0.6 + step * Double(index))
            let x = frame.x(Double(index + 1))
            canvas.line(x, frame.axisY, x, frame.y(sum), color: "muted", visible: shown)
            canvas.dot(x, frame.y(sum), color: "accent", visible: shown)
        }
        let end = 0.6 + step * Double(count)
        if let limit = spec.limit {
            let reach = "\(Anim.n(frame.left)) + \(Anim.n(frame.right - frame.left))*\(Anim.ramp(end - 0.4, end + 0.4))"
            canvas.line(frame.left, frame.y(limit), reach, frame.y(limit), color: "second", dashed: true)
            canvas.labelBeside("L = \(canvas.number(limit))", frame.right - 0.8, frame.y(limit), color: "second", visible: Anim.after(end + 0.4))
            canvas.caption(canvas.say("As somas parciais aproximam-se de \(canvas.number(limit))", "The partial sums approach \(canvas.number(limit))"),
                           row: 0, color: "accent", visible: Anim.after(end))
        } else if spec.converges == false {
            canvas.caption(canvas.say("A série diverge: as somas crescem sem limite", "The series diverges: the sums grow without bound"),
                           row: 0, color: "accent", visible: Anim.after(end))
        }
        canvas.caption(spec.name, row: 1, color: "white", visible: Anim.after(0.4))
        let boundaries = sums.indices.map { 0.6 + step * Double($0 + 1) }
        let parameters = [Self.slider("count", label: "n", value: Double(count), min: 3, max: 24)]
        canvas.recordSteps(boundaries)
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 1), parameters: parameters))
    }

    // MARK: Slope field

    /// A solution of y′ = f(x, y) through (x0, y0), by Runge–Kutta steps in x each way, kept inside the box.
    static func slopeFieldSolution(_ field: PlottedField, x0: Double, y0: Double, xLow: Double, xHigh: Double,
                                   yLow: Double, yHigh: Double, steps: Int = 120) -> [Point2D] {
        let h = (xHigh - xLow) / Double(steps)
        func march(_ direction: Double) -> [Point2D] {
            var points: [Point2D] = []
            var x = x0, y = y0
            let step = h * direction
            for _ in 0..<steps {
                let k1 = field.value(x, y)
                let k2 = field.value(x + step / 2, y + step / 2 * k1)
                let k3 = field.value(x + step / 2, y + step / 2 * k2)
                let k4 = field.value(x + step, y + step * k3)
                let next = y + step / 6 * (k1 + 2 * k2 + 2 * k3 + k4)
                guard next.isFinite, x + step >= xLow, x + step <= xHigh, next >= yLow, next <= yHigh else { break }
                x += step
                y = next
                points.append(Point2D(x: x, y: y))
            }
            return points
        }
        return march(-1).reversed() + [Point2D(x: x0, y: y0)] + march(1)
    }

    func compileSlopeField(title: String, language: String) -> Illustration? {
        guard let field = PlottedField(textParam("f")) else { return nil }
        let xLow = numberParam("xMin") ?? -4, xHigh = numberParam("xMax") ?? 4
        let yLow = numberParam("yMin") ?? -2.5, yHigh = numberParam("yMax") ?? 2.5
        guard xLow < xHigh, yLow < yHigh else { return nil }
        var starts: [Point2D] = [Point2D(x: 0, y: 1)]
        if let objects = objectsParam("solutions") {
            starts = []
            for object in objects {
                guard let x = object["x"]?.number, let y = object["y"]?.number else { return nil }
                starts.append(Point2D(x: x, y: y))
            }
        }
        guard (1...3).contains(starts.count),
              starts.allSatisfy({ $0.x >= xLow && $0.x <= xHigh && $0.y >= yLow && $0.y <= yHigh }) else { return nil }
        let frame = PremadeFrame(xLow: xLow, xHigh: xHigh, yLow: yLow, yHigh: yHigh)
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        // The field: a short stroke with the slope f(x, y) at each grid point.
        let columns = 13, rows = 7
        for column in 0..<columns {
            for row in 0..<rows {
                let x = xLow + (xHigh - xLow) * (Double(column) + 0.5) / Double(columns)
                let y = yLow + (yHigh - yLow) * (Double(row) + 0.5) / Double(rows)
                let slope = field.value(x, y)
                guard slope.isFinite else { continue }
                let dx = frame.kx, dy = slope * frame.ky
                let length = hypot(dx, dy)
                let half = 0.17
                canvas.line(frame.x(x) - dx / length * half, frame.y(y) - dy / length * half,
                            frame.x(x) + dx / length * half, frame.y(y) + dy / length * half, color: "muted")
            }
        }
        let colors = ["accent", "second", "white"]
        for (index, start) in starts.enumerated() {
            let path = Self.slopeFieldSolution(field, x0: start.x, y0: start.y, xLow: xLow, xHigh: xHigh, yLow: yLow, yHigh: yHigh)
            guard let origin = path.firstIndex(of: start) else { continue }
            for k in 0..<(path.count - 1) {
                let distance = k < origin ? origin - k : k - origin + 1
                canvas.line(frame.x(path[k].x), frame.y(path[k].y), frame.x(path[k + 1].x), frame.y(path[k + 1].y),
                            color: colors[index], visible: Anim.after(0.5 + 0.045 * Double(distance)))
            }
            canvas.dot(frame.x(start.x), frame.y(start.y), color: colors[index])
        }
        canvas.caption("y′ = \(Self.pretty(field.text))", row: 0, color: "white", visible: Anim.after(0.3))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: 0.5 + 0.045 * 62))
    }

    /// An expression as it would be written on paper: no multiplication signs, a real minus.
    static func pretty(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "*", with: "·").replacingOccurrences(of: "theta", with: "θ")
            .replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: " ", with: "")
        for (digit, raised) in Array("⁰¹²³⁴⁵⁶⁷⁸⁹").enumerated() {
            result = result.replacingOccurrences(of: "^\(digit)", with: String(raised))
        }
        return result
    }

    // MARK: Polar curve

    /// The largest |r| of r(θ) over [low, high].
    static func polarExtent(_ expression: Expression, from low: Double, to high: Double) -> Double {
        var largest = 0.0
        for index in 0...720 {
            let value = expression.evaluate(["theta": low + (high - low) * Double(index) / 720])
            if value.isFinite { largest = max(largest, abs(value)) }
        }
        return largest
    }

    /// r(θ) as the app evaluates it, as it is written for the student, and the default end of θ.
    func polarText() -> (expression: String, display: String, thetaMax: Double)? {
        if let text = textParam("r") { return (text, "r = " + Self.pretty(text), 2 * Double.pi) }
        let a = numberParam("a") ?? 1
        let factor = abs(a - 1) < 1e-9 ? "" : String(format: "%g", a)
        switch textParam("kind") {
        case "cardioid":
            return ("\(Anim.lit(a))*(1+cos(theta))", "r = \(factor)\(factor.isEmpty ? "1+cos(θ)" : "(1+cos(θ))")", 2 * Double.pi)
        case "rose":
            let k = numberParam("k") ?? 3
            return ("\(Anim.lit(a))*cos(\(Anim.lit(k))*theta)", "r = \(factor)cos(\(String(format: "%g", k))θ)",
                    k == k.rounded() && Int(k) % 2 == 0 ? 2 * Double.pi : Double.pi)
        case "spiral":
            return ("\(Anim.lit(a))*theta", "r = \(factor)θ", 4 * Double.pi)
        default:
            return nil
        }
    }

    func compilePolar(title: String, language: String) -> Illustration? {
        if textParam("kind") == "cardioid" {
            let a = numberParam("a") ?? 1
            let low = numberParam("thetaMin") ?? 0, high = numberParam("thetaMax") ?? 2 * Double.pi
            guard high > low, high - low <= 8 * Double.pi else { return nil }
            let extent = 2 * abs(a)
            let k = 2.1 / extent
            let cx = 5.3, cy = 3.1
            var canvas = FigureCanvas(language: language)
            canvas.arrow(cx - 2.4, cy, cx + 2.5, cy, color: "muted")
            canvas.arrow(cx, cy - 2.2, cx, cy + 2.2, color: "muted")
            let ringStep = TemplateBuilder.step(for: extent * 1.2)
            var radius = ringStep
            while radius <= extent * 1.001 {
                canvas.ring(cx, cy, radius: k * radius, color: "muted", dashed: true)
                canvas.label(canvas.number(radius), cx + k * radius + 0.12, cy - 0.45, anchor: "leading", color: "muted")
                radius += ringStep
            }
            let factor = abs(a - 1) < 1e-9 ? "" : String(format: "%g", a)
            let display = "r = \(factor)\(factor.isEmpty ? "1+cos(θ)" : "(1+cos(θ))")"
            let head = "\(Anim.lit(low)) + \(Anim.n(high - low))*\(Anim.ramp(0.6, 5.0))"
            let scale = Anim.lit(k * a)
            canvas.curve(
                x: "\(Anim.n(cx)) + \(scale)*(1+cos(s))*cos(s)", y: "\(Anim.n(cy)) + \(scale)*(1+cos(s))*sin(s)",
                from: Anim.n(low), to: head, color: "accent"
            )
            let tipX = "\(Anim.n(cx)) + \(scale)*(1+cos(\(head)))*cos(\(head))"
            let tipY = "\(Anim.n(cy)) + \(scale)*(1+cos(\(head)))*sin(\(head))"
            canvas.line(cx, cy, tipX, tipY, color: "second", visible: Anim.after(0.6))
            canvas.dot(tipX, tipY, color: "second", visible: Anim.after(0.6))
            canvas.caption(display, row: 1, color: "accent", visible: Anim.after(0.4))
            let parameters = [Self.slider("theta", label: "θ", value: 0, min: low, max: high)]
            canvas.dot("\(Anim.n(cx)) + \(scale)*(1+cos(theta))*cos(theta)", "\(Anim.n(cy)) + \(scale)*(1+cos(theta))*sin(theta)",
                         color: "second")
            canvas.recordSteps([0, 2.4, 5.0])
            return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: 5.8), parameters: parameters))
        }
        guard let spec = polarText(), let expression = try? Expression(spec.expression),
              expression.variables.isSubset(of: ["theta"]) else { return nil }
        let low = numberParam("thetaMin") ?? 0, high = numberParam("thetaMax") ?? spec.thetaMax
        guard high > low, high - low <= 8 * Double.pi else { return nil }
        let extent = Self.polarExtent(expression, from: low, to: high)
        guard extent > 1e-9 else { return nil }
        let k = 2.1 / extent
        let cx = 5.3, cy = 3.1
        var canvas = FigureCanvas(language: language)
        canvas.arrow(cx - 2.4, cy, cx + 2.5, cy, color: "muted")
        canvas.arrow(cx, cy - 2.2, cx, cy + 2.2, color: "muted")
        // Rings at round radii, numbered along the x axis.
        let ringStep = TemplateBuilder.step(for: extent * 1.2)
        var radius = ringStep
        while radius <= extent * 1.001 {
            canvas.ring(cx, cy, radius: k * radius, color: "muted", dashed: true)
            canvas.label(canvas.number(radius), cx + k * radius + 0.12, cy - 0.45, anchor: "leading", color: "muted")
            radius += ringStep
        }
        let head = "\(Anim.lit(low)) + \(Anim.n(high - low))*\(Anim.ramp(0.6, 5.0))"
        let r = expression.text(replacing: "theta", with: "s")
        canvas.curve(x: "\(Anim.n(cx)) + \(Anim.n(k))*(\(r))*cos(s)", y: "\(Anim.n(cy)) + \(Anim.n(k))*(\(r))*sin(s)",
                     from: Anim.n(low), to: head, color: "accent")
        let tipR = expression.text(replacing: "theta", with: head)
        let tipX = "\(Anim.n(cx)) + \(Anim.n(k))*(\(tipR))*cos(\(head))", tipY = "\(Anim.n(cy)) + \(Anim.n(k))*(\(tipR))*sin(\(head))"
        canvas.line(cx, cy, tipX, tipY, color: "second", visible: Anim.after(0.6))
        canvas.dot(tipX, tipY, color: "second", visible: Anim.after(0.6))
        canvas.caption(spec.display, row: 0, color: "accent", visible: Anim.after(0.4))
        let parameters = [Self.slider("theta", label: "θ", value: low, min: low, max: high)]
        let rAtTheta = expression.text(replacing: "theta", with: "theta")
        canvas.dot("\(Anim.n(cx)) + \(Anim.n(k))*(\(rAtTheta))*cos(theta)", "\(Anim.n(cy)) + \(Anim.n(k))*(\(rAtTheta))*sin(theta)", color: "second")
        canvas.recordSteps([0, 2.4, 5.0])
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: 5.8), parameters: parameters))
    }

    // MARK: Parametric curve

    func compileParametric(title: String, language: String) -> Illustration? {
        guard let xText = textParam("x"), let yText = textParam("y"),
              let xExpression = try? Expression(xText), let yExpression = try? Expression(yText),
              xExpression.variables.isSubset(of: ["t"]), yExpression.variables.isSubset(of: ["t"]) else { return nil }
        let low = numberParam("tMin") ?? 0, high = numberParam("tMax") ?? 2 * Double.pi
        guard high > low else { return nil }
        var xs: [Double] = [], ys: [Double] = []
        for index in 0...400 {
            let t = low + (high - low) * Double(index) / 400
            let x = xExpression.evaluate(["t": t]), y = yExpression.evaluate(["t": t])
            guard x.isFinite, y.isFinite else { return nil }
            xs.append(x)
            ys.append(y)
        }
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return nil }
        let frame = PremadeFrame.equalScale(minX: minX, maxX: maxX, minY: minY, maxY: maxY)
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        let head = "\(Anim.lit(low)) + \(Anim.n(high - low))*\(Anim.ramp(0.6, 5.0))"
        canvas.curve(x: frame.xText(xExpression.text(replacing: "t", with: "s")), y: frame.yText(yExpression.text(replacing: "t", with: "s")),
                     from: Anim.n(low), to: head, color: "accent")
        let pointX = frame.xText(xExpression.text(replacing: "t", with: head)), pointY = frame.yText(yExpression.text(replacing: "t", with: head))
        canvas.dot(pointX, pointY, color: "second", visible: Anim.after(0.6))
        canvas.caption("x(t) = \(Self.pretty(xText)),  y(t) = \(Self.pretty(yText))", row: 0, color: "accent", visible: Anim.after(0.4))
        let parameters = [Self.slider("t", label: "t", value: low, min: low, max: high)]
        canvas.dot(frame.xText(xExpression.text(replacing: "t", with: "t")), frame.yText(yExpression.text(replacing: "t", with: "t")), color: "second")
        canvas.recordSteps([0, 2.4, 5.0])
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: 5.8), parameters: parameters))
    }
}
