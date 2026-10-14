import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor struct PremadeFlowchartTests {
    private func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }

    @Test func summingRunsTheLoopAndAddsOneToN() throws {
        for n in 1...6 {
            let program = try #require(PremadeFigure.flowProgram(named: "sum", n: n, a: 0, b: 0))
            let steps = try #require(program.trace())
            #expect(steps.last?.values["s"] == n * (n + 1) / 2, "n = \(n)")
            #expect(steps.first { $0.written != nil }?.written == String(n * (n + 1) / 2))
            // Start, the set-up, n + 1 tests, n times two boxes, the output and the end.
            #expect(steps.count == 3 * n + 5, "n = \(n)")
            #expect(steps.filter { $0.node == 2 }.count == n + 1)
            #expect(steps.filter { $0.node == 2 }.map { $0.outcome } == Array(repeating: true, count: n).map { Optional($0) } + [false])
        }
    }

    @Test func factorialMultipliesInsteadOfAdding() throws {
        let known = [1: 1, 2: 2, 3: 6, 4: 24, 5: 120, 6: 720]
        for (n, factorial) in known {
            let steps = try #require(PremadeFigure.flowProgram(named: "factorial", n: n, a: 0, b: 0)?.trace())
            #expect(steps.last?.values["f"] == factorial, "\(n)!")
        }
    }

    @Test func euclidFindsTheGreatestCommonDivisor() throws {
        for (a, b) in [(48, 18), (17, 5), (55, 34), (12, 12), (7, 1), (1, 7), (99, 66), (60, 45)] {
            let program = try #require(PremadeFigure.flowProgram(named: "gcd", n: 0, a: a, b: b))
            let steps = try #require(program.trace(), "\(a), \(b)")
            #expect(steps.last?.values["a"] == gcd(a, b), "gcd(\(a), \(b))")
            #expect(steps.first { $0.written != nil }?.written == String(gcd(a, b)))
            // Every remainder is smaller than the divisor it was taken with.
            for (index, step) in steps.enumerated() where step.node == 2 {
                #expect((step.values["r"] ?? 0) < (steps[index - 1].values["b"] ?? 0))
            }
        }
        let steps = try #require(PremadeFigure.flowProgram(named: "gcd", n: 0, a: 48, b: 18)?.trace())
        let remainders = steps.filter { $0.node == 2 }.map { $0.values["r"] }
        #expect(remainders == [12, 6, 0])
        #expect(steps.count == 16)
    }

    @Test func parityTakesTheOneBranchOrTheOther() throws {
        let odd = try #require(PremadeFigure.flowProgram(named: "parity", n: 7, a: 0, b: 0)?.trace())
        #expect(odd.map(\.node) == [0, 1, 3, 4])
        #expect(odd[1].outcome == false)
        #expect(odd[2].written == "ímpar")
        let even = try #require(PremadeFigure.flowProgram(named: "parity", n: 8, a: 0, b: 0)?.trace())
        #expect(even.map(\.node) == [0, 1, 2, 4])
        #expect(even[1].outcome == true)
        #expect(even[2].written == "par")
        let zero = try #require(PremadeFigure.flowProgram(named: "parity", n: 0, a: 0, b: 0)?.trace())
        #expect(zero[1].outcome == true)
    }

    @Test func everyStepFollowsAnArrowOfTheFlowchart() throws {
        let programs: [(String, Int, Int, Int)] = [("sum", 5, 0, 0), ("factorial", 3, 0, 0), ("gcd", 0, 30, 12), ("parity", 9, 0, 0)]
        for (name, n, a, b) in programs {
            let program = try #require(PremadeFigure.flowProgram(named: name, n: n, a: a, b: b))
            let steps = try #require(program.trace())
            #expect(steps.first?.node == 0)
            #expect(program.nodes[steps.last?.node ?? 0].shape == .terminator)
            for index in 0..<(steps.count - 1) {
                let edge = try #require(steps[index].edge)
                #expect(program.edges[edge].from == steps[index].node)
                #expect(program.edges[edge].to == steps[index + 1].node)
                // A decision takes the arrow named for its outcome.
                if program.nodes[steps[index].node].shape == .decision {
                    #expect(program.edges[edge].branch == steps[index].outcome)
                }
            }
            // Arrows start and end on the borders of their boxes.
            for edge in program.edges {
                let from = program.nodes[edge.from], to = program.nodes[edge.to]
                let start = try #require(edge.path.first), end = try #require(edge.path.last)
                #expect(abs(start.x - from.centre.x) <= from.width / 2 + 1e-9 && abs(start.y - from.centre.y) <= from.height / 2 + 1e-9)
                #expect(abs(end.x - to.centre.x) <= to.width / 2 + 1e-9 && abs(end.y - to.centre.y) <= to.height / 2 + 1e-9)
            }
        }
    }

    @Test func aRunawayLoopIsNotDrawn() {
        // Euclid on large inputs would be fine; a program that never ends would not be: the limit is on the trace.
        #expect(PremadeFigure.flowProgram(named: "sum", n: 6, a: 0, b: 0)?.trace(limit: 10) == nil)
        #expect(PremadeFigure.flowProgram(named: "sum", n: 7, a: 0, b: 0) == nil)
        #expect(PremadeFigure.flowProgram(named: "gcd", n: 0, a: 0, b: 5) == nil)
        #expect(PremadeFigure.flowProgram(named: "gcd", n: 0, a: 100, b: 5) == nil)
    }

    /// The text shown in each variable's cell when step `index` (1-based) has finished.
    private func table(_ scene: Illustration, at step: Int) throws -> [String: String] {
        let playback = try #require(scene.stepPlayback)
        let labels = Batch4Check.shownLabels(scene, at: playback.boundaries[step])
        var result: [String: String] = [:]
        for name in labels.filter({ abs($0.y - 4.75) < 0.001 }) {
            let cell = try #require(labels.first { abs($0.y - 4.2) < 0.001 && abs($0.x - name.x) < 0.001 }, "no cell under \(name.text)")
            result[name.text] = cell.text
        }
        return result
    }

    @Test func theVariableTableAndTheCaptionFollowEachStep() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("flowchart", #"{"program": "sum", "n": 4}"#)))
        let steps = try #require(PremadeFigure.flowProgram(named: "sum", n: 4, a: 0, b: 0)?.trace())
        let playback = try #require(scene.stepPlayback)
        #expect(playback.stepCount == steps.count + 1)
        for (index, step) in steps.enumerated() {
            let shown = try table(scene, at: index + 1)
            #expect(shown["n"] == "4")
            for name in ["s", "i"] {
                #expect(shown[name] == (step.values[name].map { String($0) } ?? "?"), "step \(index + 1): \(name)")
            }
            let labels = Batch4Check.shownLabels(scene, at: playback.boundaries[index + 1]).map(\.text)
            #expect(labels.contains("Passo \(index + 1) de \(steps.count)"))
        }
        // Before the first step nothing is lit but the variables already hold the input.
        #expect(try table(scene, at: 0)["n"] == "4")
        #expect(try table(scene, at: 0)["s"] == "?")
        let third = Batch4Check.shownLabels(scene, at: playback.boundaries[3]).map(\.text)
        #expect(third.contains("3. i ≤ n ?  →  1 ≤ 4: sim"))
        let last = Batch4Check.shownLabels(scene, at: playback.boundaries[playback.stepCount - 1]).map(\.text)
        #expect(last.contains("Saída: 10"))
        #expect(last.contains("17. Fim"))
    }

    @Test func theLitBoxIsTheOneBeingRun() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("flowchart", #"{"program": "gcd", "a": 48, "b": 18}"#)))
        let program = try #require(PremadeFigure.flowProgram(named: "gcd", n: 0, a: 48, b: 18))
        let steps = try #require(program.trace())
        let playback = try #require(scene.stepPlayback)
        for (index, step) in steps.enumerated() {
            let lit = Batch4Check.shownElements(scene, kind: .rect, at: playback.boundaries[index + 1]).filter { $0.color == "accent" }
            let litLines = Batch4Check.shownElements(scene, kind: .line, at: playback.boundaries[index + 1]).filter { $0.color == "accent" }
            let node = program.nodes[step.node]
            switch node.shape {
            case .process, .terminator:
                // The box itself, and the cell of any variable that changed.
                let boxes = lit.filter { element in
                    guard let x = Batch4Check.number(element.x, scene), let w = Batch4Check.number(element.w, scene),
                          let y = Batch4Check.number(element.y, scene) else { return false }
                    return abs(x + w / 2 - node.centre.x) < 0.001 && abs(y + node.height / 2 - node.centre.y) < 0.001
                }
                #expect(boxes.count == 1, "step \(index + 1)")
            case .decision, .output:
                #expect(litLines.count >= 4, "step \(index + 1)")
            }
        }
    }

    @Test func theOutputBoxAppearsOnlyWhenTheAnswerIsWritten() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("flowchart", #"{"program": "parity", "n": 7}"#)))
        let playback = try #require(scene.stepPlayback)
        let before = Batch4Check.shownLabels(scene, at: playback.boundaries[2]).map(\.text)
        #expect(!before.contains { $0.hasPrefix("Saída") })
        let after = Batch4Check.shownLabels(scene, at: playback.boundaries[3]).map(\.text)
        #expect(after.contains("Saída: ímpar"))
    }

    @Test func choosingAnotherProgramStartsFromItsOwnInputs() throws {
        let figure = PremadeFigure.sample("flowchart", #"{"program": "parity", "n": 20}"#)
        let scene = try #require(Batch4Check.compile(figure))
        #expect(scene.parameters?.map(\.name) == ["program", "n"])
        // The slider view hands over every slider value, among them n = 20, which a sum cannot take.
        let moved = figure.mergingParameters(["program": 0, "n": 20])
        #expect(moved.params["n"] == nil)
        let sum = try #require(Batch4Check.compile(moved))
        #expect(Batch4Check.finalShown(sum).map(\.text).contains("Soma 1 + 2 + … + n"))
        let gcd = try #require(Batch4Check.compile(figure.mergingParameters(["program": 2, "n": 20])))
        #expect(gcd.parameters?.map(\.name) == ["program", "a", "b"])
        // Keeping the same program keeps the number.
        let same = figure.mergingParameters(["program": 3, "n": 12])
        #expect(same.params["n"] == .number(12))
    }

    @Test func englishUsesItsOwnWords() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("flowchart", #"{"program": "sum", "n": 2}"#), language: "English"))
        let labels = Batch4Check.finalShown(scene).map(\.text)
        #expect(labels.contains("Start") && labels.contains("End") && labels.contains("print s"))
        #expect(labels.contains("Output: 3"))
    }
}

@Suite @MainActor struct PremadeArrayLoopTests {
    @Test func sumKeepsARunningTotal() throws {
        let run = try #require(PremadeFigure.arrayLoopRun(task: "sum", values: [4, 7, 2, 9, 5], k: 0, target: 0))
        #expect(run.passes.map(\.accumulator) == [4, 11, 13, 22, 27])
        #expect(run.result == 27)
        #expect(run.passes.map(\.index) == [0, 1, 2, 3, 4])
    }

    @Test func maxKeepsTheBestSoFarAndWhereItIs() throws {
        let run = try #require(PremadeFigure.arrayLoopRun(task: "max", values: [4, 7, 2, 9, 5], k: 0, target: 0))
        #expect(run.passes.map(\.accumulator) == [4, 7, 7, 9, 9])
        #expect(run.passes.map(\.test) == [nil, true, false, true, false])
        #expect(run.result == 9 && run.answerIndex == 3)
        // The first of equal maxima wins, since the test is strict.
        let tie = try #require(PremadeFigure.arrayLoopRun(task: "max", values: [9, 3, 9], k: 0, target: 0))
        #expect(tie.answerIndex == 0)
        let negative = try #require(PremadeFigure.arrayLoopRun(task: "max", values: [-5, -2, -9], k: 0, target: 0))
        #expect(negative.result == -2 && negative.answerIndex == 1)
    }

    @Test func countTestsEveryElementAgainstK() throws {
        let run = try #require(PremadeFigure.arrayLoopRun(task: "count", values: [4, 7, 2, 9, 5, 6], k: 5, target: 0))
        #expect(run.passes.map(\.test) == [false, true, false, true, false, true])
        #expect(run.passes.map(\.accumulator) == [0, 1, 1, 2, 2, 3])
        #expect(run.result == 3)
    }

    @Test func searchStopsAtTheFirstMatchOrRunsOffTheEnd() throws {
        let found = try #require(PremadeFigure.arrayLoopRun(task: "search", values: [4, 7, 2, 9, 5, 9], k: 0, target: 9))
        #expect(found.passes.count == 4)
        #expect(found.result == 3 && found.answerIndex == 3)
        #expect(found.passes.map(\.test) == [false, false, false, true])
        let missing = try #require(PremadeFigure.arrayLoopRun(task: "search", values: [4, 7, 2], k: 0, target: 11))
        #expect(missing.passes.count == 3)
        #expect(missing.result == nil && missing.answerIndex == nil)
    }

    /// The trace table of a scene: the cell texts by row name (from the row labels at x = 1.15), in column order.
    private func traceTable(_ scene: Illustration) -> [String: [String]] {
        let labels = Batch4Check.finalShown(scene)
        var result: [String: [String]] = [:]
        for name in labels.filter({ abs($0.x - 1.15) < 0.001 && $0.y < 3 }) {
            result[name.text] = labels.filter { abs($0.y - name.y) < 0.001 && $0.x > 1.2 }.sorted { $0.x < $1.x }.map(\.text)
        }
        return result
    }

    @Test func theTraceTableHasOneColumnPerPassUnderItsCell() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("arrayLoop", #"{"task": "sum", "values": [4, 7, 2, 9, 5]}"#)))
        let table = traceTable(scene)
        #expect(table["i"] == ["0", "1", "2", "3", "4"])
        #expect(table["a[i]"] == ["4", "7", "2", "9", "5"])
        #expect(table["soma"] == ["4", "11", "13", "22", "27"])
        #expect(Batch4Check.finalShown(scene).map(\.text).contains("soma = 27"))
        // Each column of the table sits under its cell of the array.
        let labels = Batch4Check.finalShown(scene)
        let array = labels.filter { abs($0.y - 4.1) < 0.001 && $0.x > 1.2 }.sorted { $0.x < $1.x }
        let first = labels.filter { abs($0.y - 2.75) < 0.001 && $0.x > 1.2 }.sorted { $0.x < $1.x }
        #expect(array.map(\.x) == first.map(\.x))
        #expect(array.map(\.text) == ["4", "7", "2", "9", "5"])
    }

    @Test func thePointerIsOverTheCellBeingProcessed() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("arrayLoop", #"{"task": "max", "values": [4, 7, 2, 9, 5]}"#)))
        let pointer = try #require(scene.elements.first { $0.kind == .arrow })
        // 5 columns of width 1 start at 1.2 + (8 − 5) / 2.
        for pass in 0..<5 {
            let time = 1.0 + 1.1 * Double(pass) + 0.05
            let x = try #require(Batch4Check.number(pointer.x, scene, at: time))
            #expect(abs(x - (2.7 + Double(pass) + 0.5)) < 1e-6, "pass \(pass)")
        }
    }

    @Test func eachTaskShowsItsOwnRowsAndAnswer() throws {
        let max = try #require(Batch4Check.compile(PremadeFigure.sample("arrayLoop", #"{"task": "max", "values": [4, 7, 2, 9, 5]}"#)))
        #expect(traceTable(max)["máx"] == ["4", "7", "7", "9", "9"])
        #expect(traceTable(max)["> máx"] == ["–", "V", "F", "V", "F"])
        #expect(Batch4Check.finalShown(max).map(\.text).contains("máximo = 9 (índice 3)"))
        let count = try #require(Batch4Check.compile(PremadeFigure.sample("arrayLoop", #"{"task": "count", "values": [4, 7, 2, 9, 5, 6], "k": 5}"#)))
        #expect(traceTable(count)["total"] == ["0", "1", "1", "2", "2", "3"])
        #expect(traceTable(count)["a[i]>k"] == ["F", "V", "F", "V", "F", "V"])
        #expect(Batch4Check.finalShown(count).map(\.text).contains("3 valores maiores que 5"))
        let search = try #require(Batch4Check.compile(PremadeFigure.sample("arrayLoop", #"{"task": "search", "values": [4, 7, 2, 9, 5], "target": 9}"#)))
        // The search stops at index 3: the last column stays empty.
        #expect(traceTable(search)["i"] == ["0", "1", "2", "3"])
        #expect(Batch4Check.finalShown(search).map(\.text).contains("9 encontrado no índice 3"))
        let missing = try #require(Batch4Check.compile(PremadeFigure.sample("arrayLoop", #"{"task": "search", "values": [4, 7, 2], "target": 11}"#)))
        #expect(traceTable(missing)["i"] == ["0", "1", "2"])
        #expect(Batch4Check.finalShown(missing).map(\.text).contains("11 não existe no vetor"))
        let single = try #require(Batch4Check.compile(PremadeFigure.sample("arrayLoop", #"{"task": "count", "values": [1, 9], "k": 5}"#)))
        #expect(Batch4Check.finalShown(single).map(\.text).contains("1 valor maior que 5"))
    }

    @Test func theLengthSliderShortensTheLoop() throws {
        let figure = PremadeFigure.sample("arrayLoop", #"{"task": "sum", "values": [4, 7, 2, 9, 5]}"#)
        let scene = try #require(Batch4Check.compile(figure))
        #expect(scene.parameters?.map(\.name) == ["length"])
        let shorter = try #require(Batch4Check.compile(figure.mergingParameters(["length": 3.4])))
        #expect(traceTable(shorter)["soma"] == ["4", "11", "13"])
        #expect(Batch4Check.finalShown(shorter).map(\.text).contains("soma = 13"))
        let search = PremadeFigure.sample("arrayLoop", #"{"task": "search", "values": [4, 7, 2, 9, 5], "target": 5}"#)
        #expect(try #require(Batch4Check.compile(search)).parameters?.map(\.name) == ["length", "target"])
        // A shorter array no longer holds the target.
        let cut = try #require(Batch4Check.compile(search.mergingParameters(["length": 3])))
        #expect(Batch4Check.finalShown(cut).map(\.text).contains("5 não existe no vetor"))
    }

    @Test func theCountSliderMovesTheThreshold() throws {
        let figure = PremadeFigure.sample("arrayLoop", #"{"task": "count", "values": [4, 7, 2, 9, 5, 6], "k": 5}"#)
        let scene = try #require(Batch4Check.compile(figure))
        let slider = try #require(scene.parameters?.first { $0.name == "k" })
        #expect(slider.min == 1 && slider.max == 9)
        let expected: [Int: Int] = [1: 6, 2: 5, 4: 4, 6: 2, 8: 1, 9: 0]
        for (k, total) in expected {
            let built = try #require(Batch4Check.compile(figure.mergingParameters(["k": Double(k)])))
            #expect(traceTable(built)["total"]?.last == String(total), "k = \(k)")
        }
    }
}

@Suite @MainActor struct PremadeRecursionTests {
    @Test func fibonacciCallsAreTheKnownTree() throws {
        let known: [Int: (value: Int, calls: Int)] = [2: (1, 3), 3: (2, 5), 4: (3, 9), 5: (5, 15)]
        for (n, expected) in known {
            let trace = try #require(PremadeFigure.recursionTrace(function: "fibonacci", n: n))
            #expect(trace.calls[0].result == expected.value, "F(\(n))")
            #expect(trace.calls.count == expected.calls, "calls of F(\(n))")
            #expect(trace.events.count == 2 * expected.calls)
            // Every call that is not F(0) or F(1) makes exactly two, F(n−1) and F(n−2), and returns their sum.
            for call in trace.calls {
                if call.argument < 2 {
                    #expect(call.children.isEmpty && call.result == call.argument)
                } else {
                    #expect(call.children.map { trace.calls[$0].argument } == [call.argument - 1, call.argument - 2])
                    #expect(call.result == call.children.map { trace.calls[$0].result }.reduce(0, +))
                }
            }
        }
        // F(2) is computed fib(n − 1) times: the repeated work the picture points out.
        for n in 3...5 {
            let trace = try #require(PremadeFigure.recursionTrace(function: "fibonacci", n: n))
            var a = 0, b = 1
            for _ in 0..<(n - 1) { (a, b) = (b, a + b) }
            #expect(trace.calls.filter { $0.argument == 2 }.count == a, "n = \(n)")
        }
    }

    @Test func eventsFollowTheOrderOfARealRun() throws {
        let trace = try #require(PremadeFigure.recursionTrace(function: "fibonacci", n: 4))
        var stack: [Int] = []
        var calledBefore = Set<Int>()
        for event in trace.events {
            if event.returns {
                #expect(stack.last == event.call, "a call returns only when it is the innermost one")
                stack.removeLast()
            } else {
                #expect(!calledBefore.contains(event.call))
                calledBefore.insert(event.call)
                #expect(stack.last == trace.calls[event.call].parent)
                stack.append(event.call)
            }
        }
        #expect(stack.isEmpty)
        // The first call is the root and its return is the very last event.
        #expect(trace.events.first?.call == 0 && trace.events.first?.returns == false)
        #expect(trace.events.last?.call == 0 && trace.events.last?.returns == true)
    }

    @Test func factorialIsAChainDownToZeroAndBack() throws {
        for n in 1...6 {
            let trace = try #require(PremadeFigure.recursionTrace(function: "factorial", n: n))
            #expect(trace.calls.map(\.argument) == Array((0...n).reversed()))
            #expect(trace.calls[0].result == (1...n).reduce(1, *))
            #expect(trace.calls.last?.result == 1)
        }
        let trace = try #require(PremadeFigure.recursionTrace(function: "factorial", n: 4))
        #expect(trace.calls.map(\.detail) == ["4 × 6", "3 × 2", "2 × 1", "1 × 1", ""])
        #expect(PremadeFigure.recursionTrace(function: "fibonacci", n: 6) == nil)
        #expect(PremadeFigure.recursionTrace(function: "factorial", n: 0) == nil)
    }

    private func nodeRings(_ scene: Illustration) -> [Point2D] {
        Batch4Check.shownElements(scene, kind: .circle, at: 0.95 * (scene.duration ?? 0)).compactMap { element in
            guard let r = Batch4Check.number(element.r, scene), abs(r - 0.3) < 1e-9,
                  let x = Batch4Check.number(element.x, scene), let y = Batch4Check.number(element.y, scene) else { return nil }
            return Point2D(x: x, y: y)
        }
    }

    @Test func theTreeIsLaidOutByItsLeaves() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("recursionTree", #"{"function": "fibonacci", "n": 5}"#)))
        let rings = nodeRings(scene)
        #expect(rings.count == 15)
        let trace = try #require(PremadeFigure.recursionTrace(function: "fibonacci", n: 5))
        // Rings come in the order of the calls. A parent sits halfway between its first and last child, a level lower.
        for (id, call) in trace.calls.enumerated() where !call.children.isEmpty {
            let xs = call.children.map { rings[$0].x }
            #expect(abs(rings[id].x - ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2) < 1e-4)
            for child in call.children { #expect(rings[child].y < rings[id].y) }
        }
        // Nothing at the same level is closer than the leaf spacing, so no two calls overlap.
        for first in rings.indices {
            for second in rings.indices where second > first && abs(rings[first].y - rings[second].y) < 1e-9 {
                #expect(abs(rings[first].x - rings[second].x) >= 1.0, "\(first) and \(second)")
            }
        }
        let labels = Batch4Check.finalShown(scene).map(\.text)
        #expect(labels.contains("F(5) = 5 · 15 chamadas · F(2) é calculado 3 vezes"))
        #expect(labels.filter { $0 == "F(2)" }.count == 3)
        #expect(labels.filter { $0 == "F(1)" }.count == 5 && labels.filter { $0 == "F(0)" }.count == 3)
    }

    @Test func callsAppearInTheOrderTheyAreMadeAndValuesAfterTheyReturn() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("recursionTree", #"{"function": "fibonacci", "n": 4}"#)))
        let compiled = CompiledIllustration(scene)
        func firstShown(_ element: Illustration.Element) -> Double? {
            var time = 0.0
            let end = scene.duration ?? 0
            while time < end {
                if let visible = element.visible {
                    if let value = compiled.value(visible, AnimatedFigureCheck.values(at: time)), value > 0 { return time }
                } else { return 0 }
                time += 0.01
            }
            return nil
        }
        let names = scene.elements.filter { $0.kind == .label && ($0.text ?? "").hasPrefix("F(") && ($0.text ?? "").count == 4 }
        let values = scene.elements.filter { $0.kind == .label && ($0.text ?? "").hasPrefix("=") }
        #expect(names.count == 9 && values.count == 9)
        let callTimes = names.compactMap(firstShown)
        let returnTimes = values.compactMap(firstShown)
        #expect(callTimes == callTimes.sorted() && Set(callTimes).count == 9)
        for (call, back) in zip(callTimes, returnTimes) { #expect(back > call) }
        // The root is the last to return.
        #expect(returnTimes.first == returnTimes.max())
        // Leaves return as soon as they are called: the value of F(1) appears one step after its name.
        let trace = try #require(PremadeFigure.recursionTrace(function: "fibonacci", n: 4))
        let leaf = try #require(trace.calls.firstIndex { $0.children.isEmpty })
        #expect(abs((returnTimes[leaf] - callTimes[leaf]) - 0.38) < 0.02)
    }

    @Test func theChainShowsTheProductOnTheWayBack() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("recursionTree", #"{"function": "factorial", "n": 4}"#)))
        let labels = Batch4Check.finalShown(scene).map(\.text)
        for text in ["f(4)", "f(3)", "f(2)", "f(1)", "f(0)", "= 4 × 6 = 24", "= 3 × 2 = 6", "= 2 × 1 = 2", "= 1 × 1 = 1", "= 1", "4! = 24 · 5 chamadas"] {
            #expect(labels.contains(text), "\(text)")
        }
        // Before anything returns, the products are not shown.
        let playback = try #require(scene.stepPlayback)
        let early = Batch4Check.shownLabels(scene, at: playback.boundaries[5]).map(\.text)
        #expect(early.contains("f(0)") && !early.contains("= 1 × 1 = 1") && !early.contains { $0.hasPrefix("= 4") })
    }

    @Test func theSliderChangesTheSize() throws {
        let figure = PremadeFigure.sample("recursionTree", #"{"function": "fibonacci", "n": 3}"#)
        let scene = try #require(Batch4Check.compile(figure))
        #expect(scene.parameters?.first?.min == 2 && scene.parameters?.first?.max == 5)
        for (n, calls) in [(2, 3), (3, 5), (4, 9), (5, 15)] {
            let built = try #require(Batch4Check.compile(figure.mergingParameters(["n": Double(n)])))
            #expect(nodeRings(built).count == calls, "n = \(n)")
        }
    }
}
