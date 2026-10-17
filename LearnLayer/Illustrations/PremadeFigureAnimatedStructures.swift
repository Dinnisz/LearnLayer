//
//  PremadeFigureAnimatedStructures.swift
//  LearnLayer
//

import Foundation

// MARK: - Binary search tree

struct BinarySearchTree: Equatable {
    var values: [Double]
    var left: [Int?]
    var right: [Int?]
    var parent: [Int?]

    /// The tree made by inserting the values in order; nil when empty or when a value repeats.
    init?(inserting inputs: [Double]) {
        guard !inputs.isEmpty else { return nil }
        values = inputs
        left = Array(repeating: nil, count: inputs.count)
        right = Array(repeating: nil, count: inputs.count)
        parent = Array(repeating: nil, count: inputs.count)
        for index in 1..<max(inputs.count, 1) {
            var current = 0
            while true {
                if inputs[index] == inputs[current] { return nil }
                if inputs[index] < inputs[current] {
                    if let next = left[current] { current = next } else { left[current] = index; parent[index] = current; break }
                } else {
                    if let next = right[current] { current = next } else { right[current] = index; parent[index] = current; break }
                }
            }
        }
    }

    /// Node indices (in insertion order) left, node, right.
    func inorder(from node: Int? = 0) -> [Int] {
        guard let node else { return [] }
        return inorder(from: left[node]) + [node] + inorder(from: right[node])
    }

    func preorder(from node: Int? = 0) -> [Int] {
        guard let node else { return [] }
        return [node] + preorder(from: left[node]) + preorder(from: right[node])
    }

    func postorder(from node: Int? = 0) -> [Int] {
        guard let node else { return [] }
        return postorder(from: left[node]) + postorder(from: right[node]) + [node]
    }

    /// Nodes from the root down to the node's parent: what an insertion compared against.
    func ancestors(of node: Int) -> [Int] {
        var chain: [Int] = []
        var current = parent[node]
        while let up = current {
            chain.insert(up, at: 0)
            current = parent[up]
        }
        return chain
    }

    func depth(of node: Int) -> Int { ancestors(of: node).count }

    var height: Int { values.indices.map { depth(of: $0) }.max() ?? 0 }
}

// MARK: - Heap

struct HeapTrace {
    struct Event {
        /// "insert", "swap" or "extract".
        var kind: String
        var first: Double
        var second: Double
    }

    /// Item index per slot after each step; nil for an empty slot.
    var frames: [[Int?]]
    /// What happened to reach each frame; the first frame has none.
    var events: [Event]
    /// Frames at which an operation is complete and the heap property must hold.
    var settled: [Int]
}

// MARK: - Graph

struct GraphEdge: Equatable {
    var from: Int
    var to: Int
    var weight: Double
}

struct GraphModel {
    var names: [String]
    var edges: [GraphEdge]
    var directed: Bool

    /// Neighbours of a node with the edge weight, in the order of their indices.
    func neighbours(of node: Int) -> [(node: Int, weight: Double)] {
        var result: [(node: Int, weight: Double)] = []
        for edge in edges {
            if edge.from == node { result.append((edge.to, edge.weight)) }
            if !directed, edge.to == node { result.append((edge.from, edge.weight)) }
        }
        return result.sorted { $0.node < $1.node }
    }
}

struct GraphRun {
    /// Nodes in the order they are visited (settled, for Dijkstra).
    var order: [Int]
    var parents: [Int?]
    /// Dijkstra only: the best distance found for each node (infinity when unreached).
    var distances: [Double]
    /// Dijkstra only: (node, distance, the settle step after which it was found), in order.
    var updates: [DistanceUpdate]
}

struct DistanceUpdate: Equatable {
    var node: Int
    var distance: Double
    var afterStep: Int
}

extension PremadeFigure {
    // MARK: Tree figure

    func compileBinaryTree(title: String, language: String) -> Illustration? {
        guard let inputs = numbersParam("values"), (2...9).contains(inputs.count), let tree = BinarySearchTree(inserting: inputs),
              tree.height <= 4 else { return nil }
        let traversal = textParam("traversal") ?? "none"
        guard ["none", "inorder", "preorder", "postorder"].contains(traversal) else { return nil }
        var canvas = FigureCanvas(language: language)
        let count = inputs.count
        let radius = 0.3
        let ranks = tree.inorder()
        let rankOf = Dictionary(uniqueKeysWithValues: ranks.enumerated().map { ($0.element, $0.offset) })
        let dx = 8.2 / Double(count)
        let dy = min(0.95, 3.5 / Double(max(tree.height, 1)))
        func place(_ node: Int) -> Point2D { Point2D(x: 0.9 + dx * (Double(rankOf[node] ?? 0) + 0.5), y: 4.6 - dy * Double(tree.depth(of: node))) }
        func text(_ node: Int) -> String { shownValue(.number(inputs[node]), canvas) ?? "" }
        // Each insertion walks down from the root, comparing, then the node appears.
        var clock = 0.8
        var boundaries: [Double] = [0]
        for node in 0..<count {
            let path = tree.ancestors(of: node)
            for (step, ancestor) in path.enumerated() {
                let from = clock + 0.55 * Double(step), to = from + 0.55
                canvas.ring(place(ancestor).x, place(ancestor).y, radius: radius + 0.08, color: "second", visible: Anim.window(from, to))
                let smaller = inputs[node] < inputs[ancestor]
                let words = canvas.say(smaller ? "esquerda" : "direita", smaller ? "left" : "right")
                canvas.label("\(text(node)) \(smaller ? "<" : ">") \(text(ancestor)) → \(words)", 5.3, 5.5, anchor: "center", color: "white",
                             visible: Anim.window(from, to), claim: false)
            }
            let appears = clock + 0.55 * Double(path.count) + 0.05
            let shown = Anim.after(appears)
            let here = place(node)
            if let up = tree.parent[node] {
                let there = place(up)
                let length = hypot(here.x - there.x, here.y - there.y)
                let ux = (here.x - there.x) / length, uy = (here.y - there.y) / length
                canvas.line(there.x + ux * radius, there.y + uy * radius, here.x - ux * radius, here.y - uy * radius, color: "white", visible: shown)
            }
            canvas.ring(here.x, here.y, radius: radius, color: node == count - 1 ? "accent" : "white", visible: shown)
            canvas.label(text(node), here.x, here.y, anchor: "center", color: "white", visible: shown)
            clock = appears + 0.6
            boundaries.append(clock)
        }
        let end = clock
        if traversal != "none" {
            let order = traversal == "inorder" ? tree.inorder() : traversal == "preorder" ? tree.preorder() : tree.postorder()
            for (step, node) in order.enumerated() {
                let from = end + 0.6 * Double(step)
                canvas.ring(place(node).x, place(node).y, radius: radius + 0.08, color: "accent", visible: Anim.window(from, from + 0.6))
                boundaries.append(from + 0.6)
            }
            let names = ["inorder": ("Em ordem", "In-order"), "preorder": ("Pré-ordem", "Pre-order"), "postorder": ("Pós-ordem", "Post-order")]
            let name = names[traversal].map { canvas.say($0.0, $0.1) } ?? traversal
            canvas.caption("\(name): " + order.map { text($0) }.joined(separator: " "), row: 1, color: "accent",
                           visible: Anim.after(end + 0.6 * Double(order.count)))
            canvas.recordSteps(boundaries)
            return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6 * Double(order.count) + 0.6))
        }
        canvas.caption(canvas.say("Árvore binária de pesquisa", "Binary search tree"), row: 1, color: "white", visible: Anim.after(0.2))
        canvas.recordSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6))
    }

    // MARK: Heap

    /// Builds a heap by inserting the values one by one (sifting up), then optionally extracts the root (sifting down).
    static func heapTrace(values: [Double], isMin: Bool, extract: Bool) -> HeapTrace? {
        guard values.count >= 2 else { return nil }
        func better(_ a: Int, _ b: Int) -> Bool { isMin ? values[a] < values[b] : values[a] > values[b] }
        var slots: [Int] = []
        var frames: [[Int?]] = []
        var events: [HeapTrace.Event] = []
        var settled: [Int] = []
        func snapshot() -> [Int?] { (0..<values.count).map { $0 < slots.count ? slots[$0] : nil } }
        frames.append(snapshot())
        for item in values.indices {
            slots.append(item)
            frames.append(snapshot())
            events.append(HeapTrace.Event(kind: "insert", first: values[item], second: 0))
            var index = slots.count - 1
            while index > 0, better(slots[index], slots[(index - 1) / 2]) {
                let up = (index - 1) / 2
                events.append(HeapTrace.Event(kind: "swap", first: values[slots[index]], second: values[slots[up]]))
                slots.swapAt(index, up)
                frames.append(snapshot())
                index = up
            }
            settled.append(frames.count - 1)
        }
        if extract, let root = slots.first {
            events.append(HeapTrace.Event(kind: "extract", first: values[root], second: 0))
            let last = slots.removeLast()
            if !slots.isEmpty { slots[0] = last }
            frames.append(snapshot())
            var index = 0
            while true {
                let leftChild = 2 * index + 1, rightChild = 2 * index + 2
                var best = index
                if leftChild < slots.count, better(slots[leftChild], slots[best]) { best = leftChild }
                if rightChild < slots.count, better(slots[rightChild], slots[best]) { best = rightChild }
                guard best != index else { break }
                events.append(HeapTrace.Event(kind: "swap", first: values[slots[index]], second: values[slots[best]]))
                slots.swapAt(index, best)
                frames.append(snapshot())
                index = best
            }
            settled.append(frames.count - 1)
        }
        return frames.count <= 46 ? HeapTrace(frames: frames, events: events, settled: settled) : nil
    }

    func compileHeap(title: String, language: String) -> Illustration? {
        guard let values = numbersParam("values"), (3...10).contains(values.count) else { return nil }
        let kind = textParam("kind") ?? "min"
        guard kind == "min" || kind == "max" else { return nil }
        let extract = params["extract"]?.bool ?? false
        guard let trace = Self.heapTrace(values: values, isMin: kind == "min", extract: extract) else { return nil }
        var canvas = FigureCanvas(language: language)
        let step = min(0.8, max(0.4, 7.0 / Double(trace.frames.count)))
        let times = Anim.frames(count: trace.frames.count, start: 0.8, step: step)
        let move = step * 0.75
        let count = values.count
        func treePoint(_ slot: Int) -> Point2D {
            var level = 0
            while (1 << (level + 1)) - 1 <= slot { level += 1 }
            let first = (1 << level) - 1
            let across = Double(slot - first) + 0.5
            return Point2D(x: 0.6 + across / Double(1 << level) * 8.8, y: 4.75 - 0.85 * Double(level))
        }
        func cellPoint(_ slot: Int) -> Point2D { Point2D(x: 0.9 + (Double(slot) + 0.5) * 8.8 / Double(count), y: 1.2) }
        // Edges, shown while the child slot is occupied.
        for slot in 1..<count {
            var runStart: Int?
            for frame in 0...trace.frames.count {
                let occupied = frame < trace.frames.count && trace.frames[frame][slot] != nil
                if occupied, runStart == nil { runStart = frame }
                if !occupied, let begin = runStart {
                    runStart = nil
                    let parent = treePoint((slot - 1) / 2), child = treePoint(slot)
                    let length = hypot(child.x - parent.x, child.y - parent.y)
                    let ux = (child.x - parent.x) / length, uy = (child.y - parent.y) / length
                    let appears = begin == 0 ? nil : times[begin] - move
                    let vanishes = frame == trace.frames.count ? nil : times[frame] - move
                    let visible: String?
                    switch (appears, vanishes) {
                    case (nil, nil): visible = nil
                    case (nil, let end?): visible = "\(Anim.n(end))-t"
                    case (let start?, nil): visible = Anim.after(start)
                    case (let start?, let end?): visible = Anim.window(start, end)
                    }
                    canvas.line(parent.x + ux * 0.3, parent.y + uy * 0.3, child.x - ux * 0.3, child.y - uy * 0.3, color: "muted", visible: visible)
                }
            }
        }
        for slot in 0..<count {
            let cell = cellPoint(slot)
            canvas.box(cell.x - 0.4, cell.y - 0.25, width: 0.8, height: 0.5, color: "muted")
        }
        for item in 0..<count {
            let text = shownValue(.number(values[item]), canvas) ?? ""
            let tree = trace.frames.map { frame in frame.firstIndex(of: item).map { treePoint($0) } }
            if let node = Anim.slide(tree, frameTimes: times, move: move, bow: 0.4) {
                canvas.ring(node.x, node.y, radius: 0.3, color: "accent", visible: node.visible)
                canvas.movingLabel(text, node.x, node.y, anchor: "center", color: "white", visible: node.visible)
            }
        }
        // The array under the tree reads by slot and changes when a move ends.
        for slot in 0..<count {
            let contents: [String?] = trace.frames.map { frame in frame[slot].flatMap { shownValue(.number(values[$0]), canvas) } }
            canvas.slotLabels(contents, frameTimes: times, at: cellPoint(slot))
        }
        for (index, event) in trace.events.enumerated() {
            let begin = times[index] + 0.05, end = index == trace.events.count - 1 ? (times.last ?? 0) + 4 : times[index + 1]
            let first = shownValue(.number(event.first), canvas) ?? "", second = shownValue(.number(event.second), canvas) ?? ""
            let text: String
            switch event.kind {
            case "insert": text = canvas.say("inserir \(first)", "insert \(first)")
            case "extract": text = canvas.say("extrair a raiz (\(first))", "extract the root (\(first))")
            default: text = canvas.say("trocar \(first) ↔ \(second)", "swap \(first) ↔ \(second)")
            }
            canvas.label(text, 5.3, 5.5, anchor: "center", color: "accent", visible: Anim.window(begin, end), claim: false)
        }
        canvas.label(kind == "min" ? canvas.say("Heap de mínimo", "Min-heap") : canvas.say("Heap de máximo", "Max-heap"),
                     0.4, 5.5, anchor: "leading", color: "white", visible: Anim.after(0.2))
        canvas.recordSteps(times)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: (times.last ?? 0) + 0.6))
    }

    // MARK: Graph search

    static func graphRun(_ graph: GraphModel, algorithm: String, source: Int) -> GraphRun? {
        let count = graph.names.count
        guard (0..<count).contains(source) else { return nil }
        var run = GraphRun(order: [], parents: Array(repeating: nil, count: count),
                           distances: Array(repeating: .infinity, count: count), updates: [])
        switch algorithm {
        case "bfs":
            var seen = Set([source])
            var queue = [source]
            while !queue.isEmpty {
                let node = queue.removeFirst()
                run.order.append(node)
                for next in graph.neighbours(of: node) where !seen.contains(next.node) {
                    seen.insert(next.node)
                    run.parents[next.node] = node
                    queue.append(next.node)
                }
            }
        case "dfs":
            var seen = Set<Int>()
            func visit(_ node: Int, from origin: Int?) {
                seen.insert(node)
                run.parents[node] = origin
                run.order.append(node)
                for next in graph.neighbours(of: node) where !seen.contains(next.node) { visit(next.node, from: node) }
            }
            visit(source, from: nil)
        case "dijkstra":
            guard graph.edges.allSatisfy({ $0.weight >= 0 }) else { return nil }
            run.distances[source] = 0
            run.updates.append(DistanceUpdate(node: source, distance: 0, afterStep: -1))
            var done = Set<Int>()
            while done.count < count {
                var best: Int?
                for node in 0..<count where !done.contains(node) && run.distances[node].isFinite {
                    if best == nil || run.distances[node] < run.distances[best ?? node] { best = node }
                }
                guard let node = best else { break }
                done.insert(node)
                run.order.append(node)
                for next in graph.neighbours(of: node) where !done.contains(next.node) {
                    let candidate = run.distances[node] + next.weight
                    if candidate < run.distances[next.node] {
                        run.distances[next.node] = candidate
                        run.parents[next.node] = node
                        run.updates.append(DistanceUpdate(node: next.node, distance: candidate, afterStep: run.order.count - 1))
                    }
                }
            }
        default:
            return nil
        }
        return run
    }

    func graphModel(_ canvas: FigureCanvas) -> GraphModel? {
        guard let entries = params["nodes"]?.asArray, (2...8).contains(entries.count) else { return nil }
        var names: [String] = []
        for entry in entries {
            guard let name = shownValue(entry, canvas), name.count <= 3, !names.contains(name) else { return nil }
            names.append(name)
        }
        guard let objects = objectsParam("edges"), (1...14).contains(objects.count) else { return nil }
        var edges: [GraphEdge] = []
        for object in objects {
            guard let fromName = object["from"].flatMap({ shownValue($0, canvas) }), let toName = object["to"].flatMap({ shownValue($0, canvas) }),
                  let from = names.firstIndex(of: fromName), let to = names.firstIndex(of: toName), from != to else { return nil }
            let weight = object["weight"]?.number ?? 1
            guard weight.isFinite, weight >= 0, weight < 1000 else { return nil }
            edges.append(GraphEdge(from: from, to: to, weight: weight))
        }
        return GraphModel(names: names, edges: edges, directed: params["directed"]?.bool ?? false)
    }

    func compileGraph(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        guard let graph = graphModel(canvas) else { return nil }
        let algorithm = textParam("algorithm") ?? "bfs"
        let sourceName = params["source"].flatMap { shownValue($0, canvas) } ?? graph.names[0]
        guard let source = graph.names.firstIndex(of: sourceName), let run = Self.graphRun(graph, algorithm: algorithm, source: source) else { return nil }
        let count = graph.names.count
        let radius = 0.32
        let centre = Point2D(x: 5.0, y: 2.95)
        func place(_ node: Int) -> Point2D {
            let angle = Double.pi / 2 - 2 * Double.pi * Double(node) / Double(count)
            return Point2D(x: centre.x + 3.6 * cos(angle), y: centre.y + 1.55 * sin(angle))
        }
        // Nodes and their names claim their room first.
        for node in 0..<count {
            let here = place(node)
            canvas.ring(here.x, here.y, radius: radius, color: "white")
            canvas.label(graph.names[node], here.x, here.y, anchor: "center", color: "white")
        }
        let weighted = algorithm == "dijkstra" || graph.edges.contains { $0.weight != 1 }
        // Marks beside the nodes (visit numbers or distances) are placed before the edge weights.
        func outside(_ node: Int) -> Point2D {
            let here = place(node)
            let dx = here.x - centre.x, dy = (here.y - centre.y) * 2
            let length = max(hypot(dx, dy), 1e-9)
            return Point2D(x: here.x + dx / length * 0.62, y: here.y + dy / length * 0.62)
        }
        for edge in graph.edges {
            let a = place(edge.from), b = place(edge.to)
            let length = hypot(b.x - a.x, b.y - a.y)
            let ux = (b.x - a.x) / length, uy = (b.y - a.y) / length
            if graph.directed {
                canvas.arrow(a.x + ux * radius, a.y + uy * radius, b.x - ux * radius, b.y - uy * radius, color: "muted")
            } else {
                canvas.line(a.x + ux * radius, a.y + uy * radius, b.x - ux * radius, b.y - uy * radius, color: "muted")
            }
        }
        let step = algorithm == "dijkstra" ? 1.6 : 1.1
        let begin = 0.8
        for (rank, node) in run.order.enumerated() {
            let time = begin + step * Double(rank)
            let here = place(node)
            canvas.ring(here.x, here.y, radius: radius, color: "accent", visible: Anim.after(time))
            if let up = run.parents[node] {
                let a = place(up)
                let length = hypot(here.x - a.x, here.y - a.y)
                let ux = (here.x - a.x) / length, uy = (here.y - a.y) / length
                canvas.line(a.x + ux * radius, a.y + uy * radius, here.x - ux * radius, here.y - uy * radius, color: "accent", visible: Anim.after(time))
            }
            if algorithm != "dijkstra" {
                let mark = outside(node)
                canvas.label(String(rank + 1), mark.x, mark.y, anchor: "center", color: "accent", visible: Anim.after(time))
            }
        }
        if algorithm == "dijkstra" {
            // Each node shows its best distance so far; a new one replaces the last. A relaxation shows 0.6 s after its node is settled.
            func shownAt(_ update: DistanceUpdate) -> Double { update.afterStep < 0 ? 0.2 : begin + step * Double(update.afterStep) + 0.6 }
            for node in 0..<count {
                let versions = run.updates.filter { $0.node == node }
                for (index, update) in versions.enumerated() {
                    let from = shownAt(update)
                    let visible = index + 1 < versions.count ? Anim.window(from, shownAt(versions[index + 1])) : Anim.after(from)
                    let mark = outside(node)
                    // The versions of one node take turns in the same place, so only the first claims it.
                    canvas.label(canvas.number(update.distance), mark.x, mark.y, anchor: "center", color: "accent", visible: visible, claim: index == 0)
                }
            }
        }
        if weighted {
            for edge in graph.edges {
                let a = place(edge.from), b = place(edge.to)
                canvas.labelBeside(canvas.number(edge.weight), (a.x + b.x) / 2, (a.y + b.y) / 2, color: "white")
            }
        }
        let end = begin + step * Double(run.order.count)
        let names = run.order.map { graph.names[$0] }
        let heading: String
        switch algorithm {
        case "bfs": heading = canvas.say("BFS (largura)", "BFS")
        case "dfs": heading = canvas.say("DFS (profundidade)", "DFS")
        default: heading = "Dijkstra"
        }
        canvas.label("\(heading) · \(graph.names[source]):", 0.4, 5.5, anchor: "leading", color: "accent", visible: Anim.after(0.2))
        canvas.label(names.joined(separator: " → "), 0.4, 0.5, anchor: "leading", color: "white", visible: Anim.after(end))
        var boundaries: [Double] = [0]
        for rank in 0..<run.order.count {
            boundaries.append(begin + step * Double(rank + 1))
        }
        canvas.recordSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6))
    }

    // MARK: Complexity chart

    static let complexityNames = ["1", "log n", "n", "n log n", "n²", "n³", "2ⁿ"]

    /// T(n) for a growth rate, nil for an unknown name.
    static func complexityValue(_ name: String, at n: Double) -> Double? {
        switch name {
        case "1": return 1
        case "log n": return n > 0 ? log2(n) : nil
        case "n": return n
        case "n log n": return n > 0 ? n * log2(n) : nil
        case "n²": return n * n
        case "n³": return n * n * n
        case "2ⁿ": return pow(2, n)
        default: return nil
        }
    }

    static func complexityName(_ text: String) -> String? {
        let compact = text.lowercased().replacingOccurrences(of: " ", with: "")
        switch compact {
        case "1", "o(1)": return "1"
        case "logn", "log(n)", "lgn": return "log n"
        case "n", "o(n)": return "n"
        case "nlogn", "nlog(n)", "n*logn": return "n log n"
        case "n^2", "n²", "n2": return "n²"
        case "n^3", "n³", "n3": return "n³"
        case "2^n", "2ⁿ": return "2ⁿ"
        default: return nil
        }
    }

    func compileComplexity(title: String, language: String) -> Illustration? {
        var names = ["log n", "n", "n log n", "n²"]
        if let entries = params["curves"]?.asArray {
            names = []
            for entry in entries {
                guard let text = entry.string, let name = Self.complexityName(text), !names.contains(name) else { return nil }
                names.append(name)
            }
        }
        let nMax = numberParam("nMax") ?? 10
        guard (1...6).contains(names.count), (4...64).contains(nMax) else { return nil }
        let yMax = 4 * nMax
        let frame = PremadeFrame(xLow: 0, xHigh: nMax, yLow: 0, yHigh: yMax)
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame, xName: "n", yName: "T(n)")
        let colors = ["white", "accent", "second", "white", "accent", "second"]
        var time = 0.6
        var labelRows: [Double] = []
        for (index, name) in names.enumerated() {
            guard let function = PlottedFunction(Self.complexityText(name)) else { return nil }
            canvas.plot(function, in: frame, from: 1e-3, to: nMax, color: colors[index], dashed: index >= 3, start: time, end: time + 1.2)
            // The label sits where the curve ends: at the right edge, or where it leaves through the top.
            var end = nMax
            if (Self.complexityValue(name, at: nMax) ?? 0) > yMax {
                var low = 1e-3, high = nMax
                for _ in 0..<60 {
                    let middle = (low + high) / 2
                    if (Self.complexityValue(name, at: middle) ?? 0) > yMax { high = middle } else { low = middle }
                }
                end = low
            }
            var level = min(Self.complexityValue(name, at: end) ?? 0, yMax)
            while labelRows.contains(where: { abs($0 - level) < yMax * 0.06 }) { level += yMax * 0.07 }
            labelRows.append(level)
            canvas.labelBeside("O(\(name))", frame.x(end), frame.y(level), color: colors[index], visible: Anim.after(time + 1.2))
            time += 1.4
        }
        canvas.caption(canvas.say("Crescimento de T(n)", "Growth of T(n)"), row: 1, color: "white", visible: Anim.after(0.2))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: time + 0.6))
    }

    static func complexityText(_ name: String) -> String {
        switch name {
        case "1": return "1"
        case "log n": return "ln(x)/ln(2)"
        case "n": return "x"
        case "n log n": return "x*ln(x)/ln(2)"
        case "n²": return "x^2"
        case "n³": return "x^3"
        default: return "2^x"
        }
    }
}
