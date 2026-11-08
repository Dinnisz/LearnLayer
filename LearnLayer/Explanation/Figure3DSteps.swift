//
//  Figure3DSteps.swift
//  LearnLayer
//

import Foundation

/// What the 3D figure shows at each step of the written solution, read by the app from the
/// steps themselves (not scripted by a model): a circuit is reduced as the steps reduce it,
/// a solid lights the part a step works with.
enum Figure3DSteps {
    /// For each step (from 0), the highlight the figure takes there: resistors joined
    /// ("R1,R2,R3"), or a solid's part ("section"); nil leaves the figure as it is.
    /// `steps`: each step's formula (its numbers reduce a circuit) and its words (they name a solid's part).
    static func plan(for spec: Figure3DSpec, steps: [(formula: String, words: String)]) -> [String?] {
        switch spec.shape {
        case .circuit(let circuit):
            return CircuitReduction.plan(circuit, steps: steps.map(\.formula)).map { $0.map { $0.joined(separator: ",") } }
        case .generic(let solid):
            let order = GenericSolidBuilder.build(solid)?.order ?? []
            let volume = SolidCheck.volume(solid)
            return steps.map { step in
                // The step that writes the volume's integral (checked: the app works it out and gets the
                // drawn solid's volume) sends a slice along [a, b]; others light the part they name.
                if let volume, volume > 0, let integral = LatexIntegral(step.formula), let value = integral.value,
                   abs(value - volume) <= 0.005 * volume, [GenericSolidKindCheck.sweeps(solid)].allSatisfy({ $0 }) {
                    return [GenericSolidBuilder.sweep, "section"].joined(separator: ",")
                }
                return solidPart(for: step.formula + " " + step.words, among: order)
            }
        case .space(let figure):
            guard let model = Space3DScene(figure) else { return steps.map { _ in nil } }
            return steps.map { spaceParts(formula: $0.formula, words: $0.words, in: model) }
        default:
            return steps.map { _ in nil }
        }
    }

    /// What a step of analytic geometry is about: the points and edges its formula names (A, \overrightarrow{AB}),
    /// the plane, the line, the normal vector, the meeting point; nil when it names none of them.
    static func spaceParts(formula: String, words: String, in model: Space3DScene) -> String? {
        let parts = Set(model.parts)
        // Words inside \text{} are words, not names.
        let maths = formula.replacingOccurrences(of: #"\\text\{[^}]*\}"#, with: " ", options: .regularExpression)
        let text = (words + " " + formula).folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        var found: [String] = []
        func add(_ name: String) { if parts.contains(name), !found.contains(name) { found.append(name) } }
        // Edges and vectors between two named points: \overrightarrow{AB}, [AB], AB.
        // "O" names the origin in edges ("OA") even when it is not a drawn point.
        let names = (model.figure.points.map(\.name) + ["O"]).sorted { $0.count > $1.count }
        if let pairs = try? NSRegularExpression(pattern: #"(?:overrightarrow\{|vec\{|\[)?([A-Z][0-9']?)([A-Z][0-9']?)(?:\}|\])?"#) {
            for match in pairs.matches(in: maths, range: NSRange(maths.startIndex..., in: maths)) {
                guard let r1 = Range(match.range(at: 1), in: maths), let r2 = Range(match.range(at: 2), in: maths) else { continue }
                let a = String(maths[r1]), b = String(maths[r2])
                guard names.contains(a), names.contains(b) else { continue }
                if parts.contains(a + b) { add(a + b) } else if parts.contains(b + a) { add(b + a) } else { add(a); add(b) }
            }
        }
        // Single points: a capital name standing alone in the formula ("A(1, 2, 3)", "V =").
        if let single = try? NSRegularExpression(pattern: #"(?<![A-Za-z\\])([A-Z][0-9']?)(?![A-Za-z])"#) {
            for match in single.matches(in: maths, range: NSRange(maths.startIndex..., in: maths)) {
                if let r = Range(match.range(at: 1), in: maths), names.contains(String(maths[r])) { add(String(maths[r])) }
            }
        }
        if ["normal", "\\vec{n}", "\\vec n", "\\overrightarrow{n}"].contains(where: text.contains) { add(Space3DScene.normal); add(Space3DScene.plane) }
        if text.contains("interse") || text.contains("intersect") { add(Space3DScene.line); add(Space3DScene.plane); add(Space3DScene.intersection) }
        if text.contains("plano") || text.contains("plane") || maths.range(of: #"[xyz]\s*[+-].*[xyz].*=\s*0"#, options: .regularExpression) != nil {
            add(Space3DScene.plane)
        }
        if text.contains("reta") || text.contains("recta") || text.contains(" line") || maths.contains("(x,y,z)") || maths.contains("(x, y, z)") {
            add(Space3DScene.line)
        }
        return found.isEmpty ? nil : found.joined(separator: ",")
    }

    /// The solid's part a step works with, from its words: the disc or washer (the radii), the
    /// axis, the curves, the region; nil when it names none.
    static func solidPart(for step: String, among parts: [String]) -> String? {
        let text = step.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        let rules: [(String, [String])] = [
            ("section", ["disco", "anilha", "arruela", "washer", "disc", "disk", "casca", "shell", "seccao", "secao", "section", "raio", "radius", "radii", "\\pi r"]),
            ("axis", ["eixo", "axis", "rotacao", "rotation"]),
            ("curve2", ["g(x)", "curva interior", "inner curve"]),
            ("region", ["regiao", "region", "area", "limitad", "bounded", "intersec"]),
            ("curve", ["f(x)", "curva", "curve", "grafico", "graph"]),
            ("surface", ["volume", "integral"]),
        ]
        for (part, words) in rules where parts.contains(part) && words.contains(where: text.contains) { return part }
        return nil
    }
}

/// A circuit reduced the way its solution reduces it. Each step that combines resistors (its
/// numbers hold the values it combines and the value it gets) joins the block of the circuit
/// whose equivalent is that value; the blocks build on one another, step after step.
enum CircuitReduction {
    /// Up to this many resistors are searched; beyond that no step is matched.
    static let maximumResistors = 10

    /// For each step, the resistors joined so far into the latest block (nil before the first).
    static func plan(_ spec: CircuitSpec, steps: [String]) -> [[String]?] {
        let resistors = spec.components.filter { $0.kind == .resistor && ($0.value ?? 0) > 0 }
        guard resistors.count >= 2, resistors.count <= maximumResistors else { return steps.map { _ in nil } }
        // Every block of two or more resistors that meets the rest at two nodes, with its value.
        var blocks: [(ids: Set<String>, ohms: Double)] = []
        let count = resistors.count
        for mask in 1..<(1 << count) where mask.nonzeroBitCount >= 2 {
            let ids = (0..<count).filter { mask & (1 << $0) != 0 }.map { resistors[$0].id }
            if let merge = CircuitMerge(spec: spec, ids: ids) { blocks.append((Set(ids), merge.ohms)) }
        }
        // What is drawn as one piece now: single resistors, then the blocks the steps made.
        var pieces: [(ids: Set<String>, ohms: Double)] = resistors.map { ([$0.id], $0.value ?? 0) }
        var latest: [String]?
        var plan: [[String]?] = []
        for step in steps {
            let numbers = values(in: step)
            if let found = match(numbers: numbers, pieces: pieces, blocks: blocks) {
                pieces.removeAll { !$0.ids.isDisjoint(with: found.ids) }
                pieces.append(found)
                latest = resistors.map(\.id).filter(found.ids.contains)
            }
            plan.append(latest)
        }
        return plan
    }

    /// The block this step makes: a union of two or more current pieces, each piece's value and
    /// the block's value written in the step (in Ω, kΩ or MΩ). Ties go to the block whose value is
    /// the step's last number (its result), then to the one joining more pieces.
    private static func match(numbers: [Double], pieces: [(ids: Set<String>, ohms: Double)],
                              blocks: [(ids: Set<String>, ohms: Double)]) -> (ids: Set<String>, ohms: Double)? {
        guard !numbers.isEmpty else { return nil }
        func written(_ ohms: Double, scale: Double) -> Bool {
            numbers.contains { abs($0 - ohms * scale) <= 0.005 * max(abs(ohms * scale), 1e-9) }
        }
        var best: (block: (ids: Set<String>, ohms: Double), score: Int)?
        for scale in [1e-3, 1, 1e-6] {
            for block in blocks {
                // Made of whole pieces only, at least two of them.
                let used = pieces.filter { !$0.ids.isDisjoint(with: block.ids) }
                guard used.count >= 2, used.allSatisfy({ $0.ids.isSubset(of: block.ids) }),
                      used.reduce(Set<String>(), { $0.union($1.ids) }) == block.ids,
                      written(block.ohms, scale: scale), used.allSatisfy({ written($0.ohms, scale: scale) }) else { continue }
                let isResult = numbers.last.map { abs($0 - block.ohms * scale) <= 0.005 * max(abs(block.ohms * scale), 1e-9) } ?? false
                let score = (isResult ? 100 : 0) + used.count
                if best == nil || score > best!.score { best = (block, score) }
            }
            if best != nil { break }
        }
        return best?.block
    }

    /// The numbers a step writes, from LaTeX or plain text: "1{,}5" and "1,5" are 1.5,
    /// "\frac{21}{13}" and "21/13" are also read as their quotient.
    static func values(in step: String) -> [Double] {
        var text = step
        for (from, to) in [("{,}", "."), ("\\,", " "), ("\\!", ""), ("−", "-")] { text = text.replacingOccurrences(of: from, with: to) }
        text = text.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
        var found: [Double] = []
        let fraction = try? NSRegularExpression(pattern: #"\\frac\{\s*(\d+(?:\.\d+)?)\s*\}\{\s*(\d+(?:\.\d+)?)\s*\}|(\d+(?:\.\d+)?)\s*/\s*(\d+(?:\.\d+)?)"#)
        let range = NSRange(text.startIndex..., in: text)
        for match in fraction?.matches(in: text, range: range) ?? [] {
            let groups = [1, 2, 3, 4].map { Range(match.range(at: $0), in: text).flatMap { Double(text[$0]) } }
            if let top = groups[0] ?? groups[2], let bottom = groups[1] ?? groups[3], bottom != 0 { found.append(top / bottom) }
        }
        let number = try? NSRegularExpression(pattern: #"(?<![A-Za-z_^])\d+(?:\.\d+)?"#)
        // In order, so the last one is the step's result.
        var plain: [Double] = []
        for match in number?.matches(in: text, range: range) ?? [] {
            if let r = Range(match.range, in: text), let value = Double(text[r]) { plain.append(value) }
        }
        return found + plain
    }
}

enum GenericSolidKindCheck {
    /// The kinds whose slices the app can show travelling: discs, washers, shells and sections.
    static func sweeps(_ solid: GenericSolid) -> Bool {
        switch solid.kind {
        case .revolution, .sections: return true
        default: return false
        }
    }
}
