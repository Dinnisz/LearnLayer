//
//  PremadeFigureAnimatedCurves.swift
//  LearnLayer
//

import Foundation

// MARK: - Piecewise function

struct PiecewisePiece {
    var function: PlottedFunction
    var from: Double
    var to: Double
    var fromClosed: Bool
    var toClosed: Bool
    var text: String?
}

// MARK: - Rational function

struct RationalAsymptotes: Equatable {
    var vertical: [Double]
    var holes: [Double]
    var horizontal: Double?
    var slantSlope: Double?
    var slantIntercept: Double?
}

extension PremadeFigure {
    func piecewisePieces() -> [PiecewisePiece]? {
        guard let objects = objectsParam("pieces"), (1...5).contains(objects.count) else { return nil }
        var pieces: [PiecewisePiece] = []
        for (index, object) in objects.enumerated() {
            guard let function = PlottedFunction(object["f"]?.string), let from = object["from"]?.number,
                  let to = object["to"]?.number, from.isFinite, to.isFinite, from < to else { return nil }
            pieces.append(PiecewisePiece(
                function: function, from: from, to: to, fromClosed: object["fromClosed"]?.bool ?? true,
                toClosed: object["toClosed"]?.bool ?? (index == objects.count - 1), text: object["text"]?.string
            ))
        }
        pieces.sort { $0.from < $1.from }
        for index in 1..<max(pieces.count, 1) where pieces[index].from < pieces[index - 1].to - 1e-9 { return nil }
        return pieces
    }

    /// The value of the branch that holds x, nil outside every branch or where it is undefined.
    static func piecewiseValue(_ pieces: [PiecewisePiece], at x: Double) -> Double? {
        for piece in pieces {
            let afterStart = x > piece.from || (x == piece.from && piece.fromClosed)
            let beforeEnd = x < piece.to || (x == piece.to && piece.toClosed)
            if afterStart, beforeEnd {
                let value = piece.function.value(x)
                return value.isFinite ? value : nil
            }
        }
        return nil
    }

    func compilePiecewise(title: String, language: String) -> Illustration? {
        guard let pieces = piecewisePieces(), let first = pieces.first, let last = pieces.last else { return nil }
        var values: [Double] = []
        for piece in pieces {
            for index in 0...40 { values.append(piece.function.value(piece.from + (piece.to - piece.from) * Double(index) / 40)) }
        }
        guard values.contains(where: \.isFinite) else { return nil }
        let pad = (last.to - first.from) * 0.08
        let ends = pieces.flatMap { [$0.function.value($0.from), $0.function.value($0.to)] }
        let frame = PremadeFrame.fitting(values: values, xLow: first.from - pad, xHigh: last.to + pad, include: ends.filter(\.isFinite))
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        var end = 0.6
        for piece in pieces {
            let start = end, finish = end + 1.0
            canvas.plot(piece.function, in: frame, from: piece.from, to: piece.to, color: "white", start: start, end: finish)
            for (x, closed) in [(piece.from, piece.fromClosed), (piece.to, piece.toClosed)] {
                let y = piece.function.value(x)
                guard y.isFinite, frame.contains(y: y) else { continue }
                let shown = Anim.after(x == piece.from ? start : finish)
                if closed {
                    canvas.dot(frame.x(x), frame.y(y), color: "accent", visible: shown)
                } else {
                    canvas.ring(frame.x(x), frame.y(y), radius: 0.06, color: "accent", visible: shown)
                }
            }
            if let text = piece.text {
                let middle = frame.x((piece.from + piece.to) / 2)
                for shift in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5] {
                    if canvas.label(text, middle + shift, 5.5, anchor: "center", color: "white", visible: Anim.after(finish)) { break }
                }
            }
            end = finish + 0.1
        }
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6))
    }

    // MARK: Asymptotes

    static func snapped(_ value: Double) -> Double {
        let rounded = (value * 1e4).rounded() / 1e4
        return abs(rounded - value) < 1e-3 ? rounded : value
    }

    /// Vertical asymptotes (zeros of the denominator the numerator does not cancel), holes, and the behaviour at ±∞.
    static func rationalAsymptotes(numerator: PlottedFunction, denominator: PlottedFunction, xLow: Double, xHigh: Double) -> RationalAsymptotes? {
        guard let ratio = PlottedFunction("(\(numerator.text(replacing: "x")))/(\(denominator.text(replacing: "x")))") else { return nil }
        let samples = 4000
        let xs = (0...samples).map { xLow + (xHigh - xLow) * Double($0) / Double(samples) }
        let values = xs.map { denominator.value($0) }
        var roots: [Double] = []
        func add(_ root: Double) {
            if !roots.contains(where: { abs($0 - root) < 1e-4 }) { roots.append(root) }
        }
        for index in 0...samples {
            if values[index] == 0 { add(xs[index]) }
            guard index > 0, values[index - 1].isFinite, values[index].isFinite, values[index - 1] * values[index] < 0 else { continue }
            var low = xs[index - 1], high = xs[index], lowValue = values[index - 1]
            for _ in 0..<60 {
                let middle = (low + high) / 2
                let value = denominator.value(middle)
                if value * lowValue <= 0 { high = middle } else { low = middle; lowValue = value }
            }
            add((low + high) / 2)
        }
        // A double root touches zero without changing sign: look for dips of |D|.
        for index in 1..<samples where abs(values[index]) <= abs(values[index - 1]) && abs(values[index]) <= abs(values[index + 1]) {
            var low = xs[index - 1], high = xs[index + 1]
            for _ in 0..<80 {
                let a = low + (high - low) / 3, b = high - (high - low) / 3
                if abs(denominator.value(a)) < abs(denominator.value(b)) { high = b } else { low = a }
            }
            let candidate = (low + high) / 2
            if abs(denominator.value(candidate)) < 1e-7 { add(candidate) }
        }
        roots.sort()
        var vertical: [Double] = [], holes: [Double] = []
        for root in roots {
            if abs(numerator.value(root)) < 1e-6 { holes.append(snapped(root)) } else { vertical.append(snapped(root)) }
        }
        var result = RationalAsymptotes(vertical: vertical, holes: holes)
        let far = 1e6
        let near = ratio.value(far), double = ratio.value(2 * far)
        if near.isFinite, double.isFinite {
            if abs(double - near) < 1e-4 * max(1, abs(near)) {
                result.horizontal = snapped(double)
            } else {
                let slope = (double - near) / far
                if abs(slope) > 1e-6, abs(slope) < 1e6 {
                    result.slantSlope = snapped(slope)
                    result.slantIntercept = snapped(near - slope * far)
                }
            }
        }
        return result
    }

    static func lineText(slope: Double, intercept: Double, _ number: (Double) -> String) -> String {
        var text = "y = "
        if abs(slope - 1) < 1e-9 { text += "x" } else if abs(slope + 1) < 1e-9 { text += "−x" } else { text += number(slope) + "x" }
        if abs(intercept) > 1e-9 { text += (intercept < 0 ? " − " : " + ") + number(abs(intercept)) }
        return text
    }

    func compileRationalAsymptotes(title: String, language: String) -> Illustration? {
        guard let numerator = PlottedFunction(textParam("numerator")), let denominator = PlottedFunction(textParam("denominator")) else { return nil }
        let xLow = numberParam("xMin") ?? -6, xHigh = numberParam("xMax") ?? 6
        guard xLow < xHigh,
              let found = Self.rationalAsymptotes(numerator: numerator, denominator: denominator, xLow: xLow, xHigh: xHigh),
              let ratio = PlottedFunction("(\(numerator.text(replacing: "x")))/(\(denominator.text(replacing: "x")))") else { return nil }
        let frame = PremadeFrame.fitting([ratio], xLow: xLow, xHigh: xHigh, include: found.horizontal.map { [$0] } ?? [])
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        canvas.plot(ratio, in: frame, from: xLow, to: xHigh, color: "white", start: 0.5, end: 2.8)
        var time = 3.0
        for root in found.vertical where frame.contains(x: root) {
            let top = "\(Anim.n(frame.bottom)) + \(Anim.n(frame.top - frame.bottom))*\(Anim.ramp(time, time + 0.6))"
            canvas.line(frame.x(root), frame.bottom, frame.x(root), top, color: "accent", dashed: true)
            canvas.labelBeside("x = \(canvas.number(root))", frame.x(root), frame.top - 0.5, color: "accent", visible: Anim.after(time + 0.6))
            time += 0.8
        }
        if let level = found.horizontal, frame.contains(y: level) {
            let reach = "\(Anim.n(frame.left)) + \(Anim.n(frame.right - frame.left))*\(Anim.ramp(time, time + 0.6))"
            canvas.line(frame.left, frame.y(level), reach, frame.y(level), color: "second", dashed: true)
            canvas.labelBeside("y = \(canvas.number(level))", frame.right - 0.9, frame.y(level), color: "second", visible: Anim.after(time + 0.6))
            time += 0.8
        }
        if let slope = found.slantSlope, let intercept = found.slantIntercept {
            // The slant line, cut where it leaves the frame.
            var low = frame.xLow, high = frame.xHigh
            let atBottom = (frame.yLow - intercept) / slope, atTop = (frame.yHigh - intercept) / slope
            low = max(low, min(atBottom, atTop))
            high = min(high, max(atBottom, atTop))
            if high > low {
                let startX = frame.x(low), startY = frame.y(slope * low + intercept)
                let endX = frame.x(high), endY = frame.y(slope * high + intercept)
                let grow = Anim.ramp(time, time + 0.6)
                canvas.line(startX, startY, "\(Anim.n(startX)) + \(Anim.n(endX - startX))*\(grow)",
                            "\(Anim.n(startY)) + \(Anim.n(endY - startY))*\(grow)", color: "second", dashed: true)
                canvas.labelBeside(Self.lineText(slope: slope, intercept: intercept) { canvas.number($0) },
                                   (startX + endX) / 2, (startY + endY) / 2 + 0.3, color: "second", visible: Anim.after(time + 0.6))
                time += 0.8
            }
        }
        for hole in found.holes where frame.contains(x: hole) {
            let level = ratio.value(hole + 1e-6)
            if level.isFinite, frame.contains(y: level) {
                canvas.ring(frame.x(hole), frame.y(level), radius: 0.06, color: "white", visible: Anim.after(2.8))
            }
        }
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: time + 0.6))
    }
}
