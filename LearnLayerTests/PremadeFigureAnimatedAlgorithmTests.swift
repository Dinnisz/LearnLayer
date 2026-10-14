import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor struct PremadeFigureAlgorithmTests {
    private func figure(_ type: String, _ json: String) -> PremadeFigure { PremadeFigure.sample(type, json) }

    /// The numbers every moment of a sort rearranges: slot → bar.
    private func inversions(_ values: [Double]) -> Int {
        var count = 0
        for i in values.indices { for j in values.indices where j > i && values[i] > values[j] { count += 1 } }
        return count
    }

    @Test func everySortEndsSortedAndOnlyEverPermutes() throws {
        let samples: [[Double]] = [[5, 2, 8, 1, 9, 3], [3, 1, 2], [9, 8, 7, 6, 5, 4, 3], [4, 4, 1, 3, 1], [2, 1], [6, 2, 9, 2, 7, 1, 8, 3, 5]]
        for algorithm in ["bubble", "insertion", "merge", "quick"] {
            for values in samples {
                let snapshots = try #require(PremadeFigure.sortSnapshots(values: values, algorithm: algorithm), "\(algorithm) \(values)")
                for snapshot in snapshots { #expect(snapshot.sorted() == Array(0..<values.count)) }
                for (before, after) in zip(snapshots, snapshots.dropFirst()) { #expect(before != after) }
                #expect(snapshots[0] == Array(0..<values.count))
                let finished = snapshots[snapshots.count - 1].map { values[$0] }
                #expect(finished == values.sorted(), "\(algorithm) \(values) ended as \(finished)")
            }
        }
        // Bubble and insertion sort make exactly one swap per inversion.
        for values in samples {
            let expected = inversions(values) + 1
            #expect(PremadeFigure.sortSnapshots(values: values, algorithm: "bubble")?.count == expected)
            #expect(PremadeFigure.sortSnapshots(values: values, algorithm: "insertion")?.count == expected)
        }
        #expect(PremadeFigure.sortSnapshots(values: [1, 2, 3], algorithm: "bubble") == nil)
        #expect(PremadeFigure.sortSnapshots(values: [3, 1, 2], algorithm: "heap") == nil)
        // Insertion sort moves only neighbours.
        let steps = try #require(PremadeFigure.sortSnapshots(values: [4, 3, 2, 1], algorithm: "insertion"))
        for (before, after) in zip(steps, steps.dropFirst()) {
            let moved = before.indices.filter { before[$0] != after[$0] }
            #expect(moved.count == 2 && moved[1] - moved[0] == 1)
        }
    }

    @Test func barsEndInOrderAndMoveToGetThere() throws {
        for algorithm in ["bubble", "insertion", "merge", "quick"] {
            let json = #"{"values": [5, 2, 8, 1, 9, 3, 7], "algorithm": "\#(algorithm)"}"#
            let scene = try #require(AnimatedFigureCheck.scene(figure("arrayBars", json)))
            let compiled = CompiledIllustration(scene)
            let bars = scene.elements.filter { $0.kind == .rect && $0.color == "accent" }
            #expect(bars.count == 7)
            func heightsLeftToRight(at time: Double) -> [Double] {
                let values = AnimatedFigureCheck.values(at: time)
                return bars.compactMap { bar -> (Double, Double)? in
                    guard let x = compiled.value(bar.x, values), let h = compiled.value(bar.h, values) else { return nil }
                    return (x, h)
                }.sorted { $0.0 < $1.0 }.map { $0.1 }
            }
            let finish = heightsLeftToRight(at: 0.95 * (scene.duration ?? 0))
            #expect(finish == finish.sorted(), "\(algorithm) bars end as \(finish)")
            let start = heightsLeftToRight(at: 0)
            #expect(start != start.sorted())
            // Mid-way, some bar is between slots: the swap is animated, not a jump.
            var between = false
            let slot = 8.4 / 7
            for fraction in stride(from: 0.05, through: 0.75, by: 0.01) {
                let values = AnimatedFigureCheck.values(at: fraction * (scene.duration ?? 0))
                for bar in bars {
                    guard let x = compiled.value(bar.x, values) else { continue }
                    let offset = (x - 0.8 - slot * 0.15).truncatingRemainder(dividingBy: slot)
                    if abs(offset) > 0.1 * slot && abs(offset) < 0.9 * slot { between = true }
                }
            }
            #expect(between, "\(algorithm) never shows a bar in motion")
        }
        #expect(PremadeFigure.sample("arrayBars", #"{"values": [1, 2, 3, 4]}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("arrayBars", #"{"values": [3, -1, 2]}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func binarySearchHalvesTheRange() throws {
        let values: [Double] = [1, 3, 5, 7, 9, 11, 13]
        let hit = PremadeFigure.binarySearchTrace(values, target: 11)
        #expect(hit.steps == [PremadeFigure.BinarySearchStep(low: 0, high: 6, middle: 3), PremadeFigure.BinarySearchStep(low: 4, high: 6, middle: 5)])
        #expect(hit.found == 5)
        let miss = PremadeFigure.binarySearchTrace(values, target: 4)
        #expect(miss.found == nil)
        #expect(miss.steps.last.map { $0.low == $0.high } == true)
        #expect(miss.steps.count <= 3)
        let first = PremadeFigure.binarySearchTrace(values, target: 1)
        #expect(first.found == 0 && first.steps.count == 3)
        let scene = try #require(AnimatedFigureCheck.scene(figure("binarySearch", #"{"values": [1, 3, 5, 7, 9, 11, 13, 15], "target": 11}"#)))
        #expect(AnimatedFigureCheck.finalLabels(scene).contains("Encontrado no índice 5 em 2 passos"))
        let notFound = try #require(AnimatedFigureCheck.scene(figure("binarySearch", #"{"values": [1, 3, 5, 7], "target": 4}"#)))
        #expect(AnimatedFigureCheck.finalLabels(notFound).contains("4 não está na lista"))
        // Each step's comparison is written out.
        let duration = scene.duration ?? 0
        let early = AnimatedFigureCheck.labels(scene, at: 0.2 * duration)
        #expect(early.contains("mid = 3: 7 < 11 → procurar à direita"))
        #expect(PremadeFigure.sample("binarySearch", #"{"values": [3, 1, 2, 5], "target": 1}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func linkedListOperations() throws {
        #expect(PremadeFigure.linkedListAfter(["1", "2", "3"], operation: "insert", index: 1, value: "9") == ["1", "9", "2", "3"])
        #expect(PremadeFigure.linkedListAfter(["1", "2", "3"], operation: "insert", index: 3, value: "9") == ["1", "2", "3", "9"])
        #expect(PremadeFigure.linkedListAfter(["1", "2", "3"], operation: "delete", index: 0, value: nil) == ["2", "3"])
        #expect(PremadeFigure.linkedListAfter(["1", "2", "3"], operation: "delete", index: 3, value: nil) == nil)
        #expect(PremadeFigure.linkedListAfter(["1"], operation: "insert", index: 0, value: nil) == nil)
        #expect(PremadeFigure.linkedListAfter(["1", "2"], operation: "traverse", index: 0, value: nil) == ["1", "2"])
        func finish(_ json: String) throws -> (order: [String], arrows: Int) {
            let scene = try #require(AnimatedFigureCheck.scene(figure("linkedList", json)))
            let compiled = CompiledIllustration(scene)
            let values = AnimatedFigureCheck.values(at: 0.95 * (scene.duration ?? 0))
            let nodes = scene.elements.filter { element in
                guard element.kind == .label, let text = element.text, Int(text) != nil else { return false }
                return (element.visible.flatMap { compiled.value($0, values) } ?? 1) > 0
            }
            let order = nodes.compactMap { node -> (Double, String)? in
                guard let x = compiled.value(node.x, values), let text = node.text else { return nil }
                return (x, text)
            }.sorted { $0.0 < $1.0 }.map { $0.1 }
            let arrows = scene.elements.filter { $0.kind == .arrow && (($0.visible.flatMap { compiled.value($0, values) }) ?? 1) > 0 }.count
            return (order, arrows)
        }
        let inserted = try finish(#"{"values": [4, 7, 2], "operation": "insert", "index": 1, "value": 9}"#)
        #expect(inserted.order == ["4", "9", "7", "2"] && inserted.arrows == 5)
        let removed = try finish(#"{"values": [4, 7, 2, 8], "operation": "delete", "index": 1}"#)
        #expect(removed.order == ["4", "2", "8"] && removed.arrows == 4)
        let walked = try finish(#"{"values": [4, 7, 2], "operation": "traverse"}"#)
        #expect(walked.order == ["4", "7", "2"] && walked.arrows == 4)
        #expect(PremadeFigure.sample("linkedList", #"{"values": [1, 2], "operation": "insert", "index": 5, "value": 3}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("linkedList", #"{"values": [], "operation": "traverse"}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func stacksAreLastInFirstOutAndQueuesFirstInFirstOut() throws {
        let stack = try #require(PremadeFigure.simulateStackQueue(kind: "stack", operations: ["push 1", "push 2", "pop", "push 3"]))
        #expect(stack.states == [[], ["1"], ["1", "2"], ["1"], ["1", "3"]])
        #expect(stack.captions == ["push(1)", "push(2)", "pop()", "push(3)"])
        let queue = try #require(PremadeFigure.simulateStackQueue(kind: "queue", operations: ["enqueue 1", "enqueue 2", "enqueue 3", "dequeue"]))
        #expect(queue.states.last == ["2", "3"])
        #expect(PremadeFigure.simulateStackQueue(kind: "stack", operations: ["pop"]) == nil)
        #expect(PremadeFigure.simulateStackQueue(kind: "queue", operations: ["push 1"]) == nil)
        #expect(PremadeFigure.simulateStackQueue(kind: "deque", operations: ["push 1"]) == nil)
        #expect(PremadeFigure.simulateStackQueue(kind: "stack", operations: (0..<7).map { "push \($0)" }) == nil)
        func order(_ json: String, by axis: (Illustration.Element, CompiledIllustration, [String: Double]) -> Double?) throws -> [String] {
            let scene = try #require(AnimatedFigureCheck.scene(figure("stackQueue", json)))
            let compiled = CompiledIllustration(scene)
            let values = AnimatedFigureCheck.values(at: 0.95 * (scene.duration ?? 0))
            let items = scene.elements.compactMap { element -> (Double, String)? in
                guard element.kind == .label, let text = element.text, Int(text) != nil,
                      (element.visible.flatMap { compiled.value($0, values) } ?? 1) > 0, let position = axis(element, compiled, values) else { return nil }
                return (position, text)
            }
            return items.sorted { $0.0 < $1.0 }.map { $0.1 }
        }
        let bottomUp = try order(#"{"kind": "stack", "operations": ["push 3", "push 8", "push 5", "pop", "push 1"]}"#) { element, compiled, values in
            compiled.value(element.y, values)
        }
        #expect(bottomUp == ["3", "8", "1"])
        let frontBack = try order(#"{"kind": "queue", "operations": ["enqueue 3", "enqueue 8", "enqueue 5", "dequeue", "enqueue 1"]}"#) { element, compiled, values in
            compiled.value(element.x, values)
        }
        #expect(frontBack == ["8", "5", "1"])
    }

    @Test func hashTableChainsCollisions() throws {
        let buckets = PremadeFigure.hashBuckets(keys: [12, 7, 22, 3, 17, 8], size: 5)
        #expect(buckets == [[], [], [12, 7, 22, 17], [3, 8], []])
        #expect(PremadeFigure.hashBuckets(keys: [-3, 2, 7], size: 5)[2] == [-3, 2, 7])
        #expect(PremadeFigure.hashBuckets(keys: [1, 4, 7, 2], size: 3) == [[], [1, 4, 7], [2]])
        let scene = try #require(AnimatedFigureCheck.scene(figure("hashTable", #"{"size": 5, "keys": [12, 7, 22, 3, 17, 8]}"#)))
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: 0.95 * (scene.duration ?? 0))
        // Entries sit in the row of their bucket, in order along it.
        var rows: [Double: [(Double, String)]] = [:]
        for element in scene.elements where element.kind == .label {
            guard let text = element.text, Int(text) != nil, (element.visible.flatMap { compiled.value($0, values) } ?? 1) > 0,
                  let x = compiled.value(element.x, values), let y = compiled.value(element.y, values), x > 2.5 else { continue }
            rows[y, default: []].append((x, text))
        }
        let chains = rows.keys.sorted(by: >).map { y in rows[y, default: []].sorted { $0.0 < $1.0 }.map { $0.1 } }
        #expect(chains == [["12", "7", "22", "17"], ["3", "8"]])
        #expect(PremadeFigure.sample("hashTable", #"{"size": 2, "keys": [1, 2]}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("hashTable", #"{"size": 5, "keys": [1.5, 2]}"#).compile(title: "t", language: "English") == nil)
    }
}
