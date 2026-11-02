//
//  SignTableView.swift
//  LearnLayer
//

import SwiftUI

/// A sign or variation table as it is drawn on an exam: the x row on top,
/// a rule under it, one row of signs per factor or derivative, and the
/// function's arrows with its values at the points; a rule after the names.
struct SignTableView: View {
    let table: SignTable
    var fontSize: CGFloat = 17

    var body: some View {
        Grid(alignment: .center, horizontalSpacing: 0, verticalSpacing: 0) {
            row(name: table.variable, cells: table.points.enumerated().flatMap { index, point in
                index == 0 ? [point.text] : ["", point.text]
            }, isHeader: true)
            rule
            ForEach(Array(table.rows.enumerated()), id: \.offset) { index, row in
                self.row(name: row.name, cells: row.cells)
                if index < table.rows.count - 1 || table.variation != nil { rule.opacity(0.35) }
            }
            if let variation = table.variation {
                self.row(name: variation.name, cells: variation.cells, isVariation: true)
            }
        }
        .foregroundStyle(.white)
        .fixedSize()
    }

    private var rule: some View {
        Rectangle().fill(.white.opacity(0.55)).frame(height: 1).gridCellUnsizedAxes(.horizontal)
    }

    private func row(name: String, cells: [String], isHeader: Bool = false, isVariation: Bool = false) -> some View {
        GridRow {
            // The names' column is as wide as its widest name; the rule after it runs straight.
            Text(verbatim: Self.readable(name))
                .font(.custom("STIXTwoText-Italic", size: fontSize))
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: isVariation ? fontSize * 3.2 : fontSize * 2, alignment: .trailing)
                .overlay(alignment: .trailing) { Rectangle().fill(.white.opacity(0.55)).frame(width: 1) }
                .gridColumnAlignment(.trailing)
            ForEach(Array(cells.enumerated()), id: \.offset) { column, cell in
                cellView(cell, isInterval: !column.isMultiple(of: 2), isVariation: isVariation)
                    .frame(minWidth: column.isMultiple(of: 2) ? fontSize * 2.4 : fontSize * 2.8)
            }
        }
    }

    @ViewBuilder
    private func cellView(_ cell: String, isInterval: Bool, isVariation: Bool) -> some View {
        let text = Self.readable(cell)
        if isVariation, isInterval {
            // The arrow fills its interval, rising or falling.
            Text(verbatim: text)
                .font(.system(size: fontSize * 1.5, weight: .light))
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 8)
        } else if isVariation {
            // A value at a point: up for a maximum, down for a minimum, read from the arrows.
            Text(verbatim: text)
                .font(.custom("STIXTwoText-Italic", size: fontSize * 0.9))
                .padding(.horizontal, 6)
        } else {
            Text(verbatim: text)
                .font(.custom("STIXTwoText-Italic", size: fontSize))
                .foregroundStyle(text == "0" || SignTable.isUndefined(text) ? .white : (text == "+" ? Color.accentColor : .white))
                .padding(.horizontal, 6)
        }
    }

    /// Cells and names may come as LaTeX ("4-e^{3}"): written out in Unicode.
    static func readable(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed == "-" { return "−" }
        guard trimmed.contains("\\") || trimmed.contains("^") || trimmed.contains("_") else {
            // A command that lost its backslash ("-pi/6") is still the symbol.
            return trimmed.replacingOccurrences(of: "-", with: "−")
                .replacingOccurrences(of: #"(?<![A-Za-z])pi(?![A-Za-z])"#, with: "π", options: .regularExpression)
                .replacingOccurrences(of: #"(?<![A-Za-z])infty(?![A-Za-z])"#, with: "∞", options: .regularExpression)
        }
        return LatexText.unicode(trimmed)
    }
}
