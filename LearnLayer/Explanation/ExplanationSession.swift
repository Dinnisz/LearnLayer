//
//  ExplanationSession.swift
//  LearnLayer
//

import Foundation
import Observation

/// Where the student is in one explanation: question → hint → step →
/// animation, each revealed only when the student asks or answers.
@Observable
final class ExplanationSession {
    enum State {
        case loading
        case needsKey
        case failed(String)
        case ready
    }

    enum Feedback {
        case correct, notQuite
    }

    let equation: Equation
    private(set) var state = State.loading
    private(set) var script: ExplanationScript?
    /// How many steps are showing, counted from the first. Starts at the question.
    private(set) var revealedSteps = 1
    private(set) var feedback: Feedback?
    /// Current value of the graph's parameter; the student changes it by dragging the curve.
    private(set) var parameterValue = 0.0
    /// Bumped to make the car drive again from the start.
    private(set) var runID = 0

    private var loadTask: Task<Void, Never>?

    init(equation: Equation) {
        self.equation = equation
    }

    func load() {
        loadTask?.cancel()
        state = .loading
        loadTask = Task { [equation] in
            do {
                let script = try await ExplanationProvider.script(for: equation)
                guard !Task.isCancelled else { return }
                show(script.checked(against: equation))
            } catch ExplanationProvider.Failure.missingKey {
                state = .needsKey
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() { loadTask?.cancel() }

    private func show(_ script: ExplanationScript) {
        self.script = script
        parameterValue = script.graph?.parameter?.value ?? 0
        revealedSteps = 1
        feedback = nil
        state = .ready
    }

    var steps: ArraySlice<ExplanationScript.Step> { script?.steps.prefix(revealedSteps) ?? [] }

    var currentStep: ExplanationScript.Step? { steps.last }

    var marks: [ExplanationScript.Mark] {
        var seen = Set<ExplanationScript.Mark>()
        return steps.flatMap { $0.marks ?? [] }.filter { seen.insert($0).inserted }
    }

    /// Pieces of the equation the student can click to answer.
    var clickableTargets: [String] {
        guard let script else { return [] }
        let answers = script.steps.compactMap(\.answer)
        let marked = script.steps.flatMap { $0.marks ?? [] }.map(\.target)
        return Array(Set(answers + marked))
    }

    var showsGraph: Bool { script?.graph != nil && steps.contains { $0.showsGraph == true } }

    var hasMoreSteps: Bool { revealedSteps < (script?.steps.count ?? 0) }

    var nextStepKind: ExplanationScript.Step.Kind? {
        guard hasMoreSteps, let script else { return nil }
        return script.steps[revealedSteps].kind
    }

    func revealNextStep() {
        guard hasMoreSteps else { return }
        revealedSteps += 1
        feedback = nil
    }

    /// The student answered the question by clicking part of the equation.
    func answer(_ target: String) {
        guard currentStep?.kind == .question, let expected = currentStep?.answer, let script else { return }
        if target == expected {
            feedback = .correct
            // Skip the hints: reveal up to the step that explains the answer.
            if let stepIndex = script.steps.firstIndex(where: { $0.kind == .step }) {
                revealedSteps = max(revealedSteps, stepIndex + 1)
            }
        } else {
            feedback = .notQuite
        }
    }

    func setParameterValue(_ value: Double) {
        guard let parameter = script?.graph?.parameter else { return }
        parameterValue = min(parameter.max, max(parameter.min, value))
    }

    func replayCar() { runID += 1 }
}

extension ExplanationScript {
    /// Drops anything that points at text the equation doesn't have, and makes
    /// sure the explanation opens with a question.
    func checked(against equation: Equation) -> ExplanationScript {
        var script = self
        script.steps = steps.map { step in
            var step = step
            step.marks = step.marks?.filter { equation.rectOnPage(of: $0.target) != nil }
            if let answer = step.answer, equation.rectOnPage(of: answer) == nil { step.answer = nil }
            return step
        }
        if let graph, graph.xMax <= graph.xMin || graph.coefficients.isEmpty { script.graph = nil }
        if let parameter = script.graph?.parameter, parameter.max <= parameter.min { script.graph?.parameter = nil }
        if let first = script.steps.firstIndex(where: { $0.kind == .question }), first > 0 {
            script.steps.insert(script.steps.remove(at: first), at: 0)
        }
        return script
    }
}
