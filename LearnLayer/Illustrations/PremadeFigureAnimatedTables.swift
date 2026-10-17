//
//  PremadeFigureAnimatedTables.swift
//  LearnLayer
//

import Foundation

// MARK: - Sign table

/// A factor of an expression: sign changes at `root`, to `rightSign` on its right.
struct SignFactor: Equatable {
    var name: String
    var root: Double
    var rightSign: Int
    var denominator: Bool
}

/// The signs of each factor on each interval, and of their product.
/// Cells run interval, root, interval, root … interval.
struct ComputedSignTable: Equatable {
    var roots: [Double]
    var rows: [[String]]
    var result: [String]
}

extension PremadeFigure {
    static let plus = "+", minus = "−", zero = "0", undefinedCell = "||"

    func signFactors() -> [SignFactor]? {
        guard let objects = objectsParam("factors"), (1...4).contains(objects.count) else { return nil }
        var factors: [SignFactor] = []
        for object in objects {
            guard let root = object["root"]?.number, root.isFinite else { return nil }
            let sign = Int(object["sign"]?.number ?? 1)
            guard sign == 1 || sign == -1 else { return nil }
            let name = object["name"]?.string ?? "x − \(root)"
            guard name.count <= 16 else { return nil }
            factors.append(SignFactor(name: name, root: root, rightSign: sign, denominator: object["denominator"]?.bool ?? false))
        }
        return factors
    }

    static func signTable(_ factors: [SignFactor]) -> ComputedSignTable {
        var roots: [Double] = []
        for factor in factors.map(\.root).sorted() where roots.last.map({ abs($0 - factor) > 1e-9 }) ?? true { roots.append(factor) }
        func rootIndex(_ value: Double) -> Int { roots.firstIndex { abs($0 - value) <= 1e-9 } ?? 0 }
        var rows: [[String]] = []
        for factor in factors {
            let position = rootIndex(factor.root)
            var cells: [String] = []
            for interval in 0...roots.count {
                let right = interval > position
                cells.append((right ? factor.rightSign : -factor.rightSign) > 0 ? plus : minus)
                if interval < roots.count {
                    cells.append(interval == position ? (factor.denominator ? undefinedCell : zero) : "")
                }
            }
            rows.append(cells)
        }
        var result: [String] = []
        for column in 0..<(2 * roots.count + 1) {
            if column % 2 == 1 {
                let value = roots[column / 2]
                let here = factors.filter { abs($0.root - value) <= 1e-9 }
                result.append(here.contains { $0.denominator } ? undefinedCell : zero)
            } else {
                var negatives = 0
                for row in rows where row[column] == minus { negatives += 1 }
                result.append(negatives % 2 == 0 ? plus : minus)
            }
        }
        return ComputedSignTable(roots: roots, rows: rows, result: result)
    }

    func compileSignTable(title: String, language: String) -> Illustration? {
        guard let factors = signFactors() else { return nil }
        let table = Self.signTable(factors)
        guard table.roots.count <= 6 else { return nil }
        var canvas = FigureCanvas(language: language)
        let left = 2.7, right = 9.5
        let width = (right - left) / Double(table.roots.count + 1)
        func boundary(_ index: Int) -> Double { left + width * Double(index + 1) }
        func cell(_ column: Int) -> Double { column % 2 == 1 ? boundary(column / 2) : left + width * (Double(column / 2) + 0.5) }
        let rowCount = factors.count + 1
        var rowY: [Double] = []
        for index in 0..<rowCount {
            let gap: Double = index == factors.count ? 0.15 : 0
            rowY.append(4.0 - 0.65 * Double(index) - gap)
        }
        // Frame of the table.
        canvas.line(0.4, 4.55, right, 4.55, color: "muted")
        canvas.line(left, 5.3, left, rowY[rowCount - 1] - 0.4, color: "muted")
        // The dashed rules between columns stop short of the numbers they run past.
        for index in 0..<table.roots.count {
            var top = 4.55
            for y in rowY {
                canvas.line(boundary(index), top, boundary(index), y + 0.26, color: "muted", dashed: true)
                top = y - 0.26
            }
            canvas.line(boundary(index), top, boundary(index), rowY[rowCount - 1] - 0.4, color: "muted", dashed: true)
        }
        canvas.label("x", 0.5, 4.95, anchor: "leading", color: "white")
        canvas.label("−∞", left + 0.1, 4.95, anchor: "leading", color: "white")
        canvas.label("+∞", right, 4.95, anchor: "trailing", color: "white")
        for (index, root) in table.roots.enumerated() {
            canvas.label(canvas.number(root), boundary(index), 4.95, anchor: "center", color: "white")
        }
        let start = 0.8, gap = 0.9
        for (index, factor) in factors.enumerated() {
            let shown = Anim.after(start + gap * Double(index))
            canvas.label(factor.name, 0.5, rowY[index], anchor: "leading", color: "white", visible: shown)
            for (column, text) in table.rows[index].enumerated() {
                canvas.label(text, cell(column), rowY[index], anchor: "center", color: "white", visible: shown)
            }
        }
        let resultTime = start + gap * Double(factors.count)
        let shown = Anim.after(resultTime)
        canvas.line(0.4, rowY[factors.count] + 0.4, right, rowY[factors.count] + 0.4, color: "muted")
        canvas.label("f(x)", 0.5, rowY[factors.count], anchor: "leading", color: "accent", visible: shown)
        for (column, text) in table.result.enumerated() {
            canvas.label(text, cell(column), rowY[factors.count], anchor: "center", color: "accent", visible: shown)
        }
        var boundaries: [Double] = [0]
        for index in 0..<factors.count { boundaries.append(start + gap * Double(index + 1)) }
        boundaries.append(resultTime + 0.4)
        canvas.recordSteps(boundaries)
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: resultTime + 1)))
    }

    // MARK: Variation table

    /// The sign of f′ on each interval between `xMin`, the points and `xMax` (+1, −1 or 0 when flat).
    static func variationSigns(_ function: PlottedFunction, bounds: [Double]) -> [Int]? {
        guard bounds.count >= 2 else { return nil }
        var signs: [Int] = []
        for index in 0..<(bounds.count - 1) {
            let middle = (bounds[index] + bounds[index + 1]) / 2
            guard let slope = derivative(of: function, at: middle) else { return nil }
            signs.append(slope > 1e-6 ? 1 : slope < -1e-6 ? -1 : 0)
        }
        return signs
    }

    func compileVariationTable(title: String, language: String) -> Illustration? {
        guard let function = PlottedFunction(textParam("f")), let low = numberParam("xMin"), let high = numberParam("xMax"),
              let points = numbersParam("points"), points.count <= 3, low < high else { return nil }
        let inside = points.sorted()
        guard inside.allSatisfy({ $0 > low && $0 < high }), zip(inside, inside.dropFirst()).allSatisfy({ $1 - $0 > 1e-9 }) else { return nil }
        // The points must be critical: f′ is zero at each.
        for point in inside {
            guard let slope = Self.derivative(of: function, at: point), abs(slope) < 1e-3 else { return nil }
        }
        let bounds = [low] + inside + [high]
        let values = bounds.map { function.value($0) }
        guard values.allSatisfy(\.isFinite), let signs = Self.variationSigns(function, bounds: bounds) else { return nil }
        var canvas = FigureCanvas(language: language)
        let left = 3.3, right = 9.0
        let width = (right - left) / Double(bounds.count - 1)
        func column(_ index: Int) -> Double { left + width * Double(index) }
        let valueLow = 0.95, valueHigh = 2.45
        let smallest = values.min() ?? 0, largest = values.max() ?? 1
        func level(_ value: Double) -> Double {
            largest - smallest < 1e-9 ? (valueLow + valueHigh) / 2 : valueLow + (value - smallest) / (largest - smallest) * (valueHigh - valueLow)
        }
        canvas.line(0.4, 4.55, 9.7, 4.55, color: "muted")
        canvas.line(0.4, 3.35, 9.7, 3.35, color: "muted")
        canvas.line(2.1, 5.3, 2.1, 0.7, color: "muted")
        for index in 1..<(bounds.count - 1) {
            canvas.line(column(index), 4.55, column(index), 4.21, color: "muted", dashed: true)
            canvas.line(column(index), 3.69, column(index), 3.35, color: "muted", dashed: true)
        }
        canvas.label("x", 0.5, 4.95, anchor: "leading", color: "white")
        canvas.label("f′(x)", 0.5, 3.95, anchor: "leading", color: "white")
        canvas.label("f(x)", 0.5, 1.7, anchor: "leading", color: "accent")
        for (index, bound) in bounds.enumerated() {
            canvas.label(canvas.number(bound), column(index), 4.95, anchor: "center", color: "white")
        }
        // f′: its sign between the points and a zero at each point.
        for (index, sign) in signs.enumerated() {
            let shown = Anim.after(0.8)
            canvas.label(sign > 0 ? Self.plus : sign < 0 ? Self.minus : Self.zero, (column(index) + column(index + 1)) / 2, 3.95,
                         anchor: "center", color: "white", visible: shown)
        }
        for index in 1..<(bounds.count - 1) {
            canvas.label(Self.zero, column(index), 3.95, anchor: "center", color: "white", visible: Anim.after(0.8))
        }
        // f: values at the columns, arrows between.
        let step = 0.9
        for (index, value) in values.enumerated() {
            let time = 1.8 + step * Double(max(0, index - 1))
            canvas.label(canvas.number(value), column(index), level(value), anchor: "center", color: "accent",
                         visible: Anim.after(index == 0 ? 1.8 : time))
        }
        for (index, sign) in signs.enumerated() {
            let startX = column(index) + 0.5, endX = column(index + 1) - 0.5
            let startY = level(values[index]), endY = level(values[index + 1])
            let span = column(index + 1) - column(index)
            let shiftStart = (startX - column(index)) / span, shiftEnd = (column(index + 1) - endX) / span
            let fromY = startY + (endY - startY) * shiftStart, toY = endY - (endY - startY) * shiftEnd
            if sign != 0 {
                canvas.arrow(startX, fromY, endX, toY, color: "accent", visible: Anim.after(1.8 + step * Double(index) + 0.3))
            } else {
                canvas.line(startX, fromY, endX, toY, color: "accent", visible: Anim.after(1.8 + step * Double(index) + 0.3))
            }
        }
        // Extrema, in words, once everything is drawn.
        let end = 1.8 + step * Double(bounds.count)
        var notes: [String] = []
        for index in 1..<(bounds.count - 1) {
            if signs[index - 1] > 0, signs[index] < 0 {
                notes.append(canvas.say("máx.", "max") + " f(\(canvas.number(bounds[index]))) = \(canvas.number(values[index]))")
            } else if signs[index - 1] < 0, signs[index] > 0 {
                notes.append(canvas.say("mín.", "min") + " f(\(canvas.number(bounds[index]))) = \(canvas.number(values[index]))")
            }
        }
        if !notes.isEmpty { canvas.caption(notes.joined(separator: " · "), row: 0, color: "accent", visible: Anim.after(end)) }
        var boundaries: [Double] = [0, 0.8]
        for index in 0..<values.count { boundaries.append(1.8 + step * Double(max(0, index))) }
        boundaries.append(end)
        canvas.recordSteps(boundaries)
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6)))
    }
}
