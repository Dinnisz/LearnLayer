//
//  PDFReaderView.swift
//  LearnLayer
//

import PDFKit
import SwiftUI

/// PDFKit view with continuous scrolling, pinch to zoom, PDF drops and
/// clickable equations.
struct PDFReaderView: NSViewRepresentable {
    let model: ReaderModel

    func makeNSView(context: Context) -> ReaderPDFView {
        let pdfView = ReaderPDFView()
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.autoScales = true
        pdfView.backgroundColor = .windowBackgroundColor
        pdfView.onDropPDF = { [model] url in model.open(url) }
        pdfView.onClickEquation = { [model, unowned pdfView] equation, frame, clickPoint in
            model.explain(
                equation, sourceFrame: frame, clickPoint: clickPoint,
                backdrop: pdfView.snapshotVisiblePages(liftingOut: equation)
            )
        }
        pdfView.onClickQuestion = { [model, unowned pdfView] question, page, frame in
            let block = Equation(page: page, pageIndex: question.pageIndex, bounds: question.bounds, text: question.text, context: "")
            // A part lifts its group's statement with it ("(2) Determine…" above "(a)").
            let statement = question.statementBounds.map {
                Equation(page: page, pageIndex: question.pageIndex, bounds: $0, text: "", context: "")
            }
            model.work(
                on: question, block: block, statement: statement, sourceFrame: frame,
                // The question flies to the stage: the page behind keeps its text.
                backdrop: pdfView.snapshotVisiblePages(liftingOut: nil)
            )
        }
        pdfView.onSelectionEnd = { [model] point in model.selectionEnd = point }
        pdfView.onAskAboutPassage = { [model, unowned pdfView] passage, frame in
            model.ask(about: passage, sourceFrame: frame, backdrop: pdfView.snapshotVisiblePages(liftingOut: nil))
        }
        pdfView.onExplainSelection = { [model, unowned pdfView] equation, frame, point in
            model.explain(
                equation, intent: .explain, sourceFrame: frame, clickPoint: point,
                backdrop: pdfView.snapshotVisiblePages(liftingOut: equation)
            )
        }
        pdfView.onRestOnEquation = { text, context in
            ExplanationProvider.prefetch(equationText: text, context: context)
        }
        pdfView.onGeometryChange = { [model, unowned pdfView] settled in
            model.reader(didChangeGeometry: pdfView, settled: settled)
        }
        model.pdfView = pdfView
        return pdfView
    }

    func updateNSView(_ pdfView: ReaderPDFView, context: Context) {
        guard pdfView.document !== model.document else { return }
        pdfView.document = model.document
        pdfView.autoScales = true
    }
}

final class ReaderPDFView: PDFView {
    var onDropPDF: ((URL) -> Void)?
    /// Called with the clicked equation, its frame and the click point in this view (origin top-left).
    var onClickEquation: ((Equation, CGRect, CGPoint) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
        observeGeometry()
    }

    // MARK: Following resizes, zoom and scrolling

    /// Called as the visible page moves (`false`), and once it settles (`true`).
    var onGeometryChange: ((Bool) -> Void)?
    private var settleTimer: Timer?

    private func observeGeometry() {
        NotificationCenter.default.addObserver(self, selector: #selector(geometryChanged), name: .PDFViewScaleChanged, object: self)
        postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(geometryChanged), name: NSView.frameDidChangeNotification, object: self)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // A reader is opened for a document, never brought back at launch from the last session.
        window?.isRestorable = false
        // Scrolling moves the clip view's bounds.
        if let clip = documentView?.enclosingScrollView?.contentView {
            clip.postsBoundsChangedNotifications = true
            NotificationCenter.default.removeObserver(self, name: NSView.boundsDidChangeNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(geometryChanged), name: NSView.boundsDidChangeNotification, object: clip)
        }
    }

    @objc private func geometryChanged() {
        onGeometryChange?(false)
        settleTimer?.invalidate()
        settleTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.onGeometryChange?(true) }
        }
    }

    /// Where a piece of a page sits in this view now (origin top-left).
    func frameInView(of equation: Equation) -> CGRect {
        topLeftFrame(of: convert(equation.boundsOnPage, from: equation.page))
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.fileURL])
    }

    // MARK: Equations

    /// A click on an exam question's label: the question, its page, and its frame in this view (origin top-left).
    var onClickQuestion: ((ExamQuestion, PDFPage, CGRect) -> Void)?

    /// Where a text selection ends (origin top-left), or nil when there is none.
    var onSelectionEnd: ((CGPoint?) -> Void)?

    private func reportSelection() {
        guard let selection = currentSelection, let page = selection.pages.last,
              let text = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines), text.count >= 2
        else {
            onSelectionEnd?(nil)
            return
        }
        let end = topLeftFrame(of: convert(selection.bounds(for: page), from: page))
        onSelectionEnd?(CGPoint(x: end.maxX, y: end.maxY))
    }

    /// Asks about the current selection, as the "Ask" button beside it does.
    func askAboutSelection() {
        menuLocation = convert(window?.mouseLocationOutsideOfEventStream ?? .zero, from: nil)
        explainSelection()
    }

    /// "Ask About This" on a single line of maths: it, its frame and where the menu opened.
    var onExplainSelection: ((Equation, CGRect, CGPoint) -> Void)?
    /// "Ask About This" on any other passage: it (as white ink), its frame in this view.
    var onAskAboutPassage: ((Equation, CGRect) -> Void)?
    private var menuLocation: CGPoint = .zero

    // MARK: Explaining a selected step

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        guard let text = currentSelection?.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return menu
        }
        menuLocation = convert(event.locationInWindow, from: nil)
        let item = NSMenuItem(title: String(localized: "Ask About This"), action: #selector(explainSelection), keyEquivalent: "")
        item.target = self
        menu.insertItem(item, at: 0)
        menu.insertItem(.separator(), at: 1)
        return menu
    }

    /// Treats the selected lines like a clicked equation, with the lines above
    /// as context, so the tutor explains why this step follows.
    @objc private func explainSelection() {
        guard let document, let selection = currentSelection, let page = selection.pages.first,
              let text = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty
        else { return }
        let bounds = selection.bounds(for: page).insetBy(dx: -6, dy: -4).intersection(page.bounds(for: .mediaBox))
        let isOneLineOfMaths = !text.contains("\n") && EquationDetector.looksLikeMath(text, attributed: selection.attributedString)
        guard isOneLineOfMaths else {
            // Prose or several lines: it stays in place, with the passage choices.
            // A long drag is cut to what a selection may send.
            let normalized = TextNormalizer.normalize(text)
            let passage = Equation(
                page: page, pageIndex: document.index(for: page), bounds: bounds,
                text: SelectionAsk(normalized, source: .statement)?.text ?? normalized,
                context: EquationDetector.context(around: bounds, on: page)
            )
            clearSelection()
            onAskAboutPassage?(passage, topLeftFrame(of: convert(bounds, from: page)))
            return
        }
        let context = "The student selected this step of a worked solution and wants to know why it follows "
            + "from the lines before it.\n" + EquationDetector.context(around: bounds, on: page)
        let equation = Equation(
            page: page, pageIndex: document.index(for: page), bounds: bounds,
            text: TextNormalizer.normalize(text), context: context
        )
        clearSelection()
        onSelectionEnd?(nil)
        let point = topLeftFrame(of: CGRect(origin: menuLocation, size: .zero)).origin
        onExplainSelection?(equation, topLeftFrame(of: convert(bounds, from: page)), point)
    }

    /// Opens the equation under a page point the same way a click does.
    /// The self-test uses this when the scripted click misses the line.
    func openEquation(at pointOnPage: CGPoint, on page: PDFPage) -> Bool {
        guard let match = EquationDetector.equation(at: pointOnPage, on: page) else { return false }
        let equation = Equation(
            page: page, pageIndex: document?.index(for: page) ?? 0, bounds: match.bounds, text: match.text,
            context: EquationDetector.context(around: match.bounds, on: page)
        )
        let frame = topLeftFrame(of: convert(match.bounds, from: page))
        let click = topLeftFrame(of: CGRect(origin: convert(pointOnPage, from: page), size: .zero)).origin
        onClickEquation?(equation, frame, click)
        return true
    }

    override func mouseDown(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        if let (page, question) = examQuestion(at: location) {
            onClickQuestion?(question, page, topLeftFrame(of: convert(question.bounds, from: page)))
            return
        }
        guard let (page, pageIndex, match) = equation(at: location) else {
            super.mouseDown(with: event)
            // The click may have made (or cleared) a text selection.
            reportSelection()
            return
        }
        // A press on a line of maths is a click only if it stays a click: a drag over it selects
        // text as it does anywhere else, so every PDF can be highlighted, maths lines included.
        // PDFView tracks the whole press inside `super.mouseDown`.
        super.mouseDown(with: event)
        let release = window?.mouseLocationOutsideOfEventStream ?? event.locationInWindow
        let moved = hypot(release.x - event.locationInWindow.x, release.y - event.locationInWindow.y)
        let selected = currentSelection?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard Self.isPlainClick(moved: Double(moved), clickCount: event.clickCount, selection: selected) else {
            reportSelection()
            return
        }
        clearSelection()
        reportSelection()
        let equation = Equation(
            page: page, pageIndex: pageIndex, bounds: match.bounds, text: match.text,
            context: EquationDetector.context(around: match.bounds, on: page)
        )
        let clickPoint = topLeftFrame(of: CGRect(origin: location, size: .zero)).origin
        onClickEquation?(equation, topLeftFrame(of: convert(match.bounds, from: page)), clickPoint)
    }

    /// A press that opens the equation under it: it barely moved, is a single click, and made no selection.
    static func isPlainClick(moved: Double, clickCount: Int, selection: String) -> Bool {
        moved < 4 && clickCount <= 1 && selection.isEmpty
    }

    /// Draws the visible pages into an image, leaving a blank hole where the
    /// lifted equation was. Used as the blurred backdrop while explaining.
    func snapshotVisiblePages(liftingOut equation: Equation?) -> NSImage {
        let size = bounds.size
        let pages = visiblePages.map { page in
            (page, convert(page.bounds(for: displayBox), from: page), document?.index(for: page))
        }
        let holeOnPage = equation?.boundsOnPage
        let holePageIndex = equation?.pageIndex
        let flipped = isFlipped
        return NSImage(size: size, flipped: flipped) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(NSColor.windowBackgroundColor.cgColor)
            context.fill(CGRect(origin: .zero, size: size))
            for (page, frame, index) in pages {
                let mediaBox = page.bounds(for: .mediaBox)
                context.saveGState()
                if flipped {
                    context.translateBy(x: frame.minX, y: frame.maxY)
                    context.scaleBy(x: frame.width / mediaBox.width, y: -frame.height / mediaBox.height)
                } else {
                    context.translateBy(x: frame.minX, y: frame.minY)
                    context.scaleBy(x: frame.width / mediaBox.width, y: frame.height / mediaBox.height)
                }
                context.translateBy(x: -mediaBox.minX, y: -mediaBox.minY)
                context.setFillColor(.white)
                context.fill(mediaBox)
                page.draw(with: .mediaBox, to: context)
                if let holeOnPage, index == holePageIndex {
                    context.setFillColor(.white)
                    context.fill(holeOnPage)
                }
                context.restoreGState()
            }
            return true
        }
    }

    override func mouseMoved(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        if examQuestion(at: location) != nil {
            NSCursor.pointingHand.set()
        } else if let (page, _, match) = equation(at: location) {
            NSCursor.pointingHand.set()
            scheduleHover(on: match, page: page)
        } else {
            hoverTimer?.invalidate()
            hoveredBounds = nil
            super.mouseMoved(with: event)
        }
    }

    /// Called once the pointer has rested on an equation for a moment, with its text and context.
    var onRestOnEquation: ((String, String) -> Void)?
    private var hoverTimer: Timer?
    private var hoveredBounds: CGRect?

    private func scheduleHover(on match: EquationDetector.Match, page: PDFPage) {
        guard hoveredBounds != match.bounds else { return }
        hoveredBounds = match.bounds
        hoverTimer?.invalidate()
        hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.hoveredBounds == match.bounds else { return }
                self.onRestOnEquation?(match.text, EquationDetector.context(around: match.bounds, on: page))
            }
        }
    }

    private func examQuestion(at location: CGPoint) -> (PDFPage, ExamQuestion)? {
        guard let page = page(for: location, nearest: false),
              let question = QuestionDetector.question(labelAt: convert(location, to: page), on: page)
        else { return nil }
        return (page, question)
    }

    private func equation(at location: CGPoint) -> (PDFPage, Int, EquationDetector.Match)? {
        guard let document, let page = page(for: location, nearest: false),
              let match = EquationDetector.equation(at: convert(location, to: page), on: page)
        else { return nil }
        return (page, document.index(for: page), match)
    }

    private func topLeftFrame(of rect: CGRect) -> CGRect {
        guard !isFlipped else { return rect }
        return CGRect(x: rect.minX, y: bounds.height - rect.maxY, width: rect.width, height: rect.height)
    }

    // MARK: Dropping a PDF

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        droppedPDF(in: sender) == nil ? super.draggingEntered(sender) : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        droppedPDF(in: sender) == nil ? super.draggingUpdated(sender) : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = droppedPDF(in: sender) else {
            return super.performDragOperation(sender)
        }
        onDropPDF?(url)
        return true
    }

    private func droppedPDF(in sender: NSDraggingInfo) -> URL? {
        let urls = sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL]
        return urls?.first(where: ReaderModel.isPDF)
    }
}
