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
        guard isRequested,
              let sample = Bundle.main.url(forResource: "Sample", withExtension: "pdf")
        else { return }
        let output = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("SelfTest")
        try? FileManager.default.removeItem(at: output)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        print("SelfTest output: \(output.path)")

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

        click(reader: reader, pointOnPage: CGPoint(x: 300, y: 560))
        await pause(0.02)
        snapshot("04a-clicked", reader: reader, to: output)
        await pause(0.1)
        snapshot("04-lifting", reader: reader, to: output)
        let session = reader.explanation?.session
        // A live explanation takes a while; wait for it (up to a minute).
        for _ in 0..<120 {
            if case .loading = session?.state { await pause(0.5) } else { break }
        }
        await pause(1.0)
        snapshot("05-question", reader: reader, to: output)
        if let script = session?.script, let json = try? JSONEncoder().encode(script) {
            try? json.write(to: output.appendingPathComponent("script.json"))
        }
        session?.answer("not part of the equation")
        await pause(0.4)
        snapshot("06-not-quite", reader: reader, to: output)
        session?.revealNextStep()
        await pause(1.0)
        snapshot("07-hint", reader: reader, to: output)
        session?.revealNextStep()
        await pause(1.0)
        snapshot("08-step", reader: reader, to: output)
        session?.revealNextStep()
        await pause(1.6)
        snapshot("09-animation-drawing", reader: reader, to: output)
        await pause(2.4)
        snapshot("10-animation-done", reader: reader, to: output)
        session?.setParameterValue(4)
        session?.replayCar()
        await pause(1.2)
        snapshot("11-a-changed", reader: reader, to: output)
        await pause(2.0)

        pressEscape(reader: reader)
        await pause(1.2)
        snapshot("12-closed", reader: reader, to: output)

        let report = """
            proseClickOpenedExplanation=\(proseOpenedExplanation)
            equationText=\(session?.equation.text ?? "nil")
            answerRect=\(session?.equation.rectOnPage(of: "a").map { "\($0)" } ?? "nil")
            parsedCannedResponse=\(parseCannedResponse())
            state=\(session.map { "\($0.state)" } ?? "nil")
            explanationOpenAfterEscape=\(reader.explanation != nil)
            parameter=\(session?.parameterValue ?? .nan)
            revealedSteps=\(session?.revealedSteps ?? -1)

            """
        try? report.write(to: output.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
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

    private static func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// Clicks a point on the first page. In Resources/Sample.pdf, (300, 560) is
    /// the middle of the equation and (300, 660) is a line of prose.
    private static func click(reader: ReaderModel, pointOnPage: CGPoint) {
        guard let pdfView = reader.pdfView, let window = pdfView.window,
              let page = pdfView.document?.page(at: 0)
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
