//
//  TimingDiagram.swift
//  LearnLayer
//

import AppKit
import PDFKit

/// A timing diagram printed in the PDF: its rows (CLK, X, Q1, Q0, Z), where
/// the given waveforms change, and where the empty rows' high and low
/// levels sit, so the answer can be drawn exactly on top of it.
struct TimingDiagram: Codable {
    struct Row: Codable {
        var name: String
        /// PDF y of the high and low levels.
        var highY: CGFloat
        var lowY: CGFloat
        /// Levels per interval for a waveform printed in the PDF; nil for a row to fill in.
        var given: [Int]?
    }

    /// What happens at a boundary between intervals.
    struct Boundary: Codable {
        var x: CGFloat
        /// "CLK rises", "CLK falls", "X rises"… for the model.
        var events: [String]
    }

    var rows: [Row]
    var boundaries: [Boundary]
    var xStart: CGFloat
    var xEnd: CGFloat

    var intervalCount: Int { boundaries.count + 1 }
    var rowsToFill: [Row] { rows.filter { $0.given == nil } }

    /// How the diagram is described to the model.
    var description: String {
        var lines = ["A timing diagram is printed with \(intervalCount) time intervals (numbered 0 to \(intervalCount - 1))."]
        for (index, boundary) in boundaries.enumerated() {
            lines.append("Between interval \(index) and \(index + 1): \(boundary.events.joined(separator: ", ")).")
        }
        for row in rows where row.given != nil {
            lines.append("\(row.name) levels per interval: \(row.given!.map(String.init).joined(separator: " ")).")
        }
        lines.append("Rows to fill in: \(rowsToFill.map(\.name).joined(separator: ", ")).")
        return lines.joined(separator: "\n")
    }
}

enum TimingDetector {
    /// Set by tests to see why a diagram wasn't found.
    nonisolated(unsafe) static var debugLog: (String) -> Void = { _ in }

    private static let clockNames: Set<String> = ["CLK", "CK", "CLOCK", "Clk", "clk"]

    /// The timing diagram whose labels sit within (or just below) `area` on `page`.
    static func diagram(on page: PDFPage, near area: CGRect) -> TimingDiagram? {
        let labels = shortLabels(on: page)
        // "CLK" may also label a pin in a circuit; try each one near the question.
        for clock in labels where clockNames.contains(clock.text) && area.insetBy(dx: -20, dy: -260).intersects(clock.bounds) {
            if let diagram = diagram(under: clock, labels: labels, on: page) { return diagram }
        }
        return nil
    }

    private static func diagram(under clock: Label, labels: [Label], on page: PDFPage) -> TimingDiagram? {
        // The labels stacked under the clock's label, in one column.
        var column = labels.filter { abs($0.bounds.midX - clock.bounds.midX) < 14 && $0.bounds.maxY <= clock.bounds.maxY + 1 }
        column.sort { $0.bounds.midY > $1.bounds.midY }
        var stack = [clock]
        for label in column where label.text != clock.text || label.bounds != clock.bounds {
            guard let last = stack.last, last.bounds.midY - label.bounds.midY < 60 else { break }
            if label.bounds.midY < last.bounds.midY - 4 { stack.append(label) }
        }
        guard stack.count >= 3 else {
            debugLog("stack too small: \(stack.map(\.text)) column: \(column.map(\.text))")
            return nil
        }
        return measure(stack, on: page)
    }

    private struct Label {
        let text: String
        let bounds: CGRect
    }

    private static func shortLabels(on page: PDFPage) -> [Label] {
        guard let raw = page.string else { return [] }
        let text = raw as NSString
        var labels: [Label] = []
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byLines) { line, range, _, _ in
            guard let line = line?.trimmingCharacters(in: .whitespaces), (1...5).contains(line.count),
                  line.allSatisfy({ $0.isLetter || $0.isNumber }), line.first?.isLetter == true,
                  let selection = page.selection(for: range)
            else { return }
            labels.append(Label(text: line, bounds: selection.bounds(for: page)))
        }
        return labels
    }

    // MARK: Reading the picture

    private static func measure(_ stack: [Label], on page: PDFPage) -> TimingDiagram? {
        let media = page.bounds(for: .mediaBox)
        let left = (stack.map(\.bounds.maxX).max() ?? 0) + 3
        let region = CGRect(
            x: left, y: (stack.last?.bounds.minY ?? 0) - 26,
            width: media.maxX - 15 - left, height: (stack.first?.bounds.maxY ?? 0) - (stack.last?.bounds.minY ?? 0) + 52
        ).intersection(media)
        let scale: CGFloat = 3
        guard let bitmap = Bitmap(page: page, region: region, scale: scale) else { return nil }

        func pdfX(_ column: Int) -> CGFloat { region.minX + CGFloat(column) / scale }
        func pdfY(_ row: Int) -> CGFloat { region.maxY - CGFloat(row) / scale }
        func pixelRow(_ y: CGFloat) -> Int { Int((region.maxY - y) * scale) }

        // Each label's band of pixel rows, halfway to its neighbours.
        let centres = stack.map { pixelRow($0.bounds.midY) }
        func band(_ index: Int) -> ClosedRange<Int> {
            let top = index == 0 ? max(0, centres[0] - 60) : (centres[index - 1] + centres[index]) / 2
            let bottom = index == centres.count - 1 ? min(bitmap.height - 1, centres[index] + 40) : (centres[index] + centres[index + 1]) / 2
            return top...max(top, bottom)
        }

        // The clock row: its high and low lines, edges, and horizontal extent.
        guard let clockWave = bitmap.waveform(in: band(0)) else {
            debugLog("no clock waveform in band \(band(0)) of \(bitmap.height)")
            return nil
        }
        let amplitude = clockWave.low - clockWave.high

        var transitions: [(x: Int, events: [String])] = clockWave.edges.map { ($0.column, ["\(stack[0].text) \($0.rising ? "rises" : "falls")"]) }
        var rows: [TimingDiagram.Row] = []
        var givenWaves: [(index: Int, wave: Bitmap.Waveform)] = [(0, clockWave)]

        for index in 1..<stack.count {
            if let wave = bitmap.waveform(in: band(index)), wave.low - wave.high > amplitude / 2 {
                givenWaves.append((index, wave))
                for edge in wave.edges {
                    let event = "\(stack[index].text) \(edge.rising ? "rises" : "falls")"
                    if let near = transitions.firstIndex(where: { abs($0.x - edge.column) <= 2 }) {
                        transitions[near].events.append(event)
                    } else {
                        transitions.append((edge.column, [event]))
                    }
                }
            }
        }
        transitions.sort { $0.x < $1.x }

        // Levels of each given waveform in each interval.
        let cuts = transitions.map(\.x)
        func midColumns() -> [Int] {
            let edges = [clockWave.start] + cuts + [clockWave.end]
            return zip(edges, edges.dropFirst()).map { ($0 + $1) / 2 }
        }
        let middles = midColumns()

        for (index, label) in stack.enumerated() {
            if let given = givenWaves.first(where: { $0.index == index })?.wave {
                rows.append(TimingDiagram.Row(
                    name: label.text, highY: pdfY(given.high), lowY: pdfY(given.low),
                    given: middles.map { bitmap.isDark(column: $0, row: given.high, radius: 2) ? 1 : 0 }
                ))
            } else {
                // An empty row: the faint guide lines mark its levels; else use the clock's height.
                let lines = bitmap.guideLines(in: band(index))
                let low = lines.min { abs($0 - (centres[index] + 4)) < abs($1 - (centres[index] + 4)) } ?? centres[index] + amplitude / 2
                let high = lines.filter { $0 < low - amplitude / 2 }.min { abs($0 - (low - amplitude)) < abs($1 - (low - amplitude)) } ?? low - amplitude
                rows.append(TimingDiagram.Row(name: label.text, highY: pdfY(high), lowY: pdfY(low), given: nil))
            }
        }
        guard rows.contains(where: { $0.given == nil }) else {
            debugLog("no empty rows: \(rows.map { "\($0.name)=\($0.given.map { "\($0)" } ?? "fill")" })")
            return nil
        }
        return TimingDiagram(
            rows: rows,
            boundaries: transitions.map { TimingDiagram.Boundary(x: pdfX($0.x), events: $0.events) },
            xStart: pdfX(clockWave.start),
            xEnd: pdfX(clockWave.end)
        )
    }
}

/// A grayscale rendering of part of a page, for finding lines and edges.
private struct Bitmap {
    let width: Int
    let height: Int
    private let pixels: [UInt8]

    init?(page: PDFPage, region: CGRect, scale: CGFloat) {
        width = Int(region.width * scale)
        height = Int(region.height * scale)
        guard width > 0, height > 0,
              let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
              )
        else { return nil }
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -region.minX, y: -region.minY)
        page.draw(with: .mediaBox, to: context)
        guard let data = context.data else { return nil }
        // A bitmap context's first row in memory is the top of the picture.
        let buffer = data.bindMemory(to: UInt8.self, capacity: width * height)
        pixels = Array(UnsafeBufferPointer(start: buffer, count: width * height))
    }

    func value(_ column: Int, _ row: Int) -> UInt8 {
        guard (0..<width).contains(column), (0..<height).contains(row) else { return 255 }
        return pixels[row * width + column]
    }

    func isDark(column: Int, row: Int, radius: Int = 0) -> Bool {
        (row - radius...row + radius).contains { value(column, $0) < 170 }
    }

    struct Waveform {
        var high: Int
        var low: Int
        var start: Int
        var end: Int
        var edges: [(column: Int, rising: Bool)]
    }

    /// A dark square wave in a band of rows: its two levels and its edges.
    func waveform(in band: ClosedRange<Int>) -> Waveform? {
        let counts = band.map { row in (0..<width).filter { value($0, row) < 170 }.count }
        let levelRows = zip(band, counts).filter { $0.1 > width / 20 }.map(\.0)
        guard let high = levelRows.min(), let low = levelRows.max(), low - high >= 6 else { return nil }
        let columns = (0..<width).filter { column in (high...low).contains { value(column, $0) < 170 } }
        guard let start = columns.min(), let end = columns.max() else { return nil }
        // Vertical strokes: columns dark across most of the height.
        var edges: [(column: Int, rising: Bool)] = []
        var column = start + 2
        while column < end - 2 {
            let dark = (high...low).filter { value(column, $0) < 170 }.count
            if Double(dark) > 0.7 * Double(low - high + 1) {
                var stroke = column
                while stroke + 1 < end, Double((high...low).filter { value(stroke + 1, $0) < 170 }.count) > 0.7 * Double(low - high + 1) { stroke += 1 }
                let before = isDark(column: column - 4, row: low, radius: 1)
                edges.append(((column + stroke) / 2, before))
                column = stroke + 4
            } else {
                column += 1
            }
        }
        return Waveform(high: high, low: low, start: start, end: end, edges: edges)
    }

    /// Faint horizontal guide lines in a band (rows that are light grey across much of the width).
    func guideLines(in band: ClosedRange<Int>) -> [Int] {
        var lines: [Int] = []
        for row in band {
            // A guide line may slope by a pixel or two: look a row either side.
            let marked = stride(from: 0, to: width, by: 2).filter { column in (row - 2...row + 2).contains { value(column, $0) < 248 } }.count
            if marked > width / 5, lines.last.map({ row - $0 > 6 }) ?? true { lines.append(row + 2) }
        }
        return lines
    }
}
