//
//  TimeRead.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit

/// Debug-only: times the reading a ⌥-click on a PDF question runs, step by step, with no window and no click.
/// The question is found on its page as a click finds it (`PDFQuestionRead.make`, the page placed at 1 point per
/// unit), then read by the session's own `readPicture` (Pix2Text, then the cloud's fast reading and its cache),
/// with the acceptance the panel uses. Each label is read twice: cold, then warm. Launch with:
///   -timeRead <pdf path> <label> [<label>...]
///   -timeReadNoCache     neither the fast-questions cache nor the Mac's in-memory readings are used
///   -timeReadLocalOnly   no cloud call (only the Mac's reading)
///   -timeReadCloudOnly   no reading on the Mac (only the cloud's), to check the cloud's fallback
///   -timeReadClicks <page>  a ⌥-click at several points of each part of that page: point → part chosen
///   -timeReadScreen <png> <x,y>...  a ⌥-click's own path on a screenshot of the whole main display (2× pixels):
///                        Vision's lines, the page placed, the point brought back to it → part chosen, with timings
///   -timeReadPrefetch    first read the PDF ahead as opening it does (`DocumentPreread`), then time the labels
///                        (each should be a cache hit)
///   -costCap <dollars>   this launch stops spending once it has spent that
/// Environment: LL_EVAL_KEY, the OpenRouter key; unset, the Keychain item.
enum TimeRead {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-timeRead") }

    /// The path and labels after `-timeRead`, up to the next flag.
    static func request(in arguments: [String]) -> (path: String, labels: [String])? {
        guard let index = arguments.firstIndex(of: "-timeRead") else { return nil }
        let values = arguments[(index + 1)...].prefix { !$0.hasPrefix("-") }
        guard let path = values.first, values.count >= 2 else { return nil }
        // «-timeRead <pdf> clicks -timeReadClicks <page>»: no label to time.
        return (path, Array(values.dropFirst()))
    }

    static func run() async {
        setvbuf(stdout, nil, _IONBF, 0)
        let arguments = ProcessInfo.processInfo.arguments
        guard let parsed = request(in: arguments) else {
            DebugExit.finish("-timeRead: pass -timeRead <pdf path> <label> [<label>...]")
        }
        let path = parsed.path, labels = parsed.labels
        guard let document = PDFDocument(url: URL(fileURLWithPath: (path as NSString).expandingTildeInPath)) else {
            DebugExit.finish("-timeRead: can't open \(path)")
        }
        if let index = arguments.firstIndex(of: "-costCap"), index + 1 < arguments.count, let cap = Double(arguments[index + 1]) {
            OpenRouterClient.costCap = cap
        }
        let envKey = ProcessInfo.processInfo.environment["LL_EVAL_KEY"].flatMap { $0.isEmpty ? nil : $0 }
        if let key = envKey ?? KeychainStore.openRouterKey, !key.isEmpty {
            OpenRouterClient.transportOverride = AITransport(
                url: URL(string: "https://openrouter.ai/api/v1/chat/completions")!, bearer: key, kind: .local
            )
        }
        let noCache = arguments.contains("-timeReadNoCache")
        if noCache {
            FastTranscription.bypassesCache = true
            LocalQuestionReader.bypassesCache = true
        }
        if arguments.contains("-timeReadLocalOnly") { FastTranscription.isEnabled = false }
        if arguments.contains("-timeReadCloudOnly") { LocalQuestionReader.isEnabled = false }
        print("timeRead: \(path) · local reader \(LocalQuestionReader.isEnabled && FormulaReader.isAvailable ? "on" : "off") · cloud \(FastTranscription.isAvailable ? FastTranscription.model : "off") · cache \(noCache ? "bypassed" : "used")")
        if arguments.contains("-timeReadPrefetch") {
            await prefetch(document, firstLabel: labels[0])
        }
        if let index = arguments.firstIndex(of: "-timeReadPlace"), index + 1 < arguments.count, let number = Int(arguments[index + 1]) {
            timePlace(document, pageIndex: number - 1)
        }
        if let index = arguments.firstIndex(of: "-timeReadClicks"), index + 1 < arguments.count, let number = Int(arguments[index + 1]) {
            clicks(document, pageIndex: number - 1)
        }
        if let index = arguments.firstIndex(of: "-timeReadScreen"), index + 1 < arguments.count {
            let points = arguments[(index + 2)...].prefix { !$0.hasPrefix("-") }
            screen(arguments[index + 1], points: Array(points), in: document)
        }
        for label in labels where label != "clicks" {
            for pass in ["cold", "warm"] {
                await time(label, pass: pass, in: document)
            }
        }
        DebugExit.finish(String(format: "timeRead done: $%.5f spent by this launch (as reported)", OpenRouterClient.spentThisRun))
    }

    /// `-timeReadPrefetch`: the reading ahead a PDF gets when it is opened (`DocumentPreread`), from the first label's
    /// page, run to its end before the labels are timed.
    private static func prefetch(_ document: PDFDocument, firstLabel: String) async {
        guard let url = document.documentURL else { return }
        let visible = find(firstLabel, in: document).map { document.index(for: $0.page) } ?? 0
        let start = Date()
        let preread = DocumentPreread(url: url)
        preread.start(visible: [visible])
        let report = await preread.finished()
        print(String(
            format: "[prefetch] %@ · %ld pages, %@ · %ld items read (%ld accepted, %ld already cached) · %ld cloud calls · $%.5f%@",
            ms(since: start), report.pageCount, report.scope.map { $0 == .document ? "whole document" : "visible page ± \(PrereadPlan.neighbours)" } ?? "not run",
            report.items, report.accepted, report.cached, report.cloudCalls, report.cost, report.stoppedByBudget ? " · stopped by the budget" : ""
        ))
    }

    /// `-timeReadPlace <page>`: how long placing that page under a click takes (`PDFFigureSource.place`, every page of
    /// the PDF searched), from its own lines as the Mac would read them off a screen at 1.4 points per unit.
    private static func timePlace(_ document: PDFDocument, pageIndex: Int) {
        guard let page = document.page(at: pageIndex), let whole = page.selection(for: page.bounds(for: .mediaBox)) else { return }
        let height = page.bounds(for: .mediaBox).height
        let lines = whole.selectionsByLine().compactMap { line -> QuestionLocator.Line? in
            let rect = line.bounds(for: page), text = line.string ?? ""
            guard rect.width > 8, !text.isEmpty else { return nil }
            let screen = CGRect(x: 100 + rect.minX * 1.4, y: 80 + (height - rect.maxY) * 1.4, width: rect.width * 1.4, height: rect.height * 1.4)
            return QuestionLocator.Line(text: text, rect: screen)
        }
        for pass in ["cold", "warm"] {
            let start = Date()
            let placement = PDFFigureSource.place(lines: lines, in: document)
            print("[place \(pass)] \(ms(since: start)) · \(lines.count) lines · page \(placement.map { document.index(for: $0.page) + 1 } ?? -1) · anchors \(placement?.anchors ?? 0) · residual \(placement.map { String(format: "%.2f", $0.residual) } ?? "-")")
        }
    }

    /// `-timeReadClicks <page>`: a ⌥-click on each part of that page, at its label, the middle of its words, just past
    /// the end of its line, a fraction's top and bottom rows, and the gap beside it, sent the way a click on a screen is
    /// (the page's own lines at 1.4 points per unit, placed, the point brought back to the page). Prints point → part.
    private static func clicks(_ document: PDFDocument, pageIndex: Int) {
        guard let page = document.page(at: pageIndex), let whole = page.selection(for: page.bounds(for: .mediaBox)) else { return }
        let height = page.bounds(for: .mediaBox).height
        func screen(_ point: CGPoint) -> CGPoint { CGPoint(x: 100 + point.x * 1.4, y: 80 + (height - point.y) * 1.4) }
        let lines = whole.selectionsByLine().compactMap { line -> QuestionLocator.Line? in
            let rect = line.bounds(for: page), text = line.string ?? ""
            guard rect.width > 8, !text.isEmpty else { return nil }
            return QuestionLocator.Line(text: text, rect: CGRect(origin: screen(CGPoint(x: rect.minX, y: rect.maxY)), size: CGSize(width: rect.width * 1.4, height: rect.height * 1.4)))
        }
        let all = QuestionDetector.questions(on: page)
        let parts = all.filter { $0.label != $0.group }
        let typical = PDFQuestionRead.typicalLabelHeight(all)
        let pageLines = PDFQuestionRead.pageLines(on: page)
        var wrong = 0, total = 0
        print("clicks: page \(pageIndex + 1) · \(parts.count) parts")
        for part in parts {
            let label = PDFQuestionRead.lineBox(part.labelBounds, typical: typical)
            let area = PDFQuestionRead.questionArea(of: part, among: all, on: page)
            let words = pageLines.filter { area.contains(CGPoint(x: $0.midX, y: $0.midY)) }.reduce(label) { $0.union($1) }
            let others = all.filter { $0.label != part.label && $0.label != $0.group }.map { PDFQuestionRead.lineBox($0.labelBounds, typical: typical) }
            let besideRight = others.filter { $0.minX > label.maxX + 40 && abs($0.midY - label.midY) < typical * 2.5 }.map(\.minX).min()
            var points: [(String, CGPoint)] = [
                ("label", CGPoint(x: label.minX + 2, y: label.midY)),
                ("formula middle", CGPoint(x: (label.maxX + words.maxX) / 2, y: label.midY)),
                ("end of line +8", CGPoint(x: words.maxX + 8, y: label.midY)),
                ("row top", CGPoint(x: (label.maxX + words.maxX) / 2, y: min(words.maxY, area.maxY) - 1.5)),
                ("row bottom", CGPoint(x: (label.maxX + words.maxX) / 2, y: max(words.minY, area.minY) + 1.5)),
            ]
            if let right = besideRight {
                // The gap between the columns: its nearer third to this part.
                points.append(("gap, nearer third", CGPoint(x: words.maxX + (right - words.maxX) / 3, y: label.midY)))
            }
            if let left = others.filter({ $0.maxX < label.minX - 40 && abs($0.midY - label.midY) < typical * 2.5 }).max(by: { $0.minX < $1.minX }) {
                // From the right column, the gap's third nearer this part's label.
                let leftWords = pageLines.filter { $0.minX >= left.minX - 1 && $0.maxX < label.minX - 10 && abs($0.midY - left.midY) < typical }.map(\.maxX).max() ?? left.maxX
                points.append(("gap, nearer third", CGPoint(x: label.minX - (label.minX - leftWords) / 3, y: label.midY)))
            }
            for (name, point) in points {
                total += 1
                let read = PDFQuestionRead.read(lines: lines, at: screen(point), in: document)
                let chosen = read?.exam.label ?? "none"
                let ok = chosen == part.label
                if !ok { wrong += 1 }
                print(String(format: "click %@ · %@ (%.0f, %.0f) → %@%@", part.label, name, point.x, point.y, chosen, ok ? "" : "  ✗"))
            }
        }
        print("clicks: \(total - wrong)/\(total) on the part clicked")
    }

    /// `-timeReadScreen`: the screenshot read as `AnywhereController.pdfQuestion` reads a window's picture.
    private static func screen(_ path: String, points: [String], in document: PDFDocument) {
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard let image = ScreenGrab.decodedPicture(at: url) else { print("screen: can't read \(path)"); return }
        let size = CGSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)
        var start = Date()
        let lines = QuestionLocator.readLines(QuestionLocator.opaque(image), size: size, accurate: false)
        print("screen: \(lines.count) lines read in \(ms(since: start))")
        start = Date()
        guard let placement = PDFFigureSource.place(lines: lines, in: document) else { print("screen: not placed (\(PDFFigureSource.diagnostic))"); return }
        print(String(format: "screen: placed page %d in %@ · residual %.2f · anchors %d · %.3f units/pt", document.index(for: placement.page) + 1, ms(since: start), placement.residual, placement.anchors, placement.pageUnitsPerPoint))
        for text in points {
            let parts = text.split(separator: ",").compactMap { Double($0) }
            guard parts.count == 2 else { continue }
            let point = CGPoint(x: parts[0], y: parts[1])
            let page = point.applying(placement.place)
            start = Date()
            let read = PDFQuestionRead.read(lines: lines, at: point, in: document)
            print(String(format: "screen click (%.0f, %.0f) → page (%.1f, %.1f) → %@ · %@", point.x, point.y, page.x, page.y, read?.exam.label ?? "none", ms(since: start)))
        }
    }

    private static func ms(since start: Date) -> String { "\(Int(Date().timeIntervalSince(start) * 1000)) ms" }
    private static func ms(_ value: Double?) -> String { value.map { "\(Int($0)) ms" } ?? "-" }

    private static func time(_ label: String, pass: String, in document: PDFDocument) async {
        let total = Date()
        let tag = "[\(label) \(pass)]"
        var start = Date()
        guard let found = find(label, in: document) else {
            print("\(tag) no question labelled \(label) (labels: \(allLabels(in: document).joined(separator: ", ")))")
            return
        }
        let question = found.question, page = found.page
        print("\(tag) detect: \(ms(since: start)) · page \(document.index(for: page) + 1)")
        start = Date()
        guard let read = PDFQuestionRead.make(question, on: page, placement: .unit(on: page)) else {
            print("\(tag) PDFQuestionRead.make gave nothing")
            return
        }
        print("\(tag) build (text layer, crop, images): \(ms(since: start))")
        if let dir = ProcessInfo.processInfo.environment["LL_DUMP_DIR"] {
            print("\(tag) area \(read.modelRegions.map { NSStringFromRect($0) }) · label \(NSStringFromRect(question.labelBounds))")
            print("\(tag) exam text: \(read.exam.text.replacingOccurrences(of: "\n", with: " ⏎ "))")
            for (index, image) in read.modelImages.enumerated() {
                try? image.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(fold(label))-\(pass)-\(index).jpg"))
            }
            if let crop = read.crop { try? crop.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(fold(label))-crop.png")) }
        }
        start = Date()
        let text = read.exam.text
        let reasons = [
            FlattenedMath.looksFlattened(text) ? "flattened" : nil, TextLayerMath.looksGarbled(text) ? "garbled" : nil,
        ].compactMap { $0 }
        print("\(tag) text-layer check: \(ms(since: start)) · picture reading \(read.textIsFlattened ? "yes" : "no") (\(reasons.isEmpty ? (read.textIsFlattened ? "stem figure" : "clean") : reasons.joined(separator: ", ")))")
        let sizes = read.modelImages.map { image -> String in
            let rep = NSBitmapImageRep(data: image)
            return "\(rep?.pixelsWide ?? 0)×\(rep?.pixelsHigh ?? 0) \(image.count / 1024) KB"
        }
        let plan = read.localPieces.map { $0.isPicture ? "picture" : "text" }
        print("\(tag) images: \(sizes.isEmpty ? "none" : sizes.joined(separator: " + ")) · Mac reads: \(plan.isEmpty ? "-" : plan.joined(separator: " + ")) · part \(read.part ?? "-")")
        guard read.textIsFlattened, !read.modelImages.isEmpty else {
            print("\(tag) total: \(ms(since: total)) (typeset from the PDF's text, nothing to read)")
            return
        }
        // As `AnywhereController.opened` and `awaitModelReading` set the session up.
        QuestionTranscription.request(for: read.modelImages)
        let session = QuestionSession.pictureReading(of: read)
        let trace = QuestionReading.Trace()
        OpenRouterClient.lastStreamProvider = nil
        // The main thread's longest stall while reading: what would hold the placeholder's own clock back.
        let stall = Stall()
        let ticker = Task { @MainActor in
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(20))
                stall.longest = max(stall.longest, Date().timeIntervalSince(last) * 1000 - 20)
                last = Date()
            }
        }
        let reading = await session.readPicture(trace: trace)
        ticker.cancel()
        session.cancel()
        print("\(tag) local head start: \(trace.headStart.map { "\(Int($0 * 1000)) ms" } ?? "-") (model \(FormulaReader.shared.isLoaded ? "loaded" : "not loaded") now)")
        if let localStart = trace.localStart {
            let accepted = trace.localAccepted.map { $0 ? "accepted" : "not accepted: \(trace.localRejection ?? "?")" } ?? "still reading when the race ended"
            print("\(tag) local reading: \(ms(trace.localEnd.map { $0 - localStart })) (from \(ms(localStart))) · \(accepted)")
        } else {
            print("\(tag) local reading: not run")
        }
        for (index, reason) in trace.cloudRejections.enumerated() {
            print("\(tag) cloud reading #\(index + 1) not accepted: \(reason)")
        }
        if let cloudStart = trace.cloudStart {
            let accepted = trace.cloudAccepted.map { $0 ? "accepted" : "not accepted" } ?? "still on its way when the race ended"
            let via = trace.joinedPreread ? "joined the reading ahead" : trace.fromCache ? "cache hit" :(OpenRouterClient.lastStreamProvider ?? "cache, no stream")
            print("\(tag) cloud call: \(ms(trace.cloudEnd.map { $0 - cloudStart })) (from \(ms(cloudStart))) · \(via) · \(accepted)")
        } else {
            print("\(tag) cloud call: not made")
        }
        let blocks = reading.map { "\($0.transcription.blocks.count) blocks" } ?? "no reading (the crop would show)"
        print("\(tag) total: \(ms(since: total)) · reading \(ms(trace.total)) · from \(reading?.source.rawValue ?? "-") · \(blocks) · main thread longest stall \(Int(stall.longest)) ms")
        if let reading {
            print("\(tag) text: \(reading.transcription.plainText.replacingOccurrences(of: "\n", with: " ⏎ ").prefix(400))")
        }
    }

    private final class Stall { var longest = 0.0 }

    /// The question labelled `label` ("3(i)", "3 (i)", "3.i"), first by its label as the detector writes it.
    private static func find(_ label: String, in document: PDFDocument) -> (question: ExamQuestion, page: PDFPage)? {
        let wanted = fold(label)
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            if let question = QuestionDetector.questions(on: page).first(where: { fold($0.label) == wanted }) { return (question, page) }
        }
        return nil
    }

    private static func allLabels(in document: PDFDocument) -> [String] {
        (0..<document.pageCount).compactMap(document.page(at:)).flatMap { QuestionDetector.questions(on: $0).map(\.label) }
    }

    static func fold(_ label: String) -> String {
        label.lowercased().filter { !" .()".contains($0) }
    }
}
#endif
