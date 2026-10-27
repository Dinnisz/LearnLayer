//
//  ExplanationSession.swift
//  LearnLayer
//

import Foundation
import Observation

/// One explanation. The student chose how to be helped (explain, graph, or
/// try it themselves); the same steps from the model serve all three.
@Observable
final class ExplanationSession: GraphControlling {
    enum State {
        case loading
        case needsKey
        case failed(String)
        case ready
    }

    /// What the student picked in the menu at the click.
    enum Intent {
        /// Explain it now, with marks and the graph.
        case explain
        /// Just the interactive graph.
        case graph
        /// A question first, at most one hint, then "Show me".
        case tryIt
        /// The equation solved line by line, like Photomath.
        case solve
    }

    enum Feedback {
        case correct, notQuite
    }

    let equation: Equation
    /// Nil while the student is still choosing; the answer is already loading.
    private(set) var intent: Intent?
    /// A function-study task chosen from the Portuguese menu, when any.
    private(set) var studyAction: EquationStudyAction?
    private(set) var state = State.loading
    private(set) var script: ExplanationScript?
    /// The model that wrote the script on show.
    private(set) var model = AISettings.model
    /// Indices of the script's steps that are showing, in order.
    private(set) var visible: [Int] = []
    /// Where in `visible` the last group revealed together starts; the bubble shows that group.
    private(set) var groupStart = 0
    private(set) var feedback: Feedback?
    /// Some of the model's maths could not be confirmed, even after a retry.
    private(set) var isUnverified = false
    /// Current value of the draggable parameter.
    private(set) var parameterValue = 0.0
    /// Where the shaded area ends, once the student has dragged it.
    private(set) var areaEnd: Double?
    /// Bumped to make the car drive again from the start.
    private(set) var runID = 0
    /// How the student did, remembered for spaced repetition.
    private(set) var usedHint = false
    private(set) var answeredCorrectly = false

    private var loadTask: Task<Void, Never>?

    init(equation: Equation, intent: Intent? = nil) {
        self.equation = equation
        self.intent = intent
        state = intent == nil ? .ready : .loading
    }

    // MARK: Loading

    /// Loads the explanation; `model` asks a specific model (for "Explain better").
    func load(model: String? = nil) {
        guard intent != nil || studyAction != nil else { return }
        loadTask?.cancel()
        let model = model ?? AISettings.model
        // Explained before: show it at once, without a request. If the
        // default model's maths didn't check out, its stronger retry was saved too.
        if let cached = ExplanationProvider.cachedScript(for: equation, studyAction: studyAction, model: model) {
            if Verifier.passes(cached) {
                show(cached.checked(against: equation), model: model, verified: true)
                return
            }
            if model != AISettings.strongModel,
               let retried = ExplanationProvider.cachedScript(for: equation, studyAction: studyAction, model: AISettings.strongModel) {
                show(retried.checked(against: equation), model: AISettings.strongModel, verified: Verifier.passes(retried))
                return
            }
        }
        state = .loading
        loadTask = Task { [equation, studyAction] in
            do {
                var script = try await ExplanationProvider.script(for: equation, studyAction: studyAction, model: model)
                var usedModel = model
                // Wrong maths is worse than slow maths: retry once on the stronger model.
                if !Verifier.passes(script), model != AISettings.strongModel {
                    script = try await ExplanationProvider.script(for: equation, studyAction: studyAction, model: AISettings.strongModel)
                    usedModel = AISettings.strongModel
                }
                guard !Task.isCancelled else { return }
                show(script.checked(against: equation), model: usedModel, verified: Verifier.passes(script))
            } catch ExplanationProvider.Failure.missingKey {
                state = .needsKey
            } catch let error where OpenRouterClient.isSignedOut(error) {
                state = .needsKey
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed(error.localizedDescription)
            }
        }
    }

    /// Asks the stronger model for a fresh explanation.
    func explainBetter() {
        notePreference(.explainBetter(nil))
        noteBelief(.explainBetter)
        load(model: AISettings.strongModel)
    }

    var canExplainBetter: Bool {
        if case .ready = state { return model != AISettings.strongModel }
        return false
    }

    func cancel() { loadTask?.cancel() }

    private func show(_ script: ExplanationScript, model: String, verified: Bool) {
        self.script = script
        self.model = model
        isUnverified = !verified
        parameterValue = script.graph?.draggableParameter?.value ?? 0
        areaEnd = nil
        applyIntent()
        state = .ready
    }

    /// The student picked what they want from the options beside the equation.
    func choose(_ intent: Intent) {
        guard self.intent == nil else { return }
        self.intent = intent
        if script == nil {
            state = .loading
            load()
        } else {
            applyIntent()
        }
    }

    /// Portuguese study menu beside a clicked function or equation.
    func chooseStudy(_ action: EquationStudyAction, parsed: ParsedStandaloneMath?) {
        guard intent == nil else { return }
        if action.requiresFunction, parsed == nil {
            studyAction = nil
            intent = .solve
        } else {
            studyAction = action
            intent = .solve
        }
        state = .loading
        load()
    }

    /// Shows the steps that fit the chosen intent (nothing until both the
    /// answer and the choice are in).
    private func applyIntent() {
        feedback = nil
        groupStart = 0
        guard let script, let intent else {
            visible = []
            return
        }
        let indices = script.steps.indices
        let question = indices.first { script.steps[$0].kind == .question }
        let explanation = indices.filter { [.step, .animation].contains(script.steps[$0].kind) }
        let animation = indices.filter { script.steps[$0].kind == .animation }
        switch intent {
        case .tryIt:
            visible = question.map { [$0] } ?? explanation
        case .graph:
            visible = script.graph != nil && !animation.isEmpty ? animation : explanation
        case .explain:
            visible = explanation
        case .solve:
            // With nothing to solve, explain instead.
            visible = (script.solving ?? []).isEmpty ? explanation : []
        }
    }

    /// The lines to show when solving, once the answer is in.
    var solvingLines: [ExplanationScript.SolvingLine] {
        intent == .solve ? script?.solving ?? [] : []
    }

    /// Meanings of the symbols, once the answer is in.
    var symbols: [ExplanationScript.Symbol] { script?.symbols ?? [] }

    // MARK: What is showing

    var steps: [ExplanationScript.Step] {
        guard let script else { return [] }
        return visible.map { script.steps[$0] }
    }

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

    /// A premade figure compiled on the device (study menu or model params).
    var compiledFigure: CompiledIllustration? {
        guard case .ready = state else { return nil }
        let language = AISettings.studentLanguage
        let asked = studyAction != nil || intent == .graph
        return ExplanationFigure.compiled(
            script: script, studyAction: studyAction, equationText: equation.text,
            language: language, userRequestedFigure: asked
        )
    }

    /// Draggable graph with car or parameters, when no premade covers it.
    var usesInteractiveGraph: Bool {
        guard compiledFigure == nil, let graph = script?.graph, graph.isDrawable else { return false }
        return graph.showsCar || graph.draggableParameter != nil
    }

    var showsPremadeFigure: Bool {
        guard compiledFigure != nil else { return false }
        if studyAction != nil { return true }
        if intent == .graph { return true }
        return steps.contains { $0.showsGraph == true || $0.kind == .animation }
    }

    var showsGraph: Bool {
        if showsPremadeFigure { return true }
        guard usesInteractiveGraph else { return false }
        return steps.contains { $0.showsGraph == true || $0.kind == .animation }
    }

    /// Steps not showing yet that "Show me" would reveal.
    private var remainingExplanation: [Int] {
        guard let script else { return [] }
        return script.steps.indices.filter {
            !visible.contains($0) && [.step, .animation].contains(script.steps[$0].kind)
        }
    }

    var hasMoreSteps: Bool { intent == .tryIt && !remainingExplanation.isEmpty }

    private var unseenHint: Int? {
        guard let script else { return nil }
        return script.steps.indices.first { script.steps[$0].kind == .hint && !visible.contains($0) }
    }

    /// One hint, only while the student is trying it themselves.
    var canShowHint: Bool { intent == .tryIt && !usedHint && unseenHint != nil && hasMoreSteps }

    func showHint() {
        guard canShowHint, let hint = unseenHint else { return }
        groupStart = visible.count
        visible.append(hint)
        feedback = nil
        usedHint = true
        notePreference(.hint(.rule))
    }

    /// Everything else at once: the explanation, the marks and the graph.
    func showAll(record: Bool = true) {
        let rest = remainingExplanation
        guard !rest.isEmpty else { return }
        groupStart = visible.count
        visible.append(contentsOf: rest)
        if record { notePreference(.showSolution) }
    }

    /// The student answered the question by clicking part of the equation.
    func answer(_ target: String) {
        guard intent == .tryIt, hasMoreSteps,
              let expected = script?.steps.first(where: { $0.kind == .question })?.answer
        else { return }
        if target == expected {
            answeredCorrectly = !usedHint && feedback == nil
            noteBelief(usedHint ? .guidedCorrect : .similarCorrect)
            showAll(record: false)
            feedback = .correct
        } else {
            feedback = .notQuite
        }
    }

    // MARK: The graph

    func setParameterValue(_ value: Double) {
        guard let parameter = script?.graph?.draggableParameter else { return }
        parameterValue = min(parameter.max, max(parameter.min, value))
    }

    func setAreaEnd(_ value: Double) { areaEnd = value }

    func replayCar() { runID += 1 }

    private func notePreference(_ signal: PreferenceSignal) {
        let concept = ConceptSlug.make(equation.text)
        let area = ConceptSlug.area(StudyStore.shared.currentSubject ?? "")
        let belief = MemoryStore.shared.belief(for: concept)
        let kind: ExplanationKind = studyAction == nil ? .formula : .exercise
        MemoryStore.shared.observe(signal, area: area, state: belief.state, kind: kind)
    }

    private func noteBelief(_ event: BeliefEvent) {
        MemoryStore.shared.observe(event, concept: ConceptSlug.make(equation.text))
    }
}

extension ExplanationScript {
    /// Drops anything that points at text the equation doesn't have, and a
    /// graph the app can't draw.
    func checked(against equation: Equation) -> ExplanationScript {
        var script = self
        let symbol = steps.first { $0.kind == .question }?.answer ?? graph?.draggable
        script.steps = steps.map { step in
            var step = step
            if let text = step.text {
                step.text = Self.aligningParameterSymbol(in: text, equation: equation.text, symbol: step.answer ?? symbol)
            }
            step.marks = step.marks?.filter { equation.rectOnPage(of: $0.target) != nil }
            if let answer = step.answer, equation.rectOnPage(of: answer) == nil { step.answer = nil }
            return step
        }
        if let graph {
            let readable = graph.withReadableCurve()
            script.graph = readable.isDrawable ? readable : nil
        }
        script.symbols = symbols?.filter { equation.rectOnPage(of: $0.target) != nil }
        return script
    }
}
