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
            model.offerChoices(
                for: equation, sourceFrame: frame, clickPoint: clickPoint,
                backdrop: pdfView.snapshotVisiblePages(liftingOut: equation)
            )
        }
        pdfView.onClick = { [model] in model.dismissChoices() }
        pdfView.onRestOnEquation = { text, context in
            ExplanationProvider.prefetch(equationText: text, context: context)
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
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.fileURL])
    }

    // MARK: Equations

    /// Any click on the page, before it is handled (closes the menu at a click).
    var onClick: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        onClick?()
        let location = convert(event.locationInWindow, from: nil)
        guard let (page, pageIndex, match) = equation(at: location) else {
            super.mouseDown(with: event)
            return
        }
        let equation = Equation(
            page: page, pageIndex: pageIndex, bounds: match.bounds, text: match.text,
            context: EquationDetector.context(around: match.bounds, on: page)
        )
        let clickPoint = topLeftFrame(of: CGRect(origin: location, size: .zero)).origin
        onClickEquation?(equation, topLeftFrame(of: convert(match.bounds, from: page)), clickPoint)
    }

    /// Draws the visible pages into an image, leaving a blank hole where the
    /// lifted equation was. Used as the blurred backdrop while explaining.
    func snapshotVisiblePages(liftingOut equation: Equation) -> NSImage {
        let size = bounds.size
        let pages = visiblePages.map { page in
            (page, convert(page.bounds(for: displayBox), from: page), document?.index(for: page))
        }
        let holeOnPage = equation.boundsOnPage
        let holePageIndex = equation.pageIndex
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
                if index == holePageIndex {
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
        if let (page, _, match) = equation(at: location) {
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
