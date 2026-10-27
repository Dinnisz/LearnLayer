//
//  VoiceTutorWorkContext.swift
//  LearnLayer
//

import Foundation
import PDFKit

/// Text the voice tutor sends besides the PDF page: the alínea, the worked
/// solution on screen, and any figure the app is showing.
enum VoiceTutorWorkContext {
    /// PDF text for the pages that belong to this question (not only the current scroll position).
    static func pageText(question: ExamQuestion, document: PDFDocument?) -> String {
        guard let document, let questionPage = document.page(at: question.pageIndex) else { return "" }
        let pages = QuestionPages.pages(for: question, on: questionPage)
        let blocks = pages.compactMap { page -> String? in
            let text = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !text.isEmpty else { return nil }
            let number = document.index(for: page) + 1
            return "Page \(number):\n" + text
        }
        return blocks.joined(separator: "\n\n")
    }

    /// Solution steps, answer, and figures the student sees in the exercise panel.
    static func workContext(session: QuestionSession) -> String {
        build(
            label: session.question.label,
            groupLabels: session.question.groupLabels,
            solution: session.solution,
            part: session.part,
            solutionFigure: session.solutionFigure,
            illustration: session.illustration,
            timing: session.timing,
            groupFigure: session.solution?.figure,
            figureNote: session.figureNote
        )
    }

    static func build(
        label: String,
        groupLabels: [String],
        solution: ProblemSolution?,
        part: ProblemSolution.Part?,
        solutionFigure: QuestionSession.SolutionFigure?,
        illustration: CompiledIllustration?,
        timing: TimingDiagram?,
        groupFigure: String?,
        figureNote: String?
    ) -> String {
        var lines: [String] = []
        lines.append("Alínea (question label): \(label)")
        if !groupLabels.isEmpty {
            lines.append("Group items: " + groupLabels.joined(separator: ", "))
        }
        if let timing {
            lines.append("Timing diagram on the page: " + timing.description)
        }
        if let groupFigure, !groupFigure.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("Figure description from the solution:\n" + groupFigure)
            if let options = OptionFigures.contextBlock(groupFigure) { lines.append(options) }
        }
        if let figureNote, !figureNote.isEmpty {
            lines.append("Student note about the figure:\n" + figureNote)
        }
        if let solution {
            if !solution.subject.isEmpty { lines.append("Subject: \(solution.subject)") }
            if let graph = solution.graph {
                lines.append("Graph: \(graph.yLabel) vs \(graph.xLabel), \(graph.expression)")
            }
            let parts = part.map { [$0] } ?? solution.parts
            for item in parts {
                lines.append(contentsOf: describe(part: item))
            }
        }
        if let summary = describeSolutionFigure(solutionFigure) {
            lines.append(summary)
        }
        if let illustration, solutionFigure == nil || !summaryIncludesIllustration(solutionFigure, illustration) {
            lines.append(describeIllustration(illustration.scene))
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func summaryIncludesIllustration(_ figure: QuestionSession.SolutionFigure?, _ illustration: CompiledIllustration) -> Bool {
        guard case .drawing(let drawn) = figure else { return false }
        return drawn.scene.title == illustration.scene.title
    }

    static func describe(part: ProblemSolution.Part) -> [String] {
        var lines = ["--- Part \(part.label) ---", "Asks: \(part.asks)"]
        if let topic = part.topic, !topic.isEmpty { lines.append("Topic: \(topic)") }
        if let cards = part.cards, !cards.isEmpty {
            for (index, card) in cards.enumerated() {
                lines.append("Step \(index + 1): \(card.title)")
                if let note = card.note, !note.isEmpty { lines.append("  Why: \(note)") }
                if !card.latex.isEmpty { lines.append("  Formula: \(card.latex)") }
            }
        } else {
            for (index, step) in part.steps.enumerated() {
                lines.append("Step \(index + 1): \(step)")
            }
        }
        if !part.hint.isEmpty { lines.append("Hint: \(part.hint)") }
        lines.append("Answer: \(part.answer.text)")
        if let latex = part.answerLatex, !latex.isEmpty { lines.append("Answer (LaTeX): \(latex)") }
        if let evidence = part.evidence, !evidence.isEmpty {
            lines.append("Evidence quotes:")
            for item in evidence.prefix(6) {
                let source = item.source.map { " (\($0))" } ?? ""
                lines.append("  \"\(item.quote)\"\(source) — \(item.point)")
            }
        }
        return lines
    }

    static func describeSolutionFigure(_ figure: QuestionSession.SolutionFigure?) -> String? {
        guard let figure else { return nil }
        switch figure {
        case .table(let table):
            return "Figure on screen: sign table for \(table.variable)."
        case .drawing(let compiled):
            return describeIllustration(compiled.scene, prefix: "Figure on screen")
        case .space(let space):
            return "Figure on screen: geometry in 3D — \(space.summary)"
        }
    }

    static func describeIllustration(_ scene: Illustration, prefix: String = "Drawing") -> String {
        var lines = ["\(prefix): \(scene.title)"]
        if let template = scene.template {
            lines.append("Premade template: \(template.kind.rawValue)")
            if let expression = template.f { lines.append("  f = \(expression)") }
            if let expression = template.g { lines.append("  g = \(expression)") }
            if let points = template.points, !points.isEmpty {
                lines.append("  points: " + points.prefix(6).map { "(\($0.x), \($0.y))" }.joined(separator: "; "))
            }
            if let forces = template.forces, !forces.isEmpty {
                lines.append("  forces: " + forces.map(\.kind).joined(separator: ", "))
            }
        } else if !scene.elements.isEmpty {
            let kinds = scene.elements.prefix(10).map(\.kind.rawValue)
            lines.append("Elements: " + kinds.joined(separator: ", "))
        }
        if let parameters = scene.parameters, !parameters.isEmpty {
            lines.append(
                "Parameters: " + parameters.map { "\($0.name)=\($0.value) (\($0.label ?? $0.name))" }.joined(separator: ", ")
            )
        }
        return lines.joined(separator: "\n")
    }
}

extension SpaceFigure {
    /// Short text for the voice tutor.
    var summary: String {
        var parts: [String] = []
        if !points.isEmpty { parts.append(points.map(\.name).joined(separator: ", ")) }
        if line != nil { parts.append("line") }
        if plane != nil { parts.append("plane") }
        return parts.isEmpty ? "Oxyz frame" : parts.joined(separator: "; ")
    }
}
