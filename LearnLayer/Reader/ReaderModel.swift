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
        document = newDocument
        fileURL = url
        isAccessingSecurityScope = didStartAccess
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
