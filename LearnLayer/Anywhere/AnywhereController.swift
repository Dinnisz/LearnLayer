//
//  AnywhereController.swift
//  LearnLayer
//

import AppKit
import ImageIO
import Observation
import PDFKit
import SwiftUI
import Vision
import os

private let anywhereLog = Logger(subsystem: "si.learnlayer.LearnLayer", category: "ClickMonitor")
private let regionLog = Logger(subsystem: "si.learnlayer.LearnLayer", category: "Anywhere")

/// LearnLayer in any app: ⌥-click a question and the same stage as in the
/// reader opens over that app, the question written out from its text.
/// Nothing is shown before the click; a PDF in front of Preview has its questions read ahead (`DocumentPreread`).
@MainActor
final class AnywhereController {
    static let shared = AnywhereController()

    let model = AnywhereModel()
    /// The stage over another app has its own tutor: without these in its
    /// environment the question opens with no mascot at all.
    private let voice = VoiceTutorSession()
    private let mascot = MascotController()
    private var panel: StagePanel?
    private var blur: NSVisualEffectView?
    private var trustTimer: Timer?

    /// Watches ⌥-clicks while the permission is missing, only to say so.
    private var untrustedMonitor: Any?

    /// Starts listening for ⌥-click if the Accessibility permission is there.
    /// Without it (a new build loses it: each build is signed anew), an
    /// ⌥-click elsewhere says what to do, and listening starts by itself as
    /// soon as the permission is back.
    func startIfAllowed() {
        anywhereLog.info("startIfAllowed: anywhereEnabled=\(AppPreferences.standard.anywhereEnabled, privacy: .public) AXIsProcessTrusted=\(AccessibilityReader.isTrusted, privacy: .public)")
        // Turned off in Settings: nothing is installed or watched.
        guard AppPreferences.standard.anywhereEnabled else {
            stopListening()
            return
        }
        guard AccessibilityReader.isTrusted else {
            watchWhileUntrusted()
            return
        }
        voice.standaloneQuestion = { [weak self] in self?.model.question?.session as? QuestionSession }
        #if DEBUG
        // `-lessonReplay <lesson.json>`: the mascot plays this recorded lesson instead of asking the model.
        if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-lessonReplay"),
           index + 1 < ProcessInfo.processInfo.arguments.count,
           let data = FileManager.default.contents(atPath: ProcessInfo.processInfo.arguments[index + 1]),
           let recorded = try? MascotLesson.decode(from: String(decoding: data, as: UTF8.self)) {
            MascotLessonProvider.override = { _ in recorded }
        }
        #endif
        if let untrustedMonitor { NSEvent.removeMonitor(untrustedMonitor); self.untrustedMonitor = nil }
        let monitor = ClickMonitor.shared
        monitor.onOptionClick = { [weak self] point in self?.optionClick(at: point) }
        monitor.onEscape = { [weak self] in self?.handleEscapeOnce() }
        monitor.isOwnWindow = { point in
            let flipped = CGPoint(x: point.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - point.y)
            return NSApp.windows.contains { $0.isVisible && $0.frame.contains(flipped) && !($0 is StagePanel) }
        }
        monitor.onFailSafe = { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.model.isEnabled = false
                NotchPillController.shared.island.offersAnywhere = true
                // Back to the harmless monitor; the tap returns once trusted again.
                self.watchWhileUntrusted()
            }
        }
        model.isEnabled = monitor.start()
        anywhereLog.info("startIfAllowed: tap running=\(self.model.isEnabled, privacy: .public)")
        if !model.isEnabled { watchWhileUntrusted(); return }
        refreshOwnWindowFrames()
        watchPreview()
        AccessibilityReader.enableRunningBrowsers()
        NotchPillController.shared.island.offersAnywhere = !model.isEnabled
    }

    /// The Settings switch: on starts listening (if Accessibility is granted), off removes the tap.
    func setEnabled(_ enabled: Bool) {
        AppPreferences.standard.anywhereEnabled = enabled
        if enabled { startIfAllowed() } else { stopListening() }
    }

    /// Settings turned ⌥-click off: the tap and every watcher go.
    func stopListening() {
        ClickMonitor.shared.stop()
        trustTimer?.invalidate()
        trustTimer = nil
        if let untrustedMonitor { NSEvent.removeMonitor(untrustedMonitor); self.untrustedMonitor = nil }
        framesTimer?.invalidate()
        framesTimer = nil
        stopWatchingPreview()
        model.isEnabled = false
        NotchPillController.shared.island.offersAnywhere = true
    }

    /// The tap runs off the main thread and can't ask AppKit: it reads a copy of
    /// where LearnLayer's own windows are, kept current here (a few windows, twice a second).
    private var framesTimer: Timer?
    private func refreshOwnWindowFrames() {
        guard framesTimer == nil else { return }
        let update: @MainActor () -> Void = {
            let top = NSScreen.screens.first?.frame.maxY ?? 0
            let own = NSApp.windows.filter { $0.isVisible && !($0 is StagePanel) }
            ClickMonitor.shared.ownWindowNumbers = Set(own.map(\.windowNumber))
            ClickMonitor.shared.ownWindowFrames = own
                .map { CGRect(x: $0.frame.minX, y: top - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height) }
        }
        update()
        let timer = Timer(timeInterval: 0.5, repeats: true) { _ in MainActor.assumeIsolated { update() } }
        RunLoop.main.add(timer, forMode: .common)
        framesTimer = timer
    }

    /// A global mouse monitor needs no permission but can't keep the click
    /// from the app: enough to explain why nothing else happens.
    private func watchWhileUntrusted() {
        guard untrustedMonitor == nil else { return }
        untrustedMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .option else { return }
            MainActor.assumeIsolated { self?.explainMissingPermission() }
        }
        // Started by itself once the permission is granted again.
        trustTimer?.invalidate()
        trustTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                if AccessibilityReader.isTrusted {
                    timer.invalidate()
                    self?.startIfAllowed()
                }
            }
        }
    }

    private func explainMissingPermission() {
        let screen = NSScreen.main ?? NSScreen.screens[0]
        show(on: screen)
        panel?.ignoresMouseEvents = true
        model.notice = Notice(
            text: String(localized: "⌥-click needs Accessibility. In System Settings › Privacy & Security › Accessibility, remove LearnLayer (−) and add it again."),
            at: CGPoint(x: screen.frame.width / 2 - 260, y: 90)
        )
        AccessibilityReader.requestTrust()
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, self.model.question == nil else { return }
            self.model.notice = nil
            self.hidePanel()
        }
    }

    /// Asks for the permission, then starts as soon as it is granted.
    func turnOn() {
        // The student asked for it, so a switch left off in Settings goes back on.
        AppPreferences.standard.anywhereEnabled = true
        AccessibilityReader.requestTrust()
        trustTimer?.invalidate()
        var checks = 0
        trustTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                checks += 1
                if AccessibilityReader.isTrusted {
                    timer.invalidate()
                    self?.startIfAllowed()
                } else if checks > 80 {
                    timer.invalidate()
                }
            }
        }
    }

    // MARK: A click

    /// Counts ⌥-clicks. Reading another app takes a moment, and a second click meanwhile
    /// (a double click, a held key repeating) would open a second question, and ask for it twice.
    /// Only the latest click's reading is opened.
    private var clickGeneration = 0

    private func optionClick(at point: CGPoint) {
        anywhereLog.info("optionClick handled on main at \(point.x, privacy: .public),\(point.y, privacy: .public)")
        clickGeneration += 1
        let generation = clickGeneration
        if model.question != nil { finishClosing() }
        // The panel stays away while reading: over the point, it would be
        // what the Accessibility API finds there.
        let panelNumber = panel.flatMap { $0.isVisible ? $0.windowNumber : nil }
        hidePanel()
        let screen = screen(containing: point)
        model.isDimmed = false
        // "Reading…" only if it takes a while (Chrome building its tree).
        var isDone = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, !isDone else { return }
            self.model.notice = Notice(text: String(localized: "Reading…"), at: self.local(point, on: screen))
            self.show(on: screen)
            self.panel?.ignoresMouseEvents = true
        }
        // Reading another app's tree can take a moment: off the main thread.
        let clock = StageClock()
        Task.detached(priority: .userInitiated) {
            // ⌥-click with the stage open: ordering it out takes a moment in the window
            // server, and until then the point (and the picture of the window) is the stage's,
            // so the click read nothing and only seemed to close the panel.
            if let panelNumber { ScreenGrab.waitUntilGone(windowNumber: panelNumber); clock.mark("panel gone") }
            // ⌥-click on selected text explains that text.
            let selected = AccessibilityReader.selection()
            clock.mark("selection")
            if let selection = selected, AccessibilityReader.isClick(at: point, onSelection: selection.frame, exact: selection.exact) {
                await MainActor.run {
                    isDone = true
                    guard generation == self.clickGeneration else { return }
                    self.show(on: screen)
                    self.panel?.ignoresMouseEvents = false
                    self.openSelection(selection, on: screen)
                }
                return
            }
            // With Screen Recording allowed, a picture of the window (read on
            // the Mac, never sent whole) tells where the question starts and
            // ends and whether it has a figure; only that region goes to the
            // model, and only when its text isn't enough.
            var found: ScreenQuestion?
            var images: [Data] = []
            var hasFigure = false
            var shown: (picture: Data, frame: CGRect)?
            var reading: PictureReading?
            var pdf: PDFQuestionRead?
            let window = ScreenGrab.isAllowed ? ScreenGrab.windowPicture(at: point) : nil
            clock.mark("window picture")
            if let window {
                // A PDF in the window: the question comes from the file itself, found from where the click fell.
                pdf = Self.pdfQuestion(in: window, at: point, clock: clock)
                if let read = pdf {
                    found = ScreenQuestion(
                        text: read.exam.text, frame: read.screenFrame, appName: window.owner, bundleID: nil,
                        hasImage: read.hasFigure, method: "pdf"
                    )
                    images = read.modelImages
                    hasFigure = read.hasFigure
                }
            }
            // The app's own text, unless the PDF gave the question (Preview's tree of a page is slow to read, and unused then).
            if pdf == nil {
                found = AccessibilityReader.question(at: point)
                clock.mark("accessibility")
                regionLog.info("click \(point.x, privacy: .public),\(point.y, privacy: .public) accessibility read=\(found != nil, privacy: .public) chars=\(found?.text.count ?? 0, privacy: .public) frame=\(String(describing: found?.frame), privacy: .public)")
            }
            if let window {
                let wantsFigure = (found?.hasImage ?? false) || ScreenGrab.mentionsFigure(found?.text ?? "")
                if pdf == nil, let region = QuestionLocator.locate(
                    in: window.image, window: window.frame, at: point, known: found?.frame, wantsFigure: wantsFigure, accurate: found == nil
                ) {
                    regionLog.info("click \(point.x, privacy: .public),\(point.y, privacy: .public) window \(String(describing: window.frame), privacy: .public) -> \(region.label ?? "no label", privacy: .public) part=\(region.part ?? "-", privacy: .public) region \(String(describing: region.frame), privacy: .public) figure=\(region.hasFigure, privacy: .public)")
                    hasFigure = region.hasFigure
                    // What the panel shows is always the cropped picture, never
                    // the OCR or accessibility text (formulas come out garbled).
                    if let picture = region.picture {
                        shown = (picture, region.displayFrame ?? region.frame)
                        reading = PictureReading(figureBoxes: region.figureBoxes, ocrText: region.text, vector: Self.vectorLookup(for: region, at: point))
                    }
                    if let read = found {
                        let trimmed = read.trimmed(to: region)
                        found = trimmed
                        // A figure, or text the app didn't expose (options
                        // drawn apart, a formula as a picture): the region too.
                        let missesText = region.text.count > 80 && trimmed.text.count < region.text.count / 2
                        // Text with formulas run into stray symbols is not shown as it is: the model reads the picture.
                        let garbled = Self.textNeedsPicture(trimmed.text)
                        if let picture = region.picture, region.hasFigure || wantsFigure || missesText || garbled { images = [picture] }
                    } else if region.text.count >= 12 {
                        // Nothing readable through Accessibility: the region's
                        // text, and its picture to check that text against.
                        found = ScreenQuestion(
                            text: region.text, frame: region.frame, appName: window.owner, bundleID: nil,
                            hasImage: region.hasFigure, method: "region"
                        )
                        if let picture = region.picture { images = [picture] }
                    }
                }
            }
            let question = found, pictures = images, isPicture = hasFigure, display = shown, picture = reading, fromPDF = pdf
            clock.mark("region")
            await MainActor.run {
                isDone = true
                clock.mark("to main")
                guard generation == self.clickGeneration else { return }
                self.show(on: screen)
                self.panel?.ignoresMouseEvents = false
                self.opened(question, images: pictures, isPicture: isPicture, shown: display, reading: picture, pdf: fromPDF, at: point, on: screen)
                clock.mark("opened")
                regionLog.info("click timing \(clock.summary, privacy: .public)")
            }
        }
    }

    // MARK: Selected text

    /// The text selected in the app in front, from the island.
    func explainSelection() {
        if model.question != nil { finishClosing() }
        Task.detached(priority: .userInitiated) {
            let selection = AccessibilityReader.selection()
            await MainActor.run {
                let screen = selection.map { self.screen(containing: CGPoint(x: $0.frame.midX, y: $0.frame.midY)) } ?? NSScreen.main ?? NSScreen.screens[0]
                self.show(on: screen)
                guard let selection else {
                    self.model.notice = Notice(text: String(localized: "Select some text first."), at: CGPoint(x: screen.frame.width / 2 - 40, y: 80))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                        guard let self, self.model.question == nil else { return }
                        self.model.notice = nil
                        self.hidePanel()
                    }
                    return
                }
                self.openSelection(selection, on: screen)
            }
        }
    }

    private func openSelection(_ selection: (text: String, frame: CGRect, context: String, appName: String, exact: Bool), on screen: NSScreen) {
        let text = TextNormalizer.normalize(selection.text)
        let session = SelectionSession(passage: text, context: TextNormalizer.normalize(selection.context), image: nil)
        let ink = WrittenInk.image(of: text, width: inkWidth(for: selection.frame, on: screen), fontSize: fontSize(on: screen))
        var frame = local(selection.frame, on: screen)
        frame.size = ink.size
        model.notice = nil
        model.source = ScreenQuestion(text: text, frame: selection.frame, appName: selection.appName, bundleID: nil, hasImage: false, method: "selection")
        var active = ActiveQuestion(session: session, sourceFrame: frame, ink: ink)
        active.inkBodySize = fontSize(on: screen)
        active.topInset = screen.frame.maxY - screen.visibleFrame.maxY
        active.bottomInset = max(0, screen.visibleFrame.minY - screen.frame.minY)
        model.question = active
        model.isClosing = false
        model.isDimmed = true
        panel?.makeKeyAndOrderFront(nil)
    }

    // MARK: A captured area

    /// Like ⌘⇧4: the student drags a rectangle, and its picture becomes the
    /// question (read by the figure model). Needs Screen Recording.
    func captureArea() {
        if model.question != nil { finishClosing() }
        // Without Screen Recording the picture is only the desktop: ask first.
        guard ScreenGrab.isAllowed else {
            ScreenGrab.requestAccess()
            let screen = NSScreen.main ?? NSScreen.screens[0]
            show(on: screen)
            model.notice = Notice(
                text: String(localized: "Allow Screen Recording for LearnLayer in System Settings, then reopen it."),
                at: CGPoint(x: screen.frame.width / 2 - 200, y: 90)
            )
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                guard let self, self.model.question == nil else { return }
                self.model.notice = nil
                self.hidePanel()
            }
            return
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("LearnLayer-capture-\(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", "-o", "-t", "png", file.path]
        // Its own stdin and stdout: a child that inherits the app's can stop before the drag ends.
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { finished in
            let status = finished.terminationStatus
            Task { @MainActor in self.captured(file, status: status) }
        }
        do {
            try process.run()
        } catch {
            AnywhereLog.recordCapture(outcome: "launch failed: \(error.localizedDescription)", status: -1, bytes: 0)
        }
    }

    /// The given-data lines of the window under `mouse` (AppKit coordinates) that `question` lacks.
    private static func pageGivens(around mouse: NSPoint, screen: NSScreen, question: String) -> [String] {
        let top = (NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY) - mouse.y
        guard let window = ScreenGrab.windowPicture(at: CGPoint(x: mouse.x, y: top)) else { return [] }
        let page = ScreenText.recognize(in: NSBitmapImageRep(cgImage: window.image))
        let lines = PageGivens.lines(in: page, question: question)
        anywhereLog.info("page givens: \(lines.count, privacy: .public)")
        return lines
    }

    private func captured(_ file: URL, status: Int32) {
        defer { try? FileManager.default.removeItem(at: file) }
        let data = try? Data(contentsOf: file)
        AnywhereLog.recordCapture(outcome: data == nil ? "no file" : "picture", status: status, bytes: data?.count ?? 0)
        guard let data, let image = NSImage(data: data),
              let bitmap = NSBitmapImageRep(data: data)
        else { return } // Esc during the capture: nothing.
        // The screen where the rectangle was drawn (the pointer is still there), not the one with the key window.
        let screen = Self.screen(containing: NSEvent.mouseLocation, in: NSScreen.screens.map(\.frame))
            .map { NSScreen.screens[$0] } ?? NSScreen.main ?? NSScreen.screens[0]
        let scale = screen.backingScaleFactor
        let size = CGSize(width: CGFloat(bitmap.pixelsWide) / scale, height: CGFloat(bitmap.pixelsHigh) / scale)
        image.size = size
        let text = ScreenText.recognize(in: bitmap)
        let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) ?? data
        let screenQuestion = ScreenQuestion(text: text, frame: .zero, appName: "Screen", bundleID: nil, hasImage: true, method: "capture")
        let question = ExamQuestion(screen: screenQuestion)
        // The page the area was cut from, read before the stage covers it: its given data
        // ("Considere g = 10 m s⁻²") goes along when the capture left it out.
        let givens = Self.pageGivens(around: NSEvent.mouseLocation, screen: screen, question: text)
        let session = QuestionSession(question: question, images: [jpeg], timing: nil, isPicture: true, pageGivens: givens)
        session.openQuietly()
        show(on: screen)
        model.notice = nil
        model.source = screenQuestion
        // It rises from the middle of the screen, where the picture was taken.
        let frame = CGRect(x: (screen.frame.width - size.width) / 2, y: (screen.frame.height - size.height) / 2, width: size.width, height: size.height)
        var active = ActiveQuestion(session: session, sourceFrame: frame, ink: image)
        active.topInset = screen.frame.maxY - screen.visibleFrame.maxY
        active.bottomInset = max(0, screen.visibleFrame.minY - screen.frame.minY)
        model.question = active
        model.isClosing = false
        model.isDimmed = true
        publishToIsland(session)
        panel?.makeKeyAndOrderFront(nil)
    }

    /// Index of the frame (AppKit coordinates) holding `point`, or nil.
    nonisolated static func screen(containing point: CGPoint, in frames: [CGRect]) -> Int? {
        frames.firstIndex { NSMouseInRect(point, $0, false) }
    }

    // MARK: Sizes

    /// Text set at a size that reads like the page on this screen. A big screen's stage draws the
    /// question larger (`StageScale`), so its ink is set larger too, to stay sharp there.
    private func fontSize(on screen: NSScreen) -> CGFloat {
        min(24 * StageScale.factor(height: screen.frame.height), max(15, (screen.frame.height / 50).rounded()))
    }

    private func inkWidth(for frame: CGRect, on screen: NSScreen) -> CGFloat {
        max(280 * StageScale.factor(height: screen.frame.height), min(frame.width, screen.frame.width * 0.55))
    }

    /// What the Mac read from the picture of the question, to check the model's transcription against
    /// and to cut the figures from.
    struct PictureReading {
        var figureBoxes: [CGRect]
        var ocrText: String
        /// Where the PDF behind the window can give a figure's own drawing (nil: crop it).
        var vector: VectorFigureLookup?
    }

    /// The PDF the window shows (through Accessibility's `AXDocument`), placed under the region's picture.
    /// Nil for anything else: a web page, a scanned PDF whose lines the text layer doesn't have.
    private nonisolated static func vectorLookup(for region: QuestionRegion, at point: CGPoint) -> VectorFigureLookup? {
        guard region.hasFigure, let url = PDFFigureSource.documentURL(ofWindowAt: point), let document = PDFDocument(url: url),
              let source = PDFFigureSource.resolve(region: region, in: document) else { return nil }
        regionLog.info("vector source \(url.lastPathComponent, privacy: .public) page \(document.index(for: source.page) + 1, privacy: .public) scale \(source.pageUnitsPerPoint, privacy: .public) residual \(source.residual, privacy: .public)")
        return source.lookup
    }

    /// The PDF behind the window under `point`, with the question the click fell in read from it. The last PDF
    /// opened is kept, so its pages' text and vectors are not read again on the next click.
    private nonisolated static func pdfQuestion(
        in window: (image: CGImage, frame: CGRect, owner: String), at point: CGPoint, clock: StageClock? = nil
    ) -> PDFQuestionRead? {
        guard let url = PDFFigureSource.documentURL(ofWindowAt: point), let document = openDocument(url) else {
            regionLog.info("pdf question: no PDF behind the window")
            return nil
        }
        clock?.mark("pdf file")
        let lines = QuestionLocator.readLines(QuestionLocator.opaque(window.image), size: window.frame.size, accurate: false).map {
            QuestionLocator.Line(text: $0.text, rect: $0.rect.offsetBy(dx: window.frame.minX, dy: window.frame.minY))
        }
        clock?.mark("lines")
        defer { clock?.mark("pdf question") }
        guard let read = PDFQuestionRead.read(lines: lines, at: point, in: document) else {
            regionLog.info("pdf question: \(url.lastPathComponent, privacy: .public) read \(lines.count, privacy: .public) lines, not placed or no question under the click (\(PDFFigureSource.diagnostic, privacy: .public))")
            return nil
        }
        regionLog.info("pdf question \(url.lastPathComponent, privacy: .public) page \(document.index(for: read.page) + 1, privacy: .public) label \(read.exam.label, privacy: .public) figures \(read.figureBoxes.count, privacy: .public) anchors \(read.placement.anchors, privacy: .public) residual \(read.placement.residual, privacy: .public)")
        return read
    }

    private nonisolated(unsafe) static var lastDocument: (url: URL, stamp: Date?, document: PDFDocument)?
    private static let documentLock = NSLock()

    private nonisolated static func openDocument(_ url: URL) -> PDFDocument? {
        documentLock.lock(); defer { documentLock.unlock() }
        let stamp = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if let last = lastDocument, last.url == url, last.stamp == stamp { return last.document }
        guard let document = PDFDocument(url: url) else { return nil }
        lastDocument = (url, stamp, document)
        return document
    }

    private func opened(
        _ found: ScreenQuestion?, images: [Data], isPicture: Bool, shown: (picture: Data, frame: CGRect)?, reading: PictureReading? = nil,
        pdf: PDFQuestionRead? = nil, at point: CGPoint, on screen: NSScreen
    ) {
        AnywhereLog.record(found, at: point)
        guard let found else {
            model.notice = Notice(text: String(localized: "Couldn’t read this here."), at: local(point, on: screen))
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self, self.model.question == nil else { return }
                self.model.notice = nil
                self.hidePanel()
            }
            return
        }
        let question = pdf?.exam ?? ExamQuestion(screen: found)
        // The model reads the picture (a figure, or text it cannot trust), and its transcription is what is shown.
        // A question read from its PDF is shown from the PDF's own text and paths: no transcription is asked for.
        let transcribes = pdf == nil && !images.isEmpty && shown != nil
        // A PDF whose text layer lost the layout of a formula is read by the model too, from the page's picture.
        let readsFlattened = pdf?.textIsFlattened == true && !images.isEmpty
        if transcribes || readsFlattened { QuestionTranscription.request(for: images) }
        // A drawn figure is read by the figure model first (cheap), then solved from that reading.
        let session = QuestionSession(
            question: question, images: images, timing: nil, isPicture: isPicture && !images.isEmpty, supportText: pdf?.supportText
        )
        let cropped = shown.flatMap { crop in NSImage(data: crop.picture).map { (image: $0, frame: crop.frame) } }
        var frame = local(cropped?.frame ?? found.frame, on: screen)
        let width = min(max(cropped?.frame.width ?? inkWidth(for: found.frame, on: screen), 380), 720)
        var ink: NSImage
        var rendered: RenderedQuestion?
        var isPlaceholder = false
        var flattenedCrop: NSImage?
        if readsFlattened, let crop = pdf?.crop.flatMap(NSImage.init(data:)) {
            // Text that lost a formula's layout is never shown as it is: the page itself, until the LaTeX arrives.
            let page = Self.softened(crop)
            page.size = frame.size
            if FastTranscription.isAvailable {
                // The fast reading is on its way: a soft placeholder, the page only if the reading does not come.
                flattenedCrop = page
                ink = RenderedQuestion.placeholder(size: frame.size)
                isPlaceholder = true
            } else {
                ink = page
            }
        } else if readsFlattened {
            // No crop to stand in: still never the garbled text, only the placeholder until the reading arrives.
            ink = RenderedQuestion.placeholder(size: frame.size)
            isPlaceholder = true
        } else if let pdf, let typeset = RenderedQuestion.make(
            pdf.transcription, picture: pdf.picture, detected: pdf.figureBoxes, width: width, pictureWidth: pdf.pictureWidth,
            fontSize: fontSize(on: screen), vector: pdf.lookup
        ) {
            // Typeset from the PDF's text, its figures redrawn from the page's own paths, there at once.
            ink = typeset.image
            rendered = typeset
            frame.size = ink.size
            session.shownStatement = typeset.plainText
        } else if transcribes, let cropped {
            // The Mac's own reading, typeset, until the model's arrives; bars when there is none to show.
            if let draft = Self.draft(from: reading?.ocrText ?? "", screenText: found.text, width: width, fontSize: fontSize(on: screen)) {
                ink = draft.image
            } else {
                ink = RenderedQuestion.placeholder(size: cropped.frame.size)
            }
            frame.size = ink.size
            isPlaceholder = true
        } else if let typeset = RenderedQuestion.make(
            QuestionTranscription.fromPlainText(found.text), picture: nil, detected: [], width: width, pictureWidth: width,
            fontSize: fontSize(on: screen)
        ) {
            // The question's own text (nothing garbled), typeset: never the raw crop.
            ink = typeset.image
            rendered = typeset
            frame.size = ink.size
            session.shownStatement = typeset.plainText
        } else if let cropped {
            ink = Self.softened(cropped.image)
            ink.size = cropped.frame.size
            frame.size = cropped.frame.size
        } else {
            ink = WrittenInk.image(of: question.text, width: inkWidth(for: found.frame, on: screen), fontSize: fontSize(on: screen))
            frame.size = ink.size
        }
        if readsFlattened, let pdf {
            // The Mac reads the statement and the part each from its own picture, or a clean one from the PDF's words.
            if !pdf.localPieces.isEmpty { session.localPieces = pdf.localPieces }
            awaitModelReading(of: session, pdf: pdf, crop: flattenedCrop.map { ($0, frame.size) }, width: width, fontSize: fontSize(on: screen))
        }
        // The placeholder is never smaller than its bars; the crop, if it comes to that, keeps its own size.
        if flattenedCrop != nil { frame.size = ink.size }
        session.openQuietly()
        model.notice = nil
        model.source = found
        var active = ActiveQuestion(session: session, sourceFrame: frame, ink: ink)
        active.inkBodySize = rendered?.bodySize ?? (cropped == nil ? fontSize(on: screen) : 13)
        active.rendered = rendered
        active.isPlaceholder = isPlaceholder
        active.topInset = screen.frame.maxY - screen.visibleFrame.maxY
        active.bottomInset = max(0, screen.visibleFrame.minY - screen.frame.minY)
        model.question = active
        model.isClosing = false
        model.isDimmed = true
        publishToIsland(session)
        panel?.makeKeyAndOrderFront(nil)
        if isPlaceholder, flattenedCrop == nil, let cropped {
            awaitTranscription(of: session, picture: cropped, reading: reading ?? PictureReading(figureBoxes: [], ocrText: ""), width: width, fontSize: fontSize(on: screen))
        }
        // The page's other questions are read ahead only once this one is no longer waiting: never in its way.
        let fallback = placeholderFallback
        placeholderFallback = nil
        watchPlaceholder(of: session, fallback: fallback) { [weak self] in
            guard let pdf else { return }
            if readsFlattened { self?.prefetchPage(of: pdf) } else if let url = pdf.page.document?.documentURL {
                // Clicked, so it is an exercise PDF: the next time it is in front, it is read ahead.
                PrereadMemory.markClicked(url)
            }
        }
    }

    /// What replaces the placeholder of the question being opened when its reading does not come in time.
    private var placeholderFallback: (() -> Void)?

    /// Every placeholder gives way within `FastTranscription.placeholderLimit` by the clock, or as soon as the
    /// session fails, to `fallback` (the crop); then, once the question shows something real, `then` runs.
    private func watchPlaceholder(of session: QuestionSession, fallback: (() -> Void)?, then: @escaping () -> Void) {
        let start = Date()
        Task { @MainActor [weak self, weak session] in
            while let self, let session, self.model.question?.session === session, self.model.question?.isPlaceholder == true {
                let ended: Bool
                switch session.state {
                case .failed, .needsKey: ended = true
                default: ended = false
                }
                if FastTranscription.placeholderGivesWay(elapsed: Date().timeIntervalSince(start), sessionEnded: ended) {
                    fallback?()
                    break
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
            then()
        }
    }

    /// Text read from the window (Accessibility or the Mac's own reading) that cannot be shown as it is: stray
    /// symbols, a formula that lost its layout, or a TeX text layer with lost glyphs (Preview gives the PDF's own
    /// text layer, «SejaA2M3 3(R)talquepA( )…combinaÁ„o»). The picture is read by the model instead.
    nonisolated static func textNeedsPicture(_ text: String) -> Bool {
        // Precomposed first: a Portuguese accent set apart is not a stray combining mark.
        QuestionTranscription.looksGarbled(text) || PDFQuestionRead.needsPicture(text.precomposedStringWithCanonicalMapping)
    }

    /// The Mac's reading worth showing while the model reads the picture; nil for the placeholder. Never when the
    /// window's own text is a garbled formula: the Mac reads the same formula from the picture no better, only
    /// plausibly wrong («(2 - 1)(3 - 1)'» for (2−λ)(3−λ)², «tr (A')»).
    nonisolated static func draftText(ocr ocrText: String, screen screenText: String) -> String? {
        let text = ocrText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !textNeedsPicture(text), !textNeedsPicture(screenText) else { return nil }
        return text
    }

    /// What the Mac read from the picture, typeset, as a stand-in while the model reads it. Nil
    /// when there is nothing readable (empty, or strings of stray symbols).
    static func draft(from ocrText: String, screenText: String, width: CGFloat, fontSize: CGFloat) -> RenderedQuestion? {
        guard let text = draftText(ocr: ocrText, screen: screenText) else { return nil }
        return RenderedQuestion.make(
            QuestionTranscription.fromPlainText(text), picture: nil, detected: [], width: width, pictureWidth: width, fontSize: fontSize
        )
    }

    /// A question typeset from a PDF whose text lost the layout of a formula stays as it is until the model's
    /// reading of the page arrives; that reading (LaTeX for the sums, fractions and braces), if it keeps the
    /// numbers of the PDF's text, takes its place. If it never comes, the PDF's text stands.
    /// With `crop`, a soft placeholder is shown meanwhile and the crop (at its size) takes its place if the reading
    /// fails, is set aside, or takes longer than `FastTranscription.placeholderLimit`; a reading accepted later still replaces it.
    private func awaitModelReading(
        of session: QuestionSession, pdf: PDFQuestionRead, crop: (image: NSImage, size: CGSize)?, width: CGFloat, fontSize: CGFloat
    ) {
        let figures = pdf.transcription.blocks.filter(\.isFigure)
        // A reading of a sibling part (the model read the wrong one) is never shown for the part clicked: the crop stays.
        let part = pdf.part
        let showCrop: () -> Void = { [weak self, weak session] in
            guard let self, let session, let crop, self.model.question?.session === session,
                  self.model.question?.isPlaceholder == true else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                self.model.question?.ink = crop.image
                self.model.question?.sourceFrame.size = crop.size
                self.model.question?.isPlaceholder = false
            }
        }
        session.fastTranscriptionPart = part
        session.rejectsFastTranscription = pdf.rejection
        session.toleratesFastTranscription = pdf.toleratedRejection
        session.onFastTranscriptionMissed = showCrop
        session.onTranscription = { [weak self, weak session] found in
            guard let self, let session, self.model.question?.session === session else { return }
            // The crop is the last resort: a reading off only by a slip the check tolerates is shown (and logged).
            guard let found, pdf.shows(found),
                  let typeset = RenderedQuestion.make(
                      found.replacingFigures(with: figures), picture: pdf.picture, detected: pdf.figureBoxes, width: width,
                      pictureWidth: pdf.pictureWidth, fontSize: fontSize, vector: pdf.lookup
                  ) else { return showCrop() }
            if let slip = pdf.toleratedRejection(found) {
                regionLog.info("lenient reading shown for \(pdf.exam.label, privacy: .public) (tolerated: \(slip, privacy: .public))")
            }
            withAnimation(.easeInOut(duration: 0.3)) {
                session.shownStatement = typeset.plainText
                self.model.question?.ink = typeset.image
                self.model.question?.rendered = typeset
                self.model.question?.inkBodySize = typeset.bodySize
                self.model.question?.sourceFrame.size = typeset.image.size
                self.model.question?.isPlaceholder = false
            }
        }
        placeholderFallback = showCrop
    }

    /// Once a question of a PDF is read, the PDF's other questions are read ahead from its page outward
    /// (`DocumentPreread`), so clicking one of them finds its reading ready (or joins it).
    private func prefetchPage(of pdf: PDFQuestionRead) {
        guard let document = pdf.page.document, let url = document.documentURL else { return }
        preread(url, visible: [document.index(for: pdf.page)], fromClick: true)
    }

    // MARK: Reading ahead the PDF in front

    /// The PDF in front being read ahead: one at a time, so the one the student looks at is never behind another.
    private var frontPreread: DocumentPreread?
    private var previewTimer: Timer?
    private var previewTicks = 0
    private var isPlacingPreview = false

    /// Reads `url` ahead from the pages in view, stopping the PDF read before it if it is another. A PDF that
    /// only came to the front is read only if a question of it was clicked, now or before (`PrereadMemory`).
    private func preread(_ url: URL, visible: [Int], fromClick: Bool = false) {
        if fromClick { PrereadMemory.markClicked(url) }
        if let current = frontPreread, current.url == url {
            current.follow(visible: visible)
            return
        }
        frontPreread?.cancel()
        frontPreread = nil
        guard fromClick || PrereadMemory.wasClicked(url) else { return }
        let preread = DocumentPreread(url: url)
        frontPreread = preread
        preread.start(visible: visible)
    }

    /// Every couple of seconds while ⌥-click is on: a Preview window showing a PDF in front starts its reading
    /// ahead (the page in view first, placed from a picture of the window when Screen Recording is allowed); when
    /// it is read by its window only, the pages in view are placed again now and then, for the window to follow.
    private func watchPreview() {
        guard previewTimer == nil else { return }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.checkPreview() } }
        RunLoop.main.add(timer, forMode: .common)
        previewTimer = timer
        checkPreview()
    }

    private func stopWatchingPreview() {
        previewTimer?.invalidate()
        previewTimer = nil
        frontPreread?.cancel()
        frontPreread = nil
    }

    private func checkPreview() {
        previewTicks += 1
        guard !isPlacingPreview, let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == "com.apple.Preview" else { return }
        let pid = app.processIdentifier
        let current = frontPreread?.url
        // A PDF read whole needs no placing after its first; one read by its window, every other tick.
        let follows = frontPreread?.report.scope == .window && previewTicks % 2 == 0
        isPlacingPreview = true
        // Accessibility and the window's picture can take a moment: off the main thread.
        Task.detached(priority: .utility) {
            guard let front = Self.focusedPDF(of: pid), front.url != current || follows else {
                await MainActor.run { self.isPlacingPreview = false }
                return
            }
            let page = Self.visiblePage(of: front.url, in: front.frame)
            await MainActor.run {
                self.isPlacingPreview = false
                if let page { self.preread(front.url, visible: [page]) } else if front.url != self.frontPreread?.url { self.preread(front.url, visible: []) }
            }
        }
    }

    /// The PDF in Preview's focused window and that window's frame (global, top-left), through Accessibility.
    private nonisolated static func focusedPDF(of pid: pid_t) -> (url: URL, frame: CGRect)? {
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success, let value,
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let window = value as! AXUIElement
        var document: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXDocumentAttribute as CFString, &document) == .success, let string = document as? String,
              let url = URL(string: string), url.isFileURL, url.pathExtension.lowercased() == "pdf" else { return nil }
        var position = CGPoint.zero, size = CGSize.zero
        var raw: CFTypeRef?
        if AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &raw) == .success, let raw {
            AXValueGetValue(raw as! AXValue, .cgPoint, &position)
        }
        if AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &raw) == .success, let raw {
            AXValueGetValue(raw as! AXValue, .cgSize, &size)
        }
        return (url, CGRect(origin: position, size: size))
    }

    /// The page of `url` the window shows, placed from the lines read on a picture of it (as a ⌥-click places it);
    /// nil without Screen Recording or when it can't be placed.
    private nonisolated static func visiblePage(of url: URL, in frame: CGRect) -> Int? {
        guard ScreenGrab.isAllowed, frame.width > 40, frame.height > 40,
              let window = ScreenGrab.windowPicture(at: CGPoint(x: frame.midX, y: frame.midY)),
              let document = openDocument(url) else { return nil }
        let lines = QuestionLocator.readLines(QuestionLocator.opaque(window.image), size: window.frame.size, accurate: false).map {
            QuestionLocator.Line(text: $0.text, rect: $0.rect.offsetBy(dx: window.frame.minX, dy: window.frame.minY))
        }
        guard let placement = PDFFigureSource.place(lines: lines, in: document) else { return nil }
        return document.index(for: placement.page)
    }

    /// The crop with soft corners, for when nothing better than the crop can be shown.
    static func softened(_ image: NSImage) -> NSImage {
        let size = image.size
        return NSImage(size: size, flipped: true) { rect in
            NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).addClip()
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            return true
        }
    }

    /// While the model reads the picture the question is a soft placeholder; when it has, the
    /// question is drawn typeset in its place. If the reading fails, disagrees with the numbers the Mac
    /// read, or takes longer than `FastTranscription.placeholderLimit`, the crop is shown with soft corners;
    /// a reading accepted later (the solve's) still replaces it.
    private func awaitTranscription(
        of session: QuestionSession, picture: (image: NSImage, frame: CGRect), reading: PictureReading, width: CGFloat, fontSize: CGFloat
    ) {
        let settle: (QuestionTranscription?) -> Void = { [weak self, weak session] transcription in
            guard let self, let session, self.model.question?.session === session else { return }
            let data = picture.image.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?.representation(using: .jpeg, properties: [.compressionFactor: 0.9])
            let typeset = transcription.flatMap { found -> RenderedQuestion? in
                guard found.isUsable, found.agrees(withReading: reading.ocrText) else { return nil }
                return RenderedQuestion.make(
                    found, picture: data, detected: reading.figureBoxes, width: width, pictureWidth: picture.frame.width, fontSize: fontSize,
                    vector: reading.vector
                )
            }
            // The crop is shown once; after that only a typeset reading replaces what is there.
            guard typeset != nil || self.model.question?.isPlaceholder == true else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                if let typeset {
                    session.shownStatement = typeset.plainText
                    self.model.question?.ink = typeset.image
                    self.model.question?.rendered = typeset
                    self.model.question?.inkBodySize = typeset.bodySize
                    self.model.question?.sourceFrame.size = typeset.image.size
                } else {
                    let crop = Self.softened(picture.image)
                    crop.size = picture.frame.size
                    self.model.question?.ink = crop
                    self.model.question?.inkBodySize = 13
                    self.model.question?.sourceFrame.size = picture.frame.size
                }
                self.model.question?.isPlaceholder = false
            }
        }
        // The fast reading is shown only if it keeps the numbers the Mac read; else the crop, until the solve's.
        session.rejectsFastTranscription = { $0.rejection(part: nil, reading: reading.ocrText) }
        session.onFastTranscriptionMissed = { settle(nil) }
        session.onTranscription = settle
        // A reply that never comes (no key, offline), or a stream that is slow or stuck: the crop, not the grey
        // bars for ever (`watchPlaceholder`).
        placeholderFallback = { settle(nil) }
    }

    // MARK: Closing

    func requestClose() {
        guard model.question != nil else { return }
        model.isClosing = true
        model.isDimmed = false
        // The fade ends in `finishClosing`; if that never comes (an animation that did not
        // run) the stage would stay, and Esc with it.
        let closing = model.question?.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, self.model.isClosing, self.model.question?.id == closing else { return }
            self.finishClosing()
        }
    }

    /// Esc: a similar question steps back to the original, else close.
    func escape() {
        // A reading still on its way must not open the stage after Esc.
        clickGeneration += 1
        if let session = model.question?.session as? QuestionSession, session.mode == .variant {
            session.backToOriginal()
        } else if model.question != nil {
            // Esc again while it is already closing: close now.
            if model.isClosing { finishClosing(); return }
            requestClose()
        } else {
            model.notice = nil
            clearIsland(closing: nil)
            hidePanel()
        }
    }

    /// The session this controller last put in the notch, so closing clears it even when the
    /// stage's session was replaced since (a placeholder by its reading).
    private weak var islandSession: QuestionSession?

    private func publishToIsland(_ session: QuestionSession) {
        islandSession = session
        NotchPillController.shared.island.question = session
    }

    /// After Esc the notch goes back to its usual rows: it drops the exercise this controller showed,
    /// whichever session the stage held last, and keeps one the reader window put there.
    nonisolated static func clearsIsland(current: AnyObject?, closing: AnyObject?, published: AnyObject?) -> Bool {
        guard let current else { return false }
        return current === closing || current === published
    }

    private func clearIsland(closing session: QuestionSession?) {
        let island = NotchPillController.shared.island
        if Self.clearsIsland(current: island.question, closing: session, published: islandSession) { island.question = nil }
        islandSession = nil
    }

    func finishClosing() {
        if let active = model.question, let session = active.session as? QuestionSession {
            remember(session, ink: active.ink)
        }
        clearIsland(closing: model.question?.session as? QuestionSession)
        model.question = nil
        model.isClosing = false
        model.isDimmed = false
        model.source = nil
        hidePanel()
    }

    /// A question worked on in another app becomes a review card, under that app's name.
    private func remember(_ session: QuestionSession, ink: NSImage) {
        guard let grade = session.reviewGrade, let solution = session.solution, let part = session.part else { return }
        let source = model.source?.appName ?? "Screen"
        StudyStore.shared.recordQuestion(
            label: session.question.label, statement: String(session.question.text.prefix(400)), solution: part,
            subject: solution.subject, topic: part.topic, image: ink, documentName: source, pageIndex: 0, grade: grade
        )
    }

    // MARK: The panel

    private func hidePanel() {
        panel?.orderOut(nil)
        ClickMonitor.shared.interceptsEscape = false
        removeEscapeMonitors()
    }

    // The event tap only sees key presses when Input Monitoring allows it, and says nothing
    // when it doesn't, so Esc never arrived. These two don't depend on the tap: the local one
    // while the stage is key (the usual case), the global one while another app is.
    private var localEscapeMonitor: Any?
    private var globalEscapeMonitor: Any?
    private var lastEscape: TimeInterval = 0

    private func installEscapeMonitors() {
        if localEscapeMonitor == nil {
            localEscapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                if self?.panel?.isVisible == true, ChoiceKeys.handle(event) { return nil }
                guard event.keyCode == 53, let self, self.panel?.isVisible == true else { return event }
                anywhereLog.info("escape pressed: local monitor")
                self.handleEscapeOnce()
                return nil
            }
        }
        if globalEscapeMonitor == nil, CGPreflightListenEventAccess() {
            globalEscapeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 53 else {
                    MainActor.assumeIsolated { if self?.panel?.isVisible == true { _ = ChoiceKeys.handle(event) } }
                    return
                }
                anywhereLog.info("escape pressed: global monitor")
                MainActor.assumeIsolated { self?.handleEscapeOnce() }
            }
        }
    }

    private func removeEscapeMonitors() {
        if let localEscapeMonitor { NSEvent.removeMonitor(localEscapeMonitor) }
        if let globalEscapeMonitor { NSEvent.removeMonitor(globalEscapeMonitor) }
        localEscapeMonitor = nil
        globalEscapeMonitor = nil
    }

    /// One key press can arrive through the tap and a monitor: act on it once.
    private func handleEscapeOnce() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastEscape > 0.15 else { return }
        lastEscape = now
        escape()
    }

    private func show(on screen: NSScreen) {
        ClickMonitor.shared.interceptsEscape = true
        installEscapeMonitors()
        let panel = self.panel ?? makePanel()
        panel.setFrame(screen.frame, display: true)
        panel.orderFrontRegardless()
        // Key without bringing LearnLayer forward (non-activating), so the first
        // click on the mascot or a button is that click, not one that only focuses.
        panel.makeKey()
        self.panel = panel
    }

    private func makePanel() -> StagePanel {
        let panel = StagePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.onEscape = { [weak self] in self?.escape() }

        // The app behind, blurred by the window server: no screen capture needed.
        let container = NSView()
        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.alphaValue = 0
        blur.autoresizingMask = [.width, .height]
        container.addSubview(blur)
        let host = FirstClickHostingView(rootView: AnyView(AnywhereView(model: model, controller: self)
            .environment(\.voiceTutor, voice)
            .environment(\.mascotController, mascot)))
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        panel.contentView = container
        self.blur = blur
        model.onDimChange = { [weak self] dimmed in
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                self?.blur?.animator().alphaValue = dimmed ? 1 : 0
            }
        }
        return panel
    }

    // MARK: Coordinates

    /// Global top-left points (Accessibility) to the panel's top-left points.
    private func local(_ point: CGPoint, on screen: NSScreen) -> CGPoint {
        let top = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        return CGPoint(x: point.x - screen.frame.minX, y: point.y - (top - screen.frame.maxY))
    }

    private func local(_ rect: CGRect, on screen: NSScreen) -> CGRect {
        CGRect(origin: local(rect.origin, on: screen), size: rect.size)
    }

    private func screen(containing point: CGPoint) -> NSScreen {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let flipped = CGPoint(x: point.x, y: top - point.y)
        return NSScreen.screens.first { $0.frame.contains(flipped) } ?? NSScreen.main ?? NSScreen.screens[0]
    }
}

/// A small word near the click: reading, or that nothing could be read.
struct Notice: Equatable {
    let text: String
    let at: CGPoint
}

@Observable
final class AnywhereModel {
    var isEnabled = false
    var question: ActiveQuestion?
    var isClosing = false
    var notice: Notice?
    var source: ScreenQuestion?
    var isDimmed = false {
        didSet { if isDimmed != oldValue { onDimChange?(isDimmed) } }
    }
    @ObservationIgnored var onDimChange: ((Bool) -> Void)?
}

/// Over another app the stage's window is never the key one when the click
/// comes: without this the first click on the mascot (or "Solution") would only
/// focus the panel and do nothing, so it seemed to work only some of the time.
/// Not generic: a generic NSHostingView subclass crashes the Release compiler (Swift 6.2).
final class FirstClickHostingView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A borderless panel that can take typing (answers, questions) without
/// bringing LearnLayer to the front; Esc goes to the controller.
final class StagePanel: NSPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

struct AnywhereView: View {
    let model: AnywhereModel
    let controller: AnywhereController

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if let question = model.question {
                QuestionOverlay(
                    active: question,
                    isClosing: model.isClosing,
                    onRequestClose: { controller.requestClose() },
                    onClosed: { controller.finishClosing() },
                    closesOnBackdropTap: false
                )
                .id(question.id)
            }
            if let notice = model.notice {
                Text(verbatim: notice.text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.black.opacity(0.75)))
                    .position(x: notice.at.x + 40, y: notice.at.y - 18)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.notice)
    }
}

/// The question's text in white, set as it would be lifted from a page.
enum WrittenInk {
    static func image(of text: String, width: CGFloat, fontSize: CGFloat = 17) -> NSImage {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize),
            .foregroundColor: NSColor.white,
            .paragraphStyle: style,
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        let bounds = string.boundingRect(with: CGSize(width: width, height: 2000), options: [.usesLineFragmentOrigin, .usesFontLeading])
        let size = CGSize(width: ceil(bounds.width) + 12, height: ceil(bounds.height) + 8)
        return NSImage(size: size, flipped: true) { _ in
            string.draw(with: CGRect(x: 6, y: 4, width: width, height: bounds.height + 4), options: [.usesLineFragmentOrigin, .usesFontLeading])
            return true
        }
    }
}

extension ScreenQuestion {
    /// Only the region's question, when the text read through Accessibility
    /// runs on into the next one (or starts at the one before); a figure
    /// found in the region counts as the question's.
    nonisolated func trimmed(to region: QuestionRegion) -> ScreenQuestion {
        var kept = text
        let whole = text as NSString
        let starts = AccessibilityReader.topLabel.matches(in: text, range: NSRange(location: 0, length: whole.length))
        func number(_ label: String) -> Int? { label.split(whereSeparator: { !$0.isNumber }).last.flatMap { Int($0) } }
        if starts.count >= 2, let label = region.label, let wanted = number(label),
           let index = starts.lastIndex(where: { number(whole.substring(with: $0.range)) == wanted }) {
            let from = starts[index].range.location
            let to = index + 1 < starts.count ? starts[index + 1].range.location : whole.length
            let part = whole.substring(with: NSRange(location: from, length: to - from)).trimmingCharacters(in: .whitespacesAndNewlines)
            // Only when the clicked line is in it, otherwise the two readings disagree.
            // A focus longer than the part is the whole page (Preview exposes one
            // block for it), so it says nothing about where the click was.
            let clicked = String(focus.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
            let focusIsWholeText = focus.count > part.count
            if part.count >= 12, clicked.isEmpty || focusIsWholeText || part.contains(clicked) { kept = part }
        }
        // Text that still runs past the question, or starts at another one (Preview gives a whole
        // page as one block): the question as the Mac read it from the picture, never the page.
        if let wanted = number(region.label ?? ""), region.text.count >= 12 {
            let ns = kept as NSString
            let first = AccessibilityReader.topLabel.firstMatch(in: kept, range: NSRange(location: 0, length: ns.length))
            let leading = first.flatMap { number(ns.substring(with: $0.range)) }
            let pageSized = kept.count > max(600, region.text.count * 2)
            if pageSized || (leading != nil && leading != wanted) { kept = region.text }
        }
        if let part = region.part { kept = Self.keepingPart(part, of: kept) }
        var question = ScreenQuestion(
            text: kept, frame: frame, appName: appName, bundleID: bundleID,
            hasImage: hasImage || region.hasFigure, method: method + "+region"
        )
        question.focus = focus
        return question
    }
}

extension ScreenQuestion {
    /// A question's text cut to one numbered part ("2.1"): the statement
    /// above the first part, then that part alone (not its siblings).
    nonisolated static func keepingPart(_ part: String, of text: String) -> String {
        let ns = text as NSString
        let marker = #"(?m)^[ \t]*(?:[*★✱•▪■]\s*)?"#
        let all = try! NSRegularExpression(pattern: marker + #"\d{1,2}\.(?:\d{1,2}[.)]|\(AE\d{4}\))"#)
            .matches(in: text, range: NSRange(location: 0, length: ns.length))
        let own = try! NSRegularExpression(pattern: marker + NSRegularExpression.escapedPattern(for: part) + #"(?![0-9])"#)
        guard let mine = own.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              let first = all.first else { return text }
        let next = all.first { $0.range.location > mine.range.location }
        let stem = ns.substring(to: first.range.location).trimmingCharacters(in: .whitespacesAndNewlines)
        let end = next?.range.location ?? ns.length
        let body = ns.substring(with: NSRange(location: mine.range.location, length: end - mine.range.location)).trimmingCharacters(in: .whitespacesAndNewlines)
        return stem.isEmpty ? body : stem + "\n" + body
    }
}

extension ExamQuestion {
    /// A question read from another app: its label (if it starts with one)
    /// and its text, which is also the whole group the model sees.
    init(screen: ScreenQuestion) {
        let text = TextNormalizer.normalize(screen.text)
        let top = Self.leadingLabel(of: text) ?? "Q"
        // Its parts ("a)", "b)"…), and the one under the pointer: that is the
        // part to work on, with the rest as its context.
        let parts = Self.partLabels(in: text)
        var label = top
        if !parts.isEmpty {
            let focus = TextNormalizer.normalize(screen.focus).trimmingCharacters(in: .whitespacesAndNewlines)
            let at = focus.isEmpty ? NSNotFound : (text as NSString).range(of: String(focus.prefix(60))).location
            if at != NSNotFound, let part = parts.last(where: { $0.location <= at }) { label = part.label }
        }
        self.init(
            label: label, group: top, pageIndex: 0, labelBounds: .zero, bounds: screen.frame,
            text: text, groupText: text, groupLabels: parts.isEmpty ? [top] : parts.map(\.label)
        )
    }

    /// "a)", "(b)", "(iii)" at the start of a line, where each part begins.
    private static func partLabels(in text: String) -> [(label: String, location: Int)] {
        let pattern = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(\(?([a-h]|"# + QuestionDetector.romanSubPattern + #")\))[ \t]"#)
        let matches = pattern.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
        let kept = QuestionDetector.inRomanSequence(matches.map { (text as NSString).substring(with: $0.range(at: 2)) })
        return zip(matches, kept).filter(\.1).map { match, _ in
            ((text as NSString).substring(with: match.range(at: 1)), match.range.location)
        }
    }

    private static func leadingLabel(of text: String) -> String? {
        let pattern = try! NSRegularExpression(pattern: #"^\s*(?:(?:Questão|Pergunta|Exercício|Question|Exercise|Problem)\s+(\d{1,2})|([IVX]+\.\d+)\)|\(?(\d{1,2}(?:\.\d{1,2})*)[\.\)]|\(?([a-h])\))"#)
        guard let match = pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        for group in 1...4 {
            if let range = Range(match.range(at: group), in: text) { return String(text[range]) }
        }
        return nil
    }
}

/// Which apps ⌥-click could read, to decide what to build next (a browser
/// extension, a capture). Only counts and app names; never the text.
enum AnywhereLog {
    static func record(_ found: ScreenQuestion?, at point: CGPoint) {
        guard let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LearnLayer", isDirectory: true).appendingPathComponent("anywhere-log.jsonl")
        else { return }
        let app = found?.appName ?? NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        let entry: [String: Any] = [
            "date": ISO8601DateFormatter().string(from: Date()),
            "app": app,
            "read": found != nil,
            "method": found?.method ?? "",
            "characters": found?.text.count ?? 0,
            "hasImage": found?.hasImage ?? false,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: entry), var line = String(data: data, encoding: .utf8) else { return }
        line += "\n"
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }
}

extension AnywhereLog {
    /// A captured area: whether a picture came back, so a capture that gives nothing can be told apart.
    static func recordCapture(outcome: String, status: Int32, bytes: Int) {
        guard let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LearnLayer", isDirectory: true).appendingPathComponent("anywhere-log.jsonl")
        else { return }
        let entry: [String: Any] = [
            "date": ISO8601DateFormatter().string(from: Date()), "app": "Screen", "method": "capture",
            "outcome": outcome, "status": Int(status), "bytes": bytes, "read": bytes > 0,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: entry), let text = String(data: data, encoding: .utf8) else { return }
        let line = Data((text + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(line); try? handle.close()
        } else {
            try? line.write(to: url)
        }
    }
}

/// The text in a captured picture, read on the Mac (Vision): free, and good
/// enough to tell the model what is there; the picture itself goes along.
enum ScreenText {
    static func recognize(in bitmap: NSBitmapImageRep) -> String {
        guard let cgImage = bitmap.cgImage else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["pt-PT", "en-US"]
        request.usesLanguageCorrection = true
        try? VNImageRequestHandler(cgImage: cgImage).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}

/// Pictures of the screen, only on the student's request (a captured area,
/// or the window of a question about a figure). Needs Screen Recording.
nonisolated enum ScreenGrab {
    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    static func requestAccess() {
        _ = CGRequestScreenCaptureAccess()
    }

    /// Blocks (up to `timeout` seconds) until the window server no longer lists the window.
    static func waitUntilGone(windowNumber: Int, timeout: TimeInterval = 0.5) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
            if !list.contains(where: { ($0[kCGWindowNumber as String] as? Int) == windowNumber }) { return }
            Thread.sleep(forTimeInterval: 0.02)
        }
    }

    static func mentionsFigure(_ text: String) -> Bool {
        let lower = text.lowercased()
        return ["figura", "figure", "gráfico", "grafico", "graph", "circuito", "circuit", "diagrama", "diagram", "esquema", "tabela", "table", "imagem", "image"]
            .contains { lower.contains($0) }
    }

    /// A picture of the window under `point` (global, top-left origin), its
    /// frame in the same coordinates and its app's name; read on the Mac.
    static func windowPicture(at point: CGPoint) -> (image: CGImage, frame: CGRect, owner: String)? {
        let own = ProcessInfo.processInfo.processIdentifier
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        var found: (id: Int, frame: CGRect, owner: String)?
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerPID as String] as? Int32) != own,
                  let id = info[kCGWindowNumber as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat]
            else { continue }
            let frame = CGRect(x: bounds["X"] ?? 0, y: bounds["Y"] ?? 0, width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0)
            if frame.contains(point) {
                found = (id, frame, info[kCGWindowOwnerName as String] as? String ?? "")
                break
            }
        }
        guard let found else { return nil }
        // PNG: the page's edges and thin lines stay exact for the analysis.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("LearnLayer-window-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-l\(found.id)", "-x", "-o", "-t", "png", file.path]
        try? process.run()
        process.waitUntilExit()
        guard let image = decodedPicture(at: file) else { return nil }
        return (image, pictureFrame(of: image, window: found.frame), found.owner)
    }

    /// Where the picture of a window lies on screen. A full-screen Preview's picture holds its hidden toolbar too, above
    /// the screen: taller than the window's bounds, with the same width and bottom. Read into the bounds, its lines
    /// were squeezed and the page placed too low, so a click opened the question above the one clicked.
    static func pictureFrame(of image: CGImage, window frame: CGRect) -> CGRect {
        guard frame.width > 0, image.width > 0 else { return frame }
        let scale = CGFloat(image.width) / frame.width
        let height = CGFloat(image.height) / scale
        guard abs(height - frame.height) > 1 else { return frame }
        return CGRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
    }

    /// The picture in `file`, with its bytes and pixels taken now: one that reads its file when first drawn
    /// finds it gone (the capture's file is deleted right after), and is blank.
    static func decodedPicture(at file: URL) -> CGImage? {
        guard let data = try? Data(contentsOf: file),
              let source = CGImageSourceCreateWithData(data as CFData, nil)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}

/// How long each step of a ⌥-click took, for the log ("window picture 412 · lines 80 · … · total 640 ms").
nonisolated final class StageClock: @unchecked Sendable {
    private let lock = NSLock()
    private let start = Date()
    private var last = Date()
    private var parts: [String] = []

    func mark(_ name: String) {
        lock.lock(); defer { lock.unlock() }
        let now = Date()
        parts.append("\(name) \(Int(now.timeIntervalSince(last) * 1000))")
        last = now
    }

    var summary: String {
        lock.lock(); defer { lock.unlock() }
        return parts.joined(separator: " · ") + " · total \(Int(Date().timeIntervalSince(start) * 1000)) ms"
    }
}
