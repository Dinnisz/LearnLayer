//
//  ExplanationSession.swift
//  LearnLayer
//

import Observation

/// Where the student is in one explanation: question → hint → step →
/// animation, each revealed only when the student asks or answers.
@Observable
final class ExplanationSession {
    enum Feedback {
        case correct, notQuite
    }

    let script: ExplanationScript
    /// How many steps are showing, counted from the first. Starts at the question.
    private(set) var revealedSteps = 1
    private(set) var feedback: Feedback?
    /// Current acceleration on the graph; the student changes it by dragging the curve.
    var acceleration: Double
    /// Bumped to make the car drive again from the start.
    private(set) var runID = 0

    init(script: ExplanationScript) {
        self.script = script
        self.acceleration = script.motion?.a ?? 0
    }

    var steps: ArraySlice<ExplanationScript.Step> { script.steps.prefix(revealedSteps) }

    var currentStep: ExplanationScript.Step? { steps.last }

    var marks: [ExplanationScript.Mark] {
        var seen = Set<ExplanationScript.Mark>()
        return steps.flatMap { $0.marks ?? [] }.filter { seen.insert($0).inserted }
    }

    var showsGraph: Bool { steps.contains { $0.showsGraph == true } }

    var hasMoreSteps: Bool { revealedSteps < script.steps.count }

    func revealNextStep() {
        guard hasMoreSteps else { return }
        revealedSteps += 1
        feedback = nil
    }

    /// The student answered the question by clicking part of the equation.
    func answer(_ target: String) {
        guard currentStep?.kind == .question, let expected = currentStep?.answer else { return }
        if target == expected {
            feedback = .correct
            // Skip the hint: reveal up to the step that explains the answer.
            if let stepIndex = script.steps.firstIndex(where: { $0.kind == .step }) {
                revealedSteps = max(revealedSteps, stepIndex + 1)
            }
        } else {
            feedback = .notQuite
        }
    }

    func setAcceleration(_ value: Double) {
        guard let range = script.motion?.aRange else { return }
        acceleration = min(range.upperBound, max(range.lowerBound, value))
    }

    func replayCar() { runID += 1 }
}
