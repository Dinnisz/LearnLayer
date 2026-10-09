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

        clickFirstTestEquation(reader: reader)
        await pause(0.02)
        snapshot("04a-clicked", reader: reader, to: output)
        await pause(0.1)
        snapshot("04-lifting", reader: reader, to: output)
        await pause(1.0)
        snapshot("05-question", reader: reader, to: output)
        let session = reader.explanation?.session
        session?.answer("½at²")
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
        session?.setAcceleration(4)
        session?.replayCar()
        await pause(1.2)
        snapshot("11-a-changed", reader: reader, to: output)
        await pause(2.0)

        pressEscape(reader: reader)
        await pause(1.2)
        snapshot("12-closed", reader: reader, to: output)

        let report = """
            explanationOpenAfterEscape=\(reader.explanation != nil)
            acceleration=\(session?.acceleration ?? .nan)
            revealedSteps=\(session?.revealedSteps ?? -1)

            """
        try? report.write(to: output.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    private static func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private static func clickFirstTestEquation(reader: ReaderModel) {
        guard let pdfView = reader.pdfView, let window = pdfView.window,
              let zone = TestEquationZones.zones.first,
              let page = pdfView.document?.page(at: zone.pageIndex)
        else { return }
        let pointInView = pdfView.convert(CGPoint(x: zone.bounds.midX, y: zone.bounds.midY), from: page)
        let pointInWindow = pdfView.convert(pointInView, to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let event = NSEvent.mouseEvent(
                with: type, location: pointInWindow, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ) {
                window.sendEvent(event)
            }
        }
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
