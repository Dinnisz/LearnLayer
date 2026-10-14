//
//  OpenQuestionLaunch.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit

/// Opens one exam item for screenshots. `-openQuestion <paper> <label>`
/// Paper: bundle resource name (SampleExam) or path to a PDF. Label: question label (2, 2.1, I.1).
enum OpenQuestionLaunch {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-openQuestion") }

    static func runIfRequested(reader: ReaderModel) async {
        guard isRequested else { return }
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-openQuestion"), index + 2 < arguments.count else {
            fputs("openQuestion: pass -openQuestion <paper> <label>\n", stderr)
            return
        }
        let paper = arguments[index + 1]
        let label = arguments[index + 2]
        guard let url = resolvePDF(named: paper) else {
            fputs("openQuestion: can't find PDF \(paper)\n", stderr)
            return
        }
        reader.open(url)
        await pause(0.9)
        guard let document = reader.document else { return }
        var found: (ExamQuestion, PDFPage)?
        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            if let question = QuestionDetector.questions(on: page).first(where: { $0.label == label }) {
                found = (question, page)
                break
            }
        }
        guard let found, let pdfView = reader.pdfView else {
            fputs("openQuestion: label \(label) not found\n", stderr)
            return
        }
        let (question, page) = found
        pdfView.go(to: question.bounds, on: page)
        await pause(0.4)
        let block = Equation(
            page: page, pageIndex: question.pageIndex, bounds: question.bounds, text: question.text, context: ""
        )
        let statement = question.statementBounds.map {
            Equation(page: page, pageIndex: question.pageIndex, bounds: $0, text: "", context: "")
        }
        let pdfReader = pdfView as? ReaderPDFView
        let backdrop = pdfReader?.snapshotVisiblePages(liftingOut: nil)
            ?? NSImage(size: NSSize(width: 1, height: 1))
        let frame = pdfReader?.frameInView(of: block) ?? pdfView.convert(question.bounds, from: page)
        reader.work(on: question, block: block, statement: statement, sourceFrame: frame, backdrop: backdrop)
        NSApp.activate()
        reader.pdfView?.window?.makeKeyAndOrderFront(nil)
    }

    private static func resolvePDF(named paper: String) -> URL? {
        if paper.hasSuffix(".pdf") {
            let url = URL(fileURLWithPath: paper)
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
        if let bundled = Bundle.main.url(forResource: paper, withExtension: "pdf") { return bundled }
        return Bundle.main.url(forResource: paper, withExtension: nil)
    }

    private static func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }
}
#endif
