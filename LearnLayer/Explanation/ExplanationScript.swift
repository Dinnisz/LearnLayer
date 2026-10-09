//
//  ExplanationScript.swift
//  LearnLayer
//

import Foundation

/// The JSON of steps an explanation is animated from. Later the LLM writes
/// it (roadmap step 6); for now it comes from Resources/MockExplanation.json.
/// The model only ever describes steps; the app decides how to animate them.
struct ExplanationScript: Codable {
    var equation: String
    var motion: Motion?
    var steps: [Step]

    struct Step: Codable {
        enum Kind: String, Codable {
            case question, hint, step, animation
        }

        var kind: Kind
        var text: String?
        /// For a question: the piece of the equation that answers it.
        var answer: String?
        var marks: [Mark]?
        /// Draw the axes, the curve and the car.
        var showsGraph: Bool?
    }

    struct Mark: Codable, Hashable {
        enum Style: String, Codable {
            case circle, underline
        }

        var style: Style
        /// The piece of the equation to mark, e.g. "a" or "½at²".
        var target: String
    }

    /// x(t) = x0 + v0·t + ½·a·t², drawn for t in 0...duration.
    struct Motion: Codable {
        var x0: Double
        var v0: Double
        var a: Double
        var duration: Double
        var aRange: ClosedRange<Double>

        func position(at t: Double, a: Double? = nil) -> Double {
            x0 + v0 * t + 0.5 * (a ?? self.a) * t * t
        }

        /// Largest position over the allowed range of `a`, used to keep the axes fixed.
        var maxPosition: Double {
            max(position(at: duration, a: aRange.upperBound), position(at: duration, a: aRange.lowerBound), 1)
        }
    }

    static func loadMock() -> ExplanationScript? {
        guard let url = Bundle.main.url(forResource: "MockExplanation", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(ExplanationScript.self, from: data)
    }
}
