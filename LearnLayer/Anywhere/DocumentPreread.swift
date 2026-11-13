//
//  DocumentPreread.swift
//  LearnLayer
//

import Foundation
import PDFKit
import os

private let prereadLog = Logger(subsystem: "si.learnlayer.LearnLayer", category: "Preread")

/// The PDFs the student has clicked a question in. Opening a PDF reads nothing: it is read ahead only after a
/// first click on one of its questions, or at once when it was clicked before (an exercise PDF the student is
/// working through). A PDF only opened to read is never sent to the fast model.
enum PrereadMemory {
    /// Where the paths are kept; tests give their own suite.
    nonisolated(unsafe) static var defaults: UserDefaults = .standard
    static let key = "PrereadClickedDocuments"
    /// The most recent PDFs remembered.
    static let limit = 300

    static func wasClicked(_ url: URL) -> Bool {
        (defaults.stringArray(forKey: key) ?? []).contains(path(of: url))
    }

    static func markClicked(_ url: URL) {
        let path = path(of: url)
        var paths = defaults.stringArray(forKey: key) ?? []
        guard paths.last != path else { return }
        paths.removeAll { $0 == path }
        paths.append(path)
        if paths.count > limit { paths.removeFirst(paths.count - limit) }
        defaults.set(paths, forKey: key)
    }

    private static func path(of url: URL) -> String { url.standardizedFileURL.resolvingSymlinksInPath().path }
}

/// Reads a PDF's questions ahead of any click, so a click finds its reading ready: every question and part whose
/// text layer a click would not show (`PDFQuestionRead.textIsFlattened`: garbled or flattened maths, a figure in the
/// statement) is read as a click reads it (`QuestionSession.readPicture`: the Mac's reading, then the cloud's), and
/// an accepted reading is kept in the fast-questions cache under the click's own key. What is read and in what
/// order is `PrereadPlan`'s: the whole of a short test, else the pages in view and their neighbours, following them;
/// pages in view first. `PrereadPlan.allows` caps what one PDF spends; a question already cached is skipped, and a
/// click on one still being read waits for that reading (`QuestionReading.register`).
@MainActor
final class DocumentPreread {
    /// Questions read at once.
    static let width = 2

    struct Report {
        var scope: PrereadPlan.Scope?
        var pageCount = 0
        var items = 0
        var accepted = 0
        var cached = 0
        var cloudCalls = 0
        var cost = 0.0
        var stoppedByBudget = false
    }

    let url: URL
    private(set) var report = Report()
    private var document: PDFDocument?
    private var plan: [Int] = []
    private var started: Set<Int> = []
    private var visible: [Int] = []
    private var task: Task<Void, Never>?
    private var isCancelled = false

    /// What each PDF has spent reading ahead in this launch, by path: a PDF read again (brought to the front once
    /// more, reopened) goes on from what it already spent.
    private static var spends: [String: ItemSpend] = [:]

    init(url: URL) { self.url = url }

    /// Whether anything can read a question's picture at all.
    static var canRead: Bool {
        guard !ExplanationProvider.usesMock else { return false }
        return FastTranscription.isAvailable || (LocalQuestionReader.isEnabled && FormulaReader.isAvailable)
    }

    /// True once `start` has begun reading.
    var hasStarted: Bool { task != nil || document != nil }

    /// Starts reading, from the pages in view (indices); once only.
    func start(visible pages: [Int]) {
        guard task == nil, document == nil, !isCancelled, Self.canRead else { return }
        visible = pages
        let url = url
        task = Task { [weak self] in
            let survey = await Task.detached(priority: .utility) { Self.survey(url) }.value
            guard let self, !self.isCancelled, let survey else { return }
            self.document = survey.document
            self.report.scope = survey.scope
            self.report.pageCount = survey.document.pageCount
            self.plan = PrereadPlan.order(pageCount: survey.document.pageCount, visible: self.visible, scope: survey.scope)
            prereadLog.info("\(url.lastPathComponent, privacy: .public): \(survey.document.pageCount) pages, \(survey.scope.rawValue, privacy: .public), order \(self.plan.map { $0 + 1 }, privacy: .public)")
            await self.pump()
        }
    }

    /// The pages in view changed (a scroll, a click on another page): those come next, and, when the PDF is not
    /// read whole, the window moves with them.
    func follow(visible pages: [Int]) {
        guard !isCancelled, !pages.isEmpty, pages != visible else { return }
        visible = pages
        guard let document, let scope = report.scope else { return }
        plan = PrereadPlan.order(pageCount: document.pageCount, visible: pages, scope: scope)
        guard task == nil, plan.contains(where: { !started.contains($0) }) else { return }
        task = Task { [weak self] in await self?.pump() }
    }

    /// The PDF closed, or another came to the front: nothing more is started, and readings on their way stop.
    func cancel() {
        isCancelled = true
        task?.cancel()
        task = nil
    }

    /// Waits for the reading started now to end (`-timeReadPrefetch`).
    func finished() async -> Report {
        await task?.value
        return report
    }

    // MARK: Reading

    nonisolated struct Item {
        let read: PDFQuestionRead
        var images: [Data] { read.modelImages }
    }

    private func pump() async {
        let spend = Self.spends[url.path] ?? ItemSpend()
        Self.spends[url.path] = spend
        let callsBefore = spend.calls, costBefore = spend.cost
        await OpenRouterClient.$itemSpend.withValue(spend) {
            await QuestionReading.$isPrereading.withValue(true) {
                await withTaskGroup(of: Void.self) { group in
                    var running = 0
                    pages: while !Task.isCancelled, let index = nextPage() {
                        let pdf = self.document
                        let items = await Task.detached(priority: .utility) { pdf.map { Self.items(onPage: index, of: $0) } ?? [] }.value
                        for item in items {
                            if running >= Self.width {
                                _ = await group.next()
                                running -= 1
                            }
                            guard !Task.isCancelled else { break pages }
                            guard PrereadPlan.allows(calls: spend.calls, inFlight: running, cost: spend.cost) else {
                                report.stoppedByBudget = true
                                prereadLog.info("\(self.url.lastPathComponent, privacy: .public): budget spent (\(spend.calls) calls, $\(spend.cost))")
                                break pages
                            }
                            if FastTranscription.cachedTranscription(for: item.images) != nil {
                                report.cached += 1
                                continue
                            }
                            guard !QuestionReading.isReadAhead(item.images) else { continue }
                            group.addTask { await self.read(item) }
                            running += 1
                        }
                    }
                }
            }
        }
        report.cloudCalls += spend.calls - callsBefore
        report.cost += spend.cost - costBefore
        task = nil
        // Pages that came into view while the last ones were read.
        if !isCancelled, !report.stoppedByBudget, plan.contains(where: { !started.contains($0) }) {
            task = Task { [weak self] in await self?.pump() }
        }
    }

    private func nextPage() -> Int? {
        guard let page = plan.first(where: { !started.contains($0) }) else { return nil }
        started.insert(page)
        return page
    }

    /// One question, read as a click reads it; a reading of the Mac's is kept where the cloud's would be.
    private func read(_ item: Item) async {
        let images = item.images
        let session = QuestionSession.pictureReading(of: item.read)
        let reading = Task { () -> QuestionReading.Reading? in
            let found = await session.readPicture()
            if let found, found.source == .local { FastTranscription.store(found.transcription, for: images) }
            return found
        }
        QuestionReading.register(reading, for: images)
        let found = await withTaskCancellationHandler {
            await reading.value
        } onCancel: {
            reading.cancel()
        }
        QuestionReading.unregister(images)
        session.cancel()
        report.items += 1
        if found != nil { report.accepted += 1 }
    }

    // MARK: Off the main thread

    /// The PDF, and whether it is read whole. Its own instance, never one a window or a click is reading at the same
    /// time (PDFKit is not safe across threads); its pictures, drawn from the same file, are the same bytes.
    private nonisolated static func survey(_ url: URL) -> (document: PDFDocument, scope: PrereadPlan.Scope)? {
        guard let document = PDFDocument(url: url) else { return nil }
        let count = document.pageCount
        // A long PDF is never read whole: its pages' text is not even looked at.
        guard count <= PrereadPlan.maxPages else { return (document, .window) }
        let pages = (0..<count).compactMap(document.page(at:))
        let scope = PrereadPlan.scope(
            pageCount: count, pageTexts: pages.map { $0.string ?? "" }, questionCounts: pages.map { QuestionDetector.questions(on: $0).count }
        )
        return (document, scope)
    }

    /// The questions and parts on a page whose text a click would not show, as a click builds them.
    nonisolated static func items(onPage index: Int, of document: PDFDocument) -> [Item] {
        guard let page = document.page(at: index) else { return [] }
        let placement = PDFFigureSource.Placement.unit(on: page)
        return QuestionDetector.questions(on: page).compactMap { question in
            guard let read = PDFQuestionRead.make(question, on: page, placement: placement), read.textIsFlattened,
                  !read.modelImages.isEmpty else { return nil }
            return Item(read: read)
        }
    }
}

extension PDFFigureSource.Placement {
    /// The page placed at one point per page unit, top-left origin: what reading a question needs when there is no
    /// screen to place it on. The pictures sent are drawn from the page itself, the same for any placement.
    nonisolated static func unit(on page: PDFPage) -> Self {
        let height = page.bounds(for: .mediaBox).height
        return Self(page: page, pageUnitsPerPoint: 1, place: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: height), residual: 0, anchors: 0)
    }
}

extension QuestionSession {
    /// A session set up for the picture reading as a ⌥-click on a PDF question sets it up (`AnywhereController.opened`
    /// and `awaitModelReading`): the same pictures, pieces, part and check, so its reading is the click's.
    static func pictureReading(of read: PDFQuestionRead) -> QuestionSession {
        let session = QuestionSession(
            question: read.exam, images: read.modelImages, timing: nil, isPicture: read.hasFigure, supportText: read.supportText
        )
        if !read.localPieces.isEmpty { session.localPieces = read.localPieces }
        session.fastTranscriptionPart = read.part
        session.rejectsFastTranscription = read.rejection
        session.toleratesFastTranscription = read.toleratedRejection
        return session
    }
}
