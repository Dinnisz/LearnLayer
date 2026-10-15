//
//  PremadeFigureInteractive.swift
//  LearnLayer
//

import Foundation

extension PremadeFigure {
    /// Premades that expose step playback and/or local parameter controls.
    static let interactiveStepTypes: Set<String> = Set([
        "arrayBars", "binarySearch", "linkedList", "stackQueue", "hashTable",
        "binaryTree", "heap", "graph", "equationSteps", "ruffini",
        "orbitalDiagram", "signTable", "variationTable", "taylorPolynomials",
        "seriesPartialSums", "riemannSums", "limitApproach",
        "motionScene", "verticalThrow", "inclinedBlock",
        "truthTable", "logicGates", "flowchart", "arrayLoop", "recursionTree",
        "argumentMap", "syllogismVenn", "fallacies", "squareOfOpposition",
    ] + Batch3Kind.allCases.map(\.rawValue))

    var supportsInteractiveSteps: Bool { Self.interactiveStepTypes.contains(type) }

    var supportsCustomNumberList: Bool { type == "arrayBars" || type == "binarySearch" }

    /// Sliders that require recompiling the premade (not just re-evaluating expressions).
    var needsParameterRecompile: Bool {
        if Self.batch3SliderTypes.contains(type) { return true }
        switch type {
        case "functionGraph", "parabola", "projectile", "wave", "lens", "tangentLine",
             "riemannSums", "seriesPartialSums", "limitApproach",
             "motionScene", "verticalThrow", "inclinedBlock",
             "lensRays", "mirrorRays", "refraction", "prismDispersion", "doubleSlit",
             "parallelPlates", "lorentzForce", "rcCircuitCurve", "acSignal",
             "truthTable", "logicGates", "flowchart", "arrayLoop", "recursionTree",
             "argumentMap", "syllogismVenn", "fallacies", "squareOfOpposition":
            return true
        default:
            return false
        }
    }

    /// Parses a comma- or space-separated list of positive numbers (max 12 items).
    static func parseNumberList(_ text: String, count: ClosedRange<Int> = 3...12) -> [Double]? {
        let pieces = text
            .replacingOccurrences(of: ";", with: ",")
            .split { $0 == "," || $0 == " " || $0 == "\t" }
            .map(String.init)
            .filter { !$0.isEmpty }
        guard count.contains(pieces.count) else { return nil }
        var values: [Double] = []
        for piece in pieces {
            let normalized = piece.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "−", with: "-")
            guard let value = Double(normalized), value.isFinite, value > 0 else { return nil }
            values.append(value)
        }
        return values
    }

    /// Rebuilds params with a new `values` array; keeps algorithm / target when present.
    func withValues(_ values: [Double]) -> PremadeFigure? {
        guard supportsCustomNumberList else { return nil }
        var next = params
        next["values"] = .array(values.map { .number($0) })
        if type == "binarySearch", let target = numberParam("target") {
            next["target"] = .number(target)
        }
        return PremadeFigure(type: type, params: next)
    }

    /// Applies slider values from the illustration view onto JSON params.
    func mergingParameters(_ values: [String: Double]) -> PremadeFigure {
        var next = params
        let values = adjustingBatch4(values, params: &next)
        for (key, value) in values {
            if mergeBatch4Parameter(key, value, into: &next) { continue }
            switch (type, key) {
            case ("tangentLine", "a"):
                // Moving the point must not slide the window the model left implicit (a ± width).
                let half = numberParam("width") ?? 2
                if next["xMin"] == nil, let original = numberParam("a") { next["xMin"] = .number(original - half) }
                if next["xMax"] == nil, let original = numberParam("a") { next["xMax"] = .number(original + half) }
                next["a"] = .number(value)
            case ("riemannSums", "n"):
                next["n"] = .number(Double(max(1, min(24, Int(value.rounded())))))
            case ("seriesPartialSums", "count"):
                next["count"] = .number(Double(max(3, min(24, Int(value.rounded())))))
            case ("functionGraph", "scale"):
                next["scale"] = .number(value)
            case ("refraction", "angle"):
                next["angle"] = .number(max(5, min(89, value)))
            case ("refraction", "n2"):
                next["n2"] = .number(max(1, min(4, value)))
            case ("prismDispersion", "incidence"):
                next["incidence"] = .number(max(56, min(75, value)))
            case ("rcCircuitCurve", "R"), ("rcCircuitCurve", "C"):
                next[key] = .number(value)
                next.removeValue(forKey: "tau")
            case ("probabilityTree", "p"):
                // The slider is the first probability of a two-branch first stage; the other is what is left.
                let first = max(0.05, min(0.95, value))
                next["p1"] = .array([.number(first), .number(1 - first)])
                next.removeValue(forKey: "p")
            case ("circularMotion", "r"), ("circularMotion", "v"):
                // The sliders give r and v, so a period or an angular speed given before no longer applies.
                next[key] = .number(value)
                next.removeValue(forKey: "T")
                next.removeValue(forKey: "omega")
                if key == "r" { next.removeValue(forKey: "radius") }
            case ("vennDiagram", "AB"), ("vennDiagram", "ABC"):
                // Counts are whole numbers; probabilities are not.
                let probability = params["measure"]?.string == "probability"
                next[key] = .number(probability ? value : value.rounded())
            case _ where Self.batch3IntegerParams["\(type).\(key)"] != nil:
                let range = Self.batch3IntegerParams["\(type).\(key)"] ?? 0...1
                next[key] = .number(Double(max(range.lowerBound, min(range.upperBound, Int(value.rounded())))))
            case ("acSignal", "frequency"):
                next["frequency"] = .number(max(1, value))
                next.removeValue(forKey: "period")
            default:
                next[key] = .number(value)
            }
        }
        return PremadeFigure(type: type, params: next)
    }

    func recompiled(title: String, language: String) -> Illustration? {
        compile(title: title, language: language)
    }

    static func slider(_ name: String, label: String, value: Double, min: Double, max: Double) -> Illustration.Parameter {
        .init(name: name, label: label, value: value, min: min, max: max)
    }
}
