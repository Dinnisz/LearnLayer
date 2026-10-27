//
//  VoiceFigureMarkLayer.swift
//  LearnLayer
//

import SwiftUI

/// The tutor's marks that belong on the question's figure (a point, an angle, an option,
/// an ion), drawn on the lifted question where its label is printed, as they are said.
/// The marks on formulas stay in `VoiceCanvas`.
struct VoiceFigureMarkLayer: View {
    let reply: VoiceTutorReply
    let question: String
    let started: Set<Int>
    let active: [Int]
    let sources: [(equation: Equation, frame: CGRect)]

    struct Placed: Identifiable, Equatable {
        let id: Int
        let rect: CGRect
        let underline: Bool
    }

    /// Each started mark that goes on the page and whose label the page holds, in window
    /// coordinates of the stage.
    static func placed(
        reply: VoiceTutorReply, question: String, started: Set<Int>, sources: [(equation: Equation, frame: CGRect)]
    ) -> [Placed] {
        let presented = reply.presentedFormula(question: question)
        var out: [Placed] = []
        for index in started.sorted() where reply.drawing.indices.contains(index) {
            let command = reply.drawing[index]
            let latex = VoiceCanvasPlan.target(of: command, presented: presented)
            guard FigureLabels.goesOnThePage(command, latex: latex, spoken: reply.spoken),
                  let label = FigureLabels.label(of: command) else { continue }
            for source in sources where source.frame.width > 1 && source.frame.height > 1 {
                if let rect = FigureLabels.rect(of: label, in: source.equation, size: source.frame.size) {
                    var underline = false
                    if case .highlight = command.kind { underline = true }
                    out.append(Placed(
                        id: index,
                        rect: rect.offsetBy(dx: source.frame.minX, dy: source.frame.minY).insetBy(dx: -5, dy: -4),
                        underline: underline
                    ))
                    break
                }
            }
        }
        return out
    }

    var body: some View {
        let marks = Self.placed(reply: reply, question: question, started: started, sources: sources)
        ZStack(alignment: .topLeading) {
            ForEach(marks) { mark in
                HandDrawnMark(
                    style: mark.underline ? .underline : .circle,
                    rect: mark.rect,
                    color: active.contains(mark.id) ? .accentColor : .accentColor.opacity(0.55)
                )
                .id(mark.id)
            }
        }
        .allowsHitTesting(false)
    }
}
