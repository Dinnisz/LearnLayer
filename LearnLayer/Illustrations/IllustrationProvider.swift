//
//  IllustrationProvider.swift
//  LearnLayer
//

import Foundation

extension DiskCache where Value == Illustration {
    static let illustrations = DiskCache(fileName: "illustrations.json", maxEntries: 100)
}

/// Gets the illustration of an exam question part from the fast model, once:
/// it is saved. One the app can't draw (an unknown name, a broken
/// expression) is asked for again, then given up.
enum IllustrationProvider {
    enum Failure: LocalizedError {
        case notDrawable

        var errorDescription: String? { String(localized: "Couldn’t draw this one.") }
    }

    /// `-stage` re-renders must not pay again when a drawing was saved before.
    static var stageReusesSavedDrawing: Bool {
        ProcessInfo.processInfo.arguments.contains("-stage")
    }

    private static let legacyPromptVersions = ["7", "6"]

    /// Cache identity for `-stage` reuse; never includes the illustration prompt version.
    static func stageCacheKey(groupText: String, label: String, answer: String) -> String {
        DiskCache<Illustration>.key(
            for: "stage-illustration", SolutionProvider.stageQuestion(groupText), label, answer
        )
    }

    /// Keyed by the answer too: a corrected solution gets a new drawing.
    static func key(groupText: String, label: String, answer: String = "", promptVersion: String = IllustrationPrompt.version) -> String {
        if stageReusesSavedDrawing {
            return stageCacheKey(groupText: groupText, label: label, answer: answer)
        }
        return DiskCache<Illustration>.key(for: promptVersion, groupText, label, answer)
    }

    static func cached(groupText: String, part: ProblemSolution.Part) -> Illustration? {
        stored(groupText: groupText, part: part)
    }

    /// Seeds a drawing saved by a previous `-solve` for `-stage` reuse.
    static func seedStageCache(groupText: String, part: ProblemSolution.Part, illustration: Illustration) {
        let primary = key(groupText: groupText, label: part.label, answer: part.answer.text)
        DiskCache<Illustration>.illustrations.store(illustration, for: primary)
    }

    private static func stored(groupText: String, part: ProblemSolution.Part) -> Illustration? {
        let primary = key(groupText: groupText, label: part.label, answer: part.answer.text)
        if let saved = DiskCache<Illustration>.illustrations.cachedScript(for: primary) { return saved }
        guard stageReusesSavedDrawing else { return nil }
        for version in legacyPromptVersions {
            let legacy = DiskCache<Illustration>.key(for: version, groupText, part.label, part.answer.text)
            guard legacy != primary, let saved = DiskCache<Illustration>.illustrations.cachedScript(for: legacy) else { continue }
            DiskCache<Illustration>.illustrations.store(saved, for: primary)
            return saved
        }
        return nil
    }

    /// Three or more lines of numbers only ("0,10 0,47"): a table of measurements.
    static func hasDataTable(_ text: String) -> Bool {
        text.components(separatedBy: .newlines).filter {
            $0.range(of: #"^\s*-?\d+(?:[.,]\d+)?(?:\s+-?\d+(?:[.,]\d+)?)+\s*$"#, options: .regularExpression) != nil
        }.count >= 3
    }

    /// `images`: the question's pictures, sent only for a circuit (its netlist must copy the figure).
    /// `topicText`: what decides a 3D figure or a circuit (`ExamQuestion.figureTopicText`): the clicked question and
    /// its group's shared statement, not a sibling question's capacitor. Nil: the group's text.
    static func illustration(
        groupText: String, part: ProblemSolution.Part, figure: String?, images: [Data] = [], topicText: String? = nil
    ) async throws -> Illustration {
        let topicText = topicText ?? groupText
        let circuitImages = FigureTopic.isCircuit(topicText) ? images : []
        // A space figure is drawn by the app: an oblique box, the labelled
        // vertices and the line. A flat template would pile points that differ only in depth.
        if let drawn = part.space?.projectedIllustration(title: part.topic ?? part.asks, labelOrigin: false) {
            return drawn
        }
        let language = SolutionProvider.language(of: groupText)
        if let saved = stored(groupText: groupText, part: part) {
            return finish(saved, part: part, language: language)
        }
        // Laid out again on every read, so a saved template follows the app's layout.
        let fetched = try await DiskCache<Illustration>.illustrations.script(for: key(groupText: groupText, label: part.label, answer: part.answer.text)) {
            if ExplanationProvider.usesMock, let sample = Illustration.loadSamples().first { return sample }
            let apiKey = try AIGateway.requireCredential()
            // A 3D figure (a solid, a circuit) goes to the fast solver: Haiku misread circuits and often
            // left a solid out on the first try; the app checks the figure against the answer anyway.
            let wants3D = FigureTopic.wants3D(topicText)
            let client = OpenRouterClient(apiKey: apiKey, model: wants3D ? ModelRouting.gemini : AISettings.defaultModel)
            var note: String?
            for attempt in 0..<2 {
                var reply = try await client.illustration(
                    groupText: groupText, part: part, figure: figure, language: language, note: note, images: circuitImages
                )
                // A volume the question asks to see in 3D: the 2D revolution animation becomes the generic solid.
                if wants3D, var premade = reply.premade, premade.type == "revolutionVolume" {
                    premade.type = GenericSolid.premadeType
                    premade.params["kind"] = .string("revolution")
                    reply.premade = premade
                }
                #if DEBUG
                print("[figure] attempt \(attempt) premade \(reply.premade.map { "\($0.type) \($0.params)" } ?? "nil"), \(reply.elements.count) elements")
                #endif
                // A question that wants its solid or circuit in 3D gets a 3D figure or none: a 2D stand-in
                // (a sphere for a solid of sections, a flat curve) would show another object.
                if wants3D, Figure3DSpec(premade: reply.premade) == nil {
                    guard attempt == 0 else { throw Failure.notDrawable }
                    note = "This question's figure must be 3D: reply with premade \"solid3d\" (the solid from its equations) "
                        + "or \"circuit\" (its netlist), \"elements\": [], \"template\": null."
                    continue
                }
                // Turned about another axis than the statement names: about that one, when the volume then agrees.
                if let premade = reply.premade, case .generic(let solid)? = Figure3DSpec(premade: premade)?.shape,
                   SolidCheck.agrees(solid, answer: part.answer.text) == false,
                   let fixed = SolidCheck.repaired(solid, statement: groupText, answer: part.answer.text)?.premade {
                    reply.premade = fixed
                }
                // A solid must have the volume the answer gives (the right axis, both curves, the interval).
                if let premade = reply.premade, let spec = Figure3DSpec(premade: premade),
                   SolidCheck.agrees(spec, answer: part.answer.text) == false {
                    guard attempt == 0 else { throw Failure.notDrawable }
                    let volume: Double? = if case .generic(let solid) = spec.shape { SolidCheck.volume(solid) } else { spec.volumes.first }
                    let measured = volume.map { String(format: "%.4g", $0) } ?? "?"
                    note = "Your solid's volume is \(measured), but the answer is \(part.answer.text): the figure is not the "
                        + "question's solid. Check the axis of rotation (\"axis\" and \"k\" for a line y = k or x = k), the "
                        + "second curve \"g\" and the interval, and reply with premade \"solid3d\"."
                    continue
                }
                // A circuit must have the resistance the answer gives between its terminals.
                if let premade = reply.premade, let spec = CircuitSpec(premade: premade),
                   CircuitCheck.verdict(spec, answer: part.answer.text) == .refuse {
                    guard attempt == 0 else { throw Failure.notDrawable }
                    let measured = spec.terminals.flatMap { CircuitSolver.equivalentResistance(spec, between: $0[0], and: $0[1]) }
                    note = "Your circuit does not match the figure: between its terminals it measures "
                        + (measured.map { CircuitSpec.engineering($0, unit: "Ω") } ?? "no resistance (they are not joined)")
                        + ", but the answer is \(part.answer.text). Look at the figure again node by node (which node each "
                        + "resistor starts and ends at) and reply with the corrected netlist, values in ohms."
                    continue
                }
                let prepared = FigureRenderingPolicy.prepare(
                    reply, language: language, userRequestedFigure: true,
                    modelNeedsFigure: reply.needsFigure == true || part.figureTopic != nil
                )
                if prepared.outcome == .withheld, !reply.elements.isEmpty, !reply.isAllowedFreeForm {
                    if attempt == 0 {
                        note = "Your last reply drew free-form elements, which this question can't use: reply again with "
                            + "\"premade\" {\"type\", \"params\"} or the template that fits (function, series, geometry, …) "
                            + "and \"elements\": []. For a graph, use premade \"functionGraph\" or template \"function\" with f in x."
                        continue
                    }
                    if let fallback = IllustrationFallback.scene(groupText: groupText, part: part, language: language) {
                        return fallback
                    }
                    return prepared.illustration
                }
                // A table of measurements is drawn as the data and its fit, not the apparatus.
                if attempt == 0, reply.template?.kind != .series, hasDataTable(groupText) {
                    note = "The question gives a table of measurements: reply with the \"series\" template holding "
                        + "the table's points and \"fit\" (\"linear\" or \"throughOrigin\"), and \"elements\": []."
                    continue
                }
                if attempt == 0, reply.premade != nil, reply.template == nil,
                   prepared.outcome != .premade, prepared.illustration.elements.isEmpty {
                    note = "Your \"premade\" figure could not be drawn (unknown type or invalid params). Reply again with a "
                        + "\"template\" or, where it is allowed, free-form elements, and \"premade\": null."
                    continue
                }
                if CompiledIllustration(prepared.illustration).isDrawable { return prepared.illustration }
                if attempt == 1, let fallback = IllustrationFallback.scene(groupText: groupText, part: part, language: language) {
                    return fallback
                }
            }
            if let fallback = IllustrationFallback.scene(groupText: groupText, part: part, language: language) {
                return fallback
            }
            throw Failure.notDrawable
        }
        return finish(fetched, part: part, language: language)
    }

    private static func finish(_ illustration: Illustration, part: ProblemSolution.Part, language: String) -> Illustration {
        if stageReusesSavedDrawing { return illustration }
        return illustration.plottingAuxiliarySum(using: part).compilingTemplate(language: language)
    }
}
