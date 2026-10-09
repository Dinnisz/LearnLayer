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
    /// The menu offered at a click on an equation, before anything else appears.
    private(set) var pendingChoice: PendingChoice?
    private(set) var isClosingExplanation = false
    var isImporterPresented = false
    var isOpenErrorPresented = false

    /// Set by `PDFReaderView` so menu commands can drive zoom.
    weak var pdfView: PDFView?

    private var isAccessingSecurityScope = false

    var title: String {
        fileURL?.deletingPathExtension().lastPathComponent ?? "LearnLayer"
    }

    var hasDocument: Bool { document != nil }

    func open(_ url: URL) {
        let didStartAccess = url.startAccessingSecurityScopedResource()
        guard let newDocument = PDFDocument(url: url) else {
            if didStartAccess { url.stopAccessingSecurityScopedResource() }
            isOpenErrorPresented = true
            return
        }
        closeCurrentFile()
        pendingChoice = nil
        finishClosingExplanation()
        document = newDocument
        fileURL = url
        StudyStore.shared.documentOpened(named: url.lastPathComponent)
        isAccessingSecurityScope = didStartAccess
    }

    /// A click on an equation offers Explain · Graph · Let me try at the
    /// cursor. Nothing else happens until the student picks one.
    func offerChoices(for equation: Equation, sourceFrame: CGRect, clickPoint: CGPoint, backdrop: NSImage) {
        guard explanation == nil else { return }
        pendingChoice = PendingChoice(equation: equation, sourceFrame: sourceFrame, clickPoint: clickPoint, backdrop: backdrop)
    }

    func dismissChoices() { pendingChoice = nil }

    func choose(_ intent: ExplanationSession.Intent) {
        guard let choice = pendingChoice else { return }
        pendingChoice = nil
        explain(choice.equation, intent: intent, sourceFrame: choice.sourceFrame, clickPoint: choice.clickPoint, backdrop: choice.backdrop)
    }

    /// Opens the explanation for an equation. Only one can be open at a time.
    func explain(
        _ equation: Equation, intent: ExplanationSession.Intent = .explain,
        sourceFrame: CGRect, clickPoint: CGPoint, backdrop: NSImage
    ) {
        guard explanation == nil else { return }
        let session = ExplanationSession(equation: equation, intent: intent)
        session.load()
        explanation = ActiveExplanation(
            equation: equation,
            session: session,
            sourceFrame: sourceFrame,
            clickPoint: clickPoint,
            backdrop: backdrop
        )
        isClosingExplanation = false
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

    func zoomIn() { pdfView?.zoomIn(nil) }

    func zoomOut() { pdfView?.zoomOut(nil) }

    func zoomToFit() { pdfView?.autoScales = true }

    nonisolated static func isPDF(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) ?? false
    }

    private func closeCurrentFile() {
        if isAccessingSecurityScope, let fileURL {
            fileURL.stopAccessingSecurityScopedResource()
        }
        isAccessingSecurityScope = false
    }
}

/// An equation the student clicked, waiting for them to pick what they want.
struct PendingChoice {
    let id = UUID()
    let equation: Equation
    let sourceFrame: CGRect
    let clickPoint: CGPoint
    let backdrop: NSImage
}
