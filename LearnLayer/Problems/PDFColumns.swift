//
//  PDFColumns.swift
//  LearnLayer
//

import CoreGraphics
import Foundation

/// Finds out whether a page sets its text in two columns, from where its lines sit. Papers made
/// for printing often do, and their text layer may store both columns line by line, so the
/// questions have to be read column by column, left one first.
enum PDFColumns {
    struct Layout: Equatable {
        /// The x (in page points) between the columns.
        var gutter: Double
        var left: ClosedRange<Double>
        var right: ClosedRange<Double>
        /// The lowest text of each column, where a column's last question ends.
        var leftBottom: Double
        var rightBottom: Double

        func column(of x: Double) -> Int { x < gutter ? 0 : 1 }
        func range(of column: Int) -> ClosedRange<Double> { column == 0 ? left : right }
        func bottom(of column: Int) -> Double { column == 0 ? leftBottom : rightBottom }
    }

    /// Nil unless there is clear space between two columns, each holding a good share of the lines.
    /// A few lines across the gap (a title) do not hide it.
    static func layout(lines: [CGRect], pageWidth: Double) -> Layout? {
        let usable = lines.filter { $0.width > 4 && $0.height > 1 && !$0.isNull && !$0.isInfinite }
        guard usable.count >= 8, let minX = usable.map({ Double($0.minX) }).min(), let maxX = usable.map({ Double($0.maxX) }).max()
        else { return nil }
        let span = maxX - minX
        guard span > pageWidth * 0.5 else { return nil }
        let allowed = max(1, usable.count / 20)
        let low = minX + span * 0.3, high = maxX - span * 0.3
        var best: (start: Double, end: Double)?
        var runStart: Double?
        var x = low
        while x <= high {
            let across = usable.filter { Double($0.minX) < x && Double($0.maxX) > x }.count
            if across <= allowed {
                let start = runStart ?? x
                runStart = start
                if best == nil || x - start > best!.end - best!.start { best = (start, x) }
            } else {
                runStart = nil
            }
            x += 1
        }
        guard let best, best.end - best.start >= 8 else { return nil }
        let gutter = (best.start + best.end) / 2
        let leftLines = usable.filter { Double($0.midX) < gutter }
        let rightLines = usable.filter { Double($0.midX) >= gutter }
        let share = usable.count / 4
        guard leftLines.count >= share, rightLines.count >= share, !leftLines.isEmpty, !rightLines.isEmpty else { return nil }
        func extent(_ group: [CGRect], fallback: ClosedRange<Double>) -> ClosedRange<Double> {
            guard let lo = group.map({ Double($0.minX) }).min(), let hi = group.map({ Double($0.maxX) }).max(), lo < hi else { return fallback }
            return lo...hi
        }
        let leftRange = extent(leftLines, fallback: minX...gutter)
        let rightRange = extent(rightLines, fallback: gutter...maxX)
        return Layout(
            gutter: gutter,
            left: min(leftRange.lowerBound, gutter)...min(max(leftRange.upperBound, leftRange.lowerBound), gutter),
            right: max(rightRange.lowerBound, gutter)...max(rightRange.upperBound, gutter),
            leftBottom: leftLines.map { Double($0.minY) }.min() ?? 0,
            rightBottom: rightLines.map { Double($0.minY) }.min() ?? 0
        )
    }

    /// Items in reading order for two columns: the whole left column from top to bottom,
    /// then the right one. `anchor` is the item's place on the page (y up); an item with none
    /// keeps its relative place after the items that have one.
    static func readingOrder<Item>(_ items: [Item], in layout: Layout, anchor: (Item) -> CGPoint?) -> [Item] {
        let placed = items.enumerated().map { (offset: $0.offset, item: $0.element, point: anchor($0.element)) }
        return placed.sorted { lhs, rhs in
            switch (lhs.point, rhs.point) {
            case let (a?, b?):
                let columns = (layout.column(of: Double(a.x)), layout.column(of: Double(b.x)))
                if columns.0 != columns.1 { return columns.0 < columns.1 }
                if abs(a.y - b.y) > 0.5 { return a.y > b.y }
                return lhs.offset < rhs.offset
            case (nil, nil): return lhs.offset < rhs.offset
            case (nil, _?): return false
            case (_?, nil): return true
            }
        }.map(\.item)
    }
}
