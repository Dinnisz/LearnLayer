//
//  ExplanationFigure.swift
//  LearnLayer
//

import Foundation

/// Local premade figures for a clicked equation, before or after the model
/// returns numeric params.
enum ExplanationFigure {
    static func compiled(
        script: ExplanationScript?,
        studyAction: EquationStudyAction?,
        equationText: String,
        language: String,
        userRequestedFigure: Bool
    ) -> CompiledIllustration? {
        guard userRequestedFigure || script?.needsFigure == true else { return nil }
        guard let premade = choosePremade(script: script, studyAction: studyAction, equationText: equationText) else {
            return nil
        }
        let title = script?.subject ?? "Figure"
        var scene = Illustration(title: title, width: 10, height: 6, parameters: [], elements: [], premade: premade)
            .applyingPremadeFigure(language: language)
        let compiled = CompiledIllustration(scene)
        return compiled.isDrawable ? compiled : nil
    }

    /// Premade from the model's JSON when it compiles; otherwise built locally from the study menu and graph.
    static func choosePremade(
        script: ExplanationScript?,
        studyAction: EquationStudyAction?,
        equationText: String
    ) -> PremadeFigure? {
        if let model = script?.premade,
           model.compile(title: "Figure", language: AISettings.studentLanguage) != nil {
            return model
        }
        let parsed = ParsedStandaloneMath.parse(equationText)
        if let studyAction, let local = localPremade(action: studyAction, parsed: parsed, script: script) {
            return local
        }
        if let graph = script?.graph, graph.isDrawable,
           let expression = try? Expression(graph.expression), expression.variables.isSubset(of: [graph.variable]) {
            return PremadeFigure(
                type: PremadeFigure.Kind.functionGraph.rawValue,
                params: [
                    "f": .string(graph.expression),
                    "xMin": .number(graph.xMin),
                    "xMax": .number(graph.xMax),
                ]
            )
        }
        return nil
    }

    static func localPremade(
        action: EquationStudyAction,
        parsed: ParsedStandaloneMath?,
        script: ExplanationScript?
    ) -> PremadeFigure? {
        guard let kind = action.premadeFigure else { return nil }
        switch action {
        case .solveEquation:
            return equationStepsPremade(script: script, equation: parsed?.raw)
        case .integral:
            return integralPremade(parsed: parsed, script: script)
        default:
            return functionGraphPremade(parsed: parsed, script: script)
        }
    }

    private static func functionGraphPremade(parsed: ParsedStandaloneMath?, script: ExplanationScript?) -> PremadeFigure? {
        let graph = script?.graph
        let expression = parsed?.expression ?? graph?.expression
        guard let expression, let _ = try? Expression(expression) else { return nil }
        let xMin = graph?.xMin ?? -5
        let xMax = graph?.xMax ?? 5
        guard xMax > xMin else { return nil }
        var params: [String: PremadeFigure.PremadeValue] = [
            "f": .string(expression),
            "xMin": .number(xMin),
            "xMax": .number(xMax),
        ]
        if let marks = graph?.marks, !marks.isEmpty {
            params["marks"] = .array(marks.map { mark in
                .object(["x": .string(String(mark.x)), "text": .string(mark.label)])
            })
        }
        return PremadeFigure(type: PremadeFigure.Kind.functionGraph.rawValue, params: params)
    }

    private static func integralPremade(parsed: ParsedStandaloneMath?, script: ExplanationScript?) -> PremadeFigure? {
        guard let expression = parsed?.expression ?? script?.graph?.expression,
              let _ = try? Expression(expression) else { return nil }
        let area = script?.graph?.area
        let a = area?.from ?? script?.graph?.xMin ?? 0
        let b = area?.to ?? script?.graph?.xMax ?? 1
        guard b > a else { return nil }
        return PremadeFigure(
            type: PremadeFigure.Kind.integralArea.rawValue,
            params: ["f": .string(expression), "a": .number(a), "b": .number(b)]
        )
    }

    private static func equationStepsPremade(script: ExplanationScript?, equation: String?) -> PremadeFigure? {
        let lines = script?.solving ?? []
        guard !lines.isEmpty else {
            guard let equation, !equation.isEmpty else { return nil }
            return PremadeFigure(
                type: PremadeFigure.Kind.equationSteps.rawValue,
                params: ["steps": .array([.object(["line": .string(equation)])])]
            )
        }
        return PremadeFigure(
            type: PremadeFigure.Kind.equationSteps.rawValue,
            params: [
                "steps": .array(lines.map { line in
                    var object: [String: PremadeFigure.PremadeValue] = ["line": .string(line.line)]
                    if !line.move.isEmpty { object["highlight"] = .string(line.move) }
                    return .object(object)
                }),
            ]
        )
    }
}
