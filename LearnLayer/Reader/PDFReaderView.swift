//
//  PDFReaderView.swift
//  LearnLayer
//

import PDFKit
import SwiftUI

/// PDFKit view with continuous scrolling, pinch to zoom and PDF drops.
struct PDFReaderView: NSViewRepresentable {
    let model: ReaderModel

    func makeNSView(context: Context) -> DropAcceptingPDFView {
        let pdfView = DropAcceptingPDFView()
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.autoScales = true
        pdfView.backgroundColor = .windowBackgroundColor
        pdfView.onDropPDF = { [model] url in model.open(url) }
        model.pdfView = pdfView
        return pdfView
    }

    func updateNSView(_ pdfView: DropAcceptingPDFView, context: Context) {
        guard pdfView.document !== model.document else { return }
        pdfView.document = model.document
        pdfView.autoScales = true
    }
}

/// Accepts a PDF dropped from Finder. Covering the whole window with this view
/// means drops work the same whether or not a document is open.
final class DropAcceptingPDFView: PDFView {
    var onDropPDF: ((URL) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.fileURL])
    }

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
