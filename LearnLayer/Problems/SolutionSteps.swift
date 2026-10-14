//
//  SolutionSteps.swift
//  LearnLayer
//

import SwiftUI

/// The worked solution one step at a time, after a hint: earlier steps fold
/// to their titles, the current one shows why it is taken and its formula,
/// and the answer comes after the last. Next / Back, → / ← and space move
/// through it.
struct SolutionSteps: View {
    let session: QuestionSession
    let part: ProblemSolution.Part

    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Cards when the solver wrote them; its plain steps otherwise.
    private var steps: [ProblemSolution.Card] {
        if let cards = part.cards, !cards.isEmpty { return cards }
        return part.steps.map { ProblemSolution.Card(title: "", note: $0) }
    }

    private var current: Int { session.currentStep }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(steps.prefix(min(current, steps.count)).enumerated()), id: \.offset) { index, step in
                if index == current - 1 {
                    expanded(step, number: index + 1)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                } else {
                    folded(step, number: index + 1)
                }
            }
            if session.showsAnswer {
                answer.transition(.opacity)
            }
            controls
        }
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .defaultFocus($isFocused, true)
        .onAppear {
            // Once the panel is in place, so ←/→/space work without a click.
            DispatchQueue.main.async { isFocused = true }
        }
        .onKeyPress(.rightArrow) { advance(); return .handled }
        .onKeyPress(.space) { advance(); return .handled }
        .onKeyPress(.leftArrow) { back(); return .handled }
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.88), value: current)
    }

    private func advance() { session.nextStep() }
    private func back() { session.previousStep() }

    private func number(_ number: Int, active: Bool) -> some View {
        Text(verbatim: "\(number)")
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(Circle().fill(Color.accentColor.opacity(active ? 0.9 : 0.3)))
    }

    /// An earlier step: just its number and title.
    private func folded(_ step: ProblemSolution.Card, number: Int) -> some View {
        HStack(spacing: 10) {
            self.number(number, active: false)
            Text(verbatim: step.title.isEmpty ? (step.note ?? "") : step.title)
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
        }
        .contentShape(Rectangle())
    }

    /// The current step: its title, why it is taken, and its formula.
    private func expanded(_ step: ProblemSolution.Card, number: Int) -> some View {
        HStack(alignment: .top, spacing: 10) {
            self.number(number, active: true)
            VStack(alignment: .leading, spacing: 8) {
                if !step.title.isEmpty {
                    Text(verbatim: step.title).font(.system(size: 16, weight: .semibold))
                }
                if let note = step.note, !note.isEmpty {
                    // Prose; a stray bit of LaTeX in it is written out ("e^{3−x}" → e³⁻ˣ).
                    Text(verbatim: note.contains("\\") || note.contains("^{") || note.contains("_{") ? LatexText.unicode(note) : note)
                        .font(.system(size: 15))
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !step.latex.trimmingCharacters(in: .whitespaces).isEmpty {
                    MathView(latex: step.latex, fontSize: 21)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 4)
                }
                if let branches = step.branches, !branches.isEmpty {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(Array(branches.enumerated()), id: \.offset) { _, branch in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(verbatim: branch.title).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                                MathView(latex: branch.latex, fontSize: 18)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    private var answer: some View {
        SolutionAnswer(session: session, part: part)
            .padding(.leading, 34)
            .padding(.top, 4)
    }

    /// Progress dots (one per step and one for the answer), Back and Next.
    private var controls: some View {
        HStack(spacing: 14) {
            HStack(spacing: 5) {
                ForEach(0...steps.count, id: \.self) { index in
                    Circle()
                        .fill(index < current ? Color.accentColor : .white.opacity(0.25))
                        .frame(width: 6, height: 6)
                }
            }
            Spacer(minLength: 0)
            if current > 1 {
                Button("Back") { back() }
            }
            if session.hasMoreSolution {
                Button(current == steps.count ? "Show Answer" : "Next") { advance() }
                    .foregroundStyle(Color.accentColor)
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 14))
        .foregroundStyle(.white.opacity(0.7))
        .padding(.top, 2)
    }
}

/// The whole solution at once: the answer boxed at the top, then every step
/// in a compact column (title, formula, why in one grey line). Clicking a step
/// opens its detail and shows the figure at that step.
struct SolutionOverview: View {
    let session: QuestionSession
    let part: ProblemSolution.Part
    /// A short window: a step shows its title until it is opened.
    var compact = false
    /// False when the answer is drawn full-width above a figure column.
    var showsAnswer = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var steps: [ProblemSolution.Card] {
        if let cards = part.cards, !cards.isEmpty { return cards }
        return part.steps.map { ProblemSolution.Card(title: "", note: $0) }
    }

    private var notationLanguage: String {
        let text = session.question.groupText.isEmpty ? session.question.text : session.question.groupText
        return SolutionProvider.language(of: text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 14) {
            if showsAnswer {
                SolutionAnswer(session: session, part: part)
                    .padding(.horizontal, compact ? 10 : 14)
                    .padding(.vertical, compact ? 2 : 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor.opacity(0.55)))
            }
            VStack(alignment: .leading, spacing: compact ? 1 : 4) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    row(step, index: index)
                }
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.9), value: session.selectedStep)
    }

    private func row(_ step: ProblemSolution.Card, index: Int) -> some View {
        let selected = session.selectedStep == index
        let note = ExamNotation.trig(inProse: step.note ?? "", language: notationLanguage)
        let formula = ExamNotation.trig(inLatex: step.latex, language: notationLanguage)
        // In a short window the formula waits until the step is opened, unless it is all the step says.
        let showsFormula = !compact || selected || step.title.isEmpty
        return HStack(alignment: .top, spacing: 10) {
            Text(verbatim: "\(index + 1)")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.accentColor.opacity(selected ? 0.9 : 0.35)))
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                if !step.title.isEmpty {
                    Text(verbatim: step.title).font(.system(size: compact ? 13 : 14, weight: .semibold))
                }
                // A formula that only repeats an option's letter ("(C)") says nothing.
                if showsFormula, !formula.trimmingCharacters(in: .whitespaces).isEmpty,
                   !formulaRepeats(formula, note: note),
                   LatexText.unicode(formula).range(of: #"^\(?[A-Ea-e]\)?\.?$"#, options: .regularExpression) == nil {
                    let formulaSize: CGFloat = selected ? 19 : (compact ? 16 : 17)
                    let reserved = NoteLayout.pieceSize(text: formula, isMath: true, fontSize: Double(formulaSize))
                    MathView(latex: formula, fontSize: formulaSize)
                        .frame(maxWidth: .infinity, minHeight: CGFloat(reserved.height), alignment: .leading)
                }
                if !note.isEmpty, !compact || selected || step.title.isEmpty {
                    // One grey line in a short window until the step is opened.
                    // A tall window shows the whole reason: the right of the
                    // stage is empty, so the line must not end in an ellipsis.
                    NoteText(note: note, fontSize: compact ? 12 : 13, selected: selected, expands: selected || !compact)
                }
                if selected, let branches = step.branches, !branches.isEmpty {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(Array(branches.enumerated()), id: \.offset) { _, branch in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(verbatim: branch.title).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                                MathView(latex: ExamNotation.trig(inLatex: branch.latex, language: notationLanguage), fontSize: 17)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, compact ? 4 : 6)
        .padding(.vertical, compact ? 1 : 5)
        .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(selected ? 0.07 : 0)))
        .contentShape(Rectangle())
        .onTapGesture { session.select(step: index) }
    }

    /// The formula is the same sentence as the note (accented words, an interval).
    /// Drawing both piles one on the other. A real equation stays.
    private func formulaRepeats(_ formula: String, note: String) -> Bool {
        guard !note.isEmpty else { return false }
        let plain = LatexText.unicode(formula)
        let words = LatexText.isProse(formula)
            || LatexText.accentedTextPieces(MathView.withAccents(formula)) != nil
            || (plain.range(of: #"\p{L}{4,}"#, options: .regularExpression) != nil
                && plain.contains { "[]".contains($0) }
                && !plain.contains("="))
        guard words else { return false }
        return NoteMath.sameSentence(plain, LatexText.unicode(note))
    }
}

/// The final answer, and a word when it couldn't be fully checked.
struct SolutionAnswer: View {
    let session: QuestionSession
    let part: ProblemSolution.Part

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Answer")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            if let latex = part.answerLatex, !latex.isEmpty {
                let shown = ExamNotation.trig(inLatex: latex, language: SolutionProvider.language(of: session.question.text))
                let clauses = AnswerLines.clauses(shown)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(clauses.enumerated()), id: \.offset) { _, clause in
                        MathView(latex: clause, fontSize: 23, reportsRenderedSize: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                Text(verbatim: part.answer.text)
                    .font(LatexText.isProsePlain(part.answer.text)
                          ? .system(size: 17, weight: .medium) : .custom("STIXTwoText-Italic_SemiBold-Italic", size: 22))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !session.isConfirmed {
                Label(
                    session.isConfirming ? "Double-checking this answer…" : "I couldn’t check every step of this. Double-check it.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.6))
            }
        }
    }
}

/// The figure beside the steps: the sign table, or the graph or drawing.
struct SolutionFigureView: View {
    let figure: QuestionSession.SolutionFigure
    let revealed: Bool
    /// The step reached: labels tied to a step show from it on.
    var step: Int = .max

    var body: some View {
        switch figure {
        case .table(let table):
            SignTableView(table: table)
                .frame(maxWidth: .infinity, alignment: .center)
        case .drawing(let drawing):
            IllustrationView(scene: drawing, revealed: revealed, step: step)
        case .space(let space):
            SpaceFigureView(figure: space, step: step)
        }
    }
}

/// Content shown whole in a fixed height: at its own size when it fits,
/// scaled down (to no less than `floor`) when it doesn't, and scrolled only
/// as a last resort.
struct FitToHeight<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    var floor: CGFloat = 0.78
    /// The stage's main panel, whose fit the stage check reports.
    var reportsFit = false
    /// Told the content's own height, unscaled.
    var onNaturalHeight: ((CGFloat) -> Void)?
    @ViewBuilder let content: Content

    @State private var natural: CGFloat = 0

    private var scale: CGFloat {
        guard natural > height, natural > 0 else { return 1 }
        return max(floor, height / natural)
    }

    var body: some View {
        let needsScroll = natural * scale > height + 1
        Group {
            if needsScroll {
                ScrollView(.vertical, showsIndicators: false) { scaled }
            } else {
                scaled
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        #if DEBUG
        .onChange(of: height) { if reportsFit { FitReport.last = (natural, height) } }
        #endif
    }

    private var scaled: some View {
        content
            .frame(width: width / scale, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                natural = $0
                onNaturalHeight?($0)
                #if DEBUG
                if reportsFit { FitReport.last = (natural, height) }
                #endif
            }
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: width, height: max(1, natural * scale), alignment: .topLeading)
    }
}

#if DEBUG
/// The stage check's record of the last fitted panel: its natural height
/// and the height it had, to tell fitted, scaled and scrolled apart.
enum FitReport {
    nonisolated(unsafe) static var last: (natural: CGFloat, height: CGFloat)?

    static func describe(floor: CGFloat = 1) -> String {
        guard let last else { return "?" }
        if last.natural <= last.height + 1 { return "fits" }
        let scale = last.height / last.natural
        return scale >= floor ? String(format: "scaled %.2f", scale) : String(format: "SCROLLS (needs %.2f: %.0f in %.0f)", scale, last.natural, last.height)
    }

    /// The scale `FitToHeight` applied. Floor 1 means the panel scrolls
    /// instead of shrinking, so this stays 1.
    static func panelScale(floor: CGFloat = 1) -> CGFloat {
        guard let last, last.natural > 0, last.natural > last.height + 1 else { return 1 }
        return max(floor, last.height / last.natural)
    }
}
#endif

/// A step's note: words as text, the maths inside them typeset.
struct NoteText: View {
    let note: String
    var fontSize: CGFloat
    var selected: Bool
    /// The whole note, including its maths. A short unopened step stays one line.
    var expands = false

    var body: some View {
        let pieces = NoteMath.pieces(note)
        if pieces.contains(where: \.isMath), expands {
            noteLine(pieces)
        } else {
            let preview = note.contains("\\") || note.contains("^{") || note.contains("_{") ? LatexText.unicode(note) : note
            Text(verbatim: preview)
                .font(.system(size: fontSize))
                .foregroundStyle(.white.opacity(expands ? 0.8 : 0.55))
                .lineLimit(expands ? nil : 1)
                .fixedSize(horizontal: false, vertical: expands)
        }
    }

    private func notePiece(_ piece: NoteMath.Piece) -> some View {
        Group {
            if piece.isMath {
                MathView(latex: NoteMath.latex(piece.text), fontSize: fontSize + 2, inline: true)
            } else {
                Text(verbatim: piece.text)
                    .font(.system(size: fontSize))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
    }

    @ViewBuilder private func noteLine(_ pieces: [NoteMath.Piece]) -> some View {
        #if canImport(SwiftMath)
        let sizes = pieces.map { piece -> CGSize in
            let size = NoteLayout.pieceSize(text: piece.text, isMath: piece.isMath, fontSize: Double(fontSize))
            return CGSize(width: size.width, height: size.height)
        }
        MeasuredNoteFlow(sizes: sizes, spacing: fontSize * 0.22, lineSpacing: fontSize * 0.28) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                notePiece(piece)
            }
        }
        #else
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                notePiece(piece)
            }
        }
        #endif
    }
}

/// A note's lines. Each piece keeps the larger of the type-size estimate and
/// the size the view reports, so a formula image that reports no height still
/// holds its line and the next step starts below the note.
struct MeasuredNoteFlow: Layout {
    var sizes: [CGSize]
    var spacing: CGFloat
    var lineSpacing: CGFloat

    private func measured(_ subviews: Subviews, width: CGFloat?) -> [CGSize] {
        var result = sizes
        for (index, subview) in subviews.enumerated() where index < result.count {
            let estimate = result[index]
            let proposed = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            let loose = subview.sizeThatFits(.unspecified)
            var tight = estimate.width
            var height = estimate.height
            for candidate in [proposed, loose]
            where candidate.width > 1 && candidate.width < 2000 && candidate.height > 1 && candidate.height < 400 {
                height = max(height, candidate.height)
                // A formula view that stretches toward the whole line leaves a
                // hole before the next word ("significa      f(x)"). Keep a
                // width near the type-size estimate.
                let fillsTheLine = width.map { $0 < 1500 && candidate.width > $0 * 0.85 } ?? false
                if !fillsTheLine, candidate.width <= estimate.width * 1.35 {
                    tight = max(tight, candidate.width)
                }
            }
            result[index] = CGSize(width: tight, height: height)
        }
        return result
    }

    private func arranged(_ subviews: Subviews, width: CGFloat) -> NoteLayout.Plan {
        let sizes = measured(subviews, width: width.isFinite ? width : nil).map { (width: Double($0.width), height: Double($0.height)) }
        return NoteLayout.plan(sizes: sizes, width: Double(width), spacing: Double(spacing), lineSpacing: Double(lineSpacing))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .greatestFiniteMagnitude
        let plan = arranged(subviews, width: width)
        return CGSize(width: min(width, plan.width), height: plan.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let plan = arranged(subviews, width: bounds.width)
        for (index, place) in plan.places.enumerated() where index < subviews.count {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + place.x, y: bounds.minY + place.y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: place.width, height: place.height)
            )
        }
    }
}
