//
//  PremadeFigureLoops.swift
//  LearnLayer
//

import Foundation

// MARK: - Loop over an array

/// What a loop over an array does, one pass at a time: the element seen, the test it meets (if any) and the
/// running result after the pass.
struct ArrayLoopRun: Equatable {
    struct Pass: Equatable {
        var index: Int
        var element: Int
        /// The test of this pass: a[i] > k for "count", a[i] = target for "search", a[i] > máx for "max" (not on the first pass).
        var test: Bool?
        /// The running result after this pass; nil for a search.
        var accumulator: Int?
    }

    var passes: [Pass]
    /// The sum, the maximum, the count, or the index found (nil when the search finds nothing).
    var result: Int?
    /// The cell the answer sits in: where the maximum is, or where the search stopped.
    var answerIndex: Int?
}

extension PremadeFigure {
    static let arrayLoopTasks = ["sum", "max", "count", "search"]

    static func arrayLoopRun(task: String, values: [Int], k: Int, target: Int) -> ArrayLoopRun? {
        guard !values.isEmpty else { return nil }
        var passes: [ArrayLoopRun.Pass] = []
        switch task {
        case "sum":
            var total = 0
            for (index, element) in values.enumerated() {
                total += element
                passes.append(.init(index: index, element: element, test: nil, accumulator: total))
            }
            return ArrayLoopRun(passes: passes, result: total, answerIndex: nil)
        case "max":
            var best = values[0], bestIndex = 0
            for (index, element) in values.enumerated() {
                var test: Bool?
                if index > 0 {
                    test = element > best
                    if element > best { best = element; bestIndex = index }
                }
                passes.append(.init(index: index, element: element, test: test, accumulator: best))
            }
            return ArrayLoopRun(passes: passes, result: best, answerIndex: bestIndex)
        case "count":
            var count = 0
            for (index, element) in values.enumerated() {
                let above = element > k
                if above { count += 1 }
                passes.append(.init(index: index, element: element, test: above, accumulator: count))
            }
            return ArrayLoopRun(passes: passes, result: count, answerIndex: nil)
        case "search":
            for (index, element) in values.enumerated() {
                let hit = element == target
                passes.append(.init(index: index, element: element, test: hit, accumulator: nil))
                if hit { return ArrayLoopRun(passes: passes, result: index, answerIndex: index) }
            }
            return ArrayLoopRun(passes: passes, result: nil, answerIndex: nil)
        default:
            return nil
        }
    }

    func compileArrayLoop(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        guard let task = textParam("task"), Self.arrayLoopTasks.contains(task),
              let entries = numbersParam("values"), (2...8).contains(entries.count),
              entries.allSatisfy({ abs($0) <= 99 && $0 == $0.rounded() }) else { return nil }
        let all = entries.map { Int($0) }
        var length = all.count
        if params["length"] != nil {
            guard let asked = integerParam("length"), (2...all.count).contains(asked) else { return nil }
            length = asked
        }
        let values = Array(all.prefix(length))
        let defaultK = Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
        var k = defaultK
        if params["k"] != nil {
            guard let asked = integerParam("k"), abs(asked) <= 100 else { return nil }
            k = asked
        }
        var target = values[values.count / 2]
        if params["target"] != nil {
            guard let asked = integerParam("target"), abs(asked) <= 100 else { return nil }
            target = asked
        }
        guard let run = Self.arrayLoopRun(task: task, values: values, k: k, target: target) else { return nil }

        let count = values.count
        let columnWidth = min(1.0, 8.0 / Double(count))
        let originX = 1.2 + (8.0 - columnWidth * Double(count)) / 2
        func columnCentre(_ index: Int) -> Double { originX + columnWidth * (Double(index) + 0.5) }
        let trueText = canvas.say("V", "T"), falseText = canvas.say("F", "F")

        // The rows of the trace table: what each pass leaves in them.
        struct TraceRow {
            var name: String
            var cells: [String]
            var color: String
        }
        var rows: [TraceRow] = [
            TraceRow(name: "i", cells: run.passes.map { String($0.index) }, color: "white"),
            TraceRow(name: "a[i]", cells: run.passes.map { String($0.element) }, color: "white"),
        ]
        switch task {
        case "max":
            rows.append(TraceRow(name: canvas.say("> máx", "> max"), cells: run.passes.map { pass in
                pass.test.map { $0 ? trueText : falseText } ?? "–"
            }, color: "white"))
            rows.append(TraceRow(name: canvas.say("máx", "max"), cells: run.passes.map { String($0.accumulator ?? 0) }, color: "accent"))
        case "sum":
            rows.append(TraceRow(name: canvas.say("soma", "sum"), cells: run.passes.map { String($0.accumulator ?? 0) }, color: "accent"))
        case "count":
            rows.append(TraceRow(name: "a[i]>k", cells: run.passes.map { pass in
                pass.test.map { $0 ? trueText : falseText } ?? "–"
            }, color: "white"))
            rows.append(TraceRow(name: canvas.say("total", "count"), cells: run.passes.map { String($0.accumulator ?? 0) }, color: "accent"))
        default:
            rows.append(TraceRow(name: "a[i]=x", cells: run.passes.map { pass in
                pass.test.map { $0 ? trueText : falseText } ?? "–"
            }, color: "accent"))
        }

        let first = 1.0, passTime = 1.1
        let times = Anim.frames(count: run.passes.count, start: first, step: passTime)
        let end = times[times.count - 1] + passTime

        let heading: String
        switch task {
        case "sum": heading = canvas.say("Soma dos elementos de um vetor (ciclo for)", "Sum of the elements of an array (for loop)")
        case "max": heading = canvas.say("Máximo de um vetor (ciclo for)", "Maximum of an array (for loop)")
        case "count": heading = canvas.say("Contar valores maiores que k = \(k)", "Count the values greater than k = \(k)")
        default: heading = canvas.say("Pesquisa linear de x = \(target)", "Linear search for x = \(target)")
        }
        canvas.caption(heading, row: 0, color: "white", visible: Anim.after(0.1))

        // The array and its indices.
        canvas.label(canvas.say("vetor", "array"), 1.15, 4.1, anchor: "trailing", color: "muted")
        canvas.label(canvas.say("índice", "index"), 1.15, 3.5, anchor: "trailing", color: "muted")
        for index in 0..<count {
            canvas.box(originX + columnWidth * Double(index), 3.8, width: columnWidth, height: 0.6, color: "white")
            canvas.label(String(values[index]), columnCentre(index), 4.1, anchor: "center", color: "white")
            canvas.label(String(index), columnCentre(index), 3.5, anchor: "center", color: "muted")
        }

        // The trace table, one column per cell of the array.
        let rowCentres = rows.indices.map { 2.75 - 0.5 * Double($0) }
        let tableTop = rowCentres[0] + 0.25, tableBottom = rowCentres[rows.count - 1] - 0.25
        for (index, row) in rows.enumerated() {
            canvas.label(row.name, 1.15, rowCentres[index], anchor: "trailing", color: "muted")
            canvas.line(originX, rowCentres[index] - 0.25, originX + columnWidth * Double(count), rowCentres[index] - 0.25, color: "muted")
        }
        canvas.line(originX, tableTop, originX + columnWidth * Double(count), tableTop, color: "muted")
        for index in 0...count {
            let x = originX + columnWidth * Double(index)
            canvas.line(x, tableTop, x, tableBottom, color: "muted")
        }

        // The pointer i moves along the array; the column of the trace table being filled is lit.
        let positions: [Point2D?] = run.passes.map { Point2D(x: columnCentre($0.index), y: 0) }
        if let slide = Anim.slide(positions, frameTimes: times, move: 0.3) {
            canvas.arrow(slide.x, 4.68, slide.x, 4.47, color: "accent")
            canvas.movingLabel("i", slide.x, "4.95000", color: "accent")
        }
        for (position, current) in run.passes.enumerated() {
            let visible = Anim.window(times[position], times[position] + passTime)
            canvas.box(originX + columnWidth * Double(current.index), 3.8, width: columnWidth, height: 0.6, color: "accent", visible: visible)
            canvas.box(originX + columnWidth * Double(position), tableBottom, width: columnWidth, height: tableTop - tableBottom,
                       color: "accent", visible: visible)
            for (rowIndex, row) in rows.enumerated() {
                let delay = 0.25 * Double(rowIndex)
                canvas.label(row.cells[position], columnCentre(position), rowCentres[rowIndex], anchor: "center", color: row.color,
                             visible: Anim.after(times[position] + delay))
            }
        }

        // The answer.
        let shown = Anim.after(end)
        var answer: String
        switch task {
        case "sum": answer = canvas.say("soma = \(run.result ?? 0)", "sum = \(run.result ?? 0)")
        case "max": answer = canvas.say("máximo = \(run.result ?? 0) (índice \(run.answerIndex ?? 0))", "maximum = \(run.result ?? 0) (index \(run.answerIndex ?? 0))")
        case "count":
            let total = run.result ?? 0
            answer = canvas.say(total == 1 ? "1 valor maior que \(k)" : "\(total) valores maiores que \(k)",
                                total == 1 ? "1 value greater than \(k)" : "\(total) values greater than \(k)")
        default:
            answer = run.result.map { canvas.say("\(target) encontrado no índice \($0)", "\(target) found at index \($0)") }
                ?? canvas.say("\(target) não existe no vetor", "\(target) is not in the array")
        }
        if let index = run.answerIndex {
            canvas.box(originX + columnWidth * Double(index), 3.8, width: columnWidth, height: 0.6, color: "accent", visible: shown)
        }
        canvas.caption(answer, row: 1, color: "accent", visible: shown)

        var parameters: [Illustration.Parameter] = []
        if all.count > 2 {
            parameters.append(Self.slider("length", label: canvas.say("n (comprimento)", "n (length)"), value: Double(length), min: 2, max: Double(all.count)))
        }
        if task == "count" {
            parameters.append(Self.slider("k", label: "k", value: Double(k), min: Double((values.min() ?? 0) - 1), max: Double(values.max() ?? 0)))
        }
        if task == "search" {
            parameters.append(Self.slider("target", label: canvas.say("alvo x", "target x"), value: Double(target),
                                          min: Double(values.min() ?? 0), max: Double(values.max() ?? 0)))
        }
        canvas.recordSteps([0] + times.map { $0 + 0.78 } + [end + 0.8])
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 1.2), parameters: parameters)
    }
}

// MARK: - Recursion

/// One call of a recursive function: its argument, who called it, and what it returned.
struct RecursionCall: Equatable {
    var argument: Int
    var parent: Int?
    var children: [Int] = []
    var depth: Int
    var result: Int = 0
    /// For factorial: the product written as "n × f(n−1)"; for fibonacci: the sum.
    var detail: String = ""
}

struct RecursionTrace {
    var calls: [RecursionCall]
    /// The order things happen in: a call begins, or it returns.
    var events: [(call: Int, returns: Bool)]
}

extension PremadeFigure {
    static let recursionFunctions = ["fibonacci", "factorial"]

    static func recursionTrace(function: String, n: Int) -> RecursionTrace? {
        var trace = RecursionTrace(calls: [], events: [])
        func visit(_ argument: Int, parent: Int?, depth: Int) -> Int {
            let id = trace.calls.count
            trace.calls.append(RecursionCall(argument: argument, parent: parent, depth: depth))
            if let parent { trace.calls[parent].children.append(id) }
            trace.events.append((id, false))
            var result: Int
            var detail = ""
            switch function {
            case "fibonacci":
                if argument < 2 {
                    result = argument
                } else {
                    let a = visit(argument - 1, parent: id, depth: depth + 1)
                    let b = visit(argument - 2, parent: id, depth: depth + 1)
                    result = a + b
                    detail = "\(a) + \(b)"
                }
            default:
                if argument == 0 {
                    result = 1
                } else {
                    let inner = visit(argument - 1, parent: id, depth: depth + 1)
                    result = argument * inner
                    detail = "\(argument) × \(inner)"
                }
            }
            trace.calls[id].result = result
            trace.calls[id].detail = detail
            trace.events.append((id, true))
            return result
        }
        switch function {
        case "fibonacci":
            guard (2...5).contains(n) else { return nil }
        case "factorial":
            guard (1...6).contains(n) else { return nil }
        default:
            return nil
        }
        _ = visit(n, parent: nil, depth: 0)
        return trace
    }

    func compileRecursionTree(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        guard let function = textParam("function"), Self.recursionFunctions.contains(function), let n = integerParam("n"),
              let trace = Self.recursionTrace(function: function, n: n) else { return nil }
        let calls = trace.calls
        let fibonacci = function == "fibonacci"
        let name = fibonacci ? "F" : "f"

        // Where each call sits: a tree spread by its leaves, or a column for the single chain of factorial.
        var positions = [Point2D](repeating: Point2D(x: 0, y: 0), count: calls.count)
        let levels = (calls.map(\.depth).max() ?? 0) + 1
        let dy = min(fibonacci ? 0.85 : 0.6, 3.6 / Double(max(levels - 1, 1)))
        if fibonacci {
            let leaves = calls.filter { $0.children.isEmpty }.count
            let spacing = min(1.15, 8.6 / Double(leaves))
            let left = (10 - spacing * Double(leaves - 1)) / 2
            var nextLeaf = 0
            func place(_ id: Int) {
                if calls[id].children.isEmpty {
                    positions[id].x = left + spacing * Double(nextLeaf)
                    nextLeaf += 1
                } else {
                    for child in calls[id].children { place(child) }
                    let xs = calls[id].children.map { positions[$0].x }
                    positions[id].x = ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2
                }
                positions[id].y = 4.8 - dy * Double(calls[id].depth)
            }
            place(0)
        } else {
            for id in calls.indices { positions[id] = Point2D(x: 2.4, y: 4.8 - dy * Double(calls[id].depth)) }
        }

        let first = 0.8, eventStep = 0.38
        func eventTime(_ index: Int) -> Double { first + eventStep * Double(index) }
        var callTime = [Double](repeating: 0, count: calls.count)
        var returnTime = [Double](repeating: 0, count: calls.count)
        for (index, event) in trace.events.enumerated() {
            if event.returns { returnTime[event.call] = eventTime(index) } else { callTime[event.call] = eventTime(index) }
        }
        let end = eventTime(trace.events.count)
        let radius = 0.3

        let heading = fibonacci
            ? canvas.say("Chamadas recursivas de F(n) = F(n−1) + F(n−2)", "Recursive calls of F(n) = F(n−1) + F(n−2)")
            : canvas.say("Recursão: n! = n · (n−1)!  e  0! = 1", "Recursion: n! = n · (n−1)!  and  0! = 1")
        canvas.caption(heading, row: 0, color: "white", visible: Anim.after(0.1))

        for (id, call) in calls.enumerated() {
            let at = positions[id], shown = Anim.after(callTime[id])
            if let parent = call.parent {
                let from = positions[parent]
                let length = max(hypot(at.x - from.x, at.y - from.y), 1e-6)
                let ux = (at.x - from.x) / length, uy = (at.y - from.y) / length
                canvas.line(from.x + ux * radius, from.y + uy * radius, at.x - ux * radius, at.y - uy * radius, color: "muted", visible: shown)
                // The value travelling back up, beside the way down.
                let nx = -uy * 0.1, ny = ux * 0.1
                canvas.arrow(at.x - ux * radius + nx, at.y - uy * radius + ny, from.x + ux * radius + nx, from.y + uy * radius + ny,
                             color: "second", visible: Anim.after(returnTime[id]))
            }
            canvas.ring(at.x, at.y, radius: radius, color: "white", visible: shown)
            canvas.label("\(name)(\(call.argument))", at.x, at.y, anchor: "center", color: "white", visible: shown)
            let value = fibonacci ? "=\(call.result)" : (call.detail.isEmpty ? "= \(call.result)" : "= \(call.detail) = \(call.result)")
            canvas.label(value, at.x + radius + 0.06, at.y, anchor: "leading", color: "second", visible: Anim.after(returnTime[id]))
        }
        // The call being handled, or the one returning, is circled.
        for (index, event) in trace.events.enumerated() {
            let at = positions[event.call]
            let visible = index == trace.events.count - 1 ? Anim.after(eventTime(index)) : Anim.window(eventTime(index), eventTime(index + 1))
            canvas.ring(at.x, at.y, radius: radius + 0.07, color: event.returns ? "second" : "accent", visible: visible)
        }

        // At the end: the answer, the number of calls and, for Fibonacci, what was calculated again and again.
        let shown = Anim.after(end)
        let answer = calls[0].result
        var summary = fibonacci ? "F(\(n)) = \(answer)" : "\(n)! = \(answer)"
        summary += canvas.say(" · \(calls.count) chamadas", " · \(calls.count) calls")
        if fibonacci, n >= 4 {
            let repeats = calls.filter { $0.argument == 2 }
            for (id, call) in calls.enumerated() where call.argument == 2 {
                canvas.ring(positions[id].x, positions[id].y, radius: radius + 0.1, color: "second", dashed: true, visible: shown)
            }
            summary += canvas.say(" · F(2) é calculado \(repeats.count) vezes", " · F(2) is computed \(repeats.count) times")
        }
        canvas.caption(summary, row: 1, color: "accent", visible: shown)

        let maximum = fibonacci ? 5.0 : 6.0, minimum = fibonacci ? 2.0 : 1.0
        let parameters = [Self.slider("n", label: "n", value: Double(n), min: minimum, max: maximum)]
        var boundaries: [Double] = [0]
        for index in 0..<trace.events.count { boundaries.append(eventTime(index) + 0.2) }
        boundaries.append(end + 0.8)
        canvas.recordSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 1.2), parameters: parameters)
    }
}
