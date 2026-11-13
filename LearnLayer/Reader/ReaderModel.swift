//
//  ReaderModel.swift
//  LearnLayer
//

import Observation
import PDFKit
import UniformTypeIdentifiers

/// State of the PDF open in one window.
@Observable
final class ReaderModel {
    private(set) var document: PDFDocument?
    private(set) var fileURL: URL?
    private(set) var explanation: ActiveExplanation?
    /// An exam question being worked on; never at the same time as an explanation.
    private(set) var question: ActiveQuestion?
    private(set) var isClosingQuestion = false
    /// Where the current text selection ends, for the small "Ask" button beside it.
    var selectionEnd: CGPoint?
    private(set) var isClosingExplanation = false
    var isImporterPresented = false
    var isOpenErrorPresented = false

    /// Set by `PDFReaderView` so menu commands can drive zoom.
    weak var pdfView: PDFView?

    /// Access to the open file, held while its document is.
    private var access: SecurityScope?
    /// The open PDF's questions read ahead, so a click finds them read (`DocumentPreread`).
    @ObservationIgnored private var preread: DocumentPreread?

    var title: String {
        fileURL?.deletingPathExtension().lastPathComponent ?? "LearnLayer"
    }

    var hasDocument: Bool { document != nil }

    func open(_ url: URL) {
        let scope = SecurityScope(url)
        guard let newDocument = PDFDocument(url: url) else {
            scope.stop()
            isOpenErrorPresented = true
            return
        }
        closeCurrentFile()
        finishClosingExplanation()
        finishClosingQuestion()
        document = newDocument
        fileURL = url
        access = scope
        StudyStore.shared.documentOpened(url)
        let preread = DocumentPreread(url: url)
        self.preread = preread
        // Opening reads nothing, unless a question of this PDF was clicked before.
        if PrereadMemory.wasClicked(url) { preread.start(visible: [0]) }
    }

    /// A question was clicked: this PDF is one to work on. Its questions are read ahead from the clicked page,
    /// the following ones first.
    private func readAhead(fromClickOn page: Int) {
        guard let fileURL else { return }
        PrereadMemory.markClicked(fileURL)
        guard let preread else { return }
        if preread.hasStarted { preread.follow(visible: [page]) } else { preread.start(visible: [page]) }
    }

    /// Opens the explanation for an equation. Only one can be open at a time.
    func explain(
        _ equation: Equation, intent: ExplanationSession.Intent? = nil,
        sourceFrame: CGRect, clickPoint: CGPoint, backdrop: NSImage
    ) {
        finishClosingIfNeeded()
        guard explanation == nil, question == nil else { return }
        let session = ExplanationSession(equation: equation, intent: intent)
        if intent != nil { session.load() }
        explanation = ActiveExplanation(
            equation: equation,
            session: session,
            sourceFrame: sourceFrame,
            clickPoint: clickPoint,
            backdrop: backdrop
        )
        isClosingExplanation = false
    }

    /// Opens a clicked exam question. Nothing is solved until the student chooses.
    func work(on examQuestion: ExamQuestion, block: Equation, statement: Equation? = nil, sourceFrame: CGRect, backdrop: NSImage) {
        finishClosingIfNeeded()
        guard explanation == nil, question == nil else { return }
        // The question's page, the page before when the statement starts
        // there, and the pages of the figures and documents it names, each
        // cropped to what the question needs.
        let pages = QuestionPages.pages(for: examQuestion, on: block.page)
        readAhead(fromClickOn: examQuestion.pageIndex)
        let session = QuestionSession(
            question: examQuestion,
            images: QuestionImageCache.modelImages(for: examQuestion, on: block.page, pages: pages),
            timing: TimingDetector.diagram(on: block.page, near: examQuestion.bounds),
            sendsMaterial: QuestionPages.sendsMaterial(pages, for: examQuestion),
            passageLines: Passage.lines(of: pages)
        )
        let standing = MemoryStore.shared.standingInstructions()
        if PedagogicalFloor.requestsFullReveal(examQuestion.groupText + "\n" + examQuestion.text, standing: standing) {
            session.choose(.solution)
        }
        MemoryStore.shared.record(QuestionRecord(
            text: examQuestion.text,
            documentName: block.page.document?.documentURL?.lastPathComponent,
            page: examQuestion.pageIndex,
            concepts: [ConceptSlug.make(examQuestion.text)],
            kind: .exercise,
            language: AISettings.studentLanguage,
            explanationJSON: nil,
            area: ConceptSlug.area(StudyStore.shared.currentSubject ?? "")
        ))
        session.openQuietly()
        question = ActiveQuestion(session: session, sourceFrame: sourceFrame, block: block, backdrop: backdrop)
        if let statement, let pdfView = pdfView as? ReaderPDFView {
            question?.statement = statement
            question?.statementFrame = pdfView.frameInView(of: statement)
        }
        isClosingQuestion = false
        NotchPillController.shared.island.question = session
    }

    func askAboutSelection() {
        selectionEnd = nil
        (pdfView as? ReaderPDFView)?.askAboutSelection()
    }

    /// Opens a selected passage with its own choices.
    func ask(about passage: Equation, sourceFrame: CGRect, backdrop: NSImage) {
        finishClosingIfNeeded()
        guard explanation == nil, question == nil else { return }
        let session = SelectionSession(
            passage: passage.text, context: passage.context, image: PageImage.jpeg(of: passage.boundsOnPage, on: passage.page)
        )
        question = ActiveQuestion(session: session, sourceFrame: sourceFrame, block: passage, backdrop: backdrop)
        isClosingQuestion = false
    }

    /// The window was resized, zoomed or scrolled: move what's on screen to
    /// where its text now is. The dimmed page behind is redrawn a moment
    /// later, once the change settles.
    func reader(didChangeGeometry pdfView: ReaderPDFView, settled: Bool) {
        if settled, let document { preread?.follow(visible: pdfView.visiblePages.map { document.index(for: $0) }) }
        if let current = explanation {
            explanation?.sourceFrame = pdfView.frameInView(of: current.equation)
            if settled { explanation?.backdrop = pdfView.snapshotVisiblePages(liftingOut: current.equation) }
        }
        if let current = question, let block = current.block {
            question?.sourceFrame = pdfView.frameInView(of: block)
            if let statement = current.statement { question?.statementFrame = pdfView.frameInView(of: statement) }
            if settled {
                question?.backdrop = pdfView.snapshotVisiblePages(liftingOut: nil)
            }
        }
    }

    /// A click while the last explanation is still fading out opens the new one at once.
    private func finishClosingIfNeeded() {
        if isClosingExplanation { finishClosingExplanation() }
        if isClosingQuestion { finishClosingQuestion() }
    }

    func requestCloseQuestion() {
        guard question != nil else { return }
        isClosingQuestion = true
    }

    func finishClosingQuestion() {
        if let session = question?.session as? QuestionSession, let block = question?.block { remember(session, block: block) }
        if NotchPillController.shared.island.question === question?.session as? QuestionSession {
            NotchPillController.shared.island.question = nil
        }
        question = nil
        isClosingQuestion = false
    }

    func requestCloseExplanation() {
        guard explanation != nil else { return }
        isClosingExplanation = true
    }

    func finishClosingExplanation() {
        if let explanation { remember(explanation.session) }
        explanation = nil
        isClosingExplanation = false
    }

    /// Every equation explained becomes a review card, and the first one
    /// names the PDF's subject.
    private func remember(_ session: ExplanationSession) {
        guard let script = session.script, let documentName = fileURL?.lastPathComponent else { return }
        let store = StudyStore.shared
        if let subject = script.subject { store.noteSubject(subject, forDocument: documentName) }
        store.recordExplanation(
            of: script, equationText: session.equation.text, image: session.equation.image, documentName: documentName,
            pageIndex: session.equation.pageIndex,
            usedHint: session.usedHint, answeredCorrectly: session.answeredCorrectly || session.intent != .tryIt
        )
    }

    /// An exam question the student worked on becomes a review card.
    private func remember(_ session: QuestionSession, block: Equation) {
        guard let grade = session.reviewGrade, let solution = session.solution, let part = session.part,
              let documentName = fileURL?.lastPathComponent else { return }
        let store = StudyStore.shared
        store.noteSubject(solution.subject, forDocument: documentName)
        store.recordQuestion(
            label: session.question.label, statement: String(session.question.text.prefix(400)), solution: part,
            subject: solution.subject, topic: part.topic, image: block.image, documentName: documentName,
            pageIndex: session.question.pageIndex, grade: grade
        )
    }

    /// Opens the PDF a review card came from, at its question or page.
    /// False when the file can't be reached any more.
    @discardableResult
    func show(_ card: ReviewCard) -> Bool {
        if fileURL?.lastPathComponent != card.documentName {
            guard let url = StudyStore.shared.documentURL(named: card.documentName) else { return false }
            open(url)
            guard fileURL == url else { return false }
        }
        Task { [weak self] in
            // A newly opened PDF needs a moment for its view to appear.
            for _ in 0..<10 {
                if let pdfView = self?.pdfView, let page = pdfView.document?.page(at: card.pageIndex) {
                    pdfView.window?.makeKeyAndOrderFront(nil)
                    if let label = card.questionLabel,
                       let question = QuestionDetector.questions(on: page).first(where: { $0.label == label }) {
                        pdfView.go(to: question.bounds, on: page)
                        pdfView.setCurrentSelection(page.selection(for: question.labelBounds), animate: true)
                    } else {
                        pdfView.go(to: page)
                    }
                    return
                }
                try? await Task.sleep(for: .seconds(0.15))
            }
        }
        return true
    }

    /// Whether `show(_:)` can reach the card's PDF.
    func canShow(_ card: ReviewCard) -> Bool {
        fileURL?.lastPathComponent == card.documentName || StudyStore.shared.documentURL(named: card.documentName) != nil
    }

    func zoomIn() { pdfView?.zoomIn(nil) }

    func zoomOut() { pdfView?.zoomOut(nil) }

    func zoomToFit() { pdfView?.autoScales = true }

    nonisolated static func isPDF(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) ?? false
    }

    /// The window closed: its PDF is no longer read ahead.
    func windowClosed() {
        preread?.cancel()
        preread = nil
    }

    private func closeCurrentFile() {
        preread?.cancel()
        preread = nil
        access?.stop()
        access = nil
    }
}
