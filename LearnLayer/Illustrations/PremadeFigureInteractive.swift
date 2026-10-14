//
//  PremadeFigureInteractive.swift
//  LearnLayer
//

import Foundation

extension PremadeFigure {
    /// Animated premades the student can step through in the illustration view.
    static let interactiveStepTypes: Set<String> = [
        "arrayBars", "binarySearch", "linkedList", "stackQueue", "hashTable",
        "binaryTree", "heap", "graph", "equationSteps", "ruffini",
    ]

    var supportsInteractiveSteps: Bool { Self.interactiveStepTypes.contains(type) }

    var supportsCustomNumberList: Bool { type == "arrayBars" || type == "binarySearch" }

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

    func recompiled(title: String, language: String) -> Illustration? {
        compile(title: title, language: language)
    }
}
