//
//  QuestionSession.swift
//  LearnLayer
//

import Foundation
import Observation
import SwiftUI

/// One exam question being worked on: a hint, the student's own attempt
/// checked numerically, or the solution one step at a time.
@Observable
final class QuestionSession: SpotlightSession {
    enum State {
        case loading
        case needsKey
        case failed(String)
        case ready
    }

    enum Mode {
        case hint, tryIt, solution
        /// The student's own question about the exercise.
        case followUp
        /// The same question with new numbers.
        case variant
    }

    enum AttemptResult: Equatable {
        case matches, differs, unreadable, checking
        /// Every value given solves it, but some solutions are missing.
        case missingSolution
        /// This value (as written, with its name: "x = 4") is not a solution.
        case notASolution(String)
    }

    let question: ExamQuestion
    /// Pictures of the question's page (and the page before, when its
    /// statement starts there), so the model sees the figures.
    let images: [Data]
    /// A printed timing diagram this question asks to fill in, if any.
    let timing: TimingDiagram?
    private(set) var state = State.loading
    private(set) var solution: ProblemSolution?
    /// The answers passed the physics checks (or were re-solved by the stronger model).
    private(set) var isConfirmed = false
    private(set) var isConfirming = false
    /// Nil until the student picks an option.
    private(set) var mode: Mode?
    #if DEBUG
    /// The offscreen snapshots open the solution stage without asking the model for one.
    func debugSetMode(_ mode: Mode) { self.mode = mode }
    #endif
    private(set) var revealedSteps = 0
    private(set) var attemptResult: AttemptResult?
    private(set) var showsGraph = false
    /// What the student typed about a figure the model can't read.
    private(set) var figureNote: String?
    /// The spoken text of a listening item, pasted by the student. Until it
    /// arrives the question is not sent to a model.
    private(set) var transcript: String?
    private(set) var parameterValue = 0.0
    private(set) var areaEnd: Double?
    private(set) var runID = 0
    /// What the student did, for their review cards.
    private(set) var usedHint = false
    private(set) var sawSolution = false
    private(set) var solvedAlone = false

    private var task: Task<Void, Never>?

    /// A captured area of the screen: always read from its picture.
    private let isPicture: Bool

    /// Pages beyond the question's own were sent: a figure or document it names.
    private let sendsMaterial: Bool

    /// The source text's lines (the pages sent, or what was read on screen),
    /// where a text answer's quotes are looked for.
    let passageLines: [PassageLine]

    /// The paper's subject, captured when the session is made so a batch of
    /// papers does not share one global name. Empty when this paper has none.
    private let subjectHint: String?

    /// The text printed before the question on its page (and the page before): the poem or excerpt a
    /// question about "o texto" or "o sujeito poético" reads. Sent only to a question that refers to a text.
    let supportText: String?

    /// Given data printed elsewhere on the captured page ("Considere g = 10 m s⁻²"), not in the capture.
    let pageGivens: [String]

    init(
        question: ExamQuestion, images: [Data] = [], timing: TimingDiagram? = nil, isPicture: Bool = false,
        sendsMaterial: Bool = false, passageLines: [PassageLine] = [], subject: String? = nil, supportText: String? = nil,
        pageGivens: [String] = []
    ) {
        self.question = question
        self.images = images
        self.timing = timing
        self.isPicture = isPicture
        self.sendsMaterial = sendsMaterial
        self.supportText = supportText
        self.pageGivens = pageGivens
        // A reading question's quotes are looked for in the poem or excerpt it is sent with, then in its own words.
        let support = Self.supportPassage(supportText, for: question.groupText).map(Self.passageLines(ofSupport:)) ?? []
        self.passageLines = passageLines.isEmpty
            ? support + question.groupText.components(separatedBy: "\n").map { PassageLine(number: nil, text: $0) }
            : passageLines
        self.subjectHint = subject ?? StudyStore.shared.currentSubject
    }

    /// A text answer with its quotes found in the source; nil when the part
    /// has no evidence or none of its quotes is found (the plain answer then).
    var evidenceAnswer: EvidenceAnswer? {
        guard let part else { return nil }
        if let cached = evidenceCache, cached.label == part.label, cached.answerText == part.answer.text { return cached.answer }
        let answer = Passage.answer(for: part, in: passageLines)
        evidenceCache = (part.label, part.answer.text, answer)
        return answer
    }

    /// The stage check holds a text answer's sequence at one moment.
    var frozenMoment: EvidenceAnswerView.Moment?

    @ObservationIgnored private var evidenceCache: (label: String, answerText: String, answer: EvidenceAnswer?)?

    /// The model that solves it first. Strong until the classifier has answered.
    private(set) var route: SolverRoute = .strong
    /// reading, calculation, figure_data, mixed, or unclassified.
    private(set) var routeKind = "unclassified"
    /// Why `route` was chosen, for the evaluation log.
    private(set) var routeReason = "unclassified"
    /// The classifier's JSON, when that call ran.
    private(set) var classifierJSON = ""

    /// The subject name that was used to choose the route.
    var routeSubject: String? {
        let trimmed = subjectHint?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    /// The question relies on a figure: a printed timing diagram, or a
    /// circuit, diagram, graph or map named in its text. A rhetorical figure
    /// ("figure de style") is not one.
    var dependsOnFigure: Bool {
        if timing != nil || isPicture { return true }
        return Self.mentionsPrintedFigure(question.groupText)
    }

    /// A diagram, circuit or graph the question names, after rhetorical
    /// figures ("figura de estilo", "figure of speech") are set aside.
    static func mentionsPrintedFigure(_ text: String) -> Bool {
        let folded = withoutRhetoricalFigures(text)
        let words = ["figura", "figure", "fig.", "circuito", "circuit", "diagrama", "diagram", "esquema", "karnaugh", "grafico", "graph"]
        return words.contains { folded.contains($0) }
    }

    /// "Figura 1", not "figure de style".
    static func mentionsFigureWord(_ text: String) -> Bool {
        withoutRhetoricalFigures(text).range(of: #"\b(figura|figure)\b|\bfig\."#, options: .regularExpression) != nil
    }

    private static func withoutRhetoricalFigures(_ text: String) -> String {
        var folded = text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        for phrase in ["figura de estilo", "figura de retorica", "figure de style", "figure of speech", "rhetorical figure"] {
            folded = folded.replacingOccurrences(of: phrase, with: " ")
        }
        return folded
    }

    /// The group's text, plus the measured timing diagram when there is one,
    /// and a listening transcript once the student has pasted it. A comparison
    /// of two texts also gets the printed lines from the pages that were sent,
    /// so both excerpts are in the transcription and not only in a picture. A question that reads a text
    /// printed above it gets that text as its "Texto de apoio".
    var requestText: String {
        var text = question.groupText
        // A comparison already gets every printed line below.
        let printsSource = RouteDecision.comparesTwoTexts(question.groupText) && passageLines.contains { $0.number != nil }
        if !printsSource, let support = supportSection { text += support }
        if let givens = PageGivens.note(pageGivens) { text += givens }
        if let timing { text += "\n\nFor \(question.label): " + timing.description }
        if let transcript, !transcript.isEmpty {
            text += "\n\nTranscript of the recording, as given by the student:\n" + transcript
        }
        if RouteDecision.comparesTwoTexts(question.groupText), !passageLines.isEmpty {
            let passage = passageLines.map { line in
                guard let number = line.number else { return line.text }
                return "\(number)\t\(line.text)"
            }.joined(separator: "\n")
            if !passage.isEmpty {
                text += "\n\nPrinted source, with the exam's line numbers:\n" + String(passage.prefix(12_000))
            }
        }
        // Its own key in the saved answers, apart from the group's combined one.
        if solvesClickedPartOnly || solveLabels != partLabels { text += Self.onlyPartNote(question.label) }
        return text
    }

    /// The source text a reading question is about, as it is sent: nil when the question needs none.
    var supportSection: String? {
        Self.supportPassage(supportText, for: question.groupText).map { passage in
            Self.supportHeading(verse: Self.isVerse(passage, question: question.groupText), english: TutorLanguage.current != .pt) + passage
        }
    }

    /// A poem's numbers are verses («v. 14»), prose's lines («l. 12»): the answer cites them as the exam does.
    /// Named in the tutor's language: the model copies the name into its sources («Texto de apoio, l. 2» in English).
    static func supportHeading(verse: Bool, english: Bool = false) -> String {
        "\n\n" + (english ? "Source text" : "Texto de apoio") + " (the source text printed before the question, with the exam's "
            + (verse ? "verse numbers: it is a poem, so cite verses as \"v. 14\" or \"vv. 11-12\", never \"linha\"; "
                     : "line numbers: cite lines as \"l. 12\" or \"ll. 3-5\"; ")
            + "the question is about it, so answer from it and quote it):\n"
    }

    /// Whether a support text is a poem: named so («poema», «estrofes», «versos»), or its numbered lines are short
    /// verses (a prose excerpt's run the width of the page, ~80 characters and more).
    static func isVerse(_ support: String, question: String) -> Bool {
        let folded = (question + "\n" + support.prefix(400))
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "pt")).lowercased()
        if folded.range(of: #"\b(poema|poemas|estrofes?|versos?|soneto|quadra|poem|stanzas?|verses?|sonnet)\b"#,
                        options: .regularExpression) != nil { return true }
        let numbered = passageLines(ofSupport: support).filter { $0.number != nil }.map { $0.text.count }.sorted()
        guard numbered.count >= 4 else { return false }
        return numbered[numbered.count / 2] <= 55
    }

    /// The exercise as a follow-up question gets it: with the poem or excerpt it reads.
    var exerciseWithSource: String { question.groupText + (supportSection ?? "") }

    /// «5\tNum trem de praça…» back to a numbered line.
    static func passageLines(ofSupport support: String) -> [PassageLine] {
        // The book and author under the passage end it: they and what follows (the first questions) are not lines of it.
        var rows = support.components(separatedBy: "\n")
        if let end = rows.firstIndex(where: PDFQuestionRead.isCitation) { rows = Array(rows[..<end]) }
        return rows.map { line in
            let parts = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2, let number = Int(parts[0]) { return PassageLine(number: number, text: String(parts[1])) }
            return PassageLine(number: nil, text: line)
        }
    }

    /// The shared statement and the other parts go with a clicked part, to be read, not solved.
    static func onlyPartNote(_ label: String) -> String {
        "\n\nOnly part \(label) is asked. The statement and the other parts are context: do not solve, check or discuss them."
    }

    /// The passage to send with `question`: nil when the question doesn't refer to a text, or the
    /// passage is empty or already in the question's group. At most `PDFQuestionRead.supportLimit` characters, the nearest.
    static func supportPassage(_ support: String?, for question: String) -> String? {
        let passage = (support ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !passage.isEmpty, refersToText(question) else { return nil }
        let tail = String(passage.suffix(PDFQuestionRead.supportLimit))
        if question.contains(String(tail.prefix(200))) { return nil }
        return tail
    }

    /// "o sujeito poético", "o texto", "o excerto", "os versos", "linhas 3 a 5": the question reads a
    /// printed text it doesn't itself contain.
    static func refersToText(_ text: String) -> Bool {
        let folded = text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "pt")).lowercased()
        let pattern = #"\b(sujeito poetico|eu (poetico|lirico)|poema|poesia|estrofes?|estancias?|versos?|excertos?|fragmentos?|passagem|"#
            + #"(texto|estancias?|versos?|excertos?|passagem|fragmentos?) (transcrit|apresentad|acima)[oa]s?|cantigas?|sonetos?|narrador|cronista|autora?|"#
            + #"(d?o|no|deste|neste|desse|nesse) texto|textos? [ab12]\b|(linhas?|ll?\.|vv?\.) ?\d|"#
            + #"(the|this|these|that|those) (texts?|passages?|poems?|extracts?|excerpts?|speaker|narrator)|stanzas?|lines? \d)"#
        return folded.range(of: pattern, options: .regularExpression) != nil
    }

    /// What the panel and the paper evaluation say when the recording is missing.
    static let audioNeededTitle = "Audio needed"
    static let audioNeededDetail = "This question comes from a recording I can’t hear. Paste the transcript and I’ll answer from it."

    /// A listening item whose recording and transcript are not in the question.
    /// Answered only after the student pastes the transcript. The questions
    /// often start at "1.", so the page heading and the paper's subject count too.
    var needsTranscript: Bool {
        guard transcript == nil else { return false }
        let page = passageLines.map(\.text).joined(separator: "\n")
        let text = page.isEmpty ? question.groupText : question.groupText + "\n" + page
        return Self.isListeningWithoutSource(text, subject: StudyStore.shared.currentSubject)
    }

    /// True when the question is a listening item and the spoken text is not printed.
    static func isListeningWithoutSource(_ text: String, subject: String? = nil) -> Bool {
        ListeningDetection.isWithoutSource(text, subject: subject)
    }

    /// The student pasted the recording's words. The question is solved from those, not guessed.
    func provideTranscript(_ note: String) {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        transcript = trimmed
        solution = nil
        load()
    }

    /// This question's part; a group answered as one part still shows that part.
    /// A clicked stem ("4.") shows its first part (4.1).
    var part: ProblemSolution.Part? {
        guard let solution else { return nil }
        return Self.part(question.label, in: solution, groupLabels: question.groupLabels, allowsCombined: true)
    }

    /// The part answering `label`: "3(iii)" also matches a part the model called "(iii)" or "iii".
    /// A single part named otherwise is taken only when `allowsCombined` (a group answered as one).
    static func part(
        _ label: String, in solution: ProblemSolution, groupLabels: [String], allowsCombined: Bool
    ) -> ProblemSolution.Part? {
        if let stem = Self.stem(label, in: groupLabels),
           let first = solution.parts.first(where: { Self.stem(stem, in: [$0.label]) != nil }) {
            return first
        }
        if let found = solution.part(label) { return found }
        if let open = label.lastIndex(of: "("), label.last == ")", open != label.startIndex {
            let sub = plainLabel(String(label[open...]))
            if let found = solution.parts.first(where: { plainLabel($0.label) == sub }) { return found }
        }
        return allowsCombined && solution.parts.count == 1 ? solution.parts.first : nil
    }

    private static func plainLabel(_ text: String) -> String {
        text.lowercased().filter { !"()[]. ".contains($0) }
    }

    /// Set when the group's saved answer has no part of its own for the clicked one
    /// (one combined part for (i)–(iv)): only the clicked part is asked and saved.
    @ObservationIgnored private(set) var solvesClickedPartOnly = false

    /// A part clicked in a group whose saved answer can't show it alone is solved on its own.
    private func solveClickedPartAloneIfCombined() {
        guard !solvesClickedPartOnly, partLabels.count > 1, partLabels.contains(question.label),
              let route = SolutionProvider.savedRoute(groupText: requestText, figureNote: figureNote, images: images),
              let saved = SolutionProvider.cached(groupText: requestText, figureNote: figureNote, images: images, route: route)
        else { return }
        if !Self.showsAlone(question.label, in: saved, groupLabels: question.groupLabels) {
            solvesClickedPartOnly = true
            solution = nil
        }
    }

    /// Whether a group's answer has a part of its own for `label`.
    static func showsAlone(_ label: String, in solution: ProblemSolution, groupLabels: [String]) -> Bool {
        part(label, in: solution, groupLabels: groupLabels, allowsCombined: false) != nil
    }

    /// The labels the model answers. A stem ("4") whose parts (4.1, 4.2) are in
    /// the group is only their shared statement, not a part to solve.
    var partLabels: [String] {
        if solvesClickedPartOnly { return [question.label] }
        var labels = question.groupLabels.filter { Self.stem($0, in: question.groupLabels) == nil }
        // A part whose label was glued to the next glyph ("2.3.@") can be missing
        // from the detected list while its line is still in the group text.
        for label in QuestionText.decimalPartLabels(in: question.groupText) where !labels.contains(label) {
            if Self.stem(label, in: labels + [label]) == nil { labels.append(label) }
        }
        let clicked = question.label
        if !clicked.isEmpty, !labels.contains(clicked), Self.stem(clicked, in: labels + [clicked]) == nil {
            labels.append(clicked)
        }
        return labels
    }

    /// The labels the solve asks for: the clicked part alone when it is one of the group's
    /// parts (a call that solved (i)–(iv) for a click on (iii) cost four times as much).
    /// A clicked statement ("3" over "3(i)"…, "4" over "4.1"…) still asks for its parts.
    var solveLabels: [String] {
        Self.solveLabels(clicked: question.label, partLabels: partLabels)
    }

    static func solveLabels(clicked: String, partLabels: [String]) -> [String] {
        guard partLabels.count > 1, partLabels.contains(clicked) else { return partLabels }
        let introducesOthers = partLabels.contains { other in
            other != clicked && other.hasPrefix(clicked) && other.dropFirst(clicked.count).first?.isNumber == false
        }
        return introducesOthers ? partLabels : [clicked]
    }

    /// "4" when `label` ("4" or "4.") numbers a group that has parts "4.1", "4.2"… in `labels`;
    /// "1.2" likewise for "1.2.1", "1.2.2": an item with items of its own is their statement.
    private static func stem(_ label: String, in labels: [String]) -> String? {
        let stem = label.hasSuffix(".") ? String(label.dropLast()) : label
        guard stem.first?.isNumber == true, stem.allSatisfy({ $0.isNumber || $0 == "." }) else { return nil }
        let hasParts = labels.contains { other in
            other.hasPrefix(stem + ".") && other.dropFirst(stem.count + 1).first?.isNumber == true
        }
        return hasParts ? stem : nil
    }

    // MARK: Loading

    /// The solve has been asked for (by `load()`): a second choice finds it on its way or done.
    @ObservationIgnored private(set) var hasStartedSolve = false
    /// Set when the panel opens without a call: the stronger model's check waits for an answer to be wanted.
    @ObservationIgnored private var defersConfirmation = false
    /// The shown answer mixes languages (`SolutionLanguageCheck`).
    @ObservationIgnored private var languageMismatch = false

    /// Opens the panel with no paid call. A saved answer is read from disk (free); anything else
    /// waits for the student's first choice, and only the question's own display may be fetched.
    func openQuietly() {
        defersConfirmation = true
        guard !hasStartedSolve else { return }
        if SolutionProvider.savedRoute(groupText: requestText, figureNote: figureNote, images: images) != nil {
            load()
        } else {
            startFastTranscription()
        }
    }

    /// The student chose something that needs the solution: starts it once, never again.
    private func solveOnFirstChoice() {
        guard !hasStartedSolve, solution == nil else { return }
        load()
    }

    /// A hint needs no verified answer; every other choice does.
    private func confirmIfAnswerWanted() {
        // An answer in two languages is on screen from the start (even a hint shows it): replaced at once.
        guard !isConfirmed, languageMismatch || !defersConfirmation || (mode != nil && mode != .hint) else { return }
        confirm()
    }

    #if DEBUG
    private static let solutionFixture: ProblemSolution? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-solutionFixture"), index + 1 < arguments.count,
              let data = FileManager.default.contents(atPath: arguments[index + 1]) else { return nil }
        return try? JSONDecoder().decode(ProblemSolution.self, from: data)
    }()
    #endif

    func load() {
        hasStartedSolve = true
        task?.cancel()
        // No audio and no transcript: don't guess six answers. Ask for the words.
        if needsTranscript {
            state = .ready
            return
        }
        #if DEBUG
        // `-solutionFixture <solution.json>`: show this recorded solution, no session, no call.
        if let fixture = Self.solutionFixture {
            show(fixture)
            return
        }
        #endif
        solveClickedPartAloneIfCombined()
        state = .loading
        streamed = nil
        beginSolveProgress()
        isSlowToStart = false
        slowStartTask?.cancel()
        slowStartTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.slowStartDelay))
            guard let self, !Task.isCancelled, case .loading = self.state, !self.hasStartedStreaming else { return }
            self.isSlowToStart = true
        }
        hasStartedStreaming = false
        startFastTranscription()
        task = Task { [weak self, figureNote, images, requestText, solveLabels] in
            guard let self else { return }
            let outcome: RouteDecision.Outcome
            do {
                if let saved = SolutionProvider.savedRoute(groupText: requestText, figureNote: figureNote, images: images) {
                    // Opened before: the saved answer says which route it was made on, so no classifier call.
                    outcome = RouteDecision.Outcome(needsStrongModel: saved == .strong, reason: "saved answer", kind: "saved")
                } else {
                    outcome = try await SolutionProvider.classifiedRoute(
                        groupText: requestText, images: images, subject: self.subjectHint
                    )
                }
            } catch {
                guard !Task.isCancelled else { return }
                if OpenRouterClient.isBlocked(error) || OpenRouterClient.isSignedOut(error) {
                    self.state = OpenRouterClient.isSignedOut(error) ? .needsKey : .failed(error.localizedDescription)
                    return
                }
                outcome = RouteDecision.Outcome(needsStrongModel: true, reason: "classifier failed", kind: "unclassified")
            }
            guard !Task.isCancelled else { return }
            self.markSolveCall()
            let route: SolverRoute = outcome.needsStrongModel ? .strong : .fast
            self.route = route
            self.routeKind = outcome.kind
            self.routeReason = outcome.reason
            self.classifierJSON = outcome.classifierJSON
            if let saved = SolutionProvider.cached(groupText: requestText, figureNote: figureNote, images: images, route: route) {
                self.show(saved)
                let escalated = SolutionProvider.wasEscalated(groupText: requestText, figureNote: figureNote, images: images, route: route)
                if self.firstModelIsStrong || escalated { self.markSolvedByStrongerModel() } else { self.confirmIfAnswerWanted() }
                return
            }
            #if DEBUG
            if SolutionProvider.stageReusesSavedAnswer {
                self.state = .failed("No saved answer for -stage.")
                return
            }
            #endif
            do {
                let solution = try await SolutionProvider.solution(
                    groupText: requestText, labels: solveLabels, figureNote: figureNote, images: images, route: route,
                    subject: self.subjectHint, onPartial: { [weak self] content in self?.received(content) }
                )
                guard !Task.isCancelled else { return }
                self.show(solution)
                // The stronger model's answer isn't sent to itself again.
                if self.firstModelIsStrong { self.markSolvedByStrongerModel() } else if !self.isConfirmed { self.confirmIfAnswerWanted() } else { self.publishToSharedCache() }
            } catch ExplanationProvider.Failure.missingKey {
                self.state = .needsKey
            } catch let error where OpenRouterClient.isSignedOut(error) {
                self.state = .needsKey
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                if OpenRouterClient.isBlocked(error) {
                    // Not a wrong answer, and not a reason to call the stronger model.
                    self.state = .failed(error.localizedDescription)
                    return
                }
                if OpenRouterClient.isTransient(error) {
                    // An outage is not a wrong answer. `-solve` retries this same request;
                    // don't spend the stronger model on a connection that failed.
                    #if DEBUG
                    self.state = .failed(OpenRouterClient.networkFailurePrefix + error.localizedDescription)
                    #else
                    self.state = .failed(error.localizedDescription)
                    #endif
                    return
                }
                // The fast model's reply was unusable (cut off, malformed):
                // the stronger model solves it instead.
                self.markSolveChecking()
                guard let confirmed = try? await SolutionProvider.confirmedSolution(
                    groupText: requestText, labels: solveLabels, figureNote: figureNote, images: images, route: route,
                    after: self.firstModelName
                ) else {
                    if !Task.isCancelled { self.state = .failed(error.localizedDescription) }
                    return
                }
                guard !Task.isCancelled else { return }
                self.show(confirmed)
                self.isConfirmed = true
                self.solvedByStrongerModel = true
            }
        }
    }

    // MARK: While it streams

    /// What has arrived of this part, while the solution streams in.
    private(set) var streamed: StreamedPart?
    @ObservationIgnored private var lastParse = Date.distantPast

    /// True when no text has arrived after `slowStartDelay`: a thinking
    /// model is still working, and the panel says "Thinking…".
    private(set) var isSlowToStart = false
    @ObservationIgnored private var hasStartedStreaming = false
    @ObservationIgnored private var slowStartTask: Task<Void, Never>?
    static let slowStartDelay: TimeInterval = 4

    /// Whether the model that writes the first answer is the stronger one,
    /// so it isn't asked again to confirm itself.
    /// The model that wrote (or writes) the first answer.
    var firstModel: String { firstModelName }

    /// Only Sonnet counts. A figure model set to something else (Gemini, say) is a
    /// cheaper first answer that still gets checked: calling it strong skipped the
    /// check on MatA635 item 8 and kept a wrong answer.
    private var firstModelIsStrong: Bool {
        firstModelName == AISettings.strongModel
    }

    /// The model that wrote the first answer, so a second pass never asks the same one.
    private var firstModelName: String {
        SolutionProvider.firstChoice(route: route, images: images, subject: subjectHint).model
    }

    /// Called once with the question as the model read it from the picture (nil when it
    /// did not): from the stream as soon as that field is complete, else from the solution.
    @ObservationIgnored var onTranscription: ((QuestionTranscription?) -> Void)? {
        didSet { if let pending = pendingTranscription, onTranscription != nil { settleTranscription(pending) } }
    }
    /// What the fast reading must pass to be shown at once (the app sets the check against the
    /// Mac's own numbers); one that fails is asked for once more, then waits for the solve's transcription instead.
    var acceptsFastTranscription: (QuestionTranscription) -> Bool {
        get { { [rejectsFastTranscription] in rejectsFastTranscription($0) == nil } }
        set { rejectsFastTranscription = { newValue($0) ? nil : "the app's check" } }
    }
    /// The same check, saying which test a reading fails (for the log); nil when it passes.
    @ObservationIgnored var rejectsFastTranscription: (QuestionTranscription) -> String? = { $0.isUsable ? nil : "isUsable" }
    /// A reading the check sets aside only for a slip, not for wrong maths (`PDFQuestionRead.toleratedRejection`):
    /// shown when no reading passes, rather than the crop. Says the slip; nil: not tolerated (the default).
    @ObservationIgnored var toleratesFastTranscription: (QuestionTranscription) -> String? = { _ in nil }
    /// The part clicked ("ii"), when the picture is of one: a fast reading of another part is set aside and the
    /// fast model asked once more. Nil: any part.
    @ObservationIgnored var fastTranscriptionPart: String?
    /// The transcription's text, once the app shows the question typeset from it.
    var shownStatement: String?
    @ObservationIgnored private var transcriptionSettled = false
    /// A transcription that came before anyone was listening, handed over when someone is.
    @ObservationIgnored private var pendingTranscription: QuestionTranscription??
    @ObservationIgnored private var fastTask: Task<Void, Never>?

    private func settleTranscription(_ found: QuestionTranscription?) {
        guard !transcriptionSettled else { return }
        // The page's own spelling: a reading that writes «polinômio» for the printed «polinómio» is put right.
        // A solve's own transcription (or one streamed) is not read by `readPicture`: its lookalike label («1)» for
        // part l) is put right here too.
        let part = fastTranscriptionPart
        let transcription = found.map { $0.keepingSpelling(of: question.groupText).withLookalikeLabel(part: part) }
        guard let onTranscription else {
            if pendingTranscription == nil { pendingTranscription = .some(transcription) }
            return
        }
        transcriptionSettled = true
        pendingTranscription = nil
        onTranscription(transcription)
    }

    /// The question read by the fast model, in parallel with the solve: shown as soon as it
    /// arrives, unless the solve's own transcription already was, or it fails the check.
    private func startFastTranscription() {
        fastTask?.cancel()
        fastTask = nil
        LocalQuestionReader.warmUp()
        let local = LocalQuestionReader.isEnabled && FormulaReader.isAvailable
        guard !transcriptionSettled, QuestionTranscription.isRequested(for: images), local || FastTranscription.isAvailable else { return }
        // A saved solve already has the question in it: nothing to race.
        if let saved = SolutionProvider.savedRoute(groupText: requestText, figureNote: figureNote, images: images),
           SolutionProvider.cached(groupText: requestText, figureNote: figureNote, images: images, route: saved)?.question?.isUsable == true {
            return
        }
        fastTask = Task { [weak self] in
            guard let found = await self?.readPicture() else {
                guard !Task.isCancelled else { return }
                self?.onFastTranscriptionMissed?()
                return
            }
            guard !Task.isCancelled, let self else { return }
            if self.offerFastTranscription(found.transcription) { return }
            self.onFastTranscriptionMissed?()
        }
    }

    /// What the Mac reads of the question before the cloud does (`PDFQuestionRead.localPieces`); nil: `images`.
    @ObservationIgnored var localPieces: [LocalQuestionReader.Piece]?

    /// The question read from its picture as the panel reads it when it opens: the Mac's own reading first, the
    /// cloud's if that is not sure soon (`QuestionReading`). `-timeRead` calls this to time a click's reading.
    func readPicture(trace: QuestionReading.Trace? = nil) async -> (transcription: QuestionTranscription, source: QuestionReading.Source)? {
        let part = fastTranscriptionPart
        // The app's check is read when a reading comes: it may be set after the question opened.
        return await QuestionReading.read(
            images: images, pieces: localPieces, referenceText: requestText,
            useLocal: LocalQuestionReader.isEnabled && FormulaReader.isAvailable, useCloud: FastTranscription.isAvailable,
            rejection: { [weak self] found in
                if let reason = found.rejection(part: part, reading: nil) { return reason }
                guard let self else { return "question closed" }
                return self.rejectsFastTranscription(found)
            },
            tolerated: { [weak self] found in
                guard found.isUsable, found.rejection(part: part, reading: nil) == nil, let self else { return nil }
                return self.toleratesFastTranscription(found)
            },
            trace: trace,
            relabel: { $0.withLookalikeLabel(part: part) }
        )
    }

    /// Called when the fast reading failed or was set aside: the app shows the crop rather than wait on.
    @ObservationIgnored var onFastTranscriptionMissed: (() -> Void)?

    /// False when the reading is not shown (unusable, or it fails the check); true once a transcription is settled.
    @discardableResult
    func offerFastTranscription(_ found: QuestionTranscription) -> Bool {
        guard !transcriptionSettled else { return true }
        guard found.isUsable, acceptsFastTranscription(found) || toleratesFastTranscription(found) != nil else { return false }
        settleTranscription(found)
        return true
    }

    /// The "question" blocks once the reply has moved on to the next field (so they are whole).
    static func streamedQuestion(_ content: String) -> QuestionTranscription? {
        guard content.contains("\"question\""), content.contains("\"subject\""),
              let object = PartialJSON.value(of: content) as? [String: Any], object["subject"] != nil,
              let blocks = object["question"] as? [Any],
              let data = try? JSONSerialization.data(withJSONObject: blocks),
              let decoded = try? JSONDecoder().decode([QuestionTranscription.Block].self, from: data)
        else { return nil }
        return QuestionTranscription(blocks: decoded)
    }

    /// The reply so far: read again at most ten times a second.
    private func received(_ content: String) {
        if !hasStartedStreaming {
            hasStartedStreaming = true
            isSlowToStart = false
        }
        noteSolveStream(content)
        guard case .loading = state, Date().timeIntervalSince(lastParse) > 0.1 else { return }
        lastParse = Date()
        if !transcriptionSettled, QuestionTranscription.isRequested(for: images), let found = Self.streamedQuestion(content) {
            settleTranscription(found)
        }
        let label = partLabels.contains(question.label) ? question.label : partLabels.first
        if let part = StreamedPart(partialSolution: content, label: label), part != streamed { streamed = part }
    }

    /// The button offers an explanation, not a worked solution: a text answer,
    /// or a subject (a language, history, philosophy) with nothing to calculate.
    var explains: Bool {
        Self.explains(
            subject: solution?.subject, part: part, expectsText: expectsTextAnswer, hasEvidenceAnswer: evidenceAnswer != nil
        )
    }

    static func explains(subject: String?, part: ProblemSolution.Part?, expectsText: Bool, hasEvidenceAnswer: Bool) -> Bool {
        if hasEvidenceAnswer || part?.evidence?.isEmpty == false { return true }
        if let paragraphs = part?.paragraphs, !paragraphs.isEmpty,
           part?.answer.expression == nil, part?.equation == nil { return true }
        let formula = part?.answer.expression != nil || part?.equation != nil || part?.signTable != nil
        if formula { return false }
        if part == nil { return expectsText }
        if expectsText { return true }
        let asks = (part?.asks ?? "").lowercased()
        if ["explica", "explain", "comenta", "comment", "interpreta", "interpret"].contains(where: { asks.hasPrefix($0) }) {
            return true
        }
        guard let subject else { return false }
        let name = subject.lowercased()
        let explained = [
            "portugu", "english", "inglês", "ingles", "french", "francês", "frances", "histór", "histor",
            "geograf", "geograph", "filosof", "philosoph", "literat", "língua", "lingua",
        ]
        return explained.contains { name.contains($0) }
    }

    /// A written answer from a text or document is likely (shown with its
    /// passage while it comes); decided before any reply, by the question's words.
    var expectsTextAnswer: Bool {
        if streamed?.hasNoEvidence == true { return false }
        if streamed?.evidence.isEmpty == false { return true }
        let text = question.groupText.lowercased()
        return ["texto", "excerto", "documento", "doc.", "poema", "cantiga", "crónica", "soneto", "passage", "document", "extract"]
            .contains { text.contains($0) }
    }

    /// The quotes received so far that are found in the passage (others are never shown).
    var streamedQuotes: [(evidence: StreamedPart.Evidence, range: Range<Int>)] {
        guard let streamed else { return [] }
        let text = streamedPassage.text
        return streamed.evidence.compactMap { item in Passage.locate(item.quote, in: text).map { (item, $0) } }
    }

    /// The passage shown at once while the answer comes, from the pages
    /// sent: its first lines, and down to the last quote found so far.
    var streamedPassage: PassageChunk {
        let lines = passageText
        var end = min(lines.count, 22)
        if let streamed {
            let joined = lines.map(\.text).joined(separator: "\n")
            for item in streamed.evidence {
                guard let range = Passage.locate(item.quote, in: joined) else { continue }
                let line = joined.prefix(range.upperBound).filter { $0 == "\n" }.count
                end = max(end, min(lines.count, line + 2))
            }
        }
        if let cached = passageCache, cached.end == end { return cached.chunk }
        let chunk = PassageChunk(lines: Array(lines.prefix(end)))
        passageCache = (end, chunk)
        return chunk
    }

    /// The source's lines: the ones the exam numbers when it does (the text itself).
    private var passageText: [PassageLine] {
        let lines = passageLines.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        let numbered = lines.filter { $0.number != nil }
        return numbered.isEmpty ? lines : numbered
    }

    @ObservationIgnored private var passageCache: (end: Int, chunk: PassageChunk)?

    #if DEBUG
    /// The stage check: a moment of the stream, as if it had just arrived.
    func debugStream(_ content: String) {
        let label = partLabels.contains(question.label) ? question.label : partLabels.first
        streamed = StreamedPart(partialSolution: content, label: label)
        state = .loading
    }

    /// The stage check: a written-out solution (and drawing) shown as if it came from the solver.
    func debugShow(_ solution: ProblemSolution, illustration: Illustration? = nil) {
        // The drawing first: the solution arriving asks for one when there is none.
        if let illustration {
            self.illustration = CompiledIllustration(illustration)
            illustrationState = .ready
        }
        show(solution)
        isConfirmed = true
    }

    /// A mode open without the calls `choose` may make (a drawing, the visual check), for tests.
    func debugOpen(_ mode: Mode) {
        stopGuide()
        self.mode = mode
        selectedStep = nil
        hoveredStep = nil
    }
    #endif

    private func markSolvedByStrongerModel() {
        isConfirmed = true
        solvedByStrongerModel = true
        publishToSharedCache()
    }

    /// Offers the shown answer to the shared cache once it is confirmed (its checks passed or
    /// the strong model wrote it). Does nothing while the shared cache is off.
    private func publishToSharedCache() {
        guard isConfirmed, let solution else { return }
        let text = requestText
        let scoped = SharedAnswerCache.scoped(text, labels: solveLabels)
        Task.detached(priority: .utility) {
            await SharedAnswerCache.publish(
                solution, kind: .solution, question: scoped,
                language: SolutionProvider.language(of: text), promptVersion: ProblemPrompt.version
            )
        }
    }

    func cancel() {
        stopGuide()
        task?.cancel()
        fastTask?.cancel()
        variantTask?.cancel()
        illustrationTask?.cancel()
        visualTask?.cancel()
    }

    private func show(_ solution: ProblemSolution) {
        var solution = solution
        for index in solution.parts.indices {
            solution.parts[index].signTable = solution.parts[index].signTable?.realigned()
        }
        // A language, philosophy or text question does not depend on an unread
        // diagram, even when the model says it does.
        if solution.needsFigure, solution.ignoresMissingFigure(questionText: question.groupText) {
            solution.needsFigure = false
            #if DEBUG
            print("needsFigure ignored for a text question (\(solution.subject)).")
            #endif
        }
        self.solution = solution
        settleTranscription(solution.question)
        // Confirmed unless a check fails; a missing check is no reason to pay
        // the stronger model (a figure was already read by it).
        isConfirmed = solution.checks.allSatisfy { Verifier.outcome(of: $0) != .failed }
        // A figure was sent but the answer says it couldn't be read, an answer
        // is missing, or a multiple-choice answer isn't exactly one listed
        // option: the stronger model (which sees the pages) solves it.
        if (solution.needsFigure && !images.isEmpty) || solution.parts.contains(where: { !isUsable($0) }) {
            isConfirmed = false
        }
        // A fast reading answer that only points at line numbers, tells the
        // student to find the answer, says the excerpt is missing, or skips
        // items the question asked for, is replaced once by the strong model.
        if route == .fast, !solvedByStrongerModel, solution.parts.contains(where: { part in
            let options = ChoiceCheck.options(for: part.label, in: question.groupText, labels: partLabels)
            let asked = [part.asks, question.text].filter { !$0.isEmpty }.joined(separator: "\n")
            return ReadingAnswerCheck.needsEscalation(answer: part.answer.text, hasOptions: !options.isEmpty, question: asked)
        }) {
            isConfirmed = false
        }
        // Written partly in another language than the tutor's (titles in Portuguese under English
        // notes): the stronger model writes it again, in one language.
        languageMismatch = !solvedByStrongerModel && SolutionLanguageCheck.mismatch(solution, language: .current)
        if languageMismatch {
            isConfirmed = false
            #if DEBUG
            print("Answer in two languages: asking the stronger model.")
            #endif
        }
        // A maths or physics answer from a cheaper model whose only checks restate its own
        // formula was never tested: the strong model solves it.
        if AnswerAudit.needsStrongerModel(
            checks: solution.checks, area: ModelRouting.area(of: subjectHint),
            firstModelIsStrong: firstModelIsStrong || solvedByStrongerModel
        ) {
            isConfirmed = false
        }
        // A sign table the app can't confirm sign by sign: dropped, and on the
        // fast route the stronger model solves it again.
        if solution.parts.contains(where: { !($0.signTable?.problems() ?? []).isEmpty }) {
            isConfirmed = false
        }
        // The figure reading and the answer describe different curves.
        if let figure = solution.figure, !figure.isEmpty {
            let answers = solution.parts.map { part in
                ([part.answer.text] + part.steps + (part.cards ?? []).compactMap(\.note)).joined(separator: "\n")
            }.joined(separator: "\n")
            if FigureConsistency.disagreement(figure: figure, answer: answers) != nil {
                isConfirmed = false
            }
        }
        // A timing diagram is confirmed when the circuit, simulated, gives the model's own levels.
        timingLevels = nil
        if let timing, let answer = solution.timing {
            let simulated = TimingSimulator.simulate(timing, answer: answer)
            let expected = Dictionary(answer.signals.map { ($0.name, $0.levels) }, uniquingKeysWith: { first, _ in first })
            timingLevels = simulated ?? expected
            isConfirmed = simulated != nil && timing.rowsToFill.allSatisfy { simulated?[$0.name] == expected[$0.name] }
        }
        parameterValue = solution.graph?.draggableParameter?.value ?? 0
        // A curve the solver returned is part of the answer, shown with it.
        // The closed-form figure already is that curve: it is not drawn again.
        if sideGraph?.isDrawable == true { showsGraph = true }
        let answer = self.part?.answer.text
        if answer != visualForAnswer {
            visualTask?.cancel()
            visualTask = nil
            visualAid = nil
            visualForAnswer = answer
        }
        solveClock.ready = true
        state = .ready
        if mode != nil { considerVisual() }
        fetchFigureBesideSteps()
    }

    // MARK: Phrases while the solution is on its way

    /// What the progress line may say. Stages stay nil until they really start.
    private(set) var solveClock = SolveClock()
    /// When `load()` began this attempt. The line measures its dwell from here.
    private(set) var solveStartedAt = Date()

    /// True while «Resolução» is waiting on the solve (the progress line and the thinking pose).
    var isSolvingSolution: Bool {
        mode == .solution && { if case .loading = state { return true }; return false }()
    }

    private func beginSolveProgress() {
        solveStartedAt = Date()
        solveClock = SolveClock(
            hasFigure: SolveProgress.mentionsFigure(requestText) || !(figureNote ?? "").isEmpty,
            kind: SolveKind.detect(requestText)
        )
    }

    private func solveElapsed() -> TimeInterval {
        max(0, Date().timeIntervalSince(solveStartedAt))
    }

    /// The model request is going out. A named figure may be spoken after the reading phrase.
    private func markSolveCall() {
        let elapsed = solveElapsed()
        solveClock.note(\.solveCallAt, at: elapsed, when: true)
        solveClock.note(\.figureAt, at: elapsed, when: solveClock.hasFigure)
    }

    /// The first answer failed and another pass is checking it. The solution is not on screen yet.
    private func markSolveChecking() {
        solveClock.note(\.checkingAt, at: solveElapsed(), when: true)
    }

    /// A figure or a formula showing up in the stream is that stage starting, not a guess.
    private func noteSolveStream(_ content: String) {
        let elapsed = solveElapsed()
        if SolveProgress.figureStarted(in: content) {
            solveClock.hasFigure = true
            solveClock.note(\.figureAt, at: elapsed, when: true)
        }
        solveClock.note(\.equationsAt, at: elapsed, when: SolveProgress.equationsStarted(in: content))
    }

    private func isUsable(_ part: ProblemSolution.Part) -> Bool {
        !Self.isUnfinished(part.answer.text)
            && ChoiceCheck.isUsable(part.answer.text, options: ChoiceCheck.options(for: part.label, in: requestText, labels: partLabels))
    }

    /// An empty answer, or one with a placeholder for a number ("2,2xx %", "?").
    private static func isUnfinished(_ answer: String) -> Bool {
        answer.trimmingCharacters(in: .whitespaces).isEmpty
            || answer.range(of: #"\d[.,]?\d*x{2,}|\?\?|…\s*%"#, options: .regularExpression) != nil
    }

    /// The student asks for the stronger model's own solution (it reads the
    /// figure and solves it itself), replacing the saved one.
    func solveWithStrongerModel() {
        isConfirmed = false
        revealedSteps = 0
        let model = ModelRouting.explainBetterModel(firstModel: firstModel, solvedByStronger: solvedByStrongerModel || explainedBetterCheaply)
        confirm(model: model == AISettings.strongModel ? nil : model)
    }

    /// Whether the stronger model already solved it (no point asking again).
    var solvedByStrongerModel = false
    /// B: Gemini re-explained once, so the next "Explain better" goes to Sonnet.
    var explainedBetterCheaply = false

    /// The fast model's own checks didn't all pass: ask the stronger model in
    /// the background. Hints stay available meanwhile; answers wait for it.
    /// `model`: B's "Explain better" asks Gemini first; nil is Sonnet (or the figure model).
    private func confirm(model: String? = nil) {
        guard !isConfirming else { return }
        isConfirming = true
        Task { [figureNote, images, requestText, solveLabels, route, firstModel = firstModelName] in
            defer { isConfirming = false }
            guard let confirmed = try? await SolutionProvider.confirmedSolution(
                groupText: requestText, labels: solveLabels, figureNote: figureNote, images: images, route: route,
                model: model, after: firstModel
            ) else { return }
            show(confirmed)
            // A cheaper re-explanation leaves the next "Explain better" to Sonnet.
            isConfirmed = model == nil
            solvedByStrongerModel = model == nil
            if model != nil { explainedBetterCheaply = true }
            publishToSharedCache()
            // A drawing of the old answer is drawn again for the new one.
            if illustration != nil {
                illustrationTask?.cancel()
                illustration = nil
                illustrationState = nil
                if showsIllustration { showsIllustration = false; toggleIllustration() } else { fetchFigureBesideSteps() }
            }
            if mode == .hint { revealedSteps = 0 }
            selectedStep = nil
            if attemptResult == .checking { recheckAttempt() }
        }
    }

    // MARK: What the student asked for

    func choose(_ mode: Mode) {
        // Asking for something new never sets the mascot off; a tour of the old steps ends.
        stopGuide()
        self.mode = mode
        solveOnFirstChoice()
        // The check by the stronger model waits for a choice that needs a right answer.
        if defersConfirmation, mode != .hint, solution != nil { confirmIfAnswerWanted() }
        attemptResult = nil
        // The rows change, so a pointer left on an old one no longer counts.
        hoveredStep = nil
        if mode == .hint { usedHint = true }
        if mode == .solution { sawSolution = true }
        if mode == .solution {
            // Every step is on screen at once; none is picked yet.
            selectedStep = nil
            if canDrawTiming { showsTiming = true }
            fetchFigureBesideSteps()
        }
        if mode == .hint || mode == .tryIt || mode == .solution { considerVisual() }
    }

    /// The figure beside the steps, when a template or the solver asked
    /// for one. A sign table, the continuity graph, or a complex or space
    /// figure that checked out already shows the point. A returned curve
    /// covers a function, so it is not drawn a second time.
    /// Asked when the solution is opened and again when it arrives: on a first
    /// opening the solution is still on its way when «Resolução» is chosen, so
    /// there is no part (nor `canDraw`) to ask with yet.
    func fetchFigureBesideSteps() {
        guard mode == .solution, wantsFigureBesideSteps else { return }
        fetchIllustration()
    }

    /// The solution asks for a drawing beside its steps (a 3D solid, a circuit, a sketch).
    var wantsFigureBesideSteps: Bool {
        guard part != nil, illustration == nil else { return false }
        let graphCoversFunction = solution?.graph?.isDrawable == true && (figureTopic == nil || figureTopic == .function)
        let drawsClosedForm = part.map { localCurve(for: $0) != nil } ?? false
        // A volume of revolution or a circuit still asks: its 3D figure wins over the curve.
        let wants3D = FigureTopic.wants3D(question.figureTopicText)
        return canDraw && part?.signTable == nil && part?.continuity == nil && !builtInFigureReady
            && (wants3D || (!graphCoversFunction && !drawsClosedForm))
    }

    /// The app's own complex or space figure is ready. A failed check is not
    /// one of these: nothing unchecked is shown, and a template may be asked for.
    private var builtInFigureReady: Bool {
        guard let part else { return false }
        switch figureTopic {
        case .complex: return complexDrawing(for: part) != nil
        case .space: return part.space?.validated() != nil
        default: return false
        }
    }

    // MARK: The figure beside the steps

    enum SolutionFigure {
        case table(SignTable)
        case drawing(CompiledIllustration)
        case space(SpaceFigure)
    }

    /// What the figure is about: the question's words, else the solver's word.
    var figureTopic: FigureTopic? {
        guard let part else { return nil }
        return FigureTopic.of(questionText: question.groupText, part: part)
    }

    /// What goes in the left column while the solution is shown: the sign
    /// table (only when every sign checks out), the continuity graph, or the
    /// drawing; nil for a solution in steps alone.
    var solutionFigure: SolutionFigure? {
        guard let part, let found = figureBesideSteps(for: part) else { return nil }
        // "Hide Drawing" hides the drawing beside the steps too (it is the same one).
        if found.isDrawing, hidesDrawing { return nil }
        return found.figure
    }

    /// The drawing is the figure beside the steps (a 3D solid, the solver's sketch): it is shown
    /// there once, never a second time as the "Draw It" panel.
    var drawingIsBesideSteps: Bool { part.flatMap { figureBesideSteps(for: $0)?.isDrawing } ?? false }

    /// The "Draw It" panel: only for a drawing that is not already the figure beside the steps.
    var showsIllustrationPanel: Bool { showsIllustration && !drawingIsBesideSteps }

    /// Whether the drawing is on screen, wherever it is: what "Draw It" / "Hide Drawing" says.
    var drawingVisible: Bool { drawingIsBesideSteps ? !hidesDrawing : showsIllustration }

    /// The student hid the drawing beside the steps with "Hide Drawing".
    private(set) var hidesDrawing = false

    private func figureBesideSteps(for part: ProblemSolution.Part) -> (figure: SolutionFigure, isDrawing: Bool)? {
        // Complex numbers and space geometry use the app's own figure when its
        // numbers check out. A failed check is not shown; a template may follow.
        switch figureTopic {
        case .complex:
            if let drawing = complexDrawing(for: part) { return (.drawing(drawing), false) }
        case .space:
            if let space = part.space?.validated() { return (.space(space.inferringEdges(statement: question.groupText)), false) }
        default: break
        }
        if let table = part.signTable, table.problems().isEmpty { return (.table(table), false) }
        if let drawing = continuityDrawing(for: part) { return (.drawing(drawing), false) }
        // A 3D solid or circuit replaces the plot of the curve.
        if let illustration, illustrationState == .ready, Figure3DSpec(premade: illustration.scene.premade) != nil {
            return (.drawing(gatedDrawing(illustration, for: part)), true)
        }
        if let local = localCurve(for: part) { return (.drawing(local), false) }
        if canDraw, let illustration, illustrationState == .ready { return (.drawing(gatedDrawing(illustration, for: part)), true) }
        return nil
    }

    @ObservationIgnored private var localCurveCache: (key: String, drawing: CompiledIllustration?)?

    /// g drawn from its closed form, with no model call. A saved template of f
    /// and the line y = −x is not required, and a sum that does not compile
    /// does not leave the column empty.
    private func localCurve(for part: ProblemSolution.Part) -> CompiledIllustration? {
        let key = part.label + "\n" + part.answer.text
        if let cached = localCurveCache, cached.key == key { return cached.drawing }
        let drawing = curveIsDecorative ? nil : FunctionGraph.illustration(
            question: question.groupText, part: part, model: solution?.graph,
            language: SolutionProvider.language(of: question.groupText)
        ).map { CompiledIllustration($0) }
        localCurveCache = (key, drawing)
        return drawing
    }

    @ObservationIgnored private var gatedCache: (scene: ObjectIdentifier, label: String, drawing: CompiledIllustration)?

    /// The drawing with its revealing parts tied to the steps that write their values.
    private func gatedDrawing(_ drawing: CompiledIllustration, for part: ProblemSolution.Part) -> CompiledIllustration {
        if let cached = gatedCache, cached.scene == ObjectIdentifier(drawing), cached.label == part.label { return cached.drawing }
        let gated = CompiledIllustration(drawing.scene.gatedBySteps(part.cards ?? []))
        gatedCache = (ObjectIdentifier(drawing), part.label, gated)
        return gated
    }

    /// A figure is coming (the drawing is on its way), or a passage with its
    /// quotes: the layout keeps its column.
    var expectsFigure: Bool {
        if case .loading = state { return mode == .solution && expectsTextAnswer }
        // A drawing that failed keeps its place, to say so and offer to try again.
        return evidenceAnswer != nil || solutionFigure != nil || (canDraw && (illustrationState == .loading || illustrationState == .failed))
    }

    @ObservationIgnored private var complexCache: (label: String, drawing: CompiledIllustration?)?

    private func complexDrawing(for part: ProblemSolution.Part) -> CompiledIllustration? {
        if let cached = complexCache, cached.label == part.label { return cached.drawing }
        let drawing = part.complex?.illustration(
            cards: part.cards ?? [], title: part.topic ?? part.asks, language: SolutionProvider.language(of: question.groupText)
        ).map { CompiledIllustration($0) }
        complexCache = (part.label, drawing)
        return drawing
    }

    @ObservationIgnored private var continuityCache: (label: String, drawing: CompiledIllustration?)?

    private func continuityDrawing(for part: ProblemSolution.Part) -> CompiledIllustration? {
        guard let continuity = part.continuity else { return nil }
        if let cached = continuityCache, cached.label == part.label { return cached.drawing }
        let drawing = IllustrationTemplate.continuityIllustration(
            continuity, title: part.topic ?? part.asks, language: SolutionProvider.language(of: question.groupText)
        ).map { CompiledIllustration($0.gatedBySteps(part.cards ?? [])) }
        continuityCache = (part.label, drawing)
        return drawing
    }

    /// Sign tables whose signs don't check out: the solution is suspect.
    var signTableProblems: [String] {
        (solution?.parts ?? []).flatMap { part in (part.signTable?.problems() ?? []).map { "\(part.label): \($0)" } }
    }

    var canTry: Bool { part?.answer.expression != nil || part?.equation != nil || expectedSolutions != nil }

    /// The expected answer as a set of values, when it is one ("x = −2 ∨ x = 2"),
    /// read from the expression, the LaTeX or the text of the answer.
    var expectedSolutions: SolutionSet? {
        guard let part, part.equation == nil else { return nil }
        let set = SolutionSet.expected(expression: part.answer.expression, latex: part.answerLatex, text: part.answer.text)
        // One plain value with a formula to compare stays on the formula check.
        if let set, set.values.count == 1, let expression = part.answer.expression, (try? Expression(expression)) != nil { return nil }
        return set
    }


    /// Cards when the model drew the solution as cards, else its text steps.
    private var stepCount: Int {
        if let cards = part?.cards, !cards.isEmpty { return cards.count }
        return part?.steps.count ?? 0
    }

    var showsAnswer: Bool { revealedSteps > stepCount }

    var hasMoreSolution: Bool { revealedSteps <= stepCount }

    var currentStep: Int { revealedSteps }
    var totalSteps: Int { stepCount }

    /// The step the student clicked in the solution, whose detail is open
    /// and whose moment the figure shows; nil shows the figure complete.
    private(set) var selectedStep: Int?

    func select(step: Int) {
        // The student picked a step themselves: the mascot's tour gives way.
        stopGuide()
        selectedStep = selectedStep == step ? nil : step
    }

    /// The step under the pointer, whose data is underlined in the statement.
    var hoveredStep: Int?

    /// The step whose data the statement underlines: hovered, else the one the mascot is
    /// explaining, else the one the voice names, else the one coming in, else the open one.
    var underlinedStep: Int? {
        let open = StatementQuotes.openStep(
            isSolution: mode == .solution, isHint: mode == .hint,
            selected: selectedStep, current: currentStep, count: stepCount
        )
        // The mascot's step is underlined the moment it gets there, in step with it.
        let explained = mascotFocusStep ?? spokenStep.flatMap { (0..<stepCount).contains($0) ? $0 : nil }
        // While the solution comes in, the step coming in: its data is underlined as it appears.
        return StatementQuotes.shownStep(active: explained ?? revealingStep ?? open, hovered: hoveredStep)
    }

    /// The step the figure is drawn at: the clicked one in the solution, the
    /// one reached after a hint, the last one in while the solution comes in.
    var figureStep: Int {
        // The mascot on a step of the whole solution: the figure is drawn up to that step.
        if mode == .solution, let step = mascotFocusStep { return step + 1 }
        if let count = cascadingCount { return count }
        if mode == .solution { return selectedStep.map { $0 + 1 } ?? .max }
        return currentStep
    }

    /// Marks on the function graph appear from the step that uses them.
    var graphStep: Int { figureStep }

    /// The point of the side graph the mascot's lesson rings on this beat.
    var graphRing: CGPoint? { lessonRun?.graphRing }

    /// The figure shows the answer: in the solution unless a step is picked.
    var figureRevealed: Bool {
        if mode == .solution, mascotFocusStep != nil { return false }
        if cascadingCount != nil { return false }
        return mode == .solution ? selectedStep == nil : showsAnswer
    }

    // MARK: The solution coming in

    /// The solution the cascade ran for, how many of its steps are on screen, and whether
    /// it has finished (the answer is there too).
    private(set) var cascadeKey: String?
    private(set) var cascadeShown = 0
    private(set) var cascadeDone = false
    /// The step the voice is saying now, from the statement's data it names.
    private(set) var spokenStep: Int?

    /// The solution on screen: the cascade runs again only for a new one.
    var solutionKey: String { "\(runID)|\(part?.label ?? "")|\(stepCount)" }

    /// While the whole solution is still coming in, how many of its steps are on screen;
    /// nil once it is all there, and outside the whole solution.
    var cascadingCount: Int? {
        guard mode == .solution, stepCount > 0, evidenceAnswer == nil else { return nil }
        #if DEBUG
        // Snapshots are drawn at once, with no time for the steps to come in.
        if StageCheck.isRunning { return nil }
        #endif
        guard cascadeKey == solutionKey else { return 0 }
        return cascadeDone ? nil : min(cascadeShown, stepCount)
    }

    /// The step that came in last while the solution is coming in.
    var revealingStep: Int? {
        cascadingCount.flatMap { $0 > 0 ? $0 - 1 : nil }
    }

    /// How many of the whole solution's steps are on screen.
    var visibleSolutionSteps: Int { cascadingCount ?? stepCount }

    /// Every step has come in.
    var cascadeFinished: Bool { cascadingCount == nil }

    /// The final answer is on screen from the moment the solution opens and stays there,
    /// while the steps come in under it. Only a lesson playing holds it back, until the lesson
    /// has worked it out (`LessonRun.hidesAnswer`).
    var showsFinalAnswer: Bool { part != nil && lessonRun?.hidesAnswer != true }

    // MARK: The mascot explaining, on a click

    /// The step the mascot is explaining since the student clicked it, from 0; nil while it
    /// rests. Opening the solution or a hint never sets it: only `mascotClicked` does.
    private(set) var guideStep: Int?
    private var guideTask: Task<Void, Never>?

    /// The mascot's lesson (`QuestionSession+Lesson`): the script being played on the question,
    /// the question it is drawn on, the lessons already bought and the ones on their way.
    var lessonRun: LessonRun?
    var lessonLoading = false
    @ObservationIgnored var lessonTask: Task<Void, Never>?
    @ObservationIgnored weak var lessonVoice: VoiceTutorSession?
    @ObservationIgnored var lessonSource: (() -> LessonSource?)?
    @ObservationIgnored var lessonCache: [String: MascotLesson] = [:]
    @ObservationIgnored var lessonFlights: [String: LessonFeed] = [:]

    var isGuiding: Bool { guideStep != nil || isLessonActive }

    /// The step the tutor's body goes to (the part of the figure, else the data in the
    /// statement): the one it is explaining after a click, and none otherwise. Steps coming
    /// in, a step opened and the voice never move it by themselves.
    var mascotFocusStep: Int? {
        guard mode == .hint || mode == .solution, let guideStep, (0..<stepCount).contains(guideStep) else { return nil }
        return guideStep
    }

    /// The steps a click on the mascot explains.
    var guideSteps: [Int] {
        guard part != nil else { return [] }
        return MascotGuide.steps(
            isSolution: mode == .solution, isHint: mode == .hint,
            selected: selectedStep, current: currentStep, count: stepCount
        )
    }

    /// The student clicked the mascot. With steps on the stage it explains them one at a
    /// time, then rests; a click while it explains stops it. Returns false when there is
    /// nothing here to explain, so the click goes to the voice tutor instead.
    @discardableResult
    func mascotClicked(
        reduceMotion: Bool, prepare: StepPreparer? = nil, narrate: (@MainActor (Int) async -> Void)? = nil
    ) -> Bool {
        if guideStep != nil {
            stopGuide()
            return true
        }
        let steps = guideSteps
        guard let first = steps.first else { return false }
        guideTask?.cancel()
        let beats = steps.map {
            MascotGuide.beat(characters: beatCharacters($0), quotes: verifiedQuotes(step: $0).count, reduceMotion: reduceMotion)
        }
        guide(to: first)
        guideTask = Task { [weak self] in
            for (offset, step) in steps.enumerated() {
                if offset > 0 { self?.guide(to: step) }
                // The step is said while the body is on it and its data is underlined;
                // its beat is the least time it stays there.
                let started = Date()
                // The next step's first words are made while this one is said.
                if offset + 1 < steps.count { prepare?.prepare(steps[offset + 1]) }
                if let narrate { await narrate(step) }
                if Task.isCancelled { return }
                let left = beats[offset] - Date().timeIntervalSince(started)
                if left > 0 { try? await Task.sleep(for: .seconds(left)) }
                if Task.isCancelled { return }
            }
            self?.guideStep = nil
        }
        return true
    }

    /// The mascot goes back to rest.
    func stopGuide() {
        guideTask?.cancel()
        guideTask = nil
        guideStep = nil
        stopLesson()
    }

    /// The mascot on `step`: a step still to come in is brought on screen first.
    private func guide(to step: Int) {
        if cascadingCount != nil {
            if cascadeKey != solutionKey {
                cascadeKey = solutionKey
                cascadeShown = 0
                cascadeDone = false
            }
            cascadeShown = max(cascadeShown, min(stepCount, step + 1))
        }
        guideStep = step
    }

    /// What the stage already shows in words and formulas: the statement, the steps on
    /// screen and the answer. The tutor highlights these where they are and writes only
    /// what none of them holds.
    var onScreenText: [String] {
        var texts = [question.text, question.groupText]
        let shownSteps: Int
        switch mode {
        case .solution: shownSteps = visibleSolutionSteps
        case .hint: shownSteps = min(currentStep, stepCount)
        default: shownSteps = 0
        }
        texts += (0..<shownSteps).compactMap { stepText($0) }
        if mode == .solution, let part, showsFinalAnswer {
            texts.append(part.answer.text)
            if let latex = part.answerLatex { texts.append(LatexText.unicode(latex)) }
        }
        return texts.filter { !$0.isEmpty }
    }

    /// What the mascot says for a step: its title and why, in words (a formula alone
    /// when that is all the step has). Nothing is written: this is only spoken.
    func spokenStepText(_ step: Int) -> String? {
        guard let part else { return nil }
        if let cards = part.cards, !cards.isEmpty {
            guard cards.indices.contains(step) else { return nil }
            let card = cards[step]
            // The model's own spoken explanation: the idea, not the written text read back.
            if let said = card.say?.trimmingCharacters(in: .whitespacesAndNewlines), !said.isEmpty { return said }
            let words = [card.title, card.note ?? ""]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .map { $0.hasSuffix(".") || $0.hasSuffix(":") ? $0 : $0 + "." }
                .joined(separator: " ")
            return words.isEmpty ? LatexText.unicode(card.latex) : words
        }
        return part.steps.indices.contains(step) ? part.steps[step] : nil
    }

    /// The model wrote what to say for this step (see `ProblemSolution.Card.say`).
    func hasSpokenExplanation(_ step: Int) -> Bool {
        guard let cards = part?.cards, cards.indices.contains(step) else { return false }
        return cards[step].say?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    /// How many steps the open part has.
    var solutionStepCount: Int { stepCount }

    /// The plan for this question, read once from memory: the pointer flag says whether the
    /// student learns from figures, so the mascot points at the figure first.
    @ObservationIgnored private var cachedPlan: ExplanationPlan?
    var plan: ExplanationPlan {
        if let cachedPlan { return cachedPlan }
        let made = ExplanationProvider.plan(for: question.groupText, kind: .exercise)
        cachedPlan = made
        return made
    }

    /// A figure, graph or drawing is part of what the student sees.
    var hasFigureOnScreen: Bool { expectsFigure || showsIllustrationPanel }

    /// What the mascot says for a step: a cue to what to look at, then the step itself.
    func narratedStep(_ step: Int, pointer: Bool) -> String? {
        guard let text = spokenStepText(step) else { return nil }
        // An explanation already says what to look at; the cue is for steps read from the card.
        if hasSpokenExplanation(step) { return text }
        return MascotGuide.narration(
            step: text, quotes: verifiedQuotes(step: step).map(\.quote),
            hasFigure: hasFigureOnScreen, pointer: pointer, language: .current
        )
    }

    /// The step the words ask for, from 0, when one is open to ask about.
    func stepAsked(in transcript: String) -> Int? {
        guard part != nil else { return nil }
        return StepRequest.parse(transcript)?.index(count: stepCount)
    }

    /// The mascot and the figure go to one step while the voice expands it.
    func focusStepForVoice(_ step: Int) {
        guideTask?.cancel()
        guideTask = nil
        guide(to: step)
    }

    /// The notes a voice turn carries: the one step asked about (when the words ask for one),
    /// and how the plan wants the explanation to point.
    func voiceDirective(for transcript: String) -> String? {
        var notes: [String?] = []
        if let index = stepAsked(in: transcript), let text = stepText(index) {
            notes.append(VoiceTutorDirective.stepDetail(
                number: index + 1, total: stepCount, text: text, hasFigure: hasFigureOnScreen
            ))
        }
        notes.append(VoiceTutorDirective.pointing(plan, hasFigure: hasFigureOnScreen, language: .current))
        return VoiceTutorDirective.combine(notes)
    }

    /// What a step writes: its title, formula and words.
    /// The turn a step asks of a 3D figure, in degrees, when its card names one.
    func stepYaw(_ step: Int) -> Double? {
        guard let cards = part?.cards, cards.indices.contains(step) else { return nil }
        return cards[step].yaw
    }

    /// What a step asks of a 3D figure built in parts (a circuit), when its card names it.
    func stepFigureHooks(_ step: Int) -> (highlight: String?, assembleStep: Int?) {
        guard let cards = part?.cards, cards.indices.contains(step) else { return (nil, nil) }
        // What the step itself does to the figure (a circuit reduced, a solid's part) when its card says nothing:
        // only on a step where it changes, so the others leave the figure in its place.
        let plan = figureStepPlan
        let derived = plan.indices.contains(step) && plan[step] != (step > 0 ? plan[step - 1] : nil) ? plan[step] : nil
        return (cards[step].figureHighlight ?? derived, cards[step].assembleStep)
    }

    /// The 3D figure beside the solution: the space figure the app checked, else the drawing's 3D premade.
    var figure3DSpec: Figure3DSpec? {
        if figureTopic == .space, let space = part?.space?.validated()?.inferringEdges(statement: question.groupText),
           Space3DScene(space) != nil {
            return Figure3DSpec(id: Figure3DSpec.spaceType, shape: .space(space))
        }
        guard illustrationState == .ready else { return nil }
        return Figure3DSpec(premade: illustration?.scene.premade)
    }

    /// For each step, what the 3D figure beside the solution shows there, read from the steps (`Figure3DSteps`).
    var figureStepPlan: [String?] {
        guard let spec = figure3DSpec, let cards = part?.cards else { return [] }
        return Figure3DSteps.plan(for: spec, steps: cards.map { ($0.latex, [$0.title, $0.note ?? ""].joined(separator: " ")) })
    }

    func stepText(_ step: Int) -> String? {
        guard let part else { return nil }
        if let cards = part.cards, !cards.isEmpty {
            guard cards.indices.contains(step) else { return nil }
            let card = cards[step]
            return [card.title, LatexText.unicode(card.latex), card.note ?? ""].joined(separator: " ")
        }
        return part.steps.indices.contains(step) ? part.steps[step] : nil
    }

    /// What the mascot says or the step writes, for the length of its beat.
    private func beatCharacters(_ step: Int) -> Int {
        (hasSpokenExplanation(step) ? spokenStepText(step) : stepText(step))?.count ?? 0
    }

    /// How much each step has to read, for its beat.
    private var stepCharacters: [Int] {
        (0..<stepCount).map { stepText($0)?.count ?? 0 }
    }

    /// Brings the whole solution's steps in one after another, then its answer. Picks up
    /// where it was when the view showing it comes back; a solution already in stays in.
    /// `now` and `sleep` are the clock it runs on; tests give it one they step themselves.
    func runCascade(
        reduceMotion: Bool,
        now: () -> TimeInterval = { Date().timeIntervalSinceReferenceDate },
        sleep: (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    ) async {
        guard cascadingCount != nil else { return }
        let key = solutionKey
        if cascadeKey != key {
            cascadeKey = key
            cascadeShown = 0
            cascadeDone = false
        }
        let schedule = SolutionReveal.schedule(
            characters: stepCharacters, quotes: (0..<stepCount).map { verifiedQuotes(step: $0).count },
            reduceMotion: reduceMotion
        )
        var start = now() - schedule.resumeElapsed(shown: cascadeShown)
        while !Task.isCancelled, cascadeKey == key, !cascadeDone {
            var elapsed = now() - start
            if cascadeShown > schedule.shown(at: elapsed) {
                // The voice brought a step in early: the next one gets its whole beat from here.
                elapsed = schedule.resumeElapsed(shown: cascadeShown)
                start = now() - elapsed
            }
            cascadeShown = max(cascadeShown, schedule.shown(at: elapsed))
            guard !schedule.showsAnswer(at: elapsed), let next = schedule.nextEvent(after: elapsed) else {
                cascadeShown = stepCount
                cascadeDone = true
                break
            }
            await sleep(max(0.02, next - elapsed))
        }
    }

    /// The cascade paused with `shown` steps on screen, no timer running, for tests.
    func debugBeginCascade(shown: Int) {
        cascadeKey = solutionKey
        cascadeShown = shown
        cascadeDone = false
    }

    /// Every step and the answer at once, for checks that can't wait for them.
    func finishCascade() {
        cascadeKey = solutionKey
        cascadeShown = stepCount
        cascadeDone = true
    }

    /// The voice is saying `sentence`: the step whose data it names is the one explained,
    /// and if the solution is still coming in, that step is on screen at once.
    func voiceSaid(_ sentence: String?) {
        guard let part else {
            spokenStep = nil
            return
        }
        let open = StatementQuotes.openStep(
            isSolution: mode == .solution, isHint: mode == .hint,
            selected: selectedStep, current: currentStep, count: stepCount
        )
        spokenStep = SolutionReveal.spokenStep(steps: part.stepQuotes, spoken: sentence, from: revealingStep ?? open)
        if let count = cascadingCount, cascadeKey == solutionKey {
            cascadeShown = SolutionReveal.shown(count, spokenStep: spokenStep, count: stepCount)
        }
    }

    /// After a hint the steps come one at a time (←/→); back to none at all.
    func previousStep() {
        guard mode == .hint || mode == .solution, revealedSteps > (mode == .hint ? 0 : 1) else { return }
        revealedSteps -= 1
    }

    /// The stepped solution, stopped on the first card. The overview shows every card.
    func showFirstStep() {
        choose(.hint)
        if currentStep < 1, totalSteps > 0 { nextStep() }
    }

    func nextStep() {
        guard mode == .hint || mode == .solution, hasMoreSolution else { return }
        revealedSteps += 1
        // The answer to a timing diagram is drawn on the diagram itself.
        if showsAnswer, canDrawTiming { showsTiming = true }
    }

    // MARK: Let me try

    /// Names the student can use, taken from the expected answer.
    var answerNames: [String] {
        if let name = expectedSolutions?.name { return [name] }
        guard let expression = part?.answer.expression, let parsed = try? Expression(expression) else { return [] }
        return parsed.variables.sorted()
    }

    private var lastAttempt = ""

    func check(attempt: String) {
        lastAttempt = attempt
        // A differential equation: any function that satisfies it is right.
        if let equation = part?.equation {
            let rightSide = attempt.split(separator: "=").last.map(String.init) ?? attempt
            guard let candidate = try? Expression(rightSide), let solves = equation.solves(candidate) else {
                attemptResult = .unreadable
                return
            }
            attemptResult = solves ? .matches : .differs
            if solves, !sawSolution { solvedAlone = true }
            return
        }
        if let expected = expectedSolutions {
            guard let given = SolutionSet.parse(attempt, expectsMany: expected.values.count > 1) else {
                attemptResult = .unreadable
                return
            }
            let comparison = expected.compare(given)
            if comparison != .matches, !isConfirmed {
                // Don't tell a student they're wrong on an unconfirmed answer.
                attemptResult = .checking
                confirm()
                return
            }
            switch comparison {
            case .matches:
                attemptResult = .matches
                if !sawSolution { solvedAlone = true }
            case .missing:
                attemptResult = .missingSolution
            case .wrong(let written):
                let name = given.name ?? expected.name
                attemptResult = .notASolution(name.map { "\($0) = \(written)" } ?? written)
            }
            return
        }
        guard let expected = part?.answer.expression.flatMap({ try? Expression($0) }) else { return }
        guard let given = try? Expression(attempt) else {
            attemptResult = .unreadable
            return
        }
        let matches = Self.agree(given, expected)
        if !matches, !isConfirmed {
            // Don't tell a student they're wrong on an unconfirmed answer.
            attemptResult = .checking
            confirm()
            return
        }
        attemptResult = matches ? .matches : .differs
        if matches, !sawSolution { solvedAlone = true }
    }

    // MARK: A drawing

    enum IllustrationState {
        case loading, ready, empty, failed
    }

    private(set) var illustration: CompiledIllustration?
    private(set) var illustrationState: IllustrationState?
    private(set) var showsIllustration = false
    private var illustrationTask: Task<Void, Never>?
    /// Counts the drawings asked for, so a cancelled one leaves a newer one's state alone.
    @ObservationIgnored private var illustrationGeneration = 0

    /// The drawing put a mark the solution names somewhere else than the
    /// curve does ("mín (0; 3)" where f(0) = 4 − e³): the fast model's
    /// answer is suspect, so the stronger model solves it once more. The
    /// drawing is redone when that answer arrives.
    private(set) var resolvedAfterDrawing = false

    func drawingChecked(_ drawn: Illustration) {
        guard !(drawn.disagreements ?? []).isEmpty, route == .fast || !firstModelIsStrong, !solvedByStrongerModel, !resolvedAfterDrawing else { return }
        resolvedAfterDrawing = true
        isConfirmed = false
        confirm()
    }

    /// "Draw It" when a template topic or the solver asked for a drawing, or
    /// Haiku said a diagram would make the explanation clearer. Languages and
    /// philosophy stay words, and a curve the exam already prints is not drawn again.
    var canDraw: Bool {
        FigureTopic.shouldDraw(
            topic: figureTopic, modelAsked: solution?.drawing == true, questionText: question.groupText,
            subjectAllows: solution?.subjectAllowsDrawing == true, diagramAid: visualAid?.kind == .diagram
        )
    }

    /// Asked for once, on the first "Draw It"; saved after that. One drawing, shown or
    /// hidden: the one beside the steps when it is there, else the panel.
    func toggleIllustration() {
        if drawingVisible {
            showsIllustration = false
            hidesDrawing = true
            return
        }
        hidesDrawing = false
        showsIllustration = true
        chosenFigureTab = .figure
        fetchIllustration()
    }

    /// The drawing, asked for once (Draw It, or by itself beside the solution's steps).
    func fetchIllustration() {
        guard illustration == nil, illustrationState != .loading, let part else { return }
        #if DEBUG
        // The stage check never asks a model: it draws what it was given.
        guard !StageCheck.isRunning else { return }
        #endif
        illustrationState = .loading
        illustrationGeneration += 1
        let generation = illustrationGeneration
        // A drawing given up on (the task cancelled) never leaves "Drawing…" behind: unless a newer one started,
        // the state goes back to not asked, so the next "Draw It" or solution asks again.
        let abandon = { [weak self] in
            guard let self, generation == self.illustrationGeneration, self.illustrationState == .loading else { return }
            self.illustrationState = nil
        }
        illustrationTask = Task { [question, solution, images] in
            do {
                var drawn = try await IllustrationProvider.illustration(
                    groupText: question.groupText, part: part, figure: solution?.figure, images: images,
                    topicText: question.figureTopicText
                )
                guard !Task.isCancelled else { abandon(); return }
                // A circuit is checked against the answer: the resistance between its terminals
                // must be the one the solution gives (or the same in kΩ), else it is not shown.
                #if DEBUG
                if let premade = drawn.premade, let data = try? JSONEncoder().encode(premade) {
                    print("[figure] premade \(String(decoding: data, as: UTF8.self))")
                    if let spec = CircuitSpec(premade: premade) { print("[figure] circuit verdict \(CircuitCheck.verdict(spec, answer: part.answer.text))") }
                } else {
                    print("[figure] no premade; \(drawn.elements.count) elements, rejected \(drawn.rejected ?? false)")
                }
                #endif
                if let premade = drawn.premade, let spec = Figure3DSpec(premade: premade),
                   SolidCheck.agrees(spec, answer: part.answer.text) == false {
                    illustrationState = .failed
                    return
                }
                if let premade = drawn.premade, CircuitSpec(premade: premade) != nil {
                    guard let checked = CircuitCheck.reconcile(premade, answer: part.answer.text) else {
                        illustrationState = .failed
                        return
                    }
                    drawn.premade = checked
                }
                illustration = CompiledIllustration(drawn)
                // Not drawable as asked (free-form refused, a template that doesn't compile): say so.
                illustrationState = drawn.elements.isEmpty ? (drawn.rejected == true ? .failed : .empty) : .ready
                drawingChecked(drawn)
            } catch {
                if Task.isCancelled { abandon() } else { illustrationState = .failed }
            }
        }
    }

    /// "Try Again" on a drawing that failed: asked once more (a failure is not saved).
    func retryIllustration() {
        guard illustrationState == .failed else { return }
        illustrationState = nil
        fetchIllustration()
    }

    // MARK: A similar one

    enum VariantState {
        case loading, ready, failed
    }

    private(set) var variant: ProblemVariant?
    /// The variant's question with its numbers and equation written in.
    private(set) var variantText = ""
    private(set) var variantAnswer: Double?
    /// For a function: a solution checked against the variant's equation.
    private(set) var variantExample: String?
    /// Variants made so far, so the next one differs.
    private var earlierVariants: [String] = []
    private(set) var variantState: VariantState?
    private(set) var variantResult: AttemptResult?
    private(set) var showsVariantAnswer = false
    private(set) var showsVariantHint = false
    private(set) var solvedVariant = false
    private var variantTask: Task<Void, Never>?

    /// A variant needs a formula: evaluated with new numbers, or (for a
    /// differential equation) the app checks answers against the equation.
    var canPractiseVariant: Bool {
        part?.answer.expression.flatMap { try? Expression($0) } != nil
    }

    /// What was open before the similar question, to go back to.
    private var modeBeforeVariant: Mode?

    func backToOriginal() {
        variantTask?.cancel()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { mode = modeBeforeVariant }
    }

    func tryVariant() {
        guard let part, let expression = part.answer.expression, let formula = try? Expression(expression) else { return }
        if mode != .variant { modeBeforeVariant = mode }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { mode = .variant }
        variant = nil
        variantAnswer = nil
        variantExample = nil
        variantResult = nil
        showsVariantAnswer = false
        showsVariantHint = false
        variantState = .loading
        variantTask?.cancel()
        variantTask = Task { [question, requestText] in
            // A variant the app can't check is asked for again, then given up.
            for _ in 0..<3 {
                // Leaving the similar question ends the loop; it must not ask again.
                guard !Task.isCancelled else { return }
                guard let variant = try? await SolutionProvider.variant(
                    groupText: requestText, label: question.label, asks: part.asks, formula: expression, avoiding: earlierVariants
                ), !Task.isCancelled else { continue }
                // The numbers and equation shown must be the ones checked against.
                guard let text = variant.text(formula: formula) else {
                    #if DEBUG
                    print("Variant rejected (statement):", variant.statement, variant.values.map(\.name))
                    #endif
                    continue
                }
                switch variant.kind {
                case .number:
                    guard let answer = variant.answer(using: formula) else { continue }
                    variantAnswer = answer
                case .function:
                    // Its own example must solve its own equation.
                    // Answers are checked against its equation, so that must read.
                    guard variant.solves(Expression.variable(variant.variable ?? "t")) != nil else { continue }
                    // Its example is only shown if it really solves the equation
                    // (the fast model often slips on particular solutions).
                    if let example = variant.example.flatMap({ try? Expression($0) }), variant.solves(example) == true {
                        variantExample = variant.example
                    }
                }
                self.variant = variant
                variantText = text
                earlierVariants.append(text)
                variantState = .ready
                return
            }
            if !Task.isCancelled { variantState = .failed }
        }
    }

    func checkVariant(_ typed: String) {
        guard let variant else { return }
        switch variant.kind {
        case .number:
            guard let expected = variantAnswer else { return }
            let cleaned = typed.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "×10^", with: "e")
                .replacingOccurrences(of: "x10^", with: "e")
            guard let value = (try? Expression(cleaned))?.evaluate([:]), value.isFinite else {
                variantResult = .unreadable
                return
            }
            variantResult = ProblemVariant.agrees(value, with: expected) ? .matches : .differs
        case .function:
            // "y = …" or just the right-hand side.
            let rightSide = typed.split(separator: "=").last.map(String.init) ?? typed
            guard let candidate = try? Expression(rightSide), let solves = variant.solves(candidate) else {
                variantResult = .unreadable
                return
            }
            variantResult = solves ? .matches : .differs
        }
        if variantResult == .matches, !showsVariantAnswer { solvedVariant = true }
    }

    func revealVariantAnswer() { showsVariantAnswer = true }

    func revealVariantHint() { showsVariantHint = true }

    /// How it went, for spaced repetition; nil when the student only looked.
    var reviewGrade: ReviewCard.Grade? {
        // Solving a fresh variant shows the method stuck, whatever came before.
        if solvedVariant { return .good }
        if sawSolution { return .hard }
        if solvedAlone { return usedHint ? .good : .easy }
        if usedHint || attemptResult == .differs { return .hard }
        return nil
    }

    private func recheckAttempt() {
        check(attempt: lastAttempt)
    }

    /// Equal at random values of every name, including negative ones.
    static func agree(_ a: Expression, _ b: Expression) -> Bool {
        var compared = 0
        for _ in 0..<16 {
            var values: [String: Double] = [:]
            for name in a.variables.union(b.variables) {
                let magnitude = Double.random(in: 0.3...2.7)
                values[name] = Bool.random() ? magnitude : -magnitude
            }
            let x = a.evaluate(values), y = b.evaluate(values)
            guard x.isFinite, y.isFinite else { continue }
            compared += 1
            if abs(x - y) > 1e-6 * max(1, abs(y)) { return false }
        }
        return compared > 0
    }

    // MARK: Timing diagram

    /// Levels to draw for each row to fill: simulated from the circuit when it reads, else the model's.
    private(set) var timingLevels: [String: [Int]]?
    private(set) var showsTiming = false

    var canDrawTiming: Bool { timing != nil && timingLevels != nil }

    func toggleTiming() { showsTiming.toggle() }

    // MARK: Asking about the exercise

    private(set) var followUpQuestion: String?
    private(set) var followUpAnswer: [String]?
    private(set) var isAnsweringFollowUp = false
    /// Bumped to put the cursor in the "Ask about this exercise" field.
    private(set) var askFocusID = 0

    var followUps: [String] { part?.followUps ?? [] }

    func startAsking() {
        mode = .followUp
        solveOnFirstChoice()
        askFocusID += 1
    }

    /// Answers a question about the exercise (a suggestion, or the student's own).
    func ask(_ question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        answerFollowUp(
            heading: trimmed,
            passage: self.question.text,
            context: TextHelpContext.followUp(
                studentQuestion: trimmed,
                exercise: exerciseWithSource,
                partLabel: self.part?.label ?? "",
                partAsks: self.part?.asks ?? "",
                partAnswer: self.part?.answer.text ?? ""
            ),
            languageText: nil
        )
    }

    /// Answers a question about text the student selected (in the question, its
    /// statement, or the explanation), the same way as a typed question.
    func ask(about selection: SelectionAsk) {
        let request = selectionRequest(for: selection)
        answerFollowUp(
            heading: String(localized: "About “\(selection.preview)”"),
            passage: request.passage, context: request.context, languageText: request.languageText
        )
    }

    /// The follow-up request for a selection, with this exercise and its open part.
    func selectionRequest(for selection: SelectionAsk) -> SelectionAskRequest {
        selection.helpRequest(
            exercise: exerciseWithSource,
            partLabel: part?.label ?? "",
            partAsks: part?.asks ?? "",
            partAnswer: part?.answer.text ?? ""
        )
    }

    /// Bumped by each question, so a late answer can't replace a newer one.
    @ObservationIgnored private var followUpID = 0

    private func answerFollowUp(heading: String, passage: String, context: String, languageText: String?) {
        mode = .followUp
        followUpQuestion = heading
        followUpAnswer = nil
        isAnsweringFollowUp = true
        followUpID += 1
        let id = followUpID
        Task { [self] in
            let help = try? await TextHelpProvider.help(
                passage: passage, context: context, image: images.first, languageText: languageText
            )
            guard followUpID == id else { return }
            isAnsweringFollowUp = false
            followUpAnswer = help?.explanation ?? [String(localized: "Couldn’t get an explanation.")]
        }
    }

    // MARK: Graph and figure

    /// The curve already beside the steps (the branches, or a function drawing).
    private var functionCurveIsOnStage: Bool {
        guard case .drawing(let drawing) = solutionFigure else { return false }
        return part?.continuity != nil || drawing.scene.template?.kind == .function
    }

    /// The solution's curve, else a maths function plotted from the question,
    /// else the curve Haiku said would help. The label is the function the
    /// formulas name (g in the fixture, h when the solution wrote h).
    var graph: ExplanationScript.Graph? {
        // The sign table is already the figure. A second curve of one of its
        // rows sits in the steps and a short stage scrolls to hold it.
        if case .table = solutionFigure { return nil }
        // An induction or a sum over the naturals has no curve to explain.
        if curveIsDecorative { return nil }
        // "g'(c) < 0": a curve that rises there contradicts the steps beside it,
        // so it gives way to the sketch that falls.
        let falls = GraphRelevance.statedFall(partText)
        func agrees(_ graph: ExplanationScript.Graph) -> Bool {
            falls.map { GraphRelevance.agrees(graph, falls: $0) } ?? true
        }
        // A curve read from the formulas, with the endpoints and the crossing,
        // beats a model graph whose window hides them in a corner.
        if let local = FunctionPlot.graph(question: question.groupText, subject: solution?.subject, part: part, model: solution?.graph)?.fittedToMarks(),
           local.marks.contains(where: { $0.role == "value" || $0.role == "crossing" }), agrees(local) {
            return local
        }
        if let given = solution?.graph, given.isDrawable, agrees(given.fittedToMarks()) { return given.fittedToMarks() }
        if let local = FunctionPlot.graph(question: question.groupText, subject: solution?.subject, part: part), agrees(local) { return local }
        if let sketch = shapeSketch { return sketch }
        if let plot = visualAid?.plot, agrees(plot) { return plot }
        return nil
    }

    /// The text of this item and part, for deciding whether a curve explains it.
    private var partText: String { GraphRelevance.text(question: question.text, part: part) }

    private var curveIsDecorative: Bool { part != nil && GraphRelevance.isDecorative(partText) }

    /// A derivative's sign or a limit with no formula to plot: the app sketches the shape.
    private var shapeSketch: ExplanationScript.Graph? {
        guard part != nil, FunctionGraph.accepts(subject: solution?.subject),
              !FigureTopic.examPrintsCurve(question.groupText) else { return nil }
        return GraphRelevance.sketch(partText)
    }

    /// The curve drawn beside the steps. Nil when that curve is already the
    /// figure, so the closed form is not plotted a second time.
    var sideGraph: ExplanationScript.Graph? {
        if functionCurveIsOnStage { return nil }
        return graph
    }

    var hasGraph: Bool { sideGraph?.isDrawable == true }

    /// Formulas this part's steps actually use. Another part of the group does not bring its own.
    var formulasAtHand: [ProblemSolution.Formula] {
        guard let solution, mode != .variant else { return [] }
        guard let part else { return [] }
        return solution.formulas(for: part)
    }

    /// Haiku's call: would a graph or a diagram make this clearer? Skipped when
    /// a curve or a drawing is already coming, and never from an evaluation launch.
    private(set) var visualAid: VisualAid?
    private var visualTask: Task<Void, Never>?
    @ObservationIgnored private var visualForAnswer: String?

    private var needsVisualCheck: Bool {
        if evidenceAnswer != nil { return false }
        if curveIsDecorative || shapeSketch != nil { return false }
        if solution?.graph?.isDrawable == true { return false }
        if functionCurveIsOnStage { return false }
        if FunctionPlot.graph(question: question.groupText, subject: solution?.subject, part: part) != nil { return false }
        if FigureTopic.examPrintsCurve(question.groupText) { return false }
        if canDraw, part?.signTable == nil, part?.continuity == nil { return false }
        return part != nil
    }

    private func considerVisual() {
        guard visualAid == nil, visualTask == nil, needsVisualCheck, let part, let solution else { return }
        #if DEBUG
        if skipsVisualCheck { return }
        #endif
        guard !ExplanationProvider.usesMock, AIGateway.hasCredentials() else { return }
        visualTask = Task { [question] in
            let aid = try? await VisualAidProvider.aid(groupText: question.groupText, subject: solution.subject, part: part)
            guard !Task.isCancelled, let aid else { return }
            visualAid = aid
            if aid.kind == .diagram, mode == .solution, canDraw { fetchIllustration() }
        }
    }

    #if DEBUG
    /// Paper runs and the stage check already pay for their own calls.
    private var skipsVisualCheck: Bool {
        if StageCheck.isRunning { return true }
        let flags = [
            "-selfTest", "-stageCheck", "-layoutCheck", "-mathCheck", "-eval", "-evalExam", "-evalPapers",
            "-evalFigures", "-evalTry", "-evalVariants", "-illustrationCheck", "-solve", "-repeat",
        ]
        return ProcessInfo.processInfo.arguments.contains { flags.contains($0) }
    }
    #endif

    func toggleGraph() {
        showsGraph.toggle()
        if showsGraph { chosenFigureTab = .graph } else if chosenFigureTab == .graph { chosenFigureTab = nil }
    }

    // MARK: The figure box (a 3D solid and the graph, one at a time)

    /// What the figure box beside the steps can show.
    enum FigureTab: Hashable { case figure, graph }

    /// The tab the student (or "Draw It" / "Show the graph") picked last.
    private(set) var chosenFigureTab: FigureTab?

    func selectFigureTab(_ tab: FigureTab) { chosenFigureTab = tab }

    /// What is in the box, the figure (a solid) first.
    var figureTabs: [FigureTab] {
        var tabs: [FigureTab] = []
        if solutionFigure != nil || expectsFigure { tabs.append(.figure) }
        if showsGraph, sideGraph != nil { tabs.append(.graph) }
        return tabs
    }

    /// The tab on show: the one picked while it is there, else the figure.
    var activeFigureTab: FigureTab? {
        let tabs = figureTabs
        if let chosenFigureTab, tabs.contains(chosenFigureTab) { return chosenFigureTab }
        return tabs.first
    }

    /// The figure beside the steps is a 3D one (a solid, a circuit, a space figure), or is being drawn as one.
    var figureIs3D: Bool {
        switch solutionFigure {
        case .drawing(let drawing)?: return Figure3DSpec(premade: drawing.scene.premade) != nil
        case .space(let space)?: return Space3DScene(space) != nil
        case .table?: return false
        case nil: return canDraw && illustrationState == .loading && FigureTopic.wants3D(question.groupText)
        }
    }

    /// The figure and the graph share one box of a fixed size: always for a 3D figure, and
    /// whenever there are both.
    var figureIsBoxed: Bool {
        let tabs = figureTabs
        return tabs.count > 1 || (tabs.contains(.figure) && figureIs3D)
    }

    func setParameterValue(_ value: Double) {
        guard let parameter = solution?.graph?.draggableParameter else { return }
        parameterValue = min(parameter.max, max(parameter.min, value))
    }

    func setAreaEnd(_ value: Double) { areaEnd = value }

    func replayCar() { runID += 1 }

    /// The question mentions a figure the model couldn't read.
    var needsFigure: Bool {
        guard solution?.needsFigure == true else { return false }
        return Self.mentionsFigureWord(question.text)
    }

    func describeFigure(_ note: String) {
        figureNote = note
        solution = nil
        load()
    }
}

/// Called with the step after the one being said, so its first words can be made in advance.
/// A struct, not a closure, so a trailing closure on `mascotClicked` is always the narration.
struct StepPreparer {
    let prepare: @MainActor (Int) -> Void
}
