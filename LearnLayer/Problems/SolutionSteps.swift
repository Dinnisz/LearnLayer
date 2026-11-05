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
    /// When the student last moved on one step: its formula grows out of the one before.
    @State private var advancedAt: Date?

    /// Cards when the solver wrote them; its plain steps otherwise.
    private var steps: [ProblemSolution.Card] {
        if let cards = part.cards, !cards.isEmpty { return cards }
        return part.steps.map { ProblemSolution.Card(title: "", note: $0) }
    }

    private var current: Int { session.currentStep }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(steps.prefix(min(current, steps.count)).enumerated()), id: \.offset) { index, step in
                Group {
                    if index == current - 1 {
                        expanded(step, number: index + 1)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                    } else {
                        folded(step, number: index + 1)
                    }
                }
                .onHover { session.hover(step: index, $0) }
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
        .onChange(of: current, moved)
    }

    /// One step on: its formula morphs from the one before. Any other move shows it as it is.
    private func moved(from old: Int, to new: Int) {
        let forward: Bool = new == old + 1 && new >= 2
        advancedAt = forward ? Date() : nil
    }

    static let morphSeconds = 1.2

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
            Text(verbatim: step.title.isEmpty ? CodeText.oneLine(step.note ?? "") : step.title)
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
                    ProseAndCode(text: note) { prose in
                        // Prose; a stray bit of LaTeX in it is written out ("e^{3−x}" → e³⁻ˣ).
                        SelectableText(
                            text: prose.contains("\\") || prose.contains("^{") || prose.contains("_{") ? LatexText.unicode(prose) : prose,
                            fontSize: 15, opacity: 0.85
                        )
                    }
                }
                if !step.latex.trimmingCharacters(in: .whitespaces).isEmpty {
                    formula(step, number: number)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 4)
                }
                StepQuotes(quotes: session.shownQuotes(step: number - 1), fontSize: 13)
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

    /// The step's formula; just moved on to, it grows out of the step before's.
    @ViewBuilder private func formula(_ step: ProblemSolution.Card, number: Int) -> some View {
        let previous = number >= 2 ? steps[number - 2].latex : ""
        if let advancedAt, !previous.trimmingCharacters(in: .whitespaces).isEmpty {
            EquationMorphView(from: previous, to: step.latex, fontSize: 21, started: advancedAt, duration: Self.morphSeconds, alignment: .center)
        } else {
            MathView(latex: step.latex, fontSize: 21)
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

/// The whole solution: the answer boxed at the top, there from the start and kept,
/// then every step in a compact column (title, formula, why in one grey line). The
/// steps come in one after another when it opens (`SolutionReveal`), each with its
/// data underlined in the statement; with Reduce Motion they fade in. Clicking a
/// step opens its detail and shows the figure at that step.
struct SolutionOverview: View {
    let session: QuestionSession
    let part: ProblemSolution.Part
    /// A short window: a step shows its title until it is opened.
    var compact = false
    /// False when the answer is drawn full-width above a figure column.
    var showsAnswer = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The «Watch out» tag the student opened with a tap.
    @State private var openPitfall: Int?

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
                    .modifier(AnswerCard(compact: compact))
                    // There from the start and kept while the steps come in under it; a lesson holds it back until it works it out.
                    .opacity(session.showsFinalAnswer ? 1 : 0)
                    .animation(.easeInOut(duration: 0.35), value: session.showsFinalAnswer)
            }
            VStack(alignment: .leading, spacing: compact ? 1 : 4) {
                ForEach(Array(steps.prefix(session.visibleSolutionSteps).enumerated()), id: \.offset) { index, step in
                    row(step, index: index)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity
                        ))
                }
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.9), value: session.selectedStep)
        // The steps under an opening «Watch out» glide down with it rather than jump.
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : PitfallTag.spring, value: session.lessonRun?.pitfallIsActive == true || openPitfall != nil)
        .animation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(response: 0.45, dampingFraction: 0.86), value: session.visibleSolutionSteps)
        .task(id: session.solutionKey) { await session.runCascade(reduceMotion: reduceMotion) }
    }

    private func row(_ step: ProblemSolution.Card, index: Int) -> some View {
        let taught = session.lessonStep == index
        let selected = session.selectedStep == index || taught
        // The step just come in, or the one the mascot or the voice is on, has its number lit.
        let lit = selected || session.revealingStep == index || session.mascotFocusStep == index
            || session.spokenStep == index
        // "sin" → "sen" in the words only: a program's `sin(x)` stays as written.
        let note = CodeText.mapProse(step.note ?? "") { ExamNotation.trig(inProse: $0, language: notationLanguage) }
        let formula = ExamNotation.trig(inLatex: step.latex, language: notationLanguage)
        // In a short window the formula waits until the step is opened, unless it is all the step says.
        let showsFormula = !compact || selected || step.title.isEmpty
        // While a lesson is on another step, this one is dimmed: all but its «Watch out» tag.
        let faded = session.lessonStep == nil || taught ? 1.0 : 0.45
        return HStack(alignment: .top, spacing: 10) {
            Text(verbatim: "\(index + 1)")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.accentColor.opacity(lit ? 0.9 : 0.35)))
                .padding(.top, 1)
                .opacity(faded)
            VStack(alignment: .leading, spacing: 4) {
                if !step.title.isEmpty {
                    Text(verbatim: step.title).font(.system(size: compact ? 13 : 14, weight: .semibold)).opacity(faded)
                }
                // A formula that only repeats an option's letter ("(C)") says nothing.
                if showsFormula, !formula.trimmingCharacters(in: .whitespaces).isEmpty,
                   !formulaRepeats(formula, note: note),
                   LatexText.unicode(formula).range(of: #"^\(?[A-Ea-e]\)?\.?$"#, options: .regularExpression) == nil {
                    let formulaSize: CGFloat = selected ? 19 : (compact ? 16 : 17)
                    let reserved = NoteLayout.pieceSize(text: formula, isMath: true, fontSize: Double(formulaSize))
                    Group {
                        if let morph = session.lessonRun?.morph, morph.to == index, steps.indices.contains(morph.from) {
                            // The lesson moved here from another line: that line becomes this one.
                            EquationMorphView(
                                from: ExamNotation.trig(inLatex: steps[morph.from].latex, language: notationLanguage), to: formula,
                                fontSize: formulaSize, started: morph.started, duration: morph.duration, frozen: morph.frozen, pacing: morph.pacing
                            )
                        } else {
                            MathView(latex: formula, fontSize: formulaSize)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: CGFloat(reserved.height), alignment: .leading)
                    // A block's last row keeps the gap between its rows from the line below it.
                    .padding(.bottom, EquationMorph.isMultiline(formula) ? formulaSize * 0.6 : 0)
                    .opacity(faded)
                }
                if !note.isEmpty, !compact || selected || step.title.isEmpty {
                    // One grey line in a short window until the step is opened.
                    // A tall window shows the whole reason: the right of the
                    // stage is empty, so the line must not end in an ellipsis.
                    NoteText(note: note, fontSize: compact ? 12 : 13, selected: selected, expands: selected || !compact)
                        .opacity(faded)
                }
                if let pitfall = session.lessonRun?.pitfall, pitfall.step == index {
                    PitfallTag(
                        pitfall: pitfall, fontSize: compact ? 12 : 13,
                        isOpen: session.lessonRun?.pitfallIsActive == true || openPitfall == index,
                        toggle: { openPitfall = openPitfall == index ? nil : index }
                    )
                    // Not dimmed with its step: the tag is there to be found while the lesson is elsewhere.
                }
                if selected {
                    // The data it uses, in the colours they are underlined with in the statement.
                    StepQuotes(quotes: session.shownQuotes(step: index), fontSize: compact ? 12 : 13).opacity(faded)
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
                    .opacity(faded)
                }
            }
        }
        .padding(.horizontal, compact ? 4 : 6)
        .padding(.vertical, compact ? 1 : 5)
        .background(RoundedRectangle(cornerRadius: 9).fill(taught ? Color.accentColor.opacity(0.22) : .white.opacity(selected ? 0.07 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.accentColor.opacity(taught ? 0.9 : 0), lineWidth: 1.5))
        .id(index)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.86), value: taught)
        .contentShape(Rectangle())
        .onHover { session.hover(step: index, $0) }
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

/// «Watch out»: the mistake students typically make at a step. A small amber tag, folded; open while
/// its lesson beat is said or after a tap, with the mistake and why it is wrong. It sits in the step's
/// own column, so it never covers the lens, the step's chips or the answer card, and dims nothing.
struct PitfallTag: View {
    let pitfall: LessonPitfall
    var fontSize: CGFloat
    var isOpen: Bool
    var toggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The theme's one warm colour: a mistake to avoid, not a wrong answer.
    static let amber = Color(red: 1, green: 0.72, blue: 0.28)

    /// Opening and closing: the steps below glide with it.
    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.9)
    /// The "why" is the quieter second line: smaller than the mistake, in the secondary grey.
    static func whySize(_ fontSize: CGFloat) -> CGFloat { fontSize - 1.5 }
    static let lineSpacing: CGFloat = 2.5

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: fontSize - 3, weight: .semibold))
                Text("Watch out").font(.system(size: fontSize - 1.5, weight: .semibold))
            }
            .foregroundStyle(Self.amber)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Self.amber.opacity(0.16)))
            .overlay(Capsule().strokeBorder(Self.amber.opacity(0.4), lineWidth: 0.5))
            if isOpen {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: pitfall.mistake)
                        .font(.system(size: fontSize, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                    Text(verbatim: pitfall.why)
                        .font(.system(size: Self.whySize(fontSize)))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .lineSpacing(Self.lineSpacing)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 9)
                .padding(.vertical, 1)
                .overlay(alignment: .leading) { Capsule().fill(Self.amber.opacity(0.8)).frame(width: 2) }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98, anchor: .topLeading)))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { toggle() }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : Self.spring, value: isOpen)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Common mistake"))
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
            AnswerBodyView(
                text: part.answer.text,
                latex: part.answerLatex,
                language: SolutionProvider.language(of: session.question.text)
            )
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

    @State private var onScreen = false

    var body: some View {
        Group {
            switch figure {
            case .table(let table):
                SignTableView(table: table)
                    .frame(maxWidth: .infinity, alignment: .center)
            case .drawing(let drawing):
                // The figure the steps are about: the tutor's body points at each step's part of it.
                IllustrationView(scene: drawing, revealed: revealed, step: step, playsWhenVisible: onScreen, followsFocus: true)
            case .space(let space):
                // In real 3D, so the mascot can raise and turn it; the flat drawing when it can't be built.
                if Space3DScene(space) != nil {
                    Figure3DPanelSlot(spec: Figure3DSpec(id: Figure3DSpec.spaceType, shape: .space(space)), title: "", followsFocus: true)
                } else {
                    SpaceFigureView(figure: space, step: step)
                }
            }
        }
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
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
    /// A row id (`SolutionOverview.rowID`) to bring into view when the panel scrolls.
    var focus: Int?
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
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) { scaled }
                        .onChange(of: focus) { _, row in
                            guard let row else { return }
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) { proxy.scrollTo(row, anchor: .center) }
                        }
                }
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
        if expands, CodeText.containsCode(note) {
            ProseAndCode(text: note, fontSize: fontSize) { prose in
                AnyView(NoteText(note: prose, fontSize: fontSize, selected: selected, expands: true))
            }
        } else {
            words
        }
    }

    @ViewBuilder private var words: some View {
        let pieces = NoteMath.pieces(note)
        if pieces.contains(where: \.isMath), expands {
            noteLine(pieces)
        } else {
            // "$…$" maths as Unicode, never the marks themselves.
            let line = NoteMath.plainText(expands ? note : CodeText.oneLine(note))
            let preview = line.contains("\\") || line.contains("^{") || line.contains("_{") ? LatexText.unicode(line) : line
            if expands, selected {
                // The opened step's prose can be selected and asked about; the
                // others stay plain, so a click on them still opens them.
                SelectableText(text: preview, fontSize: fontSize, opacity: 0.8)
            } else {
                Text(verbatim: preview)
                    .font(.system(size: fontSize))
                    .foregroundStyle(.white.opacity(expands ? 0.8 : 0.55))
                    .lineLimit(expands ? nil : 1)
                    .fixedSize(horizontal: false, vertical: expands)
            }
        }
    }

    private func notePiece(_ piece: NoteMath.Piece) -> some View {
        Group {
            if piece.isMath {
                MathView(latex: piece.isLatex ? piece.text : NoteMath.latex(piece.text), fontSize: fontSize + 2, inline: true)
            } else {
                Text(verbatim: piece.text)
                    .font(.system(size: fontSize))
                    .foregroundStyle(.white.opacity(0.8))
                    .fixedSize(horizontal: true, vertical: true)
            }
        }
    }

    /// A word, a formula, or a formula with the punctuation glued to it.
    @ViewBuilder private func noteItem(_ item: [NoteMath.Piece]) -> some View {
        if item.count == 1, let piece = item.first {
            notePiece(piece)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                ForEach(Array(item.enumerated()), id: \.offset) { _, piece in
                    notePiece(piece)
                }
            }
        }
    }

    @ViewBuilder private func noteLine(_ pieces: [NoteMath.Piece]) -> some View {
        let items = NoteLayout.items(pieces)
        #if canImport(SwiftMath)
        let estimates = items.map { item -> CGSize in
            let sizes = item.map { NoteLayout.pieceSize(text: $0.text, isMath: $0.isMath, fontSize: Double(fontSize)) }
            return CGSize(width: sizes.reduce(0) { $0 + $1.width }, height: sizes.map(\.height).max() ?? 0)
        }
        // The spacing is the note's word space.
        FlowLayout(spacing: fontSize * 0.26, lineSpacing: fontSize * 0.28, estimates: estimates) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                noteItem(item)
            }
        }
        #else
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                noteItem(item)
            }
        }
        #endif
    }
}

/// The final answer's box: it hugs the answer (up to `maxWidth`, and never wider than the step
/// column it stands in, wrapping past that), with soft fill, a thin accent edge and a shadow.
struct AnswerCard: ViewModifier {
    var compact: Bool
    static let maxWidth: CGFloat = 690
    /// A typeset answer reports a width short of what it needs ("máx. local (−1 10)" and
    /// "Máximo local: (−1, 10), Mínimo local: (3, −22)" broke before their last number): the card
    /// grows that much more to the right.
    static let slack: CGFloat = 1.36

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        HuggingWidth(maxWidth: Self.maxWidth, slack: Self.slack) {
            content
                .padding(.horizontal, compact ? 12 : 16)
                .padding(.vertical, compact ? 6 : 12)
        }
            .background(shape.fill(Color.accentColor.opacity(0.08)))
            .background(shape.fill(.white.opacity(0.04)))
            .overlay(shape.strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1))
            .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Lays its one child out at the width it needs, no wider than `maxWidth` or the room
/// offered, so text wraps past that width and short content leaves no empty band.
struct HuggingWidth: Layout {
    var maxWidth: CGFloat
    /// How much wider than its ideal width the child is offered, still within the limit.
    var slack: CGFloat = 1

    static func width(ideal: CGFloat, limit: CGFloat, slack: CGFloat) -> CGFloat {
        min(ideal * max(1, slack), limit)
    }

    private func width(_ proposal: ProposedViewSize, _ child: LayoutSubview) -> CGFloat {
        let limit = min(maxWidth, proposal.width ?? maxWidth)
        return Self.width(ideal: child.sizeThatFits(.unspecified).width, limit: limit, slack: slack)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let w = width(proposal, child)
        return child.sizeThatFits(ProposedViewSize(width: w, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let w = width(proposal, child)
        child.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: w, height: nil))
    }
}
