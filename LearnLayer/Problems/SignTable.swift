//
//  SignTable.swift
//  LearnLayer
//

import Foundation

/// A sign or variation table, exam style: the x row with the critical points
/// (ends included), a row of signs for each factor or derivative, and the
/// function's variation. The solver fills it; the app checks every sign by
/// evaluating the row's own expression before showing it.
struct SignTable: Codable, Equatable {
    /// The variable, "x".
    var variable: String
    /// The columns' values in order, ends included: "−∞", "0", "3".
    var points: [Point]
    /// Sign rows ("f'(x)", or each factor). `cells` alternate point, interval,
    /// point…: 2 × points − 1 of them; "+", "−", "0", "n.d." or "".
    var rows: [Row]
    /// The function's row: "↗" or "↘" in the intervals, its values (exact
    /// text, "4 − e³") at the points.
    var variation: Row?

    struct Point: Codable, Equatable {
        /// As printed: "−∞", "0", "√2".
        var text: String
        /// Its number; nil for an infinite end.
        var value: Double?
    }

    struct Row: Codable, Equatable {
        var name: String
        /// The row's function in ASCII in `variable` ("exp(3-x)*x - x"), to check its signs.
        var expression: String?
        var cells: [String]
    }

    var columnCount: Int { max(0, 2 * points.count - 1) }

    /// The number at column `index` of the points: −∞ or +∞ for an open end.
    private func value(at index: Int) -> Double {
        if let value = points[index].value, value.isFinite { return value }
        return index == 0 ? -.infinity : .infinity
    }

    /// The table with its cells moved one column right, when the solver left
    /// out the cell under an open left end ("−∞") and every sign then checks
    /// out; else the table as it was.
    func realigned() -> SignTable {
        guard !problems().isEmpty, points.first?.value == nil else { return self }
        func shifted(_ row: Row) -> Row? {
            guard row.cells.count == columnCount,
                  row.cells.last?.trimmingCharacters(in: .whitespaces).isEmpty == true else { return nil }
            var row = row
            row.cells = [""] + row.cells.dropLast()
            return row
        }
        var table = self
        let rows = rows.compactMap(shifted)
        guard rows.count == self.rows.count else { return self }
        table.rows = rows
        if let variation {
            guard let moved = shifted(variation) else { return self }
            table.variation = moved
        }
        return table.problems().isEmpty ? table : self
    }

    /// Every sign it can check, checked: an empty list when the table holds.
    /// A row without an expression is checked only for its shape.
    func problems() -> [String] {
        var problems: [String] = []
        guard points.count >= 2 else { return ["fewer than two points"] }
        for index in 1..<points.count where !(value(at: index) > value(at: index - 1)) {
            problems.append("points out of order at \(points[index].text)")
        }
        for row in rows + (variation.map { [$0] } ?? []) where row.cells.count != columnCount {
            problems.append("\(row.name): \(row.cells.count) cells for \(columnCount) columns")
        }
        guard problems.isEmpty else { return problems }
        for row in rows {
            guard let text = row.expression, let expression = try? Expression(text),
                  expression.variables.isSubset(of: [variable]) else { continue }
            func f(_ x: Double) -> Double { expression.evaluate([variable: x]) }
            for (column, cell) in row.cells.enumerated() {
                let sign = Self.sign(of: cell)
                if column.isMultiple(of: 2) {
                    // At a point: 0, undefined, or a sign.
                    let index = column / 2
                    let x = value(at: index)
                    guard x.isFinite, !cell.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
                    let y = f(x)
                    let scale = max(1, abs(f(x - 0.1)), abs(f(x + 0.1)))
                    if sign == 0, !(y.isFinite && abs(y) <= 1e-6 * scale) {
                        problems.append("\(row.name) at \(points[index].text): \(y), not 0")
                    } else if Self.isUndefined(cell), y.isFinite {
                        problems.append("\(row.name) at \(points[index].text): \(y), not undefined")
                    } else if let sign, sign != 0, !(y.isFinite && y * Double(sign) > 0) {
                        problems.append("\(row.name) at \(points[index].text): \(y), not \(cell)")
                    }
                } else {
                    // Inside an interval: the sign at a point well inside it.
                    let a = value(at: column / 2), b = value(at: column / 2 + 1)
                    let x = Self.testPoint(a, b)
                    let y = f(x)
                    guard let sign, sign != 0 else { continue }
                    if !(y.isFinite && y * Double(sign) > 0) {
                        problems.append("\(row.name) on ]\(points[column / 2].text), \(points[column / 2 + 1].text)[: \(y) at \(x), not \(cell)")
                    }
                }
            }
        }
        // The arrows follow the derivative's row (the one named with a prime).
        if let variation, let derivative = rows.first(where: { $0.name.contains("'") || $0.name.contains("′") }) {
            for column in stride(from: 1, to: columnCount, by: 2) {
                let arrow = variation.cells[column]
                let sign = Self.sign(of: derivative.cells[column])
                if arrow.contains("↗"), sign != 1 { problems.append("↗ where \(derivative.name) is \(derivative.cells[column])") }
                if arrow.contains("↘"), sign != -1 { problems.append("↘ where \(derivative.name) is \(derivative.cells[column])") }
            }
        }
        return problems
    }

    /// A point well inside ]a, b[, which may be infinite at either end.
    static func testPoint(_ a: Double, _ b: Double) -> Double {
        switch (a.isFinite, b.isFinite) {
        case (true, true): return (a + b) / 2
        case (false, true): return b - max(1, abs(b))
        case (true, false): return a + max(1, abs(a))
        default: return 0
        }
    }

    /// +1, −1, 0, or nil for a cell that isn't a sign.
    static func sign(of cell: String) -> Int? {
        let cell = cell.trimmingCharacters(in: .whitespaces)
        if cell == "+" { return 1 }
        if cell == "−" || cell == "-" || cell == "–" { return -1 }
        if cell == "0" { return 0 }
        return nil
    }

    static func isUndefined(_ cell: String) -> Bool {
        let cell = cell.lowercased().replacingOccurrences(of: " ", with: "")
        return cell == "n.d." || cell == "nd" || cell == "n.d" || cell == "s.s." || cell == "∄"
    }
}

/// Continuity at a point: the two branches near it, with the lateral limits
/// as open dots and the value as a closed one, drawn from the solution.
struct Continuity: Codable, Equatable {
    /// The point, as a number and as printed ("3").
    var point: Double
    var pointText: String?
    /// The branches in ASCII in x, left of the point and right of it.
    var left: String
    var right: String
    /// f(point), when the function is defined there.
    var value: Double?
    /// Which branch holds the point: "left", "right" or nil.
    var closedSide: String?
}
