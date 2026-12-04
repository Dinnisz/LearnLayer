//
//  OptionClickFixesTests.swift
//  LearnLayerTests
//

import AppKit
import Testing
@testable import LearnLayer

/// ⌥-click in Preview on the MAP45 exam: the question clicked is the one opened, its figure is
/// the circuit (not a blank box), and Esc closes the stage. All local: no network, no model.
@MainActor
struct OptionClickFixesTests {
    // MARK: A Preview-like window: dark canvas, white page, three questions with a circuit each

    /// 1400 × 700 points at 2×. The page is x 450…950, a third of the window like Preview's; questions start at y 120, 300 and 480.
    private let windowSize = CGSize(width: 1400, height: 700)
    private let pageX: ClosedRange<CGFloat> = 450...950

    private func previewWindow() -> CGImage {
        let scale: CGFloat = 2
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(windowSize.width * scale), pixelsHigh: Int(windowSize.height * scale), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        rep.size = windowSize
        let graphics = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: graphics.cgContext, flipped: true)
        let cg = graphics.cgContext
        cg.translateBy(x: 0, y: windowSize.height)
        cg.scaleBy(x: 1, y: -1)
        NSColor(white: 0.12, alpha: 1).setFill()
        CGRect(origin: .zero, size: windowSize).fill()
        NSColor.white.setFill()
        CGRect(x: pageX.lowerBound, y: 0, width: pageX.upperBound - pageX.lowerBound, height: windowSize.height).fill()
        let bold = [NSAttributedString.Key.font: NSFont(name: "Times New Roman Bold", size: 15) ?? NSFont.boldSystemFont(ofSize: 15), .foregroundColor: NSColor.black]
        let plain = [NSAttributedString.Key.font: NSFont(name: "Times New Roman", size: 15) ?? NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.black]
        for (index, top) in [120, 300, 480].enumerated() {
            let y = CGFloat(top)
            NSAttributedString(string: "Questão \(index + 1) – Considere o circuito da figura e escolha", attributes: bold).draw(at: CGPoint(x: 490, y: y))
            NSAttributedString(string: "os parâmetros que caracterizam o equivalente.", attributes: bold).draw(at: CGPoint(x: 490, y: y + 20))
            for (row, option) in ["A. R = 1,2 kΩ", "B. R = 2 kΩ", "C. R = 3 kΩ", "D. Nenhuma das respostas"].enumerated() {
                NSAttributedString(string: option, attributes: plain).draw(at: CGPoint(x: 496, y: y + 46 + CGFloat(row) * 22))
            }
            // The circuit: a box with a resistor zig-zag, to the right of the options.
            NSColor.black.setStroke()
            let box = NSBezierPath(rect: CGRect(x: 700, y: y + 50, width: 160, height: 90))
            box.lineWidth = 2
            box.stroke()
            let zigzag = NSBezierPath()
            zigzag.move(to: CGPoint(x: 730, y: y + 95))
            for step in 0..<6 { zigzag.line(to: CGPoint(x: 730 + CGFloat(step + 1) * 12, y: y + 95 + (step.isMultiple(of: 2) ? -14 : 14))) }
            zigzag.lineWidth = 2
            zigzag.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage!
    }

    private let windowFrame = CGRect(x: 14, y: 67, width: 1400, height: 700)

    private func locate(atWindowY y: CGFloat, accurate: Bool, picture: CGImage) -> QuestionRegion? {
        // The click, in global points, as the event tap reports it.
        let point = CGPoint(x: windowFrame.minX + 580, y: windowFrame.minY + y)
        return QuestionLocator.locate(in: picture, window: windowFrame, at: point, known: nil, wantsFigure: false, accurate: accurate)
    }

    @Test func aClickInsideQuestionTwoOpensQuestionTwoWithItsCircuit() throws {
        let picture = previewWindow()
        for accurate in [true, false] {
            // On Questão 2's options (y 346…412) and on its statement.
            for y in [330, 380, 410] as [CGFloat] {
                let region = try #require(locate(atWindowY: y, accurate: accurate, picture: picture))
                #expect(QuestionBand.number(in: region.label) == 2, "y \(y) accurate \(accurate): \(region.label ?? "nil")")
                // Inside Q2's own span: not Q1's, not Q3's.
                #expect(region.frame.minY >= windowFrame.minY + 280 && region.frame.maxY <= windowFrame.minY + 470)
                #expect(region.hasFigure)
            }
        }
    }

    @Test func theCropStopsAtThePageAndItsFigureIsTheCircuit() throws {
        let picture = previewWindow()
        let region = try #require(locate(atWindowY: 380, accurate: true, picture: picture))
        // The dark canvas around the page is not part of the question.
        #expect(region.frame.minX >= windowFrame.minX + pageX.lowerBound)
        #expect(region.frame.maxX <= windowFrame.minX + pageX.upperBound)
        // One figure, hugging the circuit: not the whole crop.
        #expect(!region.figureBoxes.isEmpty)
        #expect(region.figureBoxes.allSatisfy { $0.width < 0.7 && $0.minX > 0.3 })
    }

    @Test func theTypesetQuestionDrawsTheCircuitNotABlankBox() throws {
        let picture = previewWindow()
        let region = try #require(locate(atWindowY: 380, accurate: true, picture: picture))
        let data = try #require(region.picture)
        let transcription = QuestionTranscription(blocks: [
            .init(type: "text", text: "Questão 2 – Considere o circuito da figura e escolha os parâmetros que caracterizam o equivalente.", box: [0, 0, 1, 0.3]),
            .init(type: "figure", text: nil, box: [0.5, 0.3, 0.5, 0.6], caption: nil),
        ])
        let rendered = try #require(RenderedQuestion.make(
            transcription, picture: data, detected: region.figureBoxes, width: 520, pictureWidth: region.frame.width
        ))
        let rep = try #require(rendered.image.representations.compactMap { $0 as? NSBitmapImageRep }.first)
        // The figure plate is white; ink inside it (the circuit's strokes) must be there.
        var dark = 0
        for y in stride(from: rep.pixelsHigh / 2, to: rep.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
                if let color = rep.colorAt(x: x, y: y), color.alphaComponent > 0.5, color.brightnessComponent < 0.3 { dark += 1 }
            }
        }
        #expect(dark > 150, "the lower half holds the figure's strokes, found \(dark) dark pixels")
    }

    @Test func aWholePageOfAccessibilityTextIsCutToTheClickedQuestion() throws {
        let page = """
        MAP45
        Duração: 0:45
        Questão 1 – O circuito da figura é equivalente a
        A. 6,5 kΩ
        Questão 2 – Considere o circuito da figura
        A. RTh = 1,2 kΩ
        Questão 3 – Escolha a afirmação verdadeira
        A. V5 = 0 V
        """ + String(repeating: "\nlinha de texto da página", count: 40)
        var read = ScreenQuestion(text: page, frame: .zero, appName: "Preview", bundleID: nil, hasImage: false, method: "block")
        read.focus = page
        let region = QuestionRegion(frame: .zero, label: "Questão 2", hasFigure: true, text: "Questão 2 – Considere o circuito da figura\nA. RTh = 1,2 kΩ", picture: nil)
        let cut = read.trimmed(to: region)
        #expect(cut.text.contains("Considere") && !cut.text.contains("Questão 3") && !cut.text.contains("Questão 1"))

        // Text that starts at another question than the picture's is replaced by the picture's.
        let wrong = ScreenQuestion(text: "Questão 3 – Escolha a afirmação verdadeira\nA. V5 = 0 V", frame: .zero, appName: "Preview", bundleID: nil, hasImage: false, method: "block")
        #expect(wrong.trimmed(to: region).text.hasPrefix("Questão 2"))
    }

    // MARK: Esc

    private func openQuestion(on controller: AnywhereController) {
        let read = ScreenQuestion(text: "Questão 2 – Considere o circuito da figura", frame: CGRect(x: 0, y: 0, width: 400, height: 100), appName: "Preview", bundleID: nil, hasImage: false, method: "block")
        let session = QuestionSession(question: ExamQuestion(screen: read), images: [], timing: nil, isPicture: false)
        controller.model.question = ActiveQuestion(session: session, sourceFrame: CGRect(x: 0, y: 0, width: 400, height: 100), ink: NSImage(size: CGSize(width: 400, height: 100)))
        controller.model.isClosing = false
    }

    @Test func escapeClosesTheStageEvenWhenTheFadeNeverFinishes() {
        let controller = AnywhereController.shared
        openQuestion(on: controller)
        controller.escape()
        #expect(controller.model.isClosing)
        // The fade's completion never came (no view in a test): Esc again closes at once.
        controller.escape()
        #expect(controller.model.question == nil && !controller.model.isClosing)
    }

    @Test func theStagePanelPassesEscapeToTheController() {
        let panel = StagePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        var closed = 0
        panel.onEscape = { closed += 1 }
        panel.cancelOperation(nil)
        #expect(closed == 1)
    }

    @Test func theClickTapHandsEscapeToTheOwnerOnlyWhileTheStageIsOpen() {
        let monitor = ClickMonitor()
        #expect(!monitor.interceptsEscape)
        monitor.interceptsEscape = true
        #expect(monitor.interceptsEscape)
    }
}

/// ⌥-click in Preview with text selected elsewhere on the page: Preview gives no box for its selection, only the page
/// view's frame, and the click opened the selected text (question 1 or 2) instead of the question clicked (3).
struct OptionClickStaleSelectionTests {
    @Test func wholeElementFrameIsNotUnderTheClick() {
        let pageView = CGRect(x: 100, y: 120, width: 1093, height: 800)
        #expect(!AccessibilityReader.isClick(at: CGPoint(x: 488, y: 597), onSelection: pageView, exact: false))
    }

    @Test func clickOnTheSelectedTextItselfStillExplainsIt() {
        let words = CGRect(x: 530, y: 368, width: 165, height: 18)
        #expect(AccessibilityReader.isClick(at: CGPoint(x: 600, y: 377), onSelection: words, exact: true))
        #expect(!AccessibilityReader.isClick(at: CGPoint(x: 488, y: 416), onSelection: words, exact: true))
    }
}

/// Full-screen Preview: the window picture (2940 × 1998 px) is taller than the window's bounds (1470 × 919 pt at y 37):
/// it holds the hidden toolbar above the screen. Its frame keeps the bottom and grows up, so lines land where they are.
struct FullScreenWindowPictureTests {
    @Test func aTallerPictureGrowsUpFromTheWindowsBottom() throws {
        let context = try #require(CGContext(data: nil, width: 2940, height: 1998, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(context.makeImage())
        let frame = ScreenGrab.pictureFrame(of: image, window: CGRect(x: 0, y: 37, width: 1470, height: 919))
        #expect(frame == CGRect(x: 0, y: -43, width: 1470, height: 999))
    }

    @Test func aPictureOfTheWindowsOwnSizeKeepsItsBounds() throws {
        let context = try #require(CGContext(data: nil, width: 2186, height: 1764, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(context.makeImage())
        let window = CGRect(x: 100, y: 40, width: 1093, height: 882)
        #expect(ScreenGrab.pictureFrame(of: image, window: window) == window)
    }
}
