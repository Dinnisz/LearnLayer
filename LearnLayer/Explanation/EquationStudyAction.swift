//
//  EquationStudyAction.swift
//  LearnLayer
//

import Foundation
import SwiftUI

/// What the student asked for when they clicked a standalone equation or function.
enum EquationStudyAction: String, CaseIterable, Equatable {
    case graph
    case zeros
    case monotonicity
    case derivative
    case integral
    case domainAsymptotes
    case signChart
    case solveEquation

    var titleKey: LocalizedStringKey {
        switch self {
        case .graph: "Gráfico"
        case .zeros: "Zeros"
        case .monotonicity: "Máximos e mínimos / monotonia"
        case .derivative: "Derivada"
        case .integral: "Integral / área"
        case .domainAsymptotes: "Domínio e assíntotas"
        case .signChart: "Quadro de sinal"
        case .solveEquation: "Resolver"
        }
    }

    /// Menu entries for a parsed click; equations also get Resolver.
    static func menuOptions(parsed: ParsedStandaloneMath?) -> [EquationStudyAction] {
        var options: [EquationStudyAction] = [.graph, .zeros, .monotonicity, .derivative, .integral, .domainAsymptotes, .signChart]
        if parsed?.isEquation == true { options.append(.solveEquation) }
        return options
    }

    var requiresFunction: Bool {
        switch self {
        case .graph, .zeros, .monotonicity, .derivative, .integral, .domainAsymptotes, .signChart: true
        case .solveEquation: false
        }
    }

    var explanationTemplate: ExplanationStepTemplate? {
        switch self {
        case .monotonicity: .derivativeMonotonicity
        case .integral: .integral
        case .solveEquation: .solveEquation
        case .graph, .zeros, .derivative, .domainAsymptotes, .signChart: nil
        }
    }

    var premadeFigure: PremadeFigure.Kind? {
        switch self {
        case .graph: .functionGraph
        case .zeros: .functionGraph
        case .monotonicity: .functionGraph
        case .derivative: .functionGraph
        case .integral: .integralArea
        case .domainAsymptotes: .functionGraph
        case .signChart: .functionGraph
        case .solveEquation: .equationSteps
        }
    }

    /// Short note for the model: structured values only, app draws the figure.
    func promptAddendum(parsed: ParsedStandaloneMath?) -> String {
        let premade = premadeFigure?.rawValue ?? "none"
        let template = explanationTemplate?.rawValue ?? "none"
        var lines = [
            "Study task: \(rawValue).",
            "Use premade figure \"\(premade)\" with numeric params only; do not draw free-form elements.",
            "Prefer explanationTemplate id \"\(template)\" with values only when it applies.",
            "Put the worked answer in \"solving\" (line by line). Leave \"steps\" empty unless the student asked to try it themselves.",
            "Include \"graph\" when a curve helps (expression in ASCII, one variable).",
        ]
        if let parsed {
            lines.append("Parsed function: \(parsed.functionName)(\(parsed.variable)) = \(parsed.expression).")
            if parsed.isEquation { lines.append("Treat the click as an equation to solve.") }
        }
        return lines.joined(separator: " ")
    }
}

/// A plottable function or equation read from the clicked line.
struct ParsedStandaloneMath: Equatable {
    var functionName: String
    var variable: String
    var expression: String
    var isEquation: Bool
    var raw: String

    static func parse(_ text: String) -> ParsedStandaloneMath? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if let spec = FunctionGraph.spec(pieces: [.init(text: raw, step: nil)]) {
            return ParsedStandaloneMath(
                functionName: spec.name, variable: spec.variable, expression: spec.expression,
                isEquation: false, raw: raw
            )
        }
        if raw.contains("=") {
            let name = raw.split(separator: "=").first.map { token in
                String(token).trimmingCharacters(in: .whitespaces)
            } ?? "f"
            let variable = name.first(where: { $0.isLetter }).map(String.init) ?? "x"
            return ParsedStandaloneMath(
                functionName: name, variable: variable, expression: raw, isEquation: true, raw: raw
            )
        }
        return nil
    }
}
