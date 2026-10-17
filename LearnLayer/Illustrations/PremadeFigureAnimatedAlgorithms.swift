//
//  PremadeFigureAnimatedAlgorithms.swift
//  LearnLayer
//

import Foundation

// MARK: - Choreography

extension Anim {
    /// The moments frames are reached.
    static func frames(count: Int, start: Double, step: Double) -> [Double] {
        (0..<count).map { start + step * Double($0) }
    }

    /// Expressions for something that sits at `positions[j]` when frame j is reached (at `frameTimes[j]`)
    /// and slides there over the `move` seconds before. A nil position means it is not on stage in that frame.
    /// With a `bow`, each move swings sideways and back, so two things that trade places pass each other.
    static func slide(_ positions: [Point2D?], frameTimes: [Double], move: Double, bow: Double = 0) -> (x: String, y: String, visible: String?)? {
        guard positions.count == frameTimes.count,
              let first = positions.firstIndex(where: { $0 != nil }),
              let last = positions.lastIndex(where: { $0 != nil }),
              let start = positions[first] else { return nil }
        for index in first...last where positions[index] == nil { return nil }
        var x = n(start.x), y = n(start.y)
        if last > first {
            for index in (first + 1)...last {
                guard let from = positions[index - 1], let to = positions[index] else { continue }
                let dx = to.x - from.x, dy = to.y - from.y
                let length = hypot(dx, dy)
                if length < 1e-9 { continue }
                let ramp = Anim.ramp(frameTimes[index] - move, frameTimes[index])
                x += " + (\(n(dx)))*\(ramp)"
                y += " + (\(n(dy)))*\(ramp)"
                if bow != 0 {
                    x += " + (\(n(-dy / length * bow)))*sin(3.14159*\(ramp))"
                    y += " + (\(n(dx / length * bow)))*sin(3.14159*\(ramp))"
                }
            }
        }
        let appears = first > 0 ? frameTimes[first] - move : nil
        let vanishes = last + 1 < positions.count ? frameTimes[last + 1] - move : nil
        let visible: String?
        switch (appears, vanishes) {
        case (nil, nil): visible = nil
        case (nil, let end?): visible = "\(n(end))-t"
        case (let begin?, nil): visible = after(begin)
        case (let begin?, let end?): visible = window(begin, end)
        }
        return (x, y, visible)
    }
}

extension FigureCanvas {
    /// What a slot holds in each frame (nil when empty), written at `point` and swapped when the frame is reached:
    /// one label per run of equal contents, so nothing slides across the other slots.
    mutating func slotLabels(_ contents: [String?], frameTimes: [Double], at point: Point2D, color: String? = "white") {
        var runStart = 0
        for frame in 1...max(contents.count, 1) {
            guard frame == contents.count || contents[frame] != contents[runStart] else { continue }
            defer { runStart = frame }
            guard let text = contents[runStart] else { continue }
            let begin = runStart == 0 ? nil : frameTimes[runStart], end = frame == contents.count ? nil : frameTimes[frame]
            let visible: String?
            switch (begin, end) {
            case (nil, nil): visible = nil
            case (nil, let end?): visible = "\(Anim.n(end))-t"
            case (let begin?, nil): visible = Anim.after(begin)
            case (let begin?, let end?): visible = Anim.window(begin, end)
            }
            label(text, point.x, point.y, anchor: "center", color: color, visible: visible, claim: false)
        }
    }
}

extension PremadeFigure {
    /// A value as shown on a node or bar: whole numbers without a decimal mark.
    func shownValue(_ value: PremadeValue, _ canvas: FigureCanvas) -> String? {
        switch value {
        case .number(let number):
            guard number.isFinite else { return nil }
            return abs(number - number.rounded()) < 1e-9 ? String(Int(number.rounded())).replacingOccurrences(of: "-", with: "−") : canvas.number(number)
        case .string(let text):
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty ? nil : trimmed
        default:
            return nil
        }
    }

    func shownValues(_ key: String, _ canvas: FigureCanvas, longest: Int = 5) -> [String]? {
        guard let entries = params[key]?.asArray else { return nil }
        var texts: [String] = []
        for entry in entries {
            guard let text = shownValue(entry, canvas), text.count <= longest else { return nil }
            texts.append(text)
        }
        return texts
    }

    // MARK: Sorting

    /// The arrangement of the bars after each swap or merge: slot → index of the bar there. The first is the start.
    static func sortSnapshots(values: [Double], algorithm: String) -> [[Int]]? {
        let count = values.count
        guard count >= 2 else { return nil }
        var order = Array(0..<count)
        var snapshots = [order]
        func swapSlots(_ a: Int, _ b: Int) {
            order.swapAt(a, b)
            snapshots.append(order)
        }
        switch algorithm {
        case "bubble":
            var end = count - 1
            while end > 0 {
                var swapped = false
                for j in 0..<end where values[order[j]] > values[order[j + 1]] {
                    swapSlots(j, j + 1)
                    swapped = true
                }
                if !swapped { break }
                end -= 1
            }
        case "insertion":
            for i in 1..<count {
                var j = i
                while j > 0, values[order[j - 1]] > values[order[j]] {
                    swapSlots(j - 1, j)
                    j -= 1
                }
            }
        case "merge":
            func sort(_ low: Int, _ high: Int) {
                guard high - low > 1 else { return }
                let middle = (low + high) / 2
                sort(low, middle)
                sort(middle, high)
                var merged: [Int] = []
                var i = low, j = middle
                while i < middle || j < high {
                    if j >= high || (i < middle && values[order[i]] <= values[order[j]]) {
                        merged.append(order[i])
                        i += 1
                    } else {
                        merged.append(order[j])
                        j += 1
                    }
                }
                if merged != Array(order[low..<high]) {
                    order.replaceSubrange(low..<high, with: merged)
                    snapshots.append(order)
                }
            }
            sort(0, count)
        case "quick":
            func sort(_ low: Int, _ high: Int) {
                guard low < high else { return }
                let pivot = values[order[high]]
                var boundary = low
                for j in low..<high where values[order[j]] < pivot {
                    if boundary != j { swapSlots(boundary, j) }
                    boundary += 1
                }
                if boundary != high { swapSlots(boundary, high) }
                sort(low, boundary - 1)
                sort(boundary + 1, high)
            }
            sort(0, count - 1)
        default:
            return nil
        }
        return snapshots.count >= 2 ? snapshots : nil
    }

    func compileArrayBars(title: String, language: String) -> Illustration? {
        guard let values = numbersParam("values"), (3...12).contains(values.count), values.allSatisfy({ $0 > 0 }) else { return nil }
        let algorithm = textParam("algorithm") ?? textParam("sortSteps") ?? "bubble"
        guard let snapshots = Self.sortSnapshots(values: values, algorithm: algorithm), snapshots.count <= 41,
              let tallest = values.max() else { return nil }
        var canvas = FigureCanvas(language: language)
        let count = values.count
        let slotWidth = 8.4 / Double(count), barWidth = slotWidth * 0.7
        let left = 0.8, baseY = 2.0, tallestBar = 2.8
        let step = min(0.9, max(0.35, 6.0 / Double(snapshots.count)))
        let times = Anim.frames(count: snapshots.count, start: 0.8, step: step)
        func slotCentre(_ slot: Int) -> Double { left + slotWidth * (Double(slot) + 0.5) }
        canvas.line(left, baseY, left + slotWidth * Double(count), baseY, color: "muted")
        // The bars, each sliding to its slot when the arrangement changes.
        for id in 0..<count {
            let positions: [Point2D?] = snapshots.map { snapshot in
                snapshot.firstIndex(of: id).map { Point2D(x: slotCentre($0) - barWidth / 2, y: 0) }
            }
            guard let slide = Anim.slide(positions, frameTimes: times, move: step * 0.7) else { return nil }
            canvas.box(slide.x, baseY, width: barWidth, height: max(0.15, values[id] / tallest * tallestBar), color: "accent")
        }
        // Under them, the array as it stands: a number per slot, replaced when the move ends.
        for slot in 0..<count {
            canvas.box(slotCentre(slot) - slotWidth * 0.42, baseY - 0.85, width: slotWidth * 0.84, height: 0.5, color: "muted")
            let contents: [String?] = snapshots.map { shownValue(.number(values[$0[slot]]), canvas) }
            canvas.slotLabels(contents, frameTimes: times, at: Point2D(x: slotCentre(slot), y: baseY - 0.6))
        }
        // Markers under the slots that change in each step.
        for frame in 1..<snapshots.count {
            for slot in 0..<count where snapshots[frame][slot] != snapshots[frame - 1][slot] {
                canvas.dot(slotCentre(slot), baseY - 1.2, color: "second", visible: Anim.window(times[frame] - step, times[frame]))
            }
        }
        let names = ["bubble": ("Ordenação por bolha", "Bubble sort"), "insertion": ("Ordenação por inserção", "Insertion sort"),
                     "merge": ("Ordenação por fusão", "Merge sort"), "quick": ("Quicksort", "Quicksort")]
        let name = names[algorithm].map { canvas.say($0.0, $0.1) } ?? algorithm
        canvas.caption(name, row: 0, color: "accent", visible: Anim.after(0.2))
        let moves = snapshots.count - 1
        canvas.caption(canvas.say("\(moves) passos", "\(moves) steps"), row: 1, color: "white", visible: Anim.after(times.last ?? 0))
        canvas.recordSteps(times)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: (times.last ?? 0) + 0.6))
    }

    // MARK: Binary search

    struct BinarySearchStep: Equatable {
        var low: Int
        var high: Int
        var middle: Int
    }

    /// The ranges and middles looked at, and the index found (nil when the target is not there).
    static func binarySearchTrace(_ values: [Double], target: Double) -> (steps: [BinarySearchStep], found: Int?) {
        var low = 0, high = values.count - 1
        var steps: [BinarySearchStep] = []
        while low <= high {
            let middle = (low + high) / 2
            steps.append(BinarySearchStep(low: low, high: high, middle: middle))
            if values[middle] == target { return (steps, middle) }
            if values[middle] < target { low = middle + 1 } else { high = middle - 1 }
        }
        return (steps, nil)
    }

    func compileBinarySearch(title: String, language: String) -> Illustration? {
        guard let values = numbersParam("values"), (3...12).contains(values.count), let target = numberParam("target"),
              zip(values, values.dropFirst()).allSatisfy({ $0 < $1 }) else { return nil }
        let trace = Self.binarySearchTrace(values, target: target)
        var canvas = FigureCanvas(language: language)
        let count = values.count
        let cell = min(0.8, 9.2 / Double(count))
        let start = (10 - cell * Double(count)) / 2
        func centre(_ index: Int) -> Double { start + cell * (Double(index) + 0.5) }
        let rowY = 2.9, rowHeight = 0.7
        for index in 0..<count {
            canvas.box(start + cell * Double(index), rowY, width: cell, height: rowHeight, color: "white")
            canvas.label(shownValue(.number(values[index]), canvas) ?? "", centre(index), rowY + rowHeight / 2, anchor: "center", color: "white")
            canvas.label(String(index), centre(index), rowY - 0.32, anchor: "center", color: "muted")
        }
        let stepTime = 1.7
        let begin = 0.8
        var excluded = Set<Int>()
        for (number, step) in trace.steps.enumerated() {
            let from = begin + stepTime * Double(number), to = from + stepTime
            let live = Anim.window(from, to)
            // What this step has ruled out stays dimmed from now on.
            for index in 0..<count where !excluded.contains(index) && (index < step.low || index > step.high) {
                excluded.insert(index)
                let left = start + cell * Double(index)
                canvas.line(left, rowY, left + cell, rowY + rowHeight, color: "muted", visible: Anim.after(from))
                canvas.line(left, rowY + rowHeight, left + cell, rowY, color: "muted", visible: Anim.after(from))
            }
            canvas.label("lo", centre(step.low) - 0.04, rowY - 0.85, anchor: "trailing", color: "second", visible: live, claim: false)
            canvas.label("hi", centre(step.high) + 0.04, rowY - 0.85, anchor: "leading", color: "second", visible: live, claim: false)
            canvas.arrow(centre(step.middle), rowY + rowHeight + 0.85, centre(step.middle), rowY + rowHeight + 0.1, color: "accent", visible: live)
            canvas.label("mid", centre(step.middle), rowY + rowHeight + 1.15, anchor: "center", color: "accent", visible: live, claim: false)
            let middleValue = values[step.middle]
            let relation = middleValue == target ? "=" : middleValue < target ? "<" : ">"
            let outcome: String
            if middleValue == target {
                outcome = canvas.say("encontrado", "found")
            } else if middleValue < target {
                outcome = canvas.say("procurar à direita", "search right")
            } else {
                outcome = canvas.say("procurar à esquerda", "search left")
            }
            canvas.label("mid = \(step.middle): \(canvas.number(middleValue)) \(relation) \(canvas.number(target)) → \(outcome)",
                         5.0, 5.45, anchor: "center", color: "white", visible: live, claim: false)
        }
        let end = begin + stepTime * Double(trace.steps.count)
        let shown = Anim.after(end)
        if let found = trace.found {
            canvas.box(start + cell * Double(found), rowY, width: cell, height: rowHeight, color: "accent", visible: shown)
            canvas.caption(canvas.say("Encontrado no índice \(found) em \(trace.steps.count) passos", "Found at index \(found) in \(trace.steps.count) steps"),
                           row: 1, color: "accent", visible: shown)
        } else {
            canvas.caption(canvas.say("\(canvas.number(target)) não está na lista", "\(canvas.number(target)) is not in the list"),
                           row: 1, color: "accent", visible: shown)
        }
        var boundaries: [Double] = [0]
        for index in 0..<trace.steps.count {
            boundaries.append(begin + stepTime * Double(index + 1))
        }
        canvas.recordSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6))
    }

    // MARK: Linked list

    /// The list after an operation: "traverse" leaves it, "insert" puts `value` before `index`, "delete" removes the node at `index`.
    static func linkedListAfter(_ values: [String], operation: String, index: Int, value: String?) -> [String]? {
        switch operation {
        case "traverse":
            return values
        case "insert":
            guard let value, (0...values.count).contains(index) else { return nil }
            var result = values
            result.insert(value, at: index)
            return result
        case "delete":
            guard (0..<values.count).contains(index) else { return nil }
            var result = values
            result.remove(at: index)
            return result
        default:
            return nil
        }
    }

    func compileLinkedList(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        guard let values = shownValues("values", canvas, longest: 4), (1...6).contains(values.count) else { return nil }
        let operation = textParam("operation") ?? "traverse"
        let index = Int(numberParam("index") ?? 0)
        let newValue = params["value"].flatMap { shownValue($0, canvas) }
        guard let result = Self.linkedListAfter(values, operation: operation, index: index, value: newValue),
              newValue.map({ $0.count <= 4 }) ?? true else { return nil }
        let count = values.count
        let slots = max(count, result.count)
        let pitch = min(1.5, 7.0 / Double(slots + 1))
        let width = pitch * 0.64, height = 0.7
        let rowY = 3.2, lowY = 1.7
        func slotX(_ slot: Int) -> Double { 2.2 + pitch * Double(slot) }
        let headID = -1, nullID = -2
        // Frames: where each node is, and which links exist, step by step.
        var nodePositions: [Int: [Point2D?]] = [:]
        var links: [[(from: Int, to: Int)]] = []
        var frameCount = 0
        func chain(_ ids: [Int]) -> [(from: Int, to: Int)] {
            let sequence = [headID] + ids + [nullID]
            return (0..<(sequence.count - 1)).map { (from: sequence[$0], to: sequence[$0 + 1]) }
        }
        let ids = Array(0..<count)
        switch operation {
        case "insert":
            let position = index
            let newID = count
            frameCount = 4
            for id in ids {
                let slot = id < position ? id : id + 1
                nodePositions[id] = Array(repeating: Point2D(x: slotX(slot), y: rowY), count: frameCount)
            }
            nodePositions[newID] = [nil, Point2D(x: slotX(position), y: lowY), Point2D(x: slotX(position), y: lowY), Point2D(x: slotX(position), y: rowY)]
            var before = ids
            before.insert(newID, at: position)
            links = [chain(ids), chain(ids), chain(before), chain(before)]
        case "delete":
            let position = index
            frameCount = 4
            for id in ids {
                let lowered = id == position
                var track: [Point2D?] = []
                for frame in 0..<frameCount {
                    let slot = (frame == 3 && id > position) ? id - 1 : id
                    if lowered {
                        track.append(frame == 0 ? Point2D(x: slotX(slot), y: rowY) : frame == 1 ? Point2D(x: slotX(slot), y: lowY) : nil)
                    } else {
                        track.append(Point2D(x: slotX(slot), y: rowY))
                    }
                }
                nodePositions[id] = track
            }
            var after = ids
            after.remove(at: position)
            links = [chain(ids), chain(after), chain(after), chain(after)]
        default:
            frameCount = count
            for id in ids { nodePositions[id] = Array(repeating: Point2D(x: slotX(id), y: rowY), count: frameCount) }
            links = Array(repeating: chain(ids), count: frameCount)
        }
        let step = operation == "traverse" ? 0.9 : 1.2
        let times = Anim.frames(count: frameCount, start: 0.8, step: step)
        let move = step * 0.7
        let headPoint = Point2D(x: 0.9, y: rowY), nullPoint = Point2D(x: slotX(slots), y: rowY)
        func edge(_ id: Int, _ frame: Int, towards: Bool) -> Point2D? {
            // Where a link meets a node: its right side to leave it, its left side to arrive.
            if id == headID { return Point2D(x: headPoint.x + 0.4, y: headPoint.y) }
            if id == nullID { return Point2D(x: nullPoint.x - 0.3, y: nullPoint.y) }
            guard let position = nodePositions[id]?[frame] else { return nil }
            return Point2D(x: position.x + (towards ? -width / 2 : width / 2), y: position.y)
        }
        canvas.label(canvas.say("cabeça", "head"), headPoint.x, headPoint.y, anchor: "center", color: "white")
        canvas.label(canvas.say("nulo", "null"), nullPoint.x, nullPoint.y, anchor: "center", color: "muted")
        for id in nodePositions.keys.sorted() {
            guard let track = nodePositions[id] else { continue }
            let corners = track.map { $0.map { Point2D(x: $0.x - width / 2, y: $0.y - height / 2) } }
            guard let body = Anim.slide(corners, frameTimes: times, move: move), let text = Anim.slide(track, frameTimes: times, move: move) else { continue }
            let label = id < count ? values[id] : (newValue ?? "")
            canvas.box(body.x, body.y, width: width, height: height, color: id >= count ? "accent" : "white", visible: body.visible)
            canvas.movingLabel(label, text.x, text.y, anchor: "center", color: "white", visible: text.visible)
        }
        // Links, each from the moment it exists to the moment it is replaced.
        var seen = Set<String>()
        for frameLinks in links {
            for link in frameLinks where !seen.contains("\(link.from)>\(link.to)") {
                seen.insert("\(link.from)>\(link.to)")
                var tails: [Point2D?] = [], heads: [Point2D?] = []
                for frame in 0..<frameCount {
                    let present = links[frame].contains { $0.from == link.from && $0.to == link.to }
                    tails.append(present ? edge(link.from, frame, towards: false) : nil)
                    heads.append(present ? edge(link.to, frame, towards: true) : nil)
                }
                guard let tail = Anim.slide(tails, frameTimes: times, move: move), let head = Anim.slide(heads, frameTimes: times, move: move) else { continue }
                canvas.arrow(tail.x, tail.y, head.x, head.y, color: "white", visible: tail.visible)
            }
        }
        if operation == "traverse" {
            let track = (0..<frameCount).map { Optional(Point2D(x: slotX($0) - width / 2 - 0.08, y: rowY - height / 2 - 0.08)) }
            if let box = Anim.slide(track, frameTimes: times, move: move) {
                canvas.box(box.x, box.y, width: width + 0.16, height: height + 0.16, color: "accent")
            }
        }
        let caption: String
        switch operation {
        case "insert": caption = canvas.say("Inserir \(newValue ?? "") na posição \(index)", "Insert \(newValue ?? "") at position \(index)")
        case "delete": caption = canvas.say("Remover o nó da posição \(index)", "Delete the node at position \(index)")
        default: caption = canvas.say("Percorrer a lista", "Traverse the list")
        }
        canvas.caption(caption, row: 0, color: "accent", visible: Anim.after(0.2))
        canvas.recordSteps(times)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: (times.last ?? 0) + 0.6))
    }

    // MARK: Stack and queue

    struct StackQueueTrace {
        /// Contents after each operation, bottom to top (or front to back), as item ids and as shown values.
        var idStates: [[Int]]
        var states: [[String]]
        /// The value each id was given.
        var values: [String]
        /// The operations as the student reads them: "push(5)", "dequeue".
        var captions: [String]
    }

    static func simulateStackQueue(kind: String, operations: [String]) -> StackQueueTrace? {
        guard kind == "stack" || kind == "queue" else { return nil }
        var ids: [Int] = []
        var values: [String] = []
        var trace = StackQueueTrace(idStates: [[]], states: [[]], values: [], captions: [])
        for operation in operations {
            let parts = operation.replacingOccurrences(of: "(", with: " ").replacingOccurrences(of: ")", with: " ")
                .split(separator: " ").map(String.init)
            guard let name = parts.first?.lowercased() else { return nil }
            switch (kind, name) {
            case ("stack", "push"), ("queue", "enqueue"):
                guard parts.count == 2, parts[1].count <= 4 else { return nil }
                values.append(parts[1])
                ids.append(values.count - 1)
                trace.captions.append("\(name)(\(parts[1]))")
            case ("stack", "pop"):
                guard !ids.isEmpty else { return nil }
                ids.removeLast()
                trace.captions.append("pop()")
            case ("queue", "dequeue"):
                guard !ids.isEmpty else { return nil }
                ids.removeFirst()
                trace.captions.append("dequeue()")
            default:
                return nil
            }
            guard ids.count <= 6 else { return nil }
            trace.idStates.append(ids)
            trace.states.append(ids.map { values[$0] })
        }
        trace.values = values
        return trace
    }

    func compileStackQueue(title: String, language: String) -> Illustration? {
        let kind = textParam("kind") ?? "stack"
        guard let entries = params["operations"]?.asArray, (1...10).contains(entries.count) else { return nil }
        var operations: [String] = []
        for entry in entries {
            guard let text = entry.string else { return nil }
            operations.append(text)
        }
        guard let trace = Self.simulateStackQueue(kind: kind, operations: operations) else { return nil }
        var canvas = FigureCanvas(language: language)
        let isStack = kind == "stack"
        func slotPoint(_ slot: Int) -> Point2D {
            isStack ? Point2D(x: 2.6, y: 1.57 + 0.62 * Double(slot)) : Point2D(x: 1.9 + Double(slot), y: 3.0)
        }
        let entry = isStack ? Point2D(x: 2.6, y: 5.4) : Point2D(x: 9.2, y: 3.0)
        let exit = isStack ? Point2D(x: 2.6, y: 5.4) : Point2D(x: 0.9, y: 3.0)
        let itemWidth = isStack ? 0.9 : 0.86, itemHeight = isStack ? 0.56 : 0.86
        // The container.
        if isStack {
            canvas.line(2.05, 1.2, 2.05, 5.0, color: "muted")
            canvas.line(3.15, 1.2, 3.15, 5.0, color: "muted")
            canvas.line(2.05, 1.2, 3.15, 1.2, color: "muted")
            canvas.label(canvas.say("Pilha (LIFO)", "Stack (LIFO)"), 5.3, 0.5, anchor: "center", color: "white")
        } else {
            canvas.line(1.4, 3.55, 8.4, 3.55, color: "muted")
            canvas.line(1.4, 2.45, 8.4, 2.45, color: "muted")
            canvas.label(canvas.say("frente", "front"), 1.9, 1.95, anchor: "center", color: "white")
            canvas.label(canvas.say("trás", "back"), 7.9, 1.95, anchor: "center", color: "white")
            canvas.label(canvas.say("Fila (FIFO)", "Queue (FIFO)"), 5.3, 0.5, anchor: "center", color: "white")
        }
        // Two frames per operation: the item travels to or from the container, then everything settles.
        var frames: [[Int: Point2D]] = [[:]]
        for index in 0..<operations.count {
            let before = trace.idStates[index], after = trace.idStates[index + 1]
            var travelling = frames[frames.count - 1]
            var settled: [Int: Point2D]
            if after.count > before.count, let added = after.first(where: { !before.contains($0) }) {
                travelling[added] = entry
                settled = travelling
            } else if let removed = before.first(where: { !after.contains($0) }) {
                travelling[removed] = exit
                settled = travelling
                settled[removed] = nil
            } else {
                settled = travelling
            }
            for (slot, id) in after.enumerated() { settled[id] = slotPoint(slot) }
            frames.append(travelling)
            frames.append(settled)
        }
        let step = min(0.8, max(0.4, 7.0 / Double(frames.count)))
        let times = Anim.frames(count: frames.count, start: 0.8, step: step)
        for id in 0..<trace.values.count {
            let track = frames.map { $0[id] }
            let corners = track.map { $0.map { Point2D(x: $0.x - itemWidth / 2, y: $0.y - itemHeight / 2) } }
            guard let body = Anim.slide(corners, frameTimes: times, move: step * 0.7),
                  let text = Anim.slide(track, frameTimes: times, move: step * 0.7) else { continue }
            canvas.box(body.x, body.y, width: itemWidth, height: itemHeight, color: "accent", visible: body.visible)
            canvas.movingLabel(trace.values[id], text.x, text.y, anchor: "center", color: "white", visible: text.visible)
        }
        for (index, caption) in trace.captions.enumerated() {
            let begin = times[2 * index] + 0.05
            let end = index == trace.captions.count - 1 ? (times.last ?? 0) + 4 : times[2 * index + 2]
            canvas.label(caption, 7.0, 5.5, anchor: "center", color: "accent", visible: Anim.window(begin, end), claim: false)
        }
        canvas.recordSteps(times)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: (times.last ?? 0) + 0.6))
    }

    // MARK: Hash table

    /// The keys in each bucket, in insertion order (separate chaining, new keys at the end of the chain).
    static func hashBuckets(keys: [Int], size: Int) -> [[Int]] {
        var buckets = [[Int]](repeating: [], count: max(size, 1))
        for key in keys { buckets[((key % size) + size) % size].append(key) }
        return buckets
    }

    func compileHashTable(title: String, language: String) -> Illustration? {
        guard let size = numberParam("size").map(Int.init), (3...8).contains(size),
              let numbers = numbersParam("keys"), (2...10).contains(numbers.count),
              numbers.allSatisfy({ $0 == $0.rounded() && abs($0) < 10_000 }) else { return nil }
        let keys = numbers.map { Int($0) }
        let buckets = Self.hashBuckets(keys: keys, size: size)
        guard buckets.allSatisfy({ $0.count <= 6 }) else { return nil }
        var canvas = FigureCanvas(language: language)
        let pitchY = min(0.62, 3.9 / Double(size))
        func rowY(_ bucket: Int) -> Double { 4.7 - pitchY * Double(bucket) }
        func entryX(_ position: Int) -> Double { 3.1 + 1.15 * Double(position) }
        for bucket in 0..<size {
            canvas.box(1.2, rowY(bucket) - 0.25, width: 0.7, height: 0.5, color: "muted")
            canvas.label(String(bucket), 1.55, rowY(bucket), anchor: "center", color: "white")
        }
        let step = 1.4, begin = 0.8
        var chains = [[Int]](repeating: [], count: size)
        for (index, key) in keys.enumerated() {
            let bucket = ((key % size) + size) % size
            let from = begin + step * Double(index), to = from + step
            let position = chains[bucket].count
            chains[bucket].append(key)
            let shownKey = String(key).replacingOccurrences(of: "-", with: "−")
            canvas.label("h(\(shownKey)) = \(shownKey) mod \(size) = \(bucket)", 5.3, 5.5, anchor: "center", color: "accent",
                         visible: Anim.window(from, to), claim: false)
            canvas.box(1.2, rowY(bucket) - 0.25, width: 0.7, height: 0.5, color: "accent", visible: Anim.window(from, from + 0.7))
            let shown = Anim.after(from + 0.7)
            let tail = position == 0 ? 1.9 : entryX(position - 1) + 0.45
            canvas.arrow(tail, rowY(bucket), entryX(position) - 0.45, rowY(bucket), color: "white", visible: shown)
            canvas.box(entryX(position) - 0.45, rowY(bucket) - 0.25, width: 0.9, height: 0.5, color: "white", visible: shown)
            canvas.label(shownKey, entryX(position), rowY(bucket), anchor: "center", color: "white", visible: shown, claim: false)
        }
        let end = begin + step * Double(keys.count)
        canvas.caption(canvas.say("Tabela de dispersão com encadeamento (m = \(size))", "Hash table with chaining (m = \(size))"),
                       row: 1, color: "white", visible: Anim.after(0.2))
        var boundaries: [Double] = [0]
        for index in 0..<keys.count {
            boundaries.append(begin + step * Double(index + 1))
        }
        canvas.recordSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6))
    }
}
