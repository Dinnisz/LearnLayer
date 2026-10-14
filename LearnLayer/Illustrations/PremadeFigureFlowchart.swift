//
//  PremadeFigureFlowchart.swift
//  LearnLayer
//

import Foundation

// MARK: - A small flowchart interpreter

/// A flowchart the app can run: boxes with what they do, arrows between them, and the variables they use.
/// The picture is drawn from the same program that is run, so the highlighted box and the variable
/// table always agree with what the algorithm really does.
struct FlowProgram {
    enum Shape { case terminator, process, decision, output }

    struct Node {
        var shape: Shape
        var pt: String
        var en: String
        var centre: Point2D
        var width: Double
        var height: Double
        /// What the box does to the variables; a decision returns its outcome.
        var run: (inout [String: Int]) -> Bool = { _ in false }
        /// For a decision: the test with the values in it ("3 ≤ 4"). For an output: what is written.
        var detail: (([String: Int]) -> String)?
        /// The same in English, when it is not just numbers.
        var detailEnglish: (([String: Int]) -> String)?

        var top: Point2D { Point2D(x: centre.x, y: centre.y + height / 2) }
        var bottom: Point2D { Point2D(x: centre.x, y: centre.y - height / 2) }
        var left: Point2D { Point2D(x: centre.x - width / 2, y: centre.y) }
        var right: Point2D { Point2D(x: centre.x + width / 2, y: centre.y) }
    }

    struct Edge {
        var from: Int
        var to: Int
        /// Which outcome of a decision takes this arrow; nil for any other box.
        var branch: Bool?
        /// The arrow's corners, from the first box's border to the next one's.
        var path: [Point2D]
    }

    struct BranchLabel {
        var branch: Bool
        var at: Point2D
        var anchor: String
    }

    var nodes: [Node]
    var edges: [Edge]
    var labels: [BranchLabel]
    var variables: [String]
    var inputs: [String: Int]
    var titlePt: String
    var titleEn: String
}

struct FlowStep {
    var node: Int
    /// The variables after the box has run.
    var values: [String: Int]
    var outcome: Bool?
    var written: String?
    /// The arrow taken to the next step, nil on the last.
    var edge: Int?
}

extension FlowProgram {
    /// Runs the flowchart from its first box to a box with nothing after it; nil if it takes more than `limit` steps.
    func trace(limit: Int = 60) -> [FlowStep]? {
        var values = inputs
        var current = 0
        var steps: [FlowStep] = []
        while steps.count < limit {
            let node = nodes[current]
            let result = node.run(&values)
            let outcome: Bool? = node.shape == .decision ? result : nil
            let written = node.shape == .output ? node.detail?(values) : nil
            let next = edges.firstIndex { $0.from == current && ($0.branch == nil || $0.branch == outcome) }
            steps.append(FlowStep(node: current, values: values, outcome: outcome, written: written, edge: next))
            guard let next else { return steps }
            current = edges[next].to
        }
        return nil
    }
}

// MARK: - The programs

extension PremadeFigure {
    static let flowchartPrograms = ["sum", "factorial", "gcd", "parity"]

    private static func boxWidth(_ text: String, minimum: Double = 1.2) -> Double {
        max(minimum, Double(text.count) * 0.13 + 0.4)
    }

    private static func node(_ shape: FlowProgram.Shape, _ pt: String, _ en: String, at x: Double, _ y: Double,
                             run: @escaping (inout [String: Int]) -> Bool = { _ in false },
                             detail: (([String: Int]) -> String)? = nil,
                             detailEnglish: (([String: Int]) -> String)? = nil) -> FlowProgram.Node {
        let longest = max(pt.count, en.count)
        let width: Double
        let height: Double
        switch shape {
        case .terminator: width = boxWidth(pt, minimum: 1.2); height = 0.4
        case .process: width = boxWidth(pt); height = 0.5
        case .output: width = boxWidth(pt, minimum: 1.5); height = 0.5
        case .decision: width = max(1.9, Double(longest) * 0.13 * 2.05); height = 0.9
        }
        return FlowProgram.Node(shape: shape, pt: pt, en: en, centre: Point2D(x: x, y: y), width: width, height: height, run: run, detail: detail,
                                detailEnglish: detailEnglish)
    }

    /// A loop that runs i from 1 to n, the first line setting the accumulator `acc` and the second updating it.
    private static func countingLoop(n: Int, acc: String, start: Int, update: String, titlePt: String, titleEn: String,
                                     step: @escaping (Int, Int) -> Int) -> FlowProgram {
        let spine = 2.2
        let nodes: [FlowProgram.Node] = [
            node(.terminator, "Início", "Start", at: spine, 5.0),
            node(.process, "\(acc) ← \(start) ; i ← 1", "\(acc) ← \(start) ; i ← 1", at: spine, 4.25,
                 run: { values in values[acc] = start; values["i"] = 1; return false }),
            node(.decision, "i ≤ n ?", "i ≤ n ?", at: spine, 3.25,
                 run: { values in (values["i"] ?? 0) <= (values["n"] ?? 0) },
                 detail: { values in "\(values["i"] ?? 0) ≤ \(values["n"] ?? 0)" }),
            node(.process, update, update, at: spine, 2.0, run: { values in
                values[acc] = step(values[acc] ?? 0, values["i"] ?? 0)
                return false
            }),
            node(.process, "i ← i + 1", "i ← i + 1", at: spine, 1.2, run: { values in values["i"] = (values["i"] ?? 0) + 1; return false }),
            node(.output, "escrever \(acc)", "print \(acc)", at: 4.75, 2.5, detail: { values in "\(values[acc] ?? 0)" }),
            node(.terminator, "Fim", "End", at: 4.75, 1.6),
        ]
        let edges: [FlowProgram.Edge] = [
            .init(from: 0, to: 1, branch: nil, path: [nodes[0].bottom, nodes[1].top]),
            .init(from: 1, to: 2, branch: nil, path: [nodes[1].bottom, nodes[2].top]),
            .init(from: 2, to: 3, branch: true, path: [nodes[2].bottom, nodes[3].top]),
            .init(from: 3, to: 4, branch: nil, path: [nodes[3].bottom, nodes[4].top]),
            .init(from: 4, to: 2, branch: nil, path: [nodes[4].left, Point2D(x: 0.6, y: nodes[4].centre.y), Point2D(x: 0.6, y: nodes[2].centre.y), nodes[2].left]),
            .init(from: 2, to: 5, branch: false, path: [nodes[2].right, Point2D(x: 4.75, y: nodes[2].centre.y), nodes[5].top]),
            .init(from: 5, to: 6, branch: nil, path: [nodes[5].bottom, nodes[6].top]),
        ]
        let labels: [FlowProgram.BranchLabel] = [
            .init(branch: true, at: Point2D(x: spine + 0.1, y: 2.6), anchor: "leading"),
            .init(branch: false, at: Point2D(x: 3.3, y: 3.5), anchor: "leading"),
        ]
        return FlowProgram(nodes: nodes, edges: edges, labels: labels, variables: ["n", acc, "i"], inputs: ["n": n],
                           titlePt: titlePt, titleEn: titleEn)
    }

    static func flowProgram(named name: String, n: Int, a: Int, b: Int) -> FlowProgram? {
        switch name {
        case "sum":
            guard (1...6).contains(n) else { return nil }
            return countingLoop(n: n, acc: "s", start: 0, update: "s ← s + i", titlePt: "Soma 1 + 2 + … + n", titleEn: "Sum 1 + 2 + … + n",
                                step: { total, i in total + i })
        case "factorial":
            guard (1...6).contains(n) else { return nil }
            return countingLoop(n: n, acc: "f", start: 1, update: "f ← f · i", titlePt: "Fatorial de n", titleEn: "Factorial of n",
                                step: { product, i in product * i })
        case "gcd":
            guard (1...99).contains(a), (1...99).contains(b) else { return nil }
            let spine = 2.2
            let nodes: [FlowProgram.Node] = [
                node(.terminator, "Início", "Start", at: spine, 5.0),
                node(.decision, "b ≠ 0 ?", "b ≠ 0 ?", at: spine, 4.05,
                     run: { values in (values["b"] ?? 0) != 0 },
                     detail: { values in "\(values["b"] ?? 0) ≠ 0" }),
                node(.process, "r ← a mod b", "r ← a mod b", at: spine, 2.85, run: { values in
                    values["r"] = (values["a"] ?? 0) % max(values["b"] ?? 1, 1)
                    return false
                }),
                node(.process, "a ← b", "a ← b", at: spine, 2.1, run: { values in values["a"] = values["b"] ?? 0; return false }),
                node(.process, "b ← r", "b ← r", at: spine, 1.35, run: { values in values["b"] = values["r"] ?? 0; return false }),
                node(.output, "escrever a", "print a", at: 4.75, 3.0, detail: { values in "\(values["a"] ?? 0)" }),
                node(.terminator, "Fim", "End", at: 4.75, 2.1),
            ]
            let edges: [FlowProgram.Edge] = [
                .init(from: 0, to: 1, branch: nil, path: [nodes[0].bottom, nodes[1].top]),
                .init(from: 1, to: 2, branch: true, path: [nodes[1].bottom, nodes[2].top]),
                .init(from: 2, to: 3, branch: nil, path: [nodes[2].bottom, nodes[3].top]),
                .init(from: 3, to: 4, branch: nil, path: [nodes[3].bottom, nodes[4].top]),
                .init(from: 4, to: 1, branch: nil, path: [nodes[4].left, Point2D(x: 0.6, y: nodes[4].centre.y), Point2D(x: 0.6, y: nodes[1].centre.y), nodes[1].left]),
                .init(from: 1, to: 5, branch: false, path: [nodes[1].right, Point2D(x: 4.75, y: nodes[1].centre.y), nodes[5].top]),
                .init(from: 5, to: 6, branch: nil, path: [nodes[5].bottom, nodes[6].top]),
            ]
            let labels: [FlowProgram.BranchLabel] = [
                .init(branch: true, at: Point2D(x: spine + 0.1, y: 3.35), anchor: "leading"),
                .init(branch: false, at: Point2D(x: 3.3, y: 4.3), anchor: "leading"),
            ]
            return FlowProgram(nodes: nodes, edges: edges, labels: labels, variables: ["a", "b", "r"], inputs: ["a": a, "b": b],
                               titlePt: "Algoritmo de Euclides: máximo divisor comum", titleEn: "Euclid's algorithm: greatest common divisor")
        case "parity":
            guard (0...99).contains(n) else { return nil }
            let spine = 2.6
            let nodes: [FlowProgram.Node] = [
                node(.terminator, "Início", "Start", at: spine, 5.0),
                node(.decision, "n é par ?", "n even ?", at: spine, 3.85,
                     run: { values in (values["n"] ?? 0) % 2 == 0 },
                     detail: { values in "\(values["n"] ?? 0) mod 2 = \((values["n"] ?? 0) % 2)" }),
                node(.output, "escrever par", "print even", at: 1.3, 2.4, detail: { _ in "par" }, detailEnglish: { _ in "even" }),
                node(.output, "escrever ímpar", "print odd", at: 4.2, 2.4, detail: { _ in "ímpar" }, detailEnglish: { _ in "odd" }),
                node(.terminator, "Fim", "End", at: spine, 1.2),
            ]
            let edges: [FlowProgram.Edge] = [
                .init(from: 0, to: 1, branch: nil, path: [nodes[0].bottom, nodes[1].top]),
                .init(from: 1, to: 2, branch: true, path: [nodes[1].left, nodes[2].top]),
                .init(from: 1, to: 3, branch: false, path: [nodes[1].right, Point2D(x: 4.2, y: nodes[1].centre.y), nodes[3].top]),
                .init(from: 2, to: 4, branch: nil, path: [nodes[2].bottom, Point2D(x: 1.3, y: nodes[4].centre.y), nodes[4].left]),
                .init(from: 3, to: 4, branch: nil, path: [nodes[3].bottom, Point2D(x: 4.2, y: nodes[4].centre.y), nodes[4].right]),
            ]
            let labels: [FlowProgram.BranchLabel] = [
                .init(branch: true, at: Point2D(x: 1.2, y: 3.3), anchor: "trailing"),
                .init(branch: false, at: Point2D(x: 4.3, y: 3.3), anchor: "leading"),
            ]
            return FlowProgram(nodes: nodes, edges: edges, labels: labels, variables: ["n"], inputs: ["n": n],
                               titlePt: "Par ou ímpar", titleEn: "Even or odd")
        default:
            return nil
        }
    }

    // MARK: Drawing

    private func drawFlowShape(_ node: FlowProgram.Node, canvas: inout FigureCanvas, color: String, visible: String? = nil) {
        let x = node.centre.x, y = node.centre.y, halfW = node.width / 2, halfH = node.height / 2
        switch node.shape {
        case .terminator, .process:
            canvas.box(x - halfW, y - halfH, width: node.width, height: node.height, color: color, visible: visible)
        case .decision:
            let corners = [Point2D(x: x, y: y + halfH), Point2D(x: x + halfW, y: y), Point2D(x: x, y: y - halfH), Point2D(x: x - halfW, y: y)]
            for index in 0..<4 {
                let a = corners[index], b = corners[(index + 1) % 4]
                canvas.line(a.x, a.y, b.x, b.y, color: color, visible: visible)
            }
        case .output:
            let slant = 0.2
            let corners = [Point2D(x: x - halfW + slant, y: y + halfH), Point2D(x: x + halfW + slant, y: y + halfH),
                           Point2D(x: x + halfW - slant, y: y - halfH), Point2D(x: x - halfW - slant, y: y - halfH)]
            for index in 0..<4 {
                let a = corners[index], b = corners[(index + 1) % 4]
                canvas.line(a.x, a.y, b.x, b.y, color: color, visible: visible)
            }
        }
    }

    private func drawFlowPath(_ path: [Point2D], canvas: inout FigureCanvas, color: String, visible: String? = nil) {
        guard path.count >= 2 else { return }
        for index in 1..<path.count {
            let a = path[index - 1], b = path[index]
            if index == path.count - 1 {
                canvas.arrow(a.x, a.y, b.x, b.y, color: color, visible: visible)
            } else {
                canvas.line(a.x, a.y, b.x, b.y, color: color, visible: visible)
            }
        }
    }

    func compileFlowchart(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        guard let choice = choiceIndex("program", keys: Self.flowchartPrograms) else { return nil }
        let name = Self.flowchartPrograms[choice]
        let defaults: [String: (n: Int, a: Int, b: Int)] = ["sum": (4, 48, 18), "factorial": (4, 48, 18), "gcd": (4, 48, 18), "parity": (7, 48, 18)]
        guard let base = defaults[name] else { return nil }
        let n = params["n"] == nil ? base.n : integerParam("n")
        let a = params["a"] == nil ? base.a : integerParam("a")
        let b = params["b"] == nil ? base.b : integerParam("b")
        guard let n, let a, let b, let program = Self.flowProgram(named: name, n: n, a: a, b: b),
              let steps = program.trace(), steps.count >= 2 else { return nil }

        let first = 1.0, step = 0.55
        let times = Anim.frames(count: steps.count, start: first, step: step)
        let finish = times[times.count - 1]

        canvas.caption(canvas.say(program.titlePt, program.titleEn), row: 0, color: "white", visible: Anim.after(0.1))

        // The boxes, the arrows and the names of the two ways out of a test.
        for node in program.nodes {
            drawFlowShape(node, canvas: &canvas, color: node.shape == .terminator ? "muted" : "white")
            canvas.label(canvas.say(node.pt, node.en), node.centre.x, node.centre.y, anchor: "center", color: "white")
        }
        for edge in program.edges { drawFlowPath(edge.path, canvas: &canvas, color: "muted") }
        for label in program.labels {
            canvas.label(label.branch ? canvas.say("sim", "yes") : canvas.say("não", "no"), label.at.x, label.at.y,
                         anchor: label.anchor, color: "muted")
        }

        // The box being run is lit while its step lasts, and the arrow taken afterwards.
        for (index, current) in steps.enumerated() {
            let last = index == steps.count - 1
            let visible = last ? Anim.after(times[index]) : Anim.window(times[index], times[index + 1])
            drawFlowShape(program.nodes[current.node], canvas: &canvas, color: "accent", visible: visible)
            if let edge = current.edge, !last {
                drawFlowPath(program.edges[edge].path, canvas: &canvas, color: "accent", visible: Anim.window(times[index] + 0.2, times[index + 1]))
            }
        }

        // The variables, with the one that just changed marked.
        let cellWidth = 1.15, gap = 0.1
        let count = program.variables.count
        let totalWidth = Double(count) * cellWidth + Double(count - 1) * gap
        let panelLeft = 7.95 - totalWidth / 2
        for (column, variable) in program.variables.enumerated() {
            let centre = panelLeft + Double(column) * (cellWidth + gap) + cellWidth / 2
            canvas.label(variable, centre, 4.75, anchor: "center", color: "white")
            canvas.box(centre - cellWidth / 2, 3.95, width: cellWidth, height: 0.5, color: "muted")
            let contents: [String?] = steps.map { current in current.values[variable].map { String($0) } ?? "?" }
            canvas.slotLabels(contents, frameTimes: times, at: Point2D(x: centre, y: 4.2), color: "white")
            for index in 1..<steps.count where steps[index].values[variable] != steps[index - 1].values[variable] {
                let visible = index == steps.count - 1 ? Anim.after(times[index]) : Anim.window(times[index], times[index + 1])
                canvas.box(centre - cellWidth / 2, 3.95, width: cellWidth, height: 0.5, color: "accent", visible: visible)
            }
        }

        // What each step did, in words, along the bottom; the answer in a box once it is written.
        for (index, current) in steps.enumerated() {
            let node = program.nodes[current.node]
            var text = "\(index + 1). \(canvas.say(node.pt, node.en))"
            if let outcome = current.outcome, let detail = node.detail?(current.values) {
                text += "  →  \(detail): " + (outcome ? canvas.say("sim", "yes") : canvas.say("não", "no"))
            } else if node.shape == .process, index > 0 {
                let changed = program.variables.filter { current.values[$0] != steps[index - 1].values[$0] }
                if !changed.isEmpty { text += "  →  " + changed.map { "\($0) = \(current.values[$0] ?? 0)" }.joined(separator: ", ") }
            } else if let written = current.written {
                text += "  →  " + (canvas.portuguese ? written : (node.detailEnglish?(current.values) ?? written))
            }
            let visible = index == steps.count - 1 ? Anim.after(times[index]) : Anim.window(times[index], times[index + 1])
            canvas.label(text, 5.3, 0.5, anchor: "center", color: "white", visible: visible, claim: false)
            canvas.label(canvas.say("Passo \(index + 1) de \(steps.count)", "Step \(index + 1) of \(steps.count)"), 7.95, 2.4,
                         anchor: "center", color: "muted", visible: visible, claim: false)
        }
        if let index = steps.firstIndex(where: { $0.written != nil }), let pt = steps[index].written {
            let written = canvas.portuguese ? pt : (program.nodes[steps[index].node].detailEnglish?(steps[index].values) ?? pt)
            canvas.box(6.6, 2.95, width: 2.7, height: 0.5, color: "accent", visible: Anim.after(times[index]))
            canvas.label(canvas.say("Saída: \(written)", "Output: \(written)"), 7.95, 3.2, anchor: "center", color: "accent",
                         visible: Anim.after(times[index]), claim: false)
        }

        var parameters = [Self.slider("program", label: canvas.say("programa: 0 soma 1 fatorial 2 mdc 3 paridade", "program: 0 sum 1 factorial 2 gcd 3 parity"),
                                      value: Double(choice), min: 0, max: Double(Self.flowchartPrograms.count - 1))]
        switch name {
        case "sum", "factorial":
            parameters.append(Self.slider("n", label: "n", value: Double(n), min: 1, max: 6))
        case "gcd":
            parameters.append(Self.slider("a", label: "a", value: Double(a), min: 1, max: 60))
            parameters.append(Self.slider("b", label: "b", value: Double(b), min: 1, max: 60))
        default:
            parameters.append(Self.slider("n", label: "n", value: Double(n), min: 0, max: 20))
        }
        canvas.recordSteps([0] + times.map { $0 + 0.3 })
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: finish + 1.2), parameters: parameters)
    }
}
