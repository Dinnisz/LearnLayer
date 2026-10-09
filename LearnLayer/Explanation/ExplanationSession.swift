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
    /// First step of the last group revealed together; the bubble shows that group.
    private(set) var groupStart = 0
    private(set) var feedback: Feedback?
    /// Current value of the graph's parameter; the student changes it by dragging the curve.
    private(set) var parameterValue = 0.0
    /// Bumped to make the car drive again from the start.
    private(set) var runID = 0
    /// How the student did, remembered for spaced repetition.
    private(set) var usedHint = false
    private(set) var answeredCorrectly = false

    private var loadTask: Task<Void, Never>?

    init(equation: Equation) {
        self.equation = equation
    }

    func load() {
        loadTask?.cancel()
        if let cached = ExplanationProvider.cachedScript(for: equation) {
            show(cached.checked(against: equation))
            return
        }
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
        feedback = nil
        groupStart = 0
        // A formula to understand is explained at once; otherwise ask first.
        if script.mode == .direct || script.steps.first?.kind != .question {
            revealedSteps = script.steps.count
        } else {
            revealedSteps = 1
        }
        state = .ready
    }

    var steps: ArraySlice<ExplanationScript.Step> { script?.steps.prefix(revealedSteps) ?? [] }

    var currentStep: ExplanationScript.Step? { steps.last }

    /// The steps revealed by the student's last action, shown together in the bubble.
    var currentGroup: ArraySlice<ExplanationScript.Step> { steps.dropFirst(groupStart) }

    var marks: [ExplanationScript.Mark] {
        var seen = Set<ExplanationScript.Mark>()
        return steps.flatMap { $0.marks ?? [] }.filter { seen.insert($0).inserted }
    }

    /// How many marks were already drawn before the last group, so new ones can follow in turn.
    var marksBeforeGroup: Int {
        Set(steps.prefix(groupStart).flatMap { $0.marks ?? [] }).count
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

    /// A hint is offered only while the next step is one.
    var canShowHint: Bool {
        guard hasMoreSteps, let script else { return false }
        return script.steps[revealedSteps].kind == .hint
    }

    func showHint() {
        guard canShowHint else { return }
        groupStart = revealedSteps
        revealedSteps += 1
        feedback = nil
        usedHint = true
    }

    /// Everything else at once: the explanation, the marks and the graph.
    func showAll() {
        guard hasMoreSteps, let script else { return }
        groupStart = revealedSteps
        revealedSteps = script.steps.count
    }

    /// The student answered the question by clicking part of the equation.
    func answer(_ target: String) {
        guard currentStep?.kind == .question || currentStep?.kind == .hint,
              let expected = script?.steps.first?.answer
        else { return }
        if target == expected {
            answeredCorrectly = !usedHint && feedback == nil
            showAll()
            feedback = .correct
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
