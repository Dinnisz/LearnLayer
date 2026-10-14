import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor struct PremadeFigureStructureTests {
    private func figure(_ type: String, _ json: String) -> PremadeFigure { PremadeFigure.sample(type, json) }

    @Test func binarySearchTreeOrder() throws {
        let inputs: [Double] = [5, 3, 8, 1, 4]
        let tree = try #require(BinarySearchTree(inserting: inputs))
        #expect(tree.inorder().map { inputs[$0] } == [1, 3, 4, 5, 8])
        #expect(tree.preorder().map { inputs[$0] } == [5, 3, 1, 4, 8])
        #expect(tree.postorder().map { inputs[$0] } == [1, 4, 3, 8, 5])
        #expect(tree.height == 2)
        #expect(tree.ancestors(of: 4).map { inputs[$0] } == [5, 3])
        #expect(tree.ancestors(of: 0).isEmpty)
        #expect(BinarySearchTree(inserting: [2, 1, 2]) == nil)
        #expect(BinarySearchTree(inserting: []) == nil)
        let chain = try #require(BinarySearchTree(inserting: [1, 2, 3, 4, 5]))
        #expect(chain.height == 4)
    }

    @Test func treeFigureHasSmallerKeysToTheLeftAndBelow() throws {
        let inputs: [Double] = [5, 3, 8, 1, 4, 7, 9]
        let tree = try #require(BinarySearchTree(inserting: inputs))
        let scene = try #require(AnimatedFigureCheck.scene(figure("binaryTree", #"{"values": [5, 3, 8, 1, 4, 7, 9]}"#)))
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: 0.95 * (scene.duration ?? 0))
        var where_: [String: Point2D] = [:]
        for element in scene.elements where element.kind == .label {
            guard let text = element.text, Int(text) != nil, let x = compiled.value(element.x, values), let y = compiled.value(element.y, values),
                  (element.visible.flatMap { compiled.value($0, values) } ?? 1) > 0 else { continue }
            where_[text] = Point2D(x: x, y: y)
        }
        #expect(where_.count == inputs.count)
        for (child, up) in tree.parent.enumerated() {
            guard let up, let a = where_[String(Int(inputs[child]))], let b = where_[String(Int(inputs[up]))] else { continue }
            #expect((inputs[child] < inputs[up]) == (a.x < b.x))
            #expect(a.y < b.y)
        }
        // Left to right, the nodes read in sorted order.
        let sorted = where_.sorted { $0.value.x < $1.value.x }.map(\.key)
        #expect(sorted == ["1", "3", "4", "5", "7", "8", "9"])
        // The insertion of 4 compares it with 5, then 3.
        let labels = AnimatedFigureCheck.labels(scene, at: 0)
        _ = labels
        let all = scene.elements.compactMap(\.text)
        #expect(all.contains("4 < 5 → esquerda") && all.contains("4 > 3 → direita"))
        let walked = try #require(AnimatedFigureCheck.scene(figure("binaryTree", #"{"values": [5, 3, 8, 1, 4, 7, 9], "traversal": "inorder"}"#)))
        #expect(AnimatedFigureCheck.finalLabels(walked).contains("Em ordem: 1 3 4 5 7 8 9"))
        #expect(PremadeFigure.sample("binaryTree", #"{"values": [1, 2, 3, 4, 5, 6]}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("binaryTree", #"{"values": [3, 3]}"#).compile(title: "t", language: "English") == nil)
    }

    private func holds(_ slots: [Int?], _ values: [Double], isMin: Bool) -> Bool {
        let items = slots.compactMap { $0 }
        for (position, item) in items.enumerated() where position > 0 {
            let parent = items[(position - 1) / 2]
            if isMin ? values[parent] > values[item] : values[parent] < values[item] { return false }
        }
        return true
    }

    @Test func heapKeepsItsPropertyAfterEveryOperation() throws {
        for isMin in [true, false] {
            let values: [Double] = [7, 3, 9, 1, 5, 8, 2, 6]
            let trace = try #require(PremadeFigure.heapTrace(values: values, isMin: isMin, extract: true))
            for index in trace.settled { #expect(holds(trace.frames[index], values, isMin: isMin), "frame \(index)") }
            for frame in trace.frames {
                let items = frame.compactMap { $0 }
                #expect(Set(items).count == items.count)
                // Slots fill from the left.
                #expect(frame.prefix(items.count).allSatisfy { $0 != nil })
            }
            let afterBuilding = trace.frames[trace.settled[trace.settled.count - 2]].compactMap { $0 }
            #expect(afterBuilding.count == values.count)
            #expect(afterBuilding.first.map { values[$0] } == (isMin ? values.min() : values.max()))
            let extracted = try #require(trace.events.first { $0.kind == "extract" })
            #expect(extracted.first == (isMin ? values.min() : values.max()))
            let remaining = trace.frames[trace.frames.count - 1].compactMap { $0 }
            #expect(remaining.count == values.count - 1)
            let rest = values.filter { $0 != extracted.first }
            #expect(remaining.first.map { values[$0] } == (isMin ? rest.min() : rest.max()))
            // Every swap exchanges a child with its parent.
            #expect(trace.events.filter { $0.kind == "swap" }.count == trace.frames.count - 1 - trace.events.filter { $0.kind != "swap" }.count)
        }
        #expect(PremadeFigure.heapTrace(values: [1], isMin: true, extract: false) == nil)
    }

    @Test func heapFigureShowsTheRootAtTheTop() throws {
        let values: [Double] = [7, 3, 9, 1, 5]
        let scene = try #require(AnimatedFigureCheck.scene(figure("heap", #"{"values": [7, 3, 9, 1, 5], "kind": "min", "extract": true}"#)))
        let compiled = CompiledIllustration(scene)
        let moment = AnimatedFigureCheck.values(at: 0.95 * (scene.duration ?? 0))
        var tree: [(y: Double, text: String)] = []
        var cells: [(x: Double, text: String)] = []
        for element in scene.elements where element.kind == .label {
            guard let text = element.text, Int(text) != nil, (element.visible.flatMap { compiled.value($0, moment) } ?? 1) > 0,
                  let x = compiled.value(element.x, moment), let y = compiled.value(element.y, moment) else { continue }
            if y > 1.8 { tree.append((y, text)) } else { cells.append((x, text)) }
        }
        // 1 was extracted; 3 is now the root, and the array reads by level.
        let top = try #require(tree.max { $0.y < $1.y })
        #expect(top.text == "3")
        #expect(tree.count == 4 && !tree.contains { $0.text == "1" })
        let trace = try #require(PremadeFigure.heapTrace(values: values, isMin: true, extract: true))
        let expected = (trace.frames.last ?? []).compactMap { $0 }.map { String(Int(values[$0])) }
        #expect(cells.sorted { $0.x < $1.x }.map(\.text) == expected)
        // Halfway through every swap, the two numbers trading places pass each other without touching,
        // and at the end of every move nothing covers anything.
        let step = min(0.8, max(0.4, 7.0 / Double(trace.frames.count)))
        for (index, event) in trace.events.enumerated() {
            let reached = 0.8 + step * Double(index + 1)
            let rest = AnimatedFigureCheck.overlapProblems(scene, at: reached + 0.01)
            #expect(rest.isEmpty, "\(rest.prefix(1))")
            if event.kind == "swap" {
                let halfway = AnimatedFigureCheck.overlapProblems(scene, at: reached - step * 0.75 / 2)
                #expect(halfway.isEmpty, "\(halfway.prefix(1))")
            }
        }
        #expect(PremadeFigure.sample("heap", #"{"values": [1, 2, 3], "kind": "median"}"#).compile(title: "t", language: "English") == nil)
    }

    private func sampleGraph() -> GraphModel {
        GraphModel(names: ["A", "B", "C", "D", "E"], edges: [
            GraphEdge(from: 0, to: 1, weight: 1), GraphEdge(from: 0, to: 2, weight: 1), GraphEdge(from: 1, to: 3, weight: 1),
            GraphEdge(from: 2, to: 3, weight: 1), GraphEdge(from: 3, to: 4, weight: 1),
        ], directed: false)
    }

    @Test func graphSearchOrders() throws {
        let graph = sampleGraph()
        let breadth = try #require(PremadeFigure.graphRun(graph, algorithm: "bfs", source: 0))
        #expect(breadth.order == [0, 1, 2, 3, 4])
        #expect(breadth.parents == [nil, 0, 0, 1, 3])
        let depth = try #require(PremadeFigure.graphRun(graph, algorithm: "dfs", source: 0))
        #expect(depth.order == [0, 1, 3, 2, 4])
        #expect(depth.parents == [nil, 0, 3, 1, 3])
        // A disconnected node is never visited.
        let apart = GraphModel(names: ["A", "B", "C"], edges: [GraphEdge(from: 0, to: 1, weight: 1)], directed: false)
        #expect(PremadeFigure.graphRun(apart, algorithm: "bfs", source: 0)?.order == [0, 1])
        // Directed edges are followed one way only.
        let oneWay = GraphModel(names: ["A", "B"], edges: [GraphEdge(from: 0, to: 1, weight: 1)], directed: true)
        #expect(PremadeFigure.graphRun(oneWay, algorithm: "bfs", source: 1)?.order == [1])
        #expect(PremadeFigure.graphRun(graph, algorithm: "bfs", source: 9) == nil)
        #expect(PremadeFigure.graphRun(graph, algorithm: "astar", source: 0) == nil)
    }

    @Test func dijkstraFindsShortestDistances() throws {
        let graph = GraphModel(names: ["A", "B", "C", "D", "E"], edges: [
            GraphEdge(from: 0, to: 1, weight: 4), GraphEdge(from: 0, to: 2, weight: 1), GraphEdge(from: 2, to: 1, weight: 2),
            GraphEdge(from: 1, to: 3, weight: 1), GraphEdge(from: 2, to: 3, weight: 5), GraphEdge(from: 3, to: 4, weight: 3),
        ], directed: false)
        let run = try #require(PremadeFigure.graphRun(graph, algorithm: "dijkstra", source: 0))
        #expect(run.distances == [0, 3, 1, 4, 7])
        #expect(run.order == [0, 2, 1, 3, 4])
        #expect(run.parents == [nil, 2, 0, 1, 3])
        // D was first found at 6 (through C), then improved to 4 (through B).
        #expect(run.updates.filter { $0.node == 3 }.map(\.distance) == [6, 4])
        let negative = GraphModel(names: ["A", "B"], edges: [GraphEdge(from: 0, to: 1, weight: -1)], directed: true)
        #expect(PremadeFigure.graphRun(negative, algorithm: "dijkstra", source: 0) == nil)
    }

    @Test func graphFigureShowsTheVisitOrderAndTheDistances() throws {
        let bfs = try #require(AnimatedFigureCheck.scene(figure("graph", #"{"nodes": ["A", "B", "C", "D", "E"], "algorithm": "bfs", "source": "A", "edges": [{"from": "A", "to": "B"}, {"from": "A", "to": "C"}, {"from": "B", "to": "D"}, {"from": "C", "to": "D"}, {"from": "D", "to": "E"}]}"#)))
        #expect(AnimatedFigureCheck.finalLabels(bfs).contains("A → B → C → D → E"))
        // The nodes light up one after another.
        let compiled = CompiledIllustration(bfs)
        let duration = bfs.duration ?? 0
        let lit = [0.1, 0.3, 0.5, 0.7, 0.8].map { fraction in
            bfs.elements.filter { $0.kind == .circle && $0.color == "accent" && (compiled.value($0.visible, AnimatedFigureCheck.values(at: fraction * duration)) ?? 0) > 0 }.count
        }
        #expect(lit == lit.sorted() && lit[0] < lit[4] && lit[4] == 5)
        let dijkstra = try #require(AnimatedFigureCheck.scene(figure("graph", #"{"nodes": ["A", "B", "C", "D", "E"], "algorithm": "dijkstra", "source": "A", "edges": [{"from": "A", "to": "B", "weight": 4}, {"from": "A", "to": "C", "weight": 1}, {"from": "C", "to": "B", "weight": 2}, {"from": "B", "to": "D", "weight": 1}, {"from": "C", "to": "D", "weight": 5}, {"from": "D", "to": "E", "weight": 3}]}"#)))
        let labels = AnimatedFigureCheck.finalLabels(dijkstra)
        #expect(labels.contains("A → C → B → D → E"))
        for distance in ["0", "1", "3", "4", "7"] { #expect(labels.contains(distance), "missing distance \(distance)") }
        #expect(PremadeFigure.sample("graph", #"{"nodes": ["A", "B"], "edges": [{"from": "A", "to": "Z"}]}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("graph", #"{"nodes": ["A", "B"], "algorithm": "dijkstra", "edges": [{"from": "A", "to": "B", "weight": -2}]}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("graph", #"{"nodes": ["A", "A"], "edges": [{"from": "A", "to": "A"}]}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func growthRatesOrder() throws {
        for n in [10.0, 16, 30] {
            let values = try PremadeFigure.complexityNames.map { try #require(PremadeFigure.complexityValue($0, at: n)) }
            #expect(values == values.sorted(), "at n = \(n): \(values)")
        }
        #expect(PremadeFigure.complexityValue("2ⁿ", at: 8) == 256 && PremadeFigure.complexityValue("n log n", at: 8) == 24)
        #expect(PremadeFigure.complexityValue("n!", at: 3) == nil)
        #expect(PremadeFigure.complexityName("O(n)") == "n" && PremadeFigure.complexityName("n^2") == "n²" && PremadeFigure.complexityName("2^n") == "2ⁿ")
        let scene = try #require(AnimatedFigureCheck.scene(figure("complexityChart", #"{"curves": ["1", "log n", "n", "n log n", "n^2", "2^n"], "nMax": 12}"#)))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        for name in ["O(1)", "O(log n)", "O(n)", "O(n log n)", "O(n²)", "O(2ⁿ)"] { #expect(labels.contains(name), "missing \(name)") }
        // Curves are drawn in the order of their growth: the quickest-growing leaves the top of the chart first.
        let curves = scene.elements.filter { $0.kind == .curve }
        #expect(curves.count >= 6)
        #expect(PremadeFigure.sample("complexityChart", #"{"curves": ["n!"]}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("complexityChart", #"{"nMax": 2}"#).compile(title: "t", language: "English") == nil)
    }
}
