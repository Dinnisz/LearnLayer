//
//  QuestionOverlay.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// A clicked exam question or selected passage: the page dims around it while
/// the text stays in place in white, and plain text beneath offers the
/// choices (a hint, an attempt, the solution; or an explanation).
struct QuestionOverlay: View {
    let active: ActiveQuestion
    let isClosing: Bool
    let onRequestClose: () -> Void
    let onClosed: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isShown = false

    private var session: any SpotlightSession { active.session }

    var body: some View {
        GeometryReader { geometry in
            let block = active.sourceFrame
            // Under the question when there is room, otherwise above it.
            let panelHeight: CGFloat = 220
            let fitsBelow = block.maxY + 26 + panelHeight <= geometry.size.height
            let panelOrigin = CGPoint(
                x: max(24, block.minX),
                y: fitsBelow ? block.maxY + 26 : max(16, block.minY - 26 - panelHeight)
            )
            ZStack(alignment: .topLeading) {
                backdrop
                    .opacity(isShown ? 1 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onRequestClose)

                Image(nsImage: active.ink)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: block.width, height: block.height)
                    .position(x: block.midX, y: block.midY)
                    .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
                    .opacity(isShown ? 1 : 0)

                panel
                    .frame(width: min(440, geometry.size.width - panelOrigin.x - 24), alignment: .leading)
                    .frame(height: fitsBelow ? nil : panelHeight, alignment: .bottomLeading)
                    .offset(x: panelOrigin.x, y: panelOrigin.y)
                    .opacity(isShown ? 1 : 0)

                if session.showsGraph, let graph = session.graph {
                    let width = max(260, geometry.size.width - panelOrigin.x - 480)
                    CurveGraphView(graph: graph, session: session)
                        .frame(width: width, height: min(300, width * 0.75))
                        .offset(x: geometry.size.width - width - 24, y: panelOrigin.y)
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: session.showsGraph)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.3)) { isShown = true }
        }
        .onChange(of: isClosing) {
            guard isClosing else { return }
            session.cancel()
            withAnimation(.easeIn(duration: 0.2)) { isShown = false } completion: { onClosed() }
        }
    }

    @ViewBuilder
    private var panel: some View {
        if let question = active.session as? QuestionSession {
            QuestionPanel(session: question)
        } else if let selection = active.session as? SelectionSession {
            SelectionPanel(session: selection)
        }
    }

    @ViewBuilder
    private var backdrop: some View {
        if reduceTransparency {
            Color.black
        } else {
            Image(nsImage: active.backdrop)
                .resizable()
                .blur(radius: 3, opaque: true)
                .overlay(Color.black.opacity(0.62))
        }
    }
}

/// Plain white text under the question: the choices, then whatever was chosen.
struct QuestionPanel: View {
    let session: QuestionSession

    @State private var attempt = ""
    @State private var figureNote = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch session.state {
            case .loading where session.mode != nil:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Thinking…").foregroundStyle(.white.opacity(0.6))
                }
            case .needsKey:
                Text("Add your OpenRouter API key in Settings to get explanations.")
                SettingsLink { Text("Open Settings…") }.controlSize(.small)
            case .failed(let message):
                Text("Couldn’t get an explanation.")
                Text(verbatim: message).font(.callout).foregroundStyle(.white.opacity(0.6))
                Button("Try Again") { session.load() }.controlSize(.small)
            default:
                content
            }
        }
        .font(.system(size: 17))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var content: some View {
        if session.mode == nil {
            ChoiceList(choices: [
                .init(title: "Give me a hint") { session.choose(.hint) },
                .init(title: "Let me try") { session.choose(.tryIt) },
                .init(title: "Show the solution") { session.choose(.solution) },
            ])
        } else if let part = session.part {
            dependencies(of: part)
            switch session.mode {
            case .hint: hint(part)
            case .tryIt: tryIt(part)
            case .solution: solution(part)
            case nil: EmptyView()
            }
            figure
            footer
        }
    }

    /// "Uses your result from I.1", with that result one click away.
    @ViewBuilder
    private func dependencies(of part: ProblemSolution.Part) -> some View {
        ForEach(part.uses, id: \.self) { label in
            if let earlier = session.solution?.part(label) {
                DisclosureGroup {
                    Text(verbatim: earlier.answer.text).font(.callout)
                } label: {
                    Text("Uses your result from \(label)").font(.callout).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }

    private func hint(_ part: ProblemSolution.Part) -> some View {
        Text(verbatim: part.hint).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func tryIt(_ part: ProblemSolution.Part) -> some View {
        if session.canTry {
            Text(verbatim: part.asks).foregroundStyle(.white.opacity(0.75))
            TextField("Your answer", text: $attempt)
                .textFieldStyle(.plain)
                .font(.system(.body, design: .monospaced))
                .focused($isTyping)
                .onSubmit { session.check(attempt: attempt) }
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.4)).frame(height: 1) }
                .onAppear { isTyping = true }
            Text("Use \(session.answerNames.joined(separator: ", ")); * for ×, ^ for powers, sqrt(), abs().")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
            switch session.attemptResult {
            case .matches:
                Label("That matches.", systemImage: "checkmark").foregroundStyle(.tint)
            case .differs:
                Text("Not yet: it differs from the expected result.").foregroundStyle(.white.opacity(0.75))
            case .unreadable:
                Text("I couldn’t read that expression.").foregroundStyle(.white.opacity(0.75))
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

    @ViewBuilder
    private func solution(_ part: ProblemSolution.Part) -> some View {
        ForEach(Array(session.visibleSteps.enumerated()), id: \.offset) { _, step in
            Text(verbatim: step).fixedSize(horizontal: false, vertical: true).transition(.opacity)
        }
        if session.showsAnswer {
            Text(verbatim: part.answer.text)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            if !session.isConfirmed {
                Label(
                    session.isConfirming ? "Double-checking this answer…" : "I couldn’t check every step of this. Double-check it.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
            }
        }
        if session.hasMoreSolution {
            Button("Next Step") { withAnimation(.easeOut(duration: 0.2)) { session.nextStep() } }
                .keyboardShortcut(.rightArrow, modifiers: [])
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
    }

    /// A figure the model can't read: the student describes it once.
    @ViewBuilder
    private var figure: some View {
        if session.needsFigure {
            Text("This question uses a figure I can’t read yet. Describe it once (charges and positions):")
                .font(.callout)
                .foregroundStyle(.white.opacity(0.75))
            TextField("e.g. q1 = +2 µC at (0, 1) m …", text: $figureNote)
                .textFieldStyle(.plain)
                .onSubmit { session.describeFigure(figureNote) }
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.4)).frame(height: 1) }
        }
    }

    /// The other options, small, so the student can switch.
    private var footer: some View {
        HStack(spacing: 14) {
            if session.mode != .hint { Button("Hint") { session.choose(.hint) } }
            if session.mode != .tryIt { Button("Let me try") { session.choose(.tryIt) } }
            if session.mode != .solution { Button("Solution") { session.choose(.solution) } }
            if session.hasGraph { Button(session.showsGraph ? "Hide Graph" : "Graph") { session.toggleGraph() } }
        }
        .buttonStyle(.plain)
        .font(.caption)
        .foregroundStyle(.white.opacity(0.55))
        .padding(.top, 4)
    }
}

/// What a spotlight shows: an exam question or a selected passage.
protocol SpotlightSession: GraphControlling {
    var showsGraph: Bool { get }
    var graph: ExplanationScript.Graph? { get }
    func cancel()
}

/// The question or passage on screen, where it sits in the reader, and the dimmed page behind it.
struct ActiveQuestion: Identifiable {
    let id = UUID()
    let session: any SpotlightSession
    /// Frame in the reader's coordinates (origin top-left).
    var sourceFrame: CGRect
    /// The question's ink in white.
    /// The question or passage on its page (its ink in white is `block.image`).
    let block: Equation
    var ink: NSImage { block.image }
    var backdrop: NSImage
}
