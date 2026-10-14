//
//  FigureRenderingPolicy.swift
//  LearnLayer
//

import Foundation

/// When the app draws a figure: premade and templates are always compiled
/// locally; free-form elements only when the student or the model asked for a
/// picture and no premade or template fits.
enum FigureRenderingPolicy {
    enum Outcome: Equatable {
        case premade
        case template
        case freeForm
        case withheld
    }

    struct Result: Equatable {
        var illustration: Illustration
        var outcome: Outcome
    }

    static func prepare(
        _ reply: Illustration,
        language: String,
        userRequestedFigure: Bool,
        modelNeedsFigure: Bool
    ) -> Result {
        if let premade = reply.premade,
           premade.compile(title: reply.title.isEmpty ? "Figure" : reply.title, language: language) != nil {
            var compiled = reply.applyingPremadeFigure(language: language)
            compiled.template = nil
            compiled.premade = premade
            return Result(illustration: compiled, outcome: .premade)
        }

        if reply.template != nil {
            let compiled = reply.compilingTemplate(language: language)
            if !compiled.elements.isEmpty {
                return Result(illustration: compiled, outcome: .template)
            }
        }

        guard !reply.elements.isEmpty else {
            return Result(illustration: reply, outcome: .withheld)
        }

        let shouldDraw = userRequestedFigure || modelNeedsFigure || reply.needsFigure == true
        guard reply.isAllowedFreeForm, shouldDraw else {
            var dropped = reply
            dropped.elements = []
            dropped.rejected = reply.isAllowedFreeForm ? !shouldDraw : true
            return Result(illustration: dropped, outcome: .withheld)
        }

        if CompiledIllustration(reply).isDrawable {
            return Result(illustration: reply, outcome: .freeForm)
        }
        var dropped = reply
        dropped.elements = []
        dropped.rejected = true
        return Result(illustration: dropped, outcome: .withheld)
    }
}
