//
//  SelfTest.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit

/// Debug-only scripted run used to check the UI without clicking by hand.
/// Launch with `-selfTest`; snapshots of the window are written as PNGs to the
/// app's temporary directory (inside its sandbox container), then the app quits.
enum SelfTest {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-selfTest") }

    static func runIfRequested(reader: ReaderModel) async {
        if ProcessInfo.processInfo.arguments.contains("-layoutCheck") {
            await layoutCheck(reader: reader)
            return
        }
        guard isRequested else { return }
        var failure: String?
        defer {
            if let failure {
                print("SelfTest FAIL: \(failure)")
                exit(EXIT_FAILURE)
            }
            DebugExit.finish()
        }
        guard let sample = Bundle.main.url(forResource: "Sample", withExtension: "pdf") else {
            print("SelfTest: Sample.pdf is missing from the app bundle.")
            return
        }
        let output = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("SelfTest")
        try? FileManager.default.removeItem(at: output)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        print("SelfTest output: \(output.path)")

        let cacheReport = await checkCache(sample: sample)
        await pause(1.0)
        if let pill = NotchPillController.shared.panel {
            snapshot("00-notch-pill", windowNumber: pill.windowNumber, to: output)
        }
        reader.open(sample)
        await pause(0.8)
        snapshot("01-open", reader: reader, to: output)

        reader.zoomIn()
        await pause(0.5)
        snapshot("02-zoom-in", reader: reader, to: output)

        reader.zoomToFit()
        await pause(0.5)
        snapshot("03-fit", reader: reader, to: output)

        click(reader: reader, pointOnPage: CGPoint(x: 300, y: 660))
        await pause(0.3)
        let proseOpenedExplanation = reader.explanation != nil
        snapshot("04-prose-click", reader: reader, to: output)

        let page = reader.pdfView?.document?.page(at: 0)
        let equationMatch = page.flatMap { EquationDetector.firstEquation(on: $0, containing: "x(t)") }
        let equationPoint = equationMatch.map { CGPoint(x: $0.bounds.midX, y: $0.bounds.midY) } ?? CGPoint(x: 300, y: 560)
        if let equationMatch, let pdfView = reader.pdfView, let page {
            pdfView.go(to: equationMatch.bounds, on: page)
            await pause(0.3)
        }
        NSApp.activate()
        reader.pdfView?.window?.makeKeyAndOrderFront(nil)

        let clickTime = Date()
        click(reader: reader, pointOnPage: equationPoint)
        await pause(0.5)
        var openedBy = reader.explanation != nil ? "click" : "none"
        if reader.explanation == nil, let pdfView = reader.pdfView as? ReaderPDFView, let page {
            if pdfView.openEquation(at: equationPoint, on: page) { openedBy = "direct" }
            await pause(0.3)
        }
        let menuOffered = reader.explanation?.session.intent == nil && reader.explanation != nil
        await pause(0.6)
        snapshot("04a-menu", reader: reader, to: output)
        reader.explanation?.session.choose(.tryIt)
        await pause(0.1)
        snapshot("04-lifting", reader: reader, to: output)
        let session = reader.explanation?.session
        if session == nil {
            failure = SelfTestReport.failure(explanationOpen: false, equationText: nil, visibleSteps: -1, parameter: .nan)
        }
        // A live explanation takes a while; wait for it (up to a minute).
        for _ in 0..<120 {
            if case .loading = session?.state { await pause(0.5) } else { break }
        }
        let firstLoadSeconds = Date().timeIntervalSince(clickTime)
        await pause(1.0)
        snapshot("05-question", reader: reader, to: output)
        if let script = session?.script, let json = try? JSONEncoder().encode(script) {
            try? json.write(to: output.appendingPathComponent("script.json"))
        }
        session?.answer("not part of the equation")
        await pause(0.4)
        snapshot("06-not-quite", reader: reader, to: output)
        session?.showHint()
        await pause(1.0)
        snapshot("07-hint", reader: reader, to: output)
        session?.showAll()
        await pause(0.4)
        snapshot("08-step", reader: reader, to: output)
        // Axes take 0.6 s, then the curve draws for 2.6 s. This frame is mid-curve.
        await pause(1.5)
        snapshot("09-animation-drawing", reader: reader, to: output)
        await pause(2.2)
        snapshot("10-animation-done", reader: reader, to: output)
        session?.setParameterValue(4)
        session?.replayCar()
        await pause(1.2)
        snapshot("11-a-changed", reader: reader, to: output)
        await pause(2.0)

        pressEscape(reader: reader)
        await pause(1.2)
        snapshot("12-closed", reader: reader, to: output)

        // Clicking the same equation again should come straight from the cache.
        click(reader: reader, pointOnPage: equationPoint)
        await pause(0.2)
        let intentBeforeChoosing = reader.explanation.map { "\(String(describing: $0.session.intent))" } ?? "no explanation"
        reader.explanation?.session.choose(.solve)
        await pause(0.05)
        let secondClickState = reader.explanation.map { "\($0.session.state)" } ?? "nil"
        await pause(4.0)
        snapshot("13-solve", reader: reader, to: output)
        let solvingShown = reader.explanation?.session.solvingLines.count ?? 0
        // Resize the window while the explanation is open: it should follow.
        if let window = reader.pdfView?.window {
            let frame = window.frame
            window.setFrame(CGRect(x: frame.minX, y: frame.minY, width: frame.width * 0.75, height: frame.height), display: true)
            await pause(1.0)
            snapshot("13c-resized", reader: reader, to: output)
            window.setFrame(frame, display: true)
            await pause(0.5)
        }
        pressEscape(reader: reader)
        await pause(1.0)

        // "Explain This Step" on a selected line.
        var selectionExplained = "nil"
        if let pdfView = reader.pdfView, let page = pdfView.document?.page(at: 0) {
            pdfView.currentSelection = page.selection(for: CGRect(x: 190, y: 548, width: 215, height: 26))
            pdfView.perform(NSSelectorFromString("explainSelection"))
            // The curve draws for about three seconds; wait until it has left the origin.
            await pause(3.8)
            selectionExplained = reader.explanation?.equation.text ?? "nil"
            snapshot("13b-explain-step", reader: reader, to: output)
            pressEscape(reader: reader)
            await pause(1.0)
        }

        // Spaced repetition: the explanation above became a card. Make it due
        // now, then go through it in the review panel opened from the pill.
        let store = StudyStore.shared
        let cardsAfterExplaining = store.cards.count
        let subject = store.currentSubject ?? "nil"
        if let card = store.cards.first { store.grade(card.id, .again) }
        await pause(0.5)
        if let pill = NotchPillController.shared.panel {
            snapshot("14-pill-with-review", windowNumber: pill.windowNumber, to: output)
            NotchPillController.shared.setExpanded(true)
            await pause(0.8)
            snapshot("14b-island-open", windowNumber: pill.windowNumber, to: output)
            NotchPillController.shared.setExpanded(false)
            await pause(0.6)
        }
        NotchPillController.shared.reviews.show()
        await pause(0.8)
        let reviewWindow = NotchPillController.shared.reviews.window
        if let reviewWindow { snapshot("15-review-question", windowNumber: reviewWindow.windowNumber, to: output) }
        pressKey(" ", keyCode: 49, in: reviewWindow)
        await pause(0.6)
        if let reviewWindow { snapshot("16-review-answer", windowNumber: reviewWindow.windowNumber, to: output) }
        pressKey("3", keyCode: 20, in: reviewWindow)
        await pause(0.6)
        if let reviewWindow { snapshot("17-review-done", windowNumber: reviewWindow.windowNumber, to: output) }
        let dueAfterReview = store.reviewsDueToday
        let lastGrade = store.cards.first?.history.last?.rawValue ?? "nil"

        // Exam questions: click I.2's label, then hint, an attempt, the solution and the graph.
        var examReport = "not run"
        var variantReport = "not run"
        if let exam = Bundle.main.url(forResource: "SampleExam", withExtension: "pdf") {
            reader.open(exam)
            // The review panel took focus; a click on an inactive window only activates it.
            NotchPillController.shared.reviews.window?.orderOut(nil)
            NSApp.activate()
            reader.pdfView?.window?.makeKeyAndOrderFront(nil)
            await pause(1.5)
            if let page = reader.pdfView?.document?.page(at: 0),
               let question = QuestionDetector.questions(on: page).first(where: { $0.label == "I.2" }) {
                click(reader: reader, pointOnPage: CGPoint(x: question.labelBounds.midX, y: question.labelBounds.midY))
                await pause(1.5)
                snapshot("20-question-options", reader: reader, to: output)
                let questionSession = reader.question?.session as? QuestionSession
                questionSession?.choose(.hint)
                await pause(0.5)
                snapshot("21-question-hint", reader: reader, to: output)
                questionSession?.choose(.tryIt)
                questionSession?.check(attempt: "sigma/(2*eps0)*(1-abs(z)/sqrt(z^2+R^2))*sign(z)")
                let correct = questionSession?.attemptResult.map { "\($0)" } ?? "nil"
                questionSession?.check(attempt: "sigma/(2*eps0)*(1-z/sqrt(z^2+R^2))")
                let wrong = questionSession?.attemptResult.map { "\($0)" } ?? "nil"
                await pause(0.5)
                snapshot("22-question-try", reader: reader, to: output)
                questionSession?.choose(.solution)
                questionSession?.finishCascade()
                questionSession?.nextStep()
                questionSession?.nextStep()
                questionSession?.toggleGraph()
                await pause(3.5)
                snapshot("23-question-solution", reader: reader, to: output)
                if let pill = NotchPillController.shared.panel {
                    NotchPillController.shared.setExpanded(true)
                    await pause(0.8)
                    snapshot("23b-island-question", windowNumber: pill.windowNumber, to: output)
                    NotchPillController.shared.setExpanded(false)
                }
                if let followUp = questionSession?.followUps.first {
                    questionSession?.toggleGraph()
                    questionSession?.ask(followUp)
                    await pause(1.2)
                    snapshot("23c-question-followup", reader: reader, to: output)
                }
                // A similar question with new numbers (a real call to the fast model).
                if questionSession?.canPractiseVariant == true {
                    questionSession?.tryVariant()
                    for _ in 0..<60 where questionSession?.variantState == .loading { await pause(0.5) }
                    await pause(0.5)
                    snapshot("23d-variant", reader: reader, to: output)
                    if let answer = questionSession?.variantAnswer {
                        questionSession?.checkVariant(String(answer * 1.3))
                        let wrongVariant = questionSession?.variantResult.map { "\($0)" } ?? "nil"
                        questionSession?.checkVariant(String(answer))
                        variantReport = "variant=\(questionSession?.variantResult.map { "\($0)" } ?? "nil") wrongVariant=\(wrongVariant) values=\(questionSession?.variant?.values.map { "\($0.name)=\($0.value)" } ?? []) answer=\(answer)"
                        await pause(0.4)
                        snapshot("23e-variant-right", reader: reader, to: output)
                    } else {
                        variantReport = "variant=\(questionSession.map { "\(String(describing: $0.variantState))" } ?? "nil")"
                    }
                }
                examReport = "explanationOpen=\(reader.explanation != nil) questionOpen=\(reader.question != nil) label=\(question.labelBounds) state=\(questionSession.map { "\($0.state)" } ?? "nil") " + "detected=\(QuestionDetector.questions(on: page).map(\.label)) confirmed=\(questionSession?.isConfirmed ?? false) "
                    + variantReport + " correctAttempt=\(correct) wrongAttempt=\(wrong) answerShown=\(questionSession?.showsAnswer ?? false)"
                pressEscape(reader: reader)
                await pause(0.8)

                // The question needed the solution, so it became a review card: review it now.
                if let card = store.cards.first(where: { $0.questionLabel == "I.2" }) {
                    store.grade(card.id, .again)
                    examReport += " questionCard=\(card.history.map(\.rawValue))"
                    NotchPillController.shared.reviews.show()
                    await pause(0.8)
                    if let window = NotchPillController.shared.reviews.window {
                        snapshot("25-review-exam-question", windowNumber: window.windowNumber, to: output)
                        pressKey("h", keyCode: 4, in: window)
                        await pause(0.5)
                        snapshot("25b-review-exam-hint", windowNumber: window.windowNumber, to: output)
                        pressKey(" ", keyCode: 49, in: window)
                        await pause(0.8)
                        snapshot("26-review-exam-answer", windowNumber: window.windowNumber, to: output)
                        pressKey("3", keyCode: 20, in: window)
                        await pause(0.5)
                        window.orderOut(nil)
                    }
                    // Back to the question from its card, after scrolling away.
                    reader.pdfView?.go(to: reader.pdfView!.document!.page(at: reader.pdfView!.document!.pageCount - 1)!)
                    await pause(0.4)
                    let shown = reader.show(card)
                    await pause(1.0)
                    snapshot("27-open-in-pdf", reader: reader, to: output)
                    examReport += " openInPDF=\(shown) page=\(reader.pdfView?.currentPage.flatMap { reader.pdfView?.document?.index(for: $0) } ?? -1)"
                    examReport += " weakSpots=\(store.weakSpots.map { "\($0.topic):\($0.struggles)/\($0.cards.count)" })"
                    NotchPillController.shared.reviews.showWeakSpots()
                    await pause(0.8)
                    if let window = NotchPillController.shared.reviews.window {
                        snapshot("28-weak-spots", windowNumber: window.windowNumber, to: output)
                        window.orderOut(nil)
                    }
                    reader.pdfView?.window?.makeKeyAndOrderFront(nil)
                    await pause(0.5)
                } else {
                    examReport += " questionCard=none"
                }

                // "Ask About This" on a passage of prose.
                if let pdfView = reader.pdfView,
                   let selection = page.selection(for: CGRect(x: 72, y: 640, width: 450, height: 40)) {
                    pdfView.currentSelection = selection
                    pdfView.perform(NSSelectorFromString("explainSelection"))
                    await pause(0.4)
                    let passageSession = reader.question?.session as? SelectionSession
                    passageSession?.choose(.explain)
                    await pause(1.0)
                    snapshot("24-passage-explain", reader: reader, to: output)
                    examReport += " passage=\(passageSession?.passage.prefix(40) ?? "nil") passageReady=\(passageSession?.help != nil)"
                    pressEscape(reader: reader)
                    await pause(0.8)
                }
            }
        }

        let report = """
            exam=\(examReport)
            menuOffered=\(menuOffered)
            intentBeforeSolve=\(intentBeforeChoosing) solvingLines=\(solvingShown) solvingCheck=\(Verifier.solvingOutcome(ExplanationScript.loadMock()?.solving ?? []))
            selectionExplained=\(selectionExplained)
            verified=\(session.map { !$0.isUnverified } ?? false)
            cardsAfterExplaining=\(cardsAfterExplaining)
            subject=\(subject)
            dueAfterReview=\(dueAfterReview)
            lastGrade=\(lastGrade)
            proseClickOpenedExplanation=\(proseOpenedExplanation)
            equationText=\(session?.equation.text ?? "nil")
            answerRect=\(session?.equation.rectOnPage(of: "a").map { "\($0)" } ?? "nil")
            cache=\(cacheReport)
            parsedCannedResponse=\(parseCannedResponse())
            state=\(session.map { "\($0.state)" } ?? "nil")
            mode=\(session?.script?.mode.map { "\($0)" } ?? "nil")
            firstLoadSeconds=\(firstLoadSeconds.formatted(.number.precision(.fractionLength(1))))
            secondClickStateAfter50ms=\(secondClickState)
            explanationOpenAfterEscape=\(reader.explanation != nil)
            openedBy=\(openedBy)
            parameter=\(session?.parameterValue ?? .nan)
            visibleSteps=\(session?.visible.count ?? -1)

            """
        try? report.write(to: output.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        if failure == nil {
            failure = SelfTestReport.failure(
                explanationOpen: session != nil,
                equationText: session?.equation.text,
                visibleSteps: session?.visible.count ?? -1,
                parameter: session?.parameterValue ?? .nan
            )
        }
    }

    /// Without any UI: explains the sample equation twice and checks that the
    /// second time is answered at once from the cache.
    private static func checkCache(sample: URL) async -> String {
        guard let document = PDFDocument(url: sample), let page = document.page(at: 0),
              let match = EquationDetector.firstEquation(on: page, containing: "x(t)")
                  ?? EquationDetector.equation(at: CGPoint(x: 300, y: 560), on: page)
        else { return "no equation detected" }
        func makeSession() -> ExplanationSession {
            ExplanationSession(equation: Equation(
                page: page, pageIndex: 0, bounds: match.bounds, text: match.text,
                context: EquationDetector.context(around: match.bounds, on: page)
            ))
        }
        let first = makeSession()
        let start = Date()
        first.load()
        for _ in 0..<120 {
            if case .loading = first.state { await pause(0.25) } else { break }
        }
        let firstSeconds = Date().timeIntervalSince(start)
        let second = makeSession()
        second.load()
        let secondReady = if case .ready = second.state { true } else { false }
        return "first=\(first.state) in \(firstSeconds.formatted(.number.precision(.fractionLength(1))))s, secondReadyImmediately=\(secondReady)"
    }

    /// Runs a typical OpenRouter reply through the same parser the app uses.
    private static func parseCannedResponse() -> String {
        let content = "```json\n{\"equation\":\"E = mc²\",\"steps\":[{\"kind\":\"question\",\"text\":\"What does c stand for?\",\"answer\":\"c\",\"marks\":[],\"showsGraph\":false}],\"graph\":null}\n```"
        let body: [String: Any] = ["choices": [["message": ["content": content]]]]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return "encode failed" }
        do {
            let script = try OpenRouterClient.script(fromResponse: data)
            return "ok steps=\(script.steps.count) answer=\(script.steps.first?.answer ?? "nil")"
        } catch {
            return "failed: \(error.localizedDescription)"
        }
    }

    struct LayoutItem: Codable {
        var pdf: String
        var page: Int
        var label: String
        /// Window width to try, in points.
        var width: Double
        /// "solution", "timing" or "options".
        var show: String?
    }

    /// Why `-layoutCheck` cannot start, when `EvalLayout.json` is missing,
    /// unreadable or empty. Nil when there are items to open.
    static func missingLayoutInput() -> String? {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
        let listURL = directory.appendingPathComponent("EvalLayout.json")
        let expected = #"a JSON array of {"pdf", "page", "label", "width"}"#
        guard FileManager.default.fileExists(atPath: listURL.path) else {
            return EvalInputs.missingFile(command: "-layoutCheck", fileName: "EvalLayout.json", directory: directory, expected: expected)
        }
        guard let data = try? Data(contentsOf: listURL),
              let items = try? JSONDecoder().decode([LayoutItem].self, from: data)
        else {
            return EvalInputs.unreadableFile(command: "-layoutCheck", url: listURL, expected: expected)
        }
        if items.isEmpty {
            return "-layoutCheck: \(listURL.path) has no items. Expected \(expected)."
        }
        return nil
    }

    /// Debug-only: opens real exam questions at given window widths and
    /// snapshots the stage. Reads `EvalLayout.json` and the PDFs from the
    /// app's temporary directory. Launch with `-layoutCheck`.
    /// Keep the Mac awake for the whole run: `caffeinate -i` around the launch.
    private static func layoutCheck(reader: ReaderModel) async {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
        let output = directory.appendingPathComponent("Layout")
        try? FileManager.default.removeItem(at: output)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { DebugExit.finish() }
        if let message = missingLayoutInput() {
            print(message)
            return
        }
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("EvalLayout.json")),
              let items = try? JSONDecoder().decode([LayoutItem].self, from: data)
        else { return }
        // Progress must show up while the run is going, not when it ends.
        setvbuf(stdout, nil, _IONBF, 0)
        print("layoutCheck: \(items.count) items, output \(output.path)")
        await pause(1.5)
        for (index, item) in items.enumerated() {
            print("layoutCheck [\(index + 1)/\(items.count)] \(item.label): opening \(item.pdf)")
            reader.open(directory.appendingPathComponent(item.pdf))
            // A window that is not on screen swallows the click and the run stalls.
            guard let window = await visibleReaderWindow(reader: reader, timeout: 10) else {
                print("layoutCheck \(item.label): SKIP, no visible reader window after 10 s")
                continue
            }
            let frame = window.frame
            window.setFrame(CGRect(x: frame.minX, y: frame.minY, width: item.width, height: 820), display: true)
            await pause(1.0)
            guard let page = reader.pdfView?.document?.page(at: item.page),
                  let question = QuestionDetector.questions(on: page).first(where: { $0.label == item.label })
            else {
                print("layoutCheck \(item.label): SKIP, question not found on page \(item.page)")
                continue
            }
            reader.pdfView?.go(to: question.bounds, on: page)
            await pause(0.6)
            print("layoutCheck \(item.label): clicking")
            click(reader: reader, pointOnPage: CGPoint(x: question.labelBounds.midX, y: question.labelBounds.midY), pageIndex: item.page)
            await pause(1.0)
            print("layoutCheck \(item.label): opened=\(reader.question != nil) label=\(question.labelBounds) page=\(item.page)")
            let session = reader.question?.session as? QuestionSession
            let show = item.show ?? "solution"
            if show != "options" {
                print("layoutCheck \(item.label): waiting for solution")
                session?.choose(.solution)
                if await wait(seconds: 120, until: { session?.solution != nil }) {
                    // The snapshot shows the whole solution, not the steps still coming in.
                    session?.finishCascade()
                    switch show {
                    case "draw":
                        print("layoutCheck \(item.label): waiting for illustration")
                        session?.toggleIllustration()
                        if !(await wait(seconds: 60, until: { session?.illustrationState != .loading })) {
                            print("layoutCheck \(item.label): illustration timed out after 60 s")
                        }
                    case "timing":
                        for _ in 0..<20 where session?.hasMoreSolution == true { session?.nextStep() }
                    default:
                        for _ in 0..<20 where session?.hasMoreSolution == true { session?.nextStep() }
                        if session?.hasGraph == true { session?.toggleGraph() }
                    }
                } else {
                    print("layoutCheck \(item.label): solution timed out after 120 s")
                }
            }
            await pause(1.5)
            let name = String(format: "%02d-", index) + item.label.replacingOccurrences(of: "/", with: "-") + "-\(Int(item.width))"
            snapshot(name, reader: reader, to: output)
            print("layoutCheck \(item.label): wrote \(name).png")
            pressEscape(reader: reader)
            await pause(0.8)
        }
        print("layoutCheck: done")
    }

    /// The reader's window once it exists, brought on screen and made key. The view can
    /// get its window a moment after the launch task starts, so this waits for it.
    private static func visibleReaderWindow(reader: ReaderModel, timeout: Double) async -> NSWindow? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let window = reader.pdfView?.window {
                NSApp.activate(ignoringOtherApps: true)
                if window.isMiniaturized { window.deminiaturize(nil) }
                window.makeKeyAndOrderFront(nil)
                window.orderFrontRegardless()
                if window.isVisible { return window }
            }
            await pause(0.25)
        }
        return nil
    }

    /// Polls `condition` until it holds or `seconds` pass. False on timeout.
    private static func wait(seconds: Double, until condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            if Date() >= deadline { return false }
            await pause(0.5)
        }
        return true
    }

    private static func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// Clicks a point on the first page. In Resources/Sample.pdf, (300, 560) is
    /// the middle of the equation and (300, 660) is a line of prose.
    private static func click(reader: ReaderModel, pointOnPage: CGPoint, pageIndex: Int = 0) {
        guard let pdfView = reader.pdfView, let window = pdfView.window,
              let page = pdfView.document?.page(at: pageIndex)
        else { return }
        let pointInView = pdfView.convert(pointOnPage, from: page)
        let pointInWindow = pdfView.convert(pointInView, to: nil)
        func event(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type, location: pointInWindow, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )
        }
        // Queue the mouse-up first so PDFView's text-selection tracking loop,
        // which starts on mouse-down over plain text, can finish.
        if let up = event(.leftMouseUp) { NSApp.postEvent(up, atStart: false) }
        if let down = event(.leftMouseDown) { window.sendEvent(down) }
    }

    private static func pressKey(_ characters: String, keyCode: UInt16, in window: NSWindow?) {
        guard let window,
              let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
              )
        else { return }
        // Shortcuts only reach the key window.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        NSApp.sendEvent(event)
    }

    private static func pressEscape(reader: ReaderModel) {
        guard let window = reader.pdfView?.window,
              let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "\u{1b}",
                charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53
              )
        else { return }
        NSApp.sendEvent(event)
    }

    /// `CGWindowListCreateImage`, looked up at run time because the SDK marks it
    /// unavailable for newer deployment targets. Fine for a Debug-only tool.
    private typealias WindowImageFunction = @convention(c) (CGRect, UInt32, CGWindowID, UInt32) -> Unmanaged<CGImage>?
    private static let createWindowImage: WindowImageFunction? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        return unsafeBitCast(symbol, to: WindowImageFunction.self)
    }()

    /// Captures the window as composited on screen, so PDF tiles and materials show up.
    /// Capturing the app's own windows needs no Screen Recording permission.
    private static func snapshot(_ name: String, reader: ReaderModel, to directory: URL) {
        guard let window = reader.pdfView?.window else { return }
        snapshot(name, windowNumber: window.windowNumber, to: directory)
    }

    private static func snapshot(_ name: String, windowNumber: Int, to directory: URL) {
        guard let createWindowImage, let image = createWindowImage(
            .null, CGWindowListOption.optionIncludingWindow.rawValue, CGWindowID(windowNumber),
            CGWindowImageOption([.boundsIgnoreFraming, .bestResolution]).rawValue
        )?.takeRetainedValue()
        else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: directory.appendingPathComponent("\(name).png"))
    }
}
#endif
