//
//  QuestionOverlay.swift
//  LearnLayer
//

import AppKit
import PDFKit
import SwiftUI

/// A clicked exam question or selected passage: the page dims, the text lifts
/// in white and slides to the same place every time (top left), the work
/// (choices, hints, the solution) goes under it, and graphs and formulas to
/// keep at hand in a column on the right when the window is wide enough.
struct QuestionOverlay: View {
    let active: ActiveQuestion
    let isClosing: Bool
    let onRequestClose: () -> Void
    let onClosed: () -> Void
    /// Over another app the stage stays until Esc: a stray click on the dimmed page (the menu
    /// bar coming down, a click meant for the page behind) closed it right after the answer came.
    var closesOnBackdropTap = true

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.voiceTutor) private var voiceTutor
    @AppStorage(AppPreferences.mascotKey) private var mascotOn = true
    @Environment(\.mascotController) private var mascotController
    @State private var isShown = false
    /// How tall the similar question drawn in place of the original is.
    @State private var variantHeight: CGFloat = 0
    /// Whether the lifted question has slid from its spot on the page to the stage.
    @State private var arrived = false
    /// The work's own height, which the compact question makes room for.
    @State private var panelHeight: CGFloat = 0
    /// The student clicked the compact question to read it whole again.
    @State private var questionExpanded = false
    @Namespace private var tutorOrbSpace
    /// Where a selection in the question, its statement or the explanation is asked about.
    @State private var askCenter = SelectionAskCenter()
    /// Text selected by dragging over the lifted question or statement.
    @State private var inkSelection: InkSelection?
    @State private var inkSelectionID = UUID()

    private var session: any SpotlightSession { active.session }

    /// What the work and the side column take on the stage while the lesson runs, so the lens stays clear.
    private func lessonOccupied(stage: Stage, panelWidth: CGFloat, workTop: CGFloat, workHeight: CGFloat, size: CGSize) -> [CGRect] {
        var rects = [CGRect(x: stage.margin, y: workTop, width: panelWidth, height: min(max(panelHeight, 1), workHeight))]
        if stage.hasSide {
            rects.append(CGRect(x: size.width - stage.margin - stage.sideWidth, y: stage.top, width: stage.sideWidth, height: size.height - active.bottomInset - stage.top))
        }
        return rects
    }

    var body: some View {
        GeometryReader { geometry in
            // Larger on a big screen, exactly as laid out on the laptop's (`StageScale`).
            let stageScale = StageScale.factor(height: geometry.size.height)
            // The solution with its figure: the words on the left, the figures on the right
            // (`ExplanationLayout`). A short window does the same, or the figure stacked on
            // the steps scrolls; a narrow one stacks them.
            let wantsColumns = ExplanationLayout.wantsSideBySide(
                windowWidth: geometry.size.width, hasFigure: solutionWithFigure, compact: Stage.isCompact(geometry.size),
                scale: stageScale
            )
            // The question as a click on it enlarges it (the reading size). While the mascot teaches, it
            // is shown so when that reads clearly, and marked in place; else it keeps its size and the
            // part the mascot names is enlarged in a lens.
            let enlarged = Stage(
                active: active, size: geometry.size, hasSide: hasSideContent && !wantsColumns, arrived: arrived,
                phase: .reading, panelHeight: panelHeight, scale: stageScale
            )
            let evidence = LessonEvidence.choose(
                enlargedPointSize: enlarged.questionPointSize, enlargedQuestion: enlarged.question,
                stage: CGRect(x: 0, y: 0, width: geometry.size.width, height: geometry.size.height - active.bottomInset)
            )
            let enlargesQuestion = evidence == .enlargeQuestion && (lessonFocus || phase == .reading)
            let stage = enlargesQuestion ? enlarged : Stage(
                active: active, size: geometry.size, hasSide: hasSideContent && !wantsColumns, arrived: arrived,
                phase: phase, panelHeight: panelHeight, scale: stageScale
            )
            let layout = ExplanationLayout.make(
                windowWidth: geometry.size.width, margin: stage.margin, stackedWidth: stage.workWidth,
                hasFigure: solutionWithFigure, compact: stage.isCompact, scale: stageScale
            )
            let panelWidth = layout.panelWidth
            let practising = (active.session as? QuestionSession)?.mode == .variant
            // Under the question (or the similar question drawn in its place).
            let workTop = (practising ? stage.question.minY + variantHeight : stage.question.maxY) + stage.gap
            let workHeight = max(stage.isCompact ? 80 : 160, geometry.size.height - active.bottomInset - workTop - (stage.isCompact ? 8 : 16))
            // The figure column starts level with the question when the question leaves it room.
            let sideLift: CGFloat = {
                guard let figureWidth = layout.figureWidth else { return 0 }
                let columnX = stage.margin + panelWidth - figureWidth
                return stage.question.maxX + layout.gutter <= columnX ? max(0, workTop - stage.top) : 0
            }()
            // Where the tutor's body waits while the explanation is open: beside it, in window coordinates.
            let restSpot = mascotRestSpot(
                layout: layout, margin: stage.margin, workTop: workTop, origin: geometry.frame(in: .global).origin
            )
            ZStack(alignment: .topLeading) {
                backdrop
                    .opacity(isShown ? 1 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture { if closesOnBackdropTap { onRequestClose() } }

                let blockFrame = stage.block
                // The words the lesson colours are left out here: its blue letters stand in their place.
                let tintCuts = (active.session as? QuestionSession)?.lessonRun.map { run in
                    enlargesQuestion && isShown && !practising ? LessonLayer.tintCuts(run, image: active.ink, size: blockFrame.size) : []
                } ?? []
                Image(nsImage: active.ink)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: blockFrame.width, height: blockFrame.height)
                    .mask { QuoteTintCutout(cuts: tintCuts) }
                    .position(x: blockFrame.midX, y: blockFrame.midY)
                    .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
                    .opacity(isShown && !practising ? 1 : 0)
                    .modifier(ReadingPulse(isActive: active.isPlaceholder))
                    .animation(.easeInOut(duration: 0.25), value: active.isPlaceholder)
                    .gesture(inkDrag(.question, size: blockFrame.size))
                    .onTapGesture { tapInk() }
                    .contextMenu { inkMenu(.question) }

                if let question = active.session as? QuestionSession, phase == .compact, !lessonFocus,
                   let ring = answerRing(for: question, in: blockFrame) {
                    // The option the answer names, circled on the question itself.
                    HandDrawnMark(style: .circle, rect: ring, color: .accentColor, delay: 0.35)
                        .allowsHitTesting(false)
                }

                if let statement = active.statement {
                    let frame = stage.statement
                    Image(nsImage: statement.image)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                        .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
                        .opacity(isShown && !practising ? 1 : 0)
                        .gesture(inkDrag(.statement, size: frame.size))
                        .onTapGesture { tapInk() }
                        .contextMenu { inkMenu(.statement) }
                }

                if let selection = inkSelection, askCenter.owner == inkSelectionID, !practising {
                    inkHighlight(selection, in: selection.target == .question ? stage.block : stage.statement)
                }

                // The data the open, hovered, spoken or explained step uses, underlined in place.
                if let question = active.session as? QuestionSession, isShown, !practising {
                    QuoteUnderlineLayer(
                        session: question, active: active, blockFrame: blockFrame, statementFrame: stage.statement,
                        spoken: voiceTutor?.spokenSentence,
                        origin: geometry.frame(in: .global).origin, bounds: geometry.size
                    )
                }

                // The mascot's lesson: enlarges, rings, strikes out and points at the exact part it is talking about.
                if let question = active.session as? QuestionSession, let run = question.lessonRun, isShown, !practising {
                    LessonLayer(
                        run: run, image: active.ink, frame: blockFrame,
                        origin: geometry.frame(in: .global).origin, bounds: geometry.size,
                        statement: active.statement == nil ? nil : stage.statement,
                        statementImage: active.statement?.image,
                        solutionBelow: question.mode == .solution,
                        occupied: lessonOccupied(stage: stage, panelWidth: panelWidth, workTop: workTop, workHeight: workHeight, size: geometry.size),
                        sharp: active.lensPage.map { block in { area, density in block.sharpInk(area: area, frame: blockFrame.size, pixelsPerUnit: density) } },
                        magnifies: !enlargesQuestion
                    )
                }

                // The tutor's marks on the figure: the printed point, angle, option or ion it names.
                if let voice = voiceTutor, let reply = voice.reply, isShown, !practising {
                    let sources = [
                        active.block.map { (equation: $0, frame: blockFrame) },
                        active.statement.map { (equation: $0, frame: stage.statement) },
                    ].compactMap { $0 }
                    VoiceFigureMarkLayer(
                        reply: reply, question: voice.question, started: voice.startedMarks,
                        active: voice.activeMarks, sources: sources
                    )
                }

                if practising, let question = active.session as? QuestionSession {
                    VariantStage(session: question)
                        .frame(width: stage.workWidth, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { variantHeight = $0 }
                        .offset(x: stage.margin, y: stage.question.minY)
                        .opacity(isShown ? 1 : 0)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98, anchor: .topLeading)))
                }

                // Drawn on the lifted diagram, so it moves and scales with it.
                if let question = active.session as? QuestionSession, question.showsTiming,
                   let diagram = question.timing, let levels = question.timingLevels {
                    TimingOverlay(diagram: diagram, levels: levels) { place($0, in: blockFrame) }
                        .transition(.opacity)
                }

                // At its own size, never scaled: the question gives way first,
                // and only then does the work scroll. A short window uses the
                // compact solution instead of scaling these letters down.
                FitToHeight(width: panelWidth, height: workHeight, floor: stage.isCompact ? CGFloat(PanelFit.compactFloor) : 1, reportsFit: true, onNaturalHeight: { panelHeight = $0 }, focus: (active.session as? QuestionSession)?.lessonStep) {
                    panel(
                        graphAtSide: stage.hasSide,
                        figureWidth: layout.figureWidth,
                        columnGap: layout.gutter,
                        compact: stage.isCompact,
                        figureBoxHeight: FigureBoxSize.height(overlayHeight: geometry.size.height, workHeight: workHeight),
                        sideLift: sideLift
                    )
                    .padding(.vertical, stage.isCompact ? 0 : 4)
                }
                .offset(x: stage.margin, y: workTop)
                .opacity(isShown && arrived ? 1 : 0)
                .allowsHitTesting(!lessonFocus)

                // Graphs and formulas to keep at hand, in their own column.
                if stage.hasSide {
                    ScrollView(.vertical, showsIndicators: false) {
                        sideColumn
                            .frame(width: stage.sideWidth, alignment: .leading)
                    }
                    .frame(width: stage.sideWidth, height: geometry.size.height - active.bottomInset - stage.top - 16, alignment: .top)
                    .offset(x: geometry.size.width - stage.margin - stage.sideWidth, y: stage.top)
                    .opacity(isShown && arrived ? 1 : 0)
                    .transition(.opacity)
                }

                // A 3D figure beside the steps, enlarged in the middle while a step explains it;
                // under the tutor, so the sphere stays bright and takes its clicks.
                Figure3DStageHost(origin: geometry.frame(in: .global).origin)

                // Every stage has the tutor: a question or a selected passage. One sphere, in a
                // layer over the rest that takes no room; only the sphere takes clicks. A click
                // stops an explanation under way; otherwise it listens (a second click cancels).
                // Only "Explain It to Me" starts the step-by-step explanation.
                if mascotOn, let voice = voiceTutor {
                    VoiceMascotExerciseOverlay(
                        session: voice, orbSpace: tutorOrbSpace, isVisible: isShown && arrived,
                        onTap: {
                            guard let question = active.session as? QuestionSession, question.isGuiding else { return false }
                            question.stopGuide()
                            return true
                        }
                    )
                        .opacity(isShown && arrived ? 1 : 0)
                }
            }
            .environment(\.selectionAsk, offersSelectionAsk ? askCenter : nil)
            .environment(\.stageScale, stageScale)
            .animation(.easeInOut(duration: 0.2), value: session.showsGraph)
            .animation(.easeInOut(duration: 0.2), value: stage.hasSide)
            .onChange(of: restSpot, initial: true) { mascotController?.contentAnchor = restSpot }
            // The step the voice is saying, and the one the body explains after a click
            // (nil until the student clicks it: asking for the solution leaves it at rest).
            .onChange(of: voiceTutor?.spokenSentence, initial: true) { _, sentence in
                (active.session as? QuestionSession)?.voiceSaid(sentence)
            }
            .onChange(of: (active.session as? QuestionSession)?.lessonRun?.figure3D, initial: true) { _, figure in
                guard !isClosing else { return }
                if mascotController?.lessonFigure3D != figure { mascotController?.lessonFigure3D = figure }
            }
            .onChange(of: (active.session as? QuestionSession)?.mascotFocusStep, initial: true) { _, step in
                guard !isClosing else { return }
                let question = active.session as? QuestionSession
                let hooks = step.flatMap { question?.stepFigureHooks($0) }
                mascotController?.focus(
                    step: step, text: step.flatMap { question?.stepText($0) }, yaw: step.flatMap { question?.stepYaw($0) },
                    highlight: hooks?.highlight, assembleStep: hooks?.assembleStep
                )
            }
            // The question steps back when the solution opens (and forward again).
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.88), value: phase)
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.88), value: lessonFocus)
            #if DEBUG
            .onAppear { StageCheck.lastQuestionPointSize = stage.questionPointSize }
            .onChange(of: stage.questionPointSize) { StageCheck.lastQuestionPointSize = stage.questionPointSize }
            #endif
        }
        .onAppear {
            syncLessonSource()
            askCenter.handler = { ask(about: $0) }
            #if DEBUG
            if StageCheck.isRunning {
                // Snapshots: already in place.
                isShown = true
                arrived = true
                return
            }
            #endif
            if reduceMotion {
                // No flight: it fades in where it settles.
                arrived = true
                withAnimation(.easeOut(duration: 0.3)) { isShown = true }
                return
            }
            withAnimation(.easeOut(duration: 0.2)) { isShown = true }
            // A beat where it was, then it slides to its place on the stage.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { arrived = true }
            }
        }
        .onChange(of: active.ink) { syncLessonSource() }
        .onChange(of: isClosing) {
            guard isClosing else { return }
            if let question = active.session as? QuestionSession, question.mode == .solution, question.isConfirmed {
                mascotController?.celebrateExam()
            }
            voiceTutor?.dismiss()
            mascotController?.releaseContentAnchor()
            session.cancel()
            // Back to its spot on the page as it fades.
            withAnimation(.easeInOut(duration: 0.3)) {
                isShown = false
                if !reduceMotion { arrived = false }
            } completion: { onClosed() }
        }
    }

    /// The question as it is now, for the mascot's lesson to draw on.
    private func syncLessonSource() {
        guard let question = active.session as? QuestionSession else { return }
        let snapshot = active
        let text = question.question.groupText
        question.lessonSource = { LessonSource(active: snapshot, fallbackText: text) }
    }

    /// The body's resting spot beside the open explanation while it explains the steps
    /// after a click, or nil: it keeps its corner. Opening the solution does not move it.
    private func mascotRestSpot(layout: ExplanationLayout, margin: CGFloat, workTop: CGFloat, origin: CGPoint) -> CGPoint? {
        guard isShown, arrived, !isClosing,
              let question = active.session as? QuestionSession, question.mode == .solution, question.isGuiding else { return nil }
        return CGPoint(x: origin.x + margin + layout.mascotHome.x, y: origin.y + workTop + layout.mascotHome.y)
    }

    /// Reading while the student works on it; compact once the solution is open.
    private var phase: Stage.Phase {
        guard let question = active.session as? QuestionSession, question.mode == .solution, !questionExpanded else { return .reading }
        return .compact
    }

    /// The mascot is teaching on the open solution: the question grows and the written steps wait.
    private var lessonFocus: Bool {
        guard let question = active.session as? QuestionSession, question.mode == .solution else { return false }
        return question.isLessonActive
    }

    /// The solution is open and has a figure (a sign table, a graph, a drawing) beside its steps.
    private var solutionWithFigure: Bool {
        guard let question = active.session as? QuestionSession, question.mode == .solution else { return false }
        return question.expectsFigure || question.showsIllustrationPanel
    }

    /// Whether the right-hand column has anything: a graph shown, or the
    /// solution's formulas once the student has started on the question.
    private var hasSideContent: Bool {
        if session.showsGraph, session.sideGraph != nil { return true }
        if let question = active.session as? QuestionSession, question.showsIllustrationPanel { return true }
        if let question = active.session as? QuestionSession, let mode = question.mode, mode != .variant,
           !question.formulasAtHand.isEmpty {
            return true
        }
        return false
    }

    @ViewBuilder
    private var sideColumn: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let question = active.session as? QuestionSession, question.showsIllustrationPanel {
                IllustrationPanel(session: question)
            }
            if let question = active.session as? QuestionSession, question.mode != nil, question.mode != .variant,
               !question.formulasAtHand.isEmpty {
                FormulaList(formulas: question.formulasAtHand)
            }
            if session.showsGraph, let graph = session.sideGraph {
                CurveGraphView(graph: graph, session: session)
                    .stageFrame(height: 280)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
            }
        }
    }

    // MARK: Asking about a selection

    /// Lines selected on the lifted question or statement, read from its PDF page.
    private struct InkSelection {
        enum Target { case question, statement }
        let target: Target
        let ask: SelectionAsk
        /// The selected lines, on the PDF page.
        let lines: [CGRect]
    }

    /// An exam question offers it; a selected passage already is the selection.
    private var offersSelectionAsk: Bool {
        guard active.session is QuestionSession else { return false }
        #if DEBUG
        // ImageRenderer draws no NSTextView: the stage check keeps plain text.
        if StageCheck.isRunning { return false }
        #endif
        return true
    }

    private func inkEquation(_ target: InkSelection.Target) -> Equation? {
        target == .question ? active.block : active.statement
    }

    /// A drag over the lifted ink selects the page's text under it, as in the reader.
    private func inkDrag(_ target: InkSelection.Target, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { selectInk(target, size: size, from: $0.startLocation, to: $0.location) }
            .onEnded { selectInk(target, size: size, from: $0.startLocation, to: $0.location) }
    }

    private func selectInk(_ target: InkSelection.Target, size: CGSize, from start: CGPoint, to end: CGPoint) {
        guard offersSelectionAsk, let equation = inkEquation(target) else { return }
        let frame = CGRect(origin: .zero, size: size)
        let bounds = equation.boundsOnPage
        let from = SelectionGeometry.pagePoint(start, in: frame, bounds: bounds)
        let to = SelectionGeometry.pagePoint(end, in: frame, bounds: bounds)
        // Only what is inside the lifted block: a selection can run on past it on the page.
        let lines = (equation.page.selection(from: from, to: to)?.selectionsByLine() ?? []).compactMap { line -> (CGRect, String)? in
            let rect = line.bounds(for: equation.page)
            guard rect.intersects(bounds), let text = line.string else { return nil }
            return (rect.intersection(bounds), text)
        }
        let text = TextNormalizer.normalize(lines.map { $0.1 }.joined(separator: "\n"))
        guard let ask = SelectionAsk(text, source: target == .question ? .question : .statement) else {
            clearInkSelection()
            return
        }
        inkSelection = InkSelection(target: target, ask: ask, lines: lines.map { $0.0 })
        askCenter.claim(inkSelectionID)
    }

    private func clearInkSelection() {
        inkSelection = nil
        askCenter.release(inkSelectionID)
    }

    /// A tap clears a selection first; with none, it opens or folds the question.
    private func tapInk() {
        if inkSelection != nil, askCenter.owner == inkSelectionID {
            clearInkSelection()
        } else {
            toggleQuestion()
        }
    }

    @ViewBuilder
    private func inkMenu(_ target: InkSelection.Target) -> some View {
        if let selection = inkSelection, selection.target == target, askCenter.owner == inkSelectionID {
            Button("Ask About Selection") { askCenter.ask(selection.ask) }
        }
    }

    /// The selected lines tinted on the ink, and the "Ask" pill after the last one.
    @ViewBuilder
    private func inkHighlight(_ selection: InkSelection, in frame: CGRect) -> some View {
        if let bounds = inkEquation(selection.target)?.boundsOnPage {
            let rects = selection.lines.map { SelectionGeometry.viewRect($0, in: frame, bounds: bounds) }
            ForEach(Array(rects.enumerated()), id: \.offset) { _, rect in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.accentColor.opacity(0.35))
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                    .allowsHitTesting(false)
            }
            if let last = rects.last {
                SelectionAskButton { askCenter.ask(selection.ask) }
                    .fixedSize()
                    .position(x: last.maxX, y: last.maxY + 16)
                    .transition(.opacity)
            }
        }
    }

    /// The written follow-up answers, or the voice tutor when the student is talking with it.
    private func ask(about selection: SelectionAsk) {
        clearInkSelection()
        guard let question = active.session as? QuestionSession else { return }
        switch SelectionAskRoute.route(voiceConversationActive: voiceTutor?.conversationActive == true) {
        case .voice:
            voiceTutor?.ask(typed: selection.voiceTranscript)
        case .explanation:
            question.ask(about: selection)
        }
    }

    /// The compact question opens to its reading size, and back.
    private func toggleQuestion() {
        guard (active.session as? QuestionSession)?.mode == .solution else { return }
        questionExpanded.toggle()
    }

    /// Where the option a multiple-choice answer names ("(C) …") is printed
    /// in the lifted question, in this view; nil for any other answer.
    private func answerRing(for session: QuestionSession, in frame: CGRect) -> CGRect? {
        guard let block = active.block, let answer = session.part?.answer.text,
              let match = answer.range(of: #"^\s*\(?([A-Ea-e])\)"#, options: .regularExpression) else { return nil }
        let letter = answer[match].filter(\.isLetter).uppercased()
        for label in ["(\(letter))", "\(letter))", "\(letter)."] {
            if let rect = block.rect(of: label, in: frame.size) {
                return rect.offsetBy(dx: frame.minX, dy: frame.minY).insetBy(dx: -4, dy: -3)
            }
        }
        return nil
    }

    /// A point on the PDF page, placed in this view where the block now is
    /// (the page scales uniformly).
    private func place(_ point: CGPoint, in frame: CGRect) -> CGPoint {
        guard let bounds = active.block?.boundsOnPage else { return point }
        return CGPoint(
            x: frame.minX + (point.x - bounds.minX) / bounds.width * frame.width,
            y: frame.minY + (bounds.maxY - point.y) / bounds.height * frame.height
        )
    }

    @ViewBuilder
    private func panel(graphAtSide: Bool, figureWidth: CGFloat?, columnGap: CGFloat, compact: Bool, figureBoxHeight: CGFloat, sideLift: CGFloat = 0) -> some View {
        if let question = active.session as? QuestionSession {
            QuestionPanel(
                session: question, extrasAtSide: graphAtSide, figureWidth: figureWidth, columnGap: columnGap,
                figureBoxHeight: figureBoxHeight, compact: compact, tutorOrbSpace: tutorOrbSpace, sideLift: sideLift
            )
        } else if let selection = active.session as? SelectionSession {
            SelectionPanel(session: selection)
        }
    }

    @ViewBuilder
    private var backdrop: some View {
        if reduceTransparency {
            Color.black
        } else if let backdrop = active.backdrop {
            Image(nsImage: backdrop)
                .resizable()
                .blur(radius: 3, opaque: true)
                .overlay(Color.black.opacity(0.7))
        } else {
            // Over another app: its window behind is blurred by the panel.
            Color.black.opacity(0.45)
        }
    }
}

/// Plain white text under the question: the choices, then whatever was chosen,
/// with questions to ask next and a field to ask anything about the exercise.
struct QuestionPanel: View {
    let session: QuestionSession
    /// The graph and formulas sit in the stage's right column (wide windows).
    var extrasAtSide = false
    /// The solution's figure goes in a right-hand column this wide, the steps on its left.
    var figureWidth: CGFloat?
    /// Between the steps and the figure column (`ExplanationLayout.gutter`).
    var columnGap: CGFloat = 32
    /// The figure box's fixed height (`FigureBoxSize`).
    var figureBoxHeight: CGFloat = 320
    /// A short window: the figure sits beside the steps, and a step's formula
    /// waits until that step is opened, so the solution fits without scrolling.
    var compact = false
    var tutorOrbSpace: Namespace.ID
    /// How far the figure column rises above the steps, to start level with the question.
    var sideLift: CGFloat = 0

    @Environment(\.voiceTutor) private var voiceTutor
    @Environment(\.mascotController) private var mascotController
    @Environment(\.stageScale) private var stageScale
    @State private var attempt = ""
    @State private var figureNote = ""
    @State private var transcriptNote = ""
    @State private var ownQuestion = ""
    @FocusState private var focus: Field?

    private enum Field { case attempt, ask }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if session.needsTranscript {
                transcriptRequest
            } else {
                sessionBody
            }
        }
        .stageFont(size: 17)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: session.askFocusID) { focus = .ask }
        .onChange(of: session.mode) {
            if session.mode == .hint { mascotController?.flash(.hint) }
            syncSolveThinking()
        }
        .onChange(of: session.isSolvingSolution) { syncSolveThinking() }
        .onAppear { syncSolveThinking() }
        .onDisappear { mascotController?.isThinking = false }
    }

    /// A small thinking pose while «Resolução» is still working. It rests again once the solution is up.
    private func syncSolveThinking() {
        mascotController?.isThinking = session.isSolvingSolution
    }

    @ViewBuilder
    private var sessionBody: some View {
        switch session.state {
            case .loading where session.mode == .solution:
                StreamingAnswerView(session: session, columnWidth: figureWidth)
            case .loading where session.mode != nil:
                thinking
            case .needsKey:
                Text("Sign in to LearnLayer in Settings to get explanations.")
                OpenSettingsButton().controlSize(.small)
            case .failed(let message):
                Text("Couldn’t get an explanation.")
                Text(verbatim: message).font(.callout).foregroundStyle(.white.opacity(0.6))
                Button("Try Again") { session.load() }.controlSize(.small)
            default:
                content
        }
    }

    private var thinking: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Thinking…").foregroundStyle(.white.opacity(0.6))
        }
    }

    @ViewBuilder
    private var content: some View {
        if compact, session.mode == .solution, session.evidenceAnswer == nil, let part = session.part {
            compactSolution(part)
        } else if let figureWidth, session.mode == .solution, session.evidenceAnswer == nil, let part = session.part {
            VStack(alignment: .leading, spacing: 10) {
            if answerIsAbove(part) { wideAnswer(part) }
            // The question and its steps on the left, the drawing, graph and formulas on the right.
            HStack(alignment: .top, spacing: columnGap) {
                VStack(alignment: .leading, spacing: 14) { work }
                    .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(SideColumnItem.order(
                        formulas: !session.formulasAtHand.isEmpty,
                        figure: session.solutionFigure != nil || session.expectsFigure,
                        graph: session.showsGraph && session.sideGraph != nil,
                        illustration: session.showsIllustrationPanel,
                        boxed: session.figureIsBoxed
                    ), id: \.self) { item in
                        sideColumnItem(item, width: figureWidth)
                    }
                }
                .frame(width: figureWidth, alignment: .topLeading)
                // Whatever is too wide is cut at the column's edge, never drawn over the steps.
                .clipped()
                // Level with the question, beside it; not over an answer drawn across the top.
                .offset(y: answerIsAbove(part) ? 0 : -sideLift)
            }
            }
        } else {
            VStack(alignment: .leading, spacing: 14) { work }
        }
    }

    @ViewBuilder
    private var work: some View {
        if let voice = voiceTutor, voice.conversationActive || voice.reply != nil {
            // What is on the stage already is highlighted there, never written again.
            VoiceTutorInlineView(session: voice, orbSpace: tutorOrbSpace, onScreen: session.onScreenText)
        }
        if session.needsTranscript {
            transcriptRequest
        } else if session.mode == nil {
            ChoiceList(choices: [
                .init(title: "Give me a hint") { session.choose(.hint) },
                .init(title: "Let me try") { session.choose(.tryIt) },
                .init(title: session.explains ? "Show the explanation" : "Show the solution") { session.choose(.solution) },
                .init(title: "Ask about this exercise") { session.startAsking() },
            ])
        } else if let part = session.part {
            if let figure = session.solution?.figure, !figure.isEmpty {
                DisclosureGroup {
                    Text(verbatim: figure).stageFont(size: 14).fixedSize(horizontal: false, vertical: true)
                } label: {
                    Text("How I read the figure").stageFont(size: 14).foregroundStyle(.white.opacity(0.6))
                }
            }
            // A similar question stands alone: no links back to the exam's parts.
            if session.mode != .variant { dependencies(of: part) }
            switch session.mode {
            case .hint: hint(part)
            case .tryIt: tryIt(part)
            case .solution: solution(part)
            case .followUp: followUp
            case .variant: variant
            case nil: EmptyView()
            }
            if !extrasAtSide, !figureColumn, session.showsGraph, let graph = session.sideGraph {
                CurveGraphView(graph: graph, session: session)
                    .stageFrame(height: 260)
                    .transition(.opacity)
            }
            if !extrasAtSide, !figureColumn, session.showsIllustrationPanel, figureWidth == nil {
                IllustrationPanel(session: session)
            }
            if !extrasAtSide, session.mode != .variant, !formulasBesideFigure, !session.formulasAtHand.isEmpty {
                FormulaList(formulas: session.formulasAtHand)
            }
            if session.mode != .variant {
                figure
                suggestions
                if !compact || focus == .ask { askField }
            }
            footer
        }
    }

    /// The solution in a short window: figure beside the steps, the ask field
    /// one button until it is used, so the answer and the steps fit under the question.
    @ViewBuilder
    private func compactSolution(_ part: ProblemSolution.Part) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let figure = session.solution?.figure, !figure.isEmpty {
                DisclosureGroup {
                    Text(verbatim: figure).stageFont(size: 14).fixedSize(horizontal: false, vertical: true)
                } label: {
                    Text("How I read the figure").stageFont(size: 14).foregroundStyle(.white.opacity(0.6))
                }
            }
            dependencies(of: part)
            if answerIsAbove(part) { wideAnswer(part) }
            explainEntry
            if let figureWidth {
                HStack(alignment: .top, spacing: columnGap) {
                    SolutionOverview(session: session, part: part, compact: true, showsAnswer: !answerIsAbove(part))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    compactFigure(width: figureWidth)
                }
            } else {
                SolutionOverview(session: session, part: part, compact: true)
            }
            if !extrasAtSide, !session.formulasAtHand.isEmpty {
                FormulaList(formulas: session.formulasAtHand)
            }
            if !extrasAtSide, session.showsGraph, let graph = session.sideGraph {
                CurveGraphView(graph: graph, session: session)
                    .frame(height: 150)
            }
            figure
            if focus == .ask {
                suggestions
                askField
            }
            footer
        }
    }

    @ViewBuilder
    private func compactFigure(width: CGFloat) -> some View {
        if let figure = session.solutionFigure {
            switch figure {
            case .table(let table):
                FittedBox(maxWidth: width, maxHeight: 200) {
                    SignTableView(table: table)
                }
            case .drawing, .space:
                SolutionFigureView(figure: figure, revealed: session.figureRevealed, step: session.figureStep)
                    .frame(maxWidth: width, maxHeight: 200, alignment: .topLeading)
            }
        } else if !session.drawingIsBesideSteps {
            // Drawing, or why not (a failed drawing offers to try again): never a spinner with nothing behind it.
            IllustrationPanel(session: session)
                .frame(width: width, alignment: .topLeading)
        }
    }

    /// One entry of the wide solution's right column, sized to the column.
    @ViewBuilder
    private func sideColumnItem(_ item: SideColumnItem, width: CGFloat) -> some View {
        switch item {
        case .formulas:
            FormulaList(formulas: session.formulasAtHand, width: width)
        case .figure:
            figureItem(width: width)
        case .graph:
            if let graph = session.sideGraph {
                CurveGraphView(graph: graph, session: session)
                    .stageFrame(height: 260)
                    .transition(.opacity)
            }
        case .illustration:
            IllustrationPanel(session: session)
        case .figureBox:
            figureBox(width: width)
        }
    }

    /// The figure beside the steps, or that it is on its way.
    @ViewBuilder
    private func figureItem(width: CGFloat) -> some View {
        if let figure = session.solutionFigure {
            if case .table = figure {
                // A sign table is drawn at its own size, often wider than the column.
                FittedBox(maxWidth: width, maxHeight: .infinity) {
                    SolutionFigureView(figure: figure, revealed: session.figureRevealed, step: session.figureStep)
                }
            } else {
                SolutionFigureView(figure: figure, revealed: session.figureRevealed, step: session.figureStep)
            }
        } else if !session.showsIllustrationPanel {
            // The drawing on its way, or why it isn't there (the illustration item shows it otherwise).
            IllustrationPanel(session: session)
        }
    }

    /// The 3D figure and the graph, one at a time, in a box of a fixed size under the formulas.
    @ViewBuilder
    private func figureBox(width: CGFloat) -> some View {
        let tabs = session.figureTabs
        VStack(alignment: .leading, spacing: 10) {
            if tabs.count > 1 {
                Picker("", selection: Binding(
                    get: { session.activeFigureTab ?? .figure },
                    set: { session.selectFigureTab($0) }
                )) {
                    Text(session.figureIs3D ? "3D" : "Figure").tag(QuestionSession.FigureTab.figure)
                    Text("Graph").tag(QuestionSession.FigureTab.graph)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            Group {
                switch session.activeFigureTab {
                case .graph?:
                    if let graph = session.sideGraph {
                        CurveGraphView(graph: graph, session: session)
                            .frame(height: figureBoxHeight)
                    }
                default:
                    figureItem(width: width)
                        .environment(\.figure3DHeight, figureBoxHeight - FigureBoxSize.titleRoom)
                }
            }
            .frame(width: width, height: figureBoxHeight, alignment: .top)
            .clipped()
            .transition(.opacity)
        }
        // A step about the solid shows the solid, so the mascot can point into it.
        .onChange(of: mascotController?.figure3DFocus.isExplaining == true) { _, explaining in
            if explaining, tabs.contains(.figure) { session.selectFigureTab(.figure) }
        }
    }

    /// The solution's two columns hold the formulas above the figure.
    private var formulasBesideFigure: Bool {
        figureWidth != nil && session.mode == .solution && session.evidenceAnswer == nil
    }

    /// The wide solution keeps its figure, graph and drawing in the right column.
    private var figureColumn: Bool { formulasBesideFigure && !compact }

    /// "Uses your result from I.1", with that result one click away.
    @ViewBuilder
    private func dependencies(of part: ProblemSolution.Part) -> some View {
        // The group's own statement ("8" for 8(a)) is on screen already, not a result.
        ForEach(part.uses.filter { $0 != session.question.group || session.question.label == $0 }, id: \.self) { label in
            if let earlier = session.solution?.part(label) {
                DisclosureGroup {
                    ProseAndCode(text: earlier.answer.text) { Text(verbatim: $0).stageFont(size: 15) }
                } label: {
                    Text("Uses your result from \(label)").stageFont(size: 14).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }

    /// The hint, then the steps one at a time (→), for a student who wants
    /// to be led rather than shown.
    @ViewBuilder
    private func hint(_ part: ProblemSolution.Part) -> some View {
        Label {
            ProseAndCode(text: part.hint) { SelectableText(text: $0, fontSize: 17, opacity: 1) }
        } icon: {
            Image(systemName: "lightbulb").foregroundStyle(Color.accentColor)
        }
        if session.evidenceAnswer == nil, session.totalSteps > 0 {
            SolutionSteps(session: session, part: part)
        }
    }

    @ViewBuilder
    private func tryIt(_ part: ProblemSolution.Part) -> some View {
        if session.canTry {
            ProseAndCode(text: part.asks) { Text(verbatim: $0).foregroundStyle(.white.opacity(0.75)) }
            TextField("Your answer", text: $attempt)
                .textFieldStyle(.plain)
                .stageFont(size: 17, design: .monospaced)
                .focused($focus, equals: .attempt)
                .onSubmit { session.check(attempt: attempt) }
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.4)).frame(height: 1) }
                .onAppear { focus = .attempt }
            Text("Use \(session.answerNames.joined(separator: ", ")); * for ×, ^ for powers, sqrt(), abs().")
                .stageFont(size: 12)
                .foregroundStyle(.white.opacity(0.5))
            switch session.attemptResult {
            case .matches:
                Label("That matches.", systemImage: "checkmark.circle.fill").foregroundStyle(.tint)
                    .onAppear { mascotController?.flash(.correct) }
            case .differs:
                Text("Not yet: it differs from the expected result.").foregroundStyle(.white.opacity(0.75))
                    .onAppear { mascotController?.flash(.wrong) }
            case .unreadable:
                Text("I couldn’t read that expression.").foregroundStyle(.white.opacity(0.75))
            case .missingSolution:
                Text("Almost: one solution is missing.").foregroundStyle(.white.opacity(0.75))
                    .onAppear { mascotController?.flash(.wrong) }
            case .notASolution(let written):
                Text("\(written) is not a solution.").foregroundStyle(.white.opacity(0.75))
                    .onAppear { mascotController?.flash(.wrong) }
            case .checking:
                Text("Checking the expected result…").foregroundStyle(.white.opacity(0.6))
            case nil:
                EmptyView()
            }
        } else {
            Text("This part has no formula to check. Try writing your answer, then compare with the solution.")
                .foregroundStyle(.white.opacity(0.75))
        }
    }

    /// Beside the similar question (drawn in the original's place): its hint,
    /// its answer and what to do next.
    @ViewBuilder
    private var variant: some View {
        switch session.variantState {
        case .loading, nil:
            thinking
        case .failed:
            Text("Couldn’t make a similar question this time.").foregroundStyle(.white.opacity(0.75))
            Button("Try Again") { session.tryVariant() }.controlSize(.small)
        case .ready:
            if let variant = session.variant {
                if session.showsVariantHint, !session.showsVariantAnswer {
                    Label {
                        Text(verbatim: variant.hint).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "lightbulb").foregroundStyle(Color.accentColor)
                    }
                }
                if session.showsVariantAnswer, let answer = session.variantAnswer.map({ ProblemVariant.format($0) }) ?? session.variantExample {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(variant.kind == .function ? "One answer" : "Answer")
                            .stageFont(size: 13, weight: .semibold).foregroundStyle(Color.accentColor)
                        Text(verbatim: answer + (variant.unit.isEmpty ? "" : " " + variant.unit))
                            .stageFont(size: 20, weight: .medium, monospacedDigit: true)
                        Text("Same steps as the solution, with these numbers.")
                            .stageFont(size: 13).foregroundStyle(.white.opacity(0.6))
                    }
                }
                HStack(spacing: 14) {
                    if !session.showsVariantHint, !session.showsVariantAnswer, session.variantResult != .matches {
                        Button("Hint") { session.revealVariantHint() }
                    }
                    if !session.showsVariantAnswer, session.variantResult != .matches {
                        if session.variantAnswer != nil || session.variantExample != nil {
                            Button("Show Answer") { session.revealVariantAnswer() }
                        } else {
                            // No checked answer to show: the original's steps are the method.
                            Button("Show the Method") { session.backToOriginal(); session.choose(.solution) }
                        }
                    }
                    Button("Another One") { session.tryVariant() }
                }
                .buttonStyle(.plain)
                .stageFont(size: 14)
                .foregroundStyle(Color.accentColor)
            }
        }
    }

    /// Numbered steps, one per →, then the answer set apart in blue.
    @ViewBuilder
    private func solution(_ part: ProblemSolution.Part) -> some View {
        if let evidence = session.evidenceAnswer {
            // A text answer: the passage, its key points and the answer.
            EvidenceAnswerView(answer: evidence, columnWidth: figureWidth, frozen: session.frozenMoment)
        } else {
            steps(part)
        }
    }

    @ViewBuilder
    private func steps(_ part: ProblemSolution.Part) -> some View {
        // Too narrow for two columns: the figure above the steps.
        if figureWidth == nil, let figure = session.solutionFigure {
            // Kept small, so the steps still fit under it.
            switch figure {
            case .table:
                FitToHeight(width: 360, height: 170, floor: 0.4) {
                    SolutionFigureView(figure: figure, revealed: session.figureRevealed, step: session.figureStep)
                }
            case .drawing, .space:
                SolutionFigureView(figure: figure, revealed: session.figureRevealed, step: session.figureStep)
                    .stageFrame(width: 300)
            }
        }
        explainEntry
        SolutionOverview(session: session, part: part, compact: compact, showsAnswer: session.part.map { !answerIsAbove($0) } ?? true)
    }

    /// A long formula beside a figure is squeezed until it is smaller than the
    /// question. It takes the full width instead; the steps stay beside the figure.
    private func answerIsAbove(_ part: ProblemSolution.Part) -> Bool {
        guard compact || figureWidth != nil else { return false }
        guard let latex = part.answerLatex, !latex.isEmpty, !LatexText.isProse(latex) else { return false }
        return LatexText.unicode(latex).count > 36
    }

    private func wideAnswer(_ part: ProblemSolution.Part) -> some View {
        SolutionAnswer(session: session, part: part)
            .modifier(AnswerCard(compact: compact))
            // There from the start and kept while the steps come in under it; a lesson holds it back until it works it out.
            .opacity(session.showsFinalAnswer ? 1 : 0)
            .animation(.easeInOut(duration: 0.35), value: session.showsFinalAnswer)
    }

    /// The student's question and its answer.
    @ViewBuilder
    private var followUp: some View {
        if let question = session.followUpQuestion {
            Text(verbatim: question).stageFont(size: 15, weight: .semibold).foregroundStyle(.white.opacity(0.8))
            if session.isAnsweringFollowUp {
                thinking
            } else {
                ForEach(Array((session.followUpAnswer ?? []).enumerated()), id: \.offset) { _, line in
                    ProseAndCode(text: line) { SelectableText(text: $0, fontSize: 17, opacity: 1) }
                }
            }
        }
    }

    /// Questions to ask next: one click asks them.
    @ViewBuilder
    private var suggestions: some View {
        let questions = session.followUps.filter { $0 != session.followUpQuestion }
        // Offered once the student turns to the question field, not before.
        if !questions.isEmpty, focus == .ask || session.mode == .followUp {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(questions, id: \.self) { question in
                    SuggestionRow(text: question) { session.ask(question) }
                }
            }
            .padding(.top, 4)
        }
    }

    private var askField: some View {
        HStack(spacing: 8) {
            Image(systemName: "questionmark.bubble").foregroundStyle(Color.accentColor)
            TextField("Ask about this exercise…", text: $ownQuestion)
                .textFieldStyle(.plain)
                .focused($focus, equals: .ask)
                .onSubmit {
                    session.ask(ownQuestion)
                    ownQuestion = ""
                }
        }
        .stageFont(size: 15)
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.3)).frame(height: 1) }
        // As wide as the column of words above it, never across the whole screen to the tutor.
        .frame(maxWidth: ExplanationLayout.readableMeasure * stageScale, alignment: .leading)
    }

    /// A listening item with no recording in the paper: the student pastes the words.
    private var transcriptRequest: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(LocalizedStringKey(QuestionSession.audioNeededTitle))
                .stageFont(size: 17, weight: .semibold)
            Text(LocalizedStringKey(QuestionSession.audioNeededDetail))
                .stageFont(size: 15)
                .foregroundStyle(.white.opacity(0.75))
            TextField("Paste the transcript…", text: $transcriptNote, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(3...8)
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.4)).frame(height: 1) }
            Button("Answer from this transcript") { session.provideTranscript(transcriptNote) }
                .buttonStyle(.plain)
                .stageFont(size: 14)
                .foregroundStyle(Color.accentColor)
                .disabled(transcriptNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    /// A figure the model can't read: the student describes it once.
    @ViewBuilder
    private var figure: some View {
        if session.needsFigure {
            Text("This question uses a figure I can’t read yet. Describe it once (charges and positions):")
                .stageFont(size: 15)
                .foregroundStyle(.white.opacity(0.75))
            TextField("e.g. q1 = +2 µC at (0, 1) m …", text: $figureNote)
                .textFieldStyle(.plain)
                .onSubmit { session.describeFigure(figureNote) }
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.4)).frame(height: 1) }
        }
    }

    /// The other options, small, so the student can switch.
    /// The mascot's explanation, one tap from the answer: it used to sit in the footer, under every step.
    /// The written resolution comes in on its own; the mascot explains it only when asked.
    @ViewBuilder
    private var explainEntry: some View {
        if session.mode == .solution, !session.guideSteps.isEmpty || session.isGuiding {
            Button { explainSteps() } label: {
                Text(session.isGuiding ? "Stop Explaining" : "Explain It to Me")
                    .stageFont(size: compact ? 12 : 13, weight: .semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.85), in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
    }

    private var footer: some View {
        Group {
            if compact {
                #if canImport(SwiftMath)
                FlowLayout(spacing: 8, lineSpacing: 4) { footerButtons }
                #else
                HStack(spacing: 8) { footerButtons }
                #endif
            } else {
                HStack(spacing: 14) { footerButtons }
            }
        }
        .buttonStyle(.plain)
        .stageFont(size: compact ? 12 : 13)
        .foregroundStyle(.white.opacity(0.55))
    }

    @ViewBuilder
    private var footerButtons: some View {
        if compact, focus != .ask { Button("Ask") { focus = .ask } }
        if session.mode != .hint { Button("Hint") { session.choose(.hint) } }
        if session.mode != .tryIt { Button("Let me try") { session.choose(.tryIt) } }
        if session.mode != .solution {
            Button(session.explains ? "Explain" : "Solution") { session.choose(.solution) }
        }
        if session.canPractiseVariant, session.mode != .variant {
            Button("Try a Similar One") { session.tryVariant() }
        }
        if session.canDraw {
            Button(session.drawingVisible ? "Hide Drawing" : "Draw It") { session.toggleIllustration() }
        }
        if session.hasGraph { Button(session.showsGraph ? "Hide Graph" : "Show the graph") { session.toggleGraph() } }
        if session.canDrawTiming {
            Button(session.showsTiming ? "Hide Waveforms" : "Draw Waveforms") { session.toggleTiming() }
        }
        if !session.solvedByStrongerModel, !session.isConfirming {
            Button("Explain Better") { session.solveWithStrongerModel() }
        }
    }

    /// «Explica-me»: the mascot teaches the question in its own way, pointing at the exact parts
    /// while it speaks (`MascotLesson`). Without a key, or when the lesson cannot be made, it
    /// reads the steps as before. A second press stops it.
    private func explainSteps() {
        #if DEBUG
        // `-lessonDoubt "<words>"`: asks the mascot this doubt instead, as if it had been said.
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-lessonDoubt"), index + 1 < arguments.count, !session.isGuiding {
            voiceTutor?.ask(typed: arguments[index + 1])
            return
        }
        #endif
        if session.isGuiding {
            session.stopGuide()
            return
        }
        if session.canTeachWithLesson, AIGateway.hasCredentials() || MascotLessonProvider.override != nil {
            voiceTutor?.beginReadout(firstStep: nil, subject: session.routeSubject)
            session.explainWithLesson(voice: voiceTutor) { readSteps() }
        } else {
            readSteps()
        }
    }

    /// The same as a click on the mascot: each step on screen is said while its figure spot and
    /// data are marked; a second press stops it.
    private func readSteps() {
        let pointer = session.plan.pointer
        mascotController?.prefersFigure = pointer
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !session.isGuiding, let first = session.guideSteps.first {
            voiceTutor?.beginReadout(firstStep: session.narratedStep(first, pointer: pointer), subject: session.routeSubject)
        }
        let prepare = StepPreparer { [weak voice = voiceTutor, weak session] step in
            guard let text = session?.narratedStep(step, pointer: pointer) else { return }
            voice?.prepareNarration(text)
        }
        _ = session.mascotClicked(reduceMotion: reduceMotion, prepare: prepare) { [weak voice = voiceTutor, weak session] step in
            guard let text = session?.narratedStep(step, pointer: pointer) else { return }
            await voice?.narrate(text)
        }
    }
}

/// A suggested question: plain text with an arrow, blue under the pointer.
struct SuggestionRow: View {
    let text: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "arrow.turn.down.right")
                    .stageFont(size: 12, weight: .semibold)
                    .foregroundStyle(Color.accentColor)
                Text(verbatim: text)
                    .stageFont(size: 15)
                    .foregroundStyle(isHovered ? Color.accentColor : .white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

/// What a spotlight shows: an exam question or a selected passage.
protocol SpotlightSession: GraphControlling {
    var showsGraph: Bool { get }
    var graph: ExplanationScript.Graph? { get }
    /// The curve to draw beside the work. A session whose figure already shows
    /// that curve returns nil here and still reports it from `graph`.
    var sideGraph: ExplanationScript.Graph? { get }
    func cancel()
}

extension SpotlightSession {
    var sideGraph: ExplanationScript.Graph? { graph }
}

/// The question or passage on screen, where it sits in the reader, and the dimmed page behind it.
struct ActiveQuestion: Identifiable {
    let id = UUID()
    let session: any SpotlightSession
    /// Frame in the reader's coordinates (origin top-left).
    var sourceFrame: CGRect
    /// The question or passage on its PDF page; nil for one read from another app.
    let block: Equation?
    /// Its text in white: the ink lifted from the page, or written out by the app.
    var ink: NSImage
    /// The dimmed page behind; nil over another app, whose window blurs what is behind it.
    var backdrop: NSImage?
    /// The group's statement, lifted too when the question is one of its parts.
    var statement: Equation?
    var statementFrame: CGRect = .null
    /// Space kept free at the top (the menu bar and notch, over another app).
    var topInset: CGFloat = 0
    /// Space kept free at the bottom (the Dock), so the buttons under the work are never behind it.
    var bottomInset: CGFloat = 0
    /// The size of the question's body text in the ink's own units (PDF
    /// points for a page's ink, points for text the app wrote out), so the
    /// stage can size it by the letters a student sees.
    var inkBodySize: CGFloat = 15
    /// The question as the app typeset it from the model's transcription, when it is what `ink` shows.
    var rendered: RenderedQuestion?
    /// `ink` is a soft placeholder while the question is being read.
    var isPlaceholder = false

    /// The page the lens may draw part of `ink` again from, sharper. Only `block.image` maps box for box
    /// onto the page: the app's typeset transcription (and the placeholder) lays the question out anew, so
    /// the same box on the page is another part, often blank, and the lens showed an empty dark plate.
    var lensPage: Equation? { Self.lensPage(block: block, typeset: rendered != nil || isPlaceholder) }

    static func lensPage(block: Equation?, typeset: Bool) -> Equation? { typeset ? nil : block }

    init(session: any SpotlightSession, sourceFrame: CGRect, block: Equation, backdrop: NSImage) {
        self.session = session
        self.sourceFrame = sourceFrame
        self.block = block
        ink = block.image
        self.backdrop = backdrop
        inkBodySize = block.bodyFontSize
    }

    /// A question read from another app, its text written out in white.
    init(session: any SpotlightSession, sourceFrame: CGRect, ink: NSImage) {
        self.session = session
        self.sourceFrame = sourceFrame
        block = nil
        self.ink = ink
        backdrop = nil
    }
}

/// A similar question, drawn where the original was: it reads as a new exam
/// question, with the answer field right under it. "Original" (or Esc)
/// brings the exam's question back.
struct VariantStage: View {
    let session: QuestionSession

    @State private var attempt = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("Similar question")
                    .stageFont(size: 12, weight: .semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.accentColor))
                Button {
                    session.backToOriginal()
                } label: {
                    Label("Original", systemImage: "arrow.uturn.backward")
                        .stageFont(size: 12, weight: .medium)
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Capsule().strokeBorder(.white.opacity(0.35)))
                }
                .buttonStyle(.plain)
                .help(Text("Back to the exam’s question (Esc)"))
            }
            switch session.variantState {
            case .ready:
                if let variant = session.variant {
                    Text(verbatim: session.variantText)
                        .stageFont(size: 21)
                        .fixedSize(horizontal: false, vertical: true)
                    TextField(variant.unit.isEmpty ? String(localized: "Your answer") : String(localized: "Your answer in \(variant.unit)"),
                              text: $attempt)
                        .textFieldStyle(.plain)
                        .stageFont(size: 18, design: .monospaced)
                        .focused($isFocused)
                        .onSubmit { session.checkVariant(attempt) }
                        .padding(.bottom, 4)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(session.variantResult == .matches ? Color.accentColor : .white.opacity(0.4)).frame(height: 1)
                        }
                    HStack(spacing: 12) {
                        Text(variant.kind == .function
                             ? "A function of \(variant.variable ?? "t"), like exp(-t)*cos(3*t)."
                             : "A number; 2.5e-3 for 2.5 × 10⁻³.")
                            .stageFont(size: 12)
                            .foregroundStyle(.white.opacity(0.5))
                        Spacer()
                        switch session.variantResult {
                        case .matches:
                            Label("That’s right.", systemImage: "checkmark.circle.fill").foregroundStyle(.tint)
                        case .differs:
                            Text("Not yet.").foregroundStyle(.white.opacity(0.75))
                        case .unreadable:
                            Text(variant.kind == .function ? "I couldn’t read that expression." : "Type just the number.")
                                .foregroundStyle(.white.opacity(0.75))
                        default:
                            EmptyView()
                        }
                    }
                    .stageFont(size: 14)
                }
            case .failed:
                EmptyView()
            case .loading, nil:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Writing a similar question…").foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
        .onChange(of: session.variantText) {
            attempt = ""
            isFocused = true
        }
        .onAppear { isFocused = true }
    }
}

/// Scales its content down until it fits a box, keeping the top left in place.
/// A sign table is drawn at its own size; in a short window that size is wider
/// than the column beside the steps.
private struct FittedBox<Content: View>: View {
    let maxWidth: CGFloat
    let maxHeight: CGFloat
    @ViewBuilder var content: Content

    @State private var natural = CGSize(width: 1, height: 1)

    private var scale: CGFloat {
        min(1, maxWidth / max(natural.width, 1), maxHeight / max(natural.height, 1))
    }

    var body: some View {
        content
            .fixedSize()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { natural = $0 }
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: max(1, natural.width * scale), height: max(1, natural.height * scale), alignment: .topLeading)
    }
}

/// Where everything goes on the dimmed page, the same for every click: the
/// question (and its figure, as one picture) at the top left, with its group
/// statement right above it; the work under it; a right column for graphs and
/// formulas when the window is wide.
///
/// The question is sized by the letters the student sees. While they work on
/// it (the choices, a hint, their own try) it reads at about 17 pt and takes
/// at most 45 % of the height. Once the solution is open it steps back to
/// about 14 pt and 30 %, and gives way further (down to 11 pt) so the
/// solution, whose text is never scaled, fits under it.
struct Stage {
    enum Phase { case reading, compact }

    static let readingSize: CGFloat = 17
    static let compactSize: CGFloat = 14
    static let smallestSize: CGFloat = 11
    /// At this height and below, the solution uses the compact layout.
    static let compactWindowHeight: CGFloat = 420

    static func isCompact(_ size: CGSize) -> Bool { size.height <= compactWindowHeight }

    /// Between the question and the work under it. Shorter when the window is.
    let gap: CGFloat
    let margin: CGFloat
    let isCompact: Bool
    /// The lifted question (with its group statement) where it is drawn now.
    let question: CGRect
    /// Where the question's part and its group statement are drawn now.
    let block: CGRect
    let statement: CGRect
    let workWidth: CGFloat
    let sideWidth: CGFloat
    let hasSide: Bool
    /// Where the stage starts: below the menu bar and notch when over another app.
    let top: CGFloat
    /// The question's body text as drawn now, in points.
    let questionPointSize: CGFloat

    /// `panelHeight`: the work's own height, which the compact question makes room for.
    /// `scale`: the stage's `StageScale` factor (1 on the laptop): sizes, margins and measures grow with it.
    init(
        active: ActiveQuestion, size: CGSize, hasSide wantsSide: Bool, arrived: Bool, phase: Phase = .reading, panelHeight: CGFloat = 0,
        scale stageScale: CGFloat = 1
    ) {
        let compact = Self.isCompact(size)
        let edge: CGFloat = (compact ? 12 : 28) * stageScale
        let spacing: CGFloat = (compact ? 8 : 16) * stageScale
        isCompact = compact
        margin = edge
        gap = spacing
        top = edge + active.topInset
        hasSide = wantsSide && size.width >= 1000 * stageScale
        sideWidth = hasSide ? min(440 * stageScale, size.width * 0.34) : 0
        let leftWidth = size.width - 2 * margin - (hasSide ? sideWidth + 36 * stageScale : 0)
        // With nothing in the right column, the steps use the window. A side
        // column keeps the steps in a readable measure.
        workWidth = min(hasSide ? 720 * stageScale : leftWidth, leftWidth)
        let source = active.sourceFrame, sourceStatement = active.statement == nil ? CGRect.null : active.statementFrame
        // Points of body text per unit of scale, as the source frame shows it.
        let pointsPerScale = active.inkBodySize * source.width / max(1, active.ink.size.width)
        guard arrived else {
            // Still on the page, where it was clicked.
            block = source
            statement = sourceStatement
            question = sourceStatement.isNull ? source : source.union(sourceStatement)
            questionPointSize = pointsPerScale
            return
        }
        // The statement right above its part, whatever lies between them on the page.
        let gap: CGFloat = sourceStatement.isNull ? 0 : 10
        let width = max(source.width, sourceStatement.isNull ? 0 : sourceStatement.width)
        let height = source.height + (sourceStatement.isNull ? 0 : sourceStatement.height + gap)
        // Sized by its letters, never wider than the column nor taller than its
        // share of the height; the ink is rendered sharp enough for this.
        let available = size.height - active.topInset - active.bottomInset
        let fits = leftWidth / max(1, width)
        var scale: CGFloat
        switch phase {
        case .reading:
            scale = min(Self.readingSize * stageScale / max(1, pointsPerScale), fits, available * 0.45 / max(1, height))
        case .compact:
            scale = min(Self.compactSize * stageScale / max(1, pointsPerScale), fits, available * 0.3 / max(1, height))
            // Room for the work under it, down to the smallest readable size.
            let room = (available - 2 * edge - spacing - panelHeight) / max(1, height)
            let smallest = min(scale, Self.smallestSize * stageScale / max(1, pointsPerScale))
            if panelHeight > 0 { scale = max(smallest, min(scale, room)) }
        }
        questionPointSize = pointsPerScale * scale
        // The ink has a small margin around the text; let the text, not it, line up.
        let origin = CGPoint(x: edge - 6, y: top)
        if sourceStatement.isNull {
            statement = .null
            block = CGRect(origin: origin, size: CGSize(width: source.width * scale, height: source.height * scale))
        } else {
            statement = CGRect(origin: origin, size: CGSize(width: sourceStatement.width * scale, height: sourceStatement.height * scale))
            block = CGRect(x: origin.x, y: statement.maxY + gap * scale, width: source.width * scale, height: source.height * scale)
        }
        question = statement.isNull ? block : block.union(statement)
    }
}

/// Formulas the solution relies on, typeset, each under its name.
struct FormulaList: View {
    let formulas: [ProblemSolution.Formula]
    /// The column it sits in: each typeset formula shrinks to it instead of running past the edge.
    var width: CGFloat? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Formulas")
                .stageFont(size: 13, weight: .semibold)
                .foregroundStyle(Color.accentColor)
            ForEach(Array(formulas.enumerated()), id: \.offset) { _, formula in
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: formula.name)
                        .stageFont(size: 13)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    if let width, !LatexText.isProse(formula.latex) {
                        FittedBox(maxWidth: width, maxHeight: .infinity) {
                            MathView(latex: formula.latex, fontSize: 18)
                        }
                    } else {
                        MathView(latex: formula.latex, fontSize: 18)
                    }
                }
            }
        }
        .frame(maxWidth: width, alignment: .leading)
        .foregroundStyle(.white)
    }
}

/// What the wide solution's right column holds, top to bottom: the formulas
/// first, beside the answer, then the figure or table, the graph and the drawing.
enum SideColumnItem: Hashable {
    case formulas, figure, graph, illustration
    /// The figure and the graph in one box of a fixed size, one at a time.
    case figureBox

    static func order(formulas: Bool, figure: Bool, graph: Bool, illustration: Bool, boxed: Bool = false) -> [SideColumnItem] {
        let box = boxed && (figure || graph)
        let items: [(shown: Bool, item: SideColumnItem)] = [
            (formulas, .formulas), (box, .figureBox), (figure && !box, .figure), (graph && !box, .graph),
            (illustration, .illustration),
        ]
        return items.filter { $0.shown }.map { $0.item }
    }
}

/// The figure box's height: fixed for the window, whatever the steps or the column,
/// and never more than about 40% of the overlay, so the box always fits on screen.
enum FigureBoxSize {
    static let overlayShare: CGFloat = 0.42
    static let workShare: CGFloat = 0.55
    static let minimum: CGFloat = 200
    /// Above the 3D view, inside the box: the figure's title.
    static let titleRoom: CGFloat = 32

    static func height(overlayHeight: CGFloat, workHeight: CGFloat) -> CGFloat {
        max(minimum, min(overlayHeight * overlayShare, workHeight * workShare))
    }
}

/// The question's drawing, or what is happening with it.
struct IllustrationPanel: View {
    let session: QuestionSession

    @State private var onScreen = false

    var body: some View {
        switch session.illustrationState {
        case .ready:
            if let illustration = session.illustration {
                IllustrationView(scene: illustration, revealed: session.sawSolution, playsWhenVisible: onScreen)
                    .transition(.opacity)
                    .onAppear { onScreen = true }
                    .onDisappear { onScreen = false }
            }
        case .empty:
            Text("Nothing worth drawing for this one.").foregroundStyle(.white.opacity(0.6))
        case .failed:
            HStack(spacing: 10) {
                Text("Couldn’t draw this one.").foregroundStyle(.white.opacity(0.6))
                Button("Try Again") { session.retryIllustration() }.controlSize(.small)
            }
        case .loading, nil:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Drawing…").foregroundStyle(.white.opacity(0.6))
            }
        }
    }
}


/// A soft breathing of the placeholder while the question is read; still with Reduce Motion.
private struct ReadingPulse: ViewModifier {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    func body(content: Content) -> some View {
        // Scoped to the opacity: on the whole view, the animation also carried the question's slide to the
        // stage made in the same update, so it was left drawn where it lay on the page while its marks and
        // the work under it stood in their places.
        content
            .animation(isActive && !reduceMotion ? .easeInOut(duration: 1.1).repeatForever(autoreverses: true) : .default) {
                $0.opacity(isActive && dim && !reduceMotion ? 0.55 : 1)
            }
            .onAppear { dim = true }
    }
}
