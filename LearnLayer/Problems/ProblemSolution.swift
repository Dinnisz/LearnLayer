//
//  ProblemSolution.swift
//  LearnLayer
//

import Foundation

/// The model's worked solution for one group of exam questions (I.1, I.2,
/// I.3…), solved together so later parts build on earlier results. The app
/// shows it a hint or a step at a time, and checks the student's own answers
/// against `answer.expression`.
struct ProblemSolution: Codable {
    var subject: String
    var parts: [Part]
    /// Physics checks the app evaluates before trusting the answers.
    var checks: [ExplanationScript.Check]
    /// A curve worth drawing (e.g. E_z and V against z), or nil.
    var graph: ExplanationScript.Graph?
    /// Some part depends on a figure the model could not read.
    var needsFigure: Bool
    /// For a timing diagram to fill in: the levels and the circuit behind them.
    var timing: TimingAnswer?

    struct Part: Codable {
        /// The label as printed: "I.1".
        var label: String
        /// What the part asks, in one sentence.
        var asks: String
        /// One hint that doesn't give the answer away.
        var hint: String
        var steps: [String]
        var answer: Answer
        /// Labels of earlier parts whose results this one uses.
        var uses: [String]
        /// Questions a student might ask next ("Why is V₅ = 0?").
        var followUps: [String]?
    }

    struct Answer: Codable {
        /// The result as the student would write it, in Unicode.
        var text: String
        /// The same result in ASCII for checking ("sigma/(2*eps0)*(sqrt(R^2+z^2)-abs(z))"), or nil when it is not a formula.
        var expression: String?
    }

    func part(_ label: String) -> Part? {
        parts.first { $0.label == label }
    }
}
