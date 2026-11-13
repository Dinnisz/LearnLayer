import AppKit
import CoreGraphics
import CoreText
import Foundation
import PDFKit
import Testing
@testable import LearnLayer

/// A question's figure redrawn from the PDF's own paths, and the fallback to a crop when there are none.
@Suite @MainActor
struct VectorFigureTests {
    /// A one-page PDF: whatever `draw` paints, on a 300×200 page.
    private func page(_ draw: (CGContext) -> Void) throws -> PDFPage {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 300, height: 200)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        draw(context)
        context.endPDFPage()
        context.closePDF()
        return try #require(PDFDocument(data: data as Data)?.page(at: 0))
    }

    private func label(_ text: String, at point: CGPoint, size: CGFloat, in context: CGContext) {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        context.textPosition = point
        CTLineDraw(line, context)
    }

    /// A little circuit: a box, a wire, a dot, a curve and a label.
    private func circuit(_ context: CGContext) {
        context.setStrokeColor(CGColor(gray: 0, alpha: 1))
        context.setLineWidth(1.5)
        context.stroke(CGRect(x: 60, y: 60, width: 120, height: 70))
        context.move(to: CGPoint(x: 20, y: 95)); context.addLine(to: CGPoint(x: 60, y: 95)); context.strokePath()
        context.move(to: CGPoint(x: 180, y: 95)); context.addCurve(to: CGPoint(x: 240, y: 95), control1: CGPoint(x: 200, y: 140), control2: CGPoint(x: 220, y: 50)); context.strokePath()
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fillEllipse(in: CGRect(x: 56, y: 91, width: 8, height: 8))
        // A white "paper" rectangle behind everything would be background, not figure.
        label("R1", at: CGPoint(x: 100, y: 140), size: 12, in: context)
    }

    private func region() -> CGRect { CGRect(x: 10, y: 50, width: 240, height: 110) }

    @Test func readsPathsAndLabelsFromAPage() throws {
        let page = try page(circuit)
        let vector = try #require(VectorPage.of(page))
        let figure = try #require(vector.figure(in: region()))
        #expect(figure.rasterShare == 0)
        #expect(figure.isDrawable)
        #expect(figure.shapes.filter { $0.run == nil }.count >= 4)
        #expect(figure.shapes.contains { $0.curved })
        #expect(figure.labels.contains { $0.text == "R1" })
        // The ink's box is the drawing, not the region.
        let box = figure.bounds
        #expect(box.minX >= 10 && box.maxX <= 250)
    }

    @Test func drawsInTheAppsInkWithNoBackground() throws {
        let figure = try #require(try VectorPage.of(page(circuit))?.figure(in: region()))
        let size = CGSize(width: 240, height: 140)
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 240, pixelsHigh: 140, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        let graphics = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
        let cg = graphics.cgContext
        cg.translateBy(x: 0, y: size.height); cg.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
        figure.draw(in: CGRect(origin: .zero, size: size), context: cg)
        NSGraphicsContext.restoreGraphicsState()
        var inked = 0, opaqueWhite = 0, corners = 0
        for y in 0..<140 { for x in 0..<240 {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
            if color.alphaComponent > 0.5 { inked += 1; if color.redComponent < 0.5 { opaqueWhite += 1 } }
            if (x < 3 || x > 236) && (y < 3 || y > 136), color.alphaComponent > 0 { corners += 1 }
        } }
        #expect(inked > 200)
        // Ink is white on nothing: no dark pixel, no filled background.
        #expect(opaqueWhite == 0)
        #expect(corners == 0)
    }

    @Test func aScannedRegionIsNotRedrawn() throws {
        let page = try page { context in
            let image = NSImage(size: CGSize(width: 40, height: 40), flipped: false) { rect in
                NSColor.gray.setFill(); rect.fill(); return true
            }
            if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                context.draw(cg, in: CGRect(x: 20, y: 20, width: 260, height: 160))
            }
        }
        let figure = try #require(VectorPage.of(page)?.figure(in: CGRect(x: 20, y: 20, width: 260, height: 160)))
        #expect(figure.rasterShare > 0.9)
        #expect(!figure.isDrawable)
    }

    @Test func themeMapsPaperToNothingAndColoursToTheSmallPalette() {
        let theme = VectorFigure.Theme()
        #expect(VectorFigure.paint(.init(r: 1, g: 1, b: 1), filled: true, share: 0.5, theme: theme) == nil)
        #expect(VectorFigure.paint(.init(r: 0, g: 0, b: 0), filled: false, share: 0, theme: theme)?.alphaComponent == 1)
        let red = VectorFigure.paint(.init(r: 0.9, g: 0.1, b: 0.1), filled: false, share: 0, theme: theme)
        #expect(red?.alphaComponent == 1 && red != theme.ink)
        // A big dark area is a tint, a small dark mark is ink.
        #expect(VectorFigure.paint(.init(r: 0, g: 0, b: 0), filled: true, share: 0.5, theme: theme)?.alphaComponent ?? 1 < 0.3)
        #expect(VectorFigure.paint(.init(r: 0, g: 0, b: 0), filled: true, share: 0.01, theme: theme)?.alphaComponent == 1)
    }

    @Test func coloursKeepTheirMeaningInASmallPalette() {
        let theme = VectorFigure.Theme()
        let red = theme.tint(for: .init(r: 0.9, g: 0.1, b: 0.1))
        let green = theme.tint(for: .init(r: 0.1, g: 0.7, b: 0.2))
        let blue = theme.tint(for: .init(r: 0.1, g: 0.2, b: 0.9))
        let orange = theme.tint(for: .init(r: 1, g: 0.55, b: 0.05))
        #expect(red == theme.red && green == theme.green && blue == theme.accent && orange == theme.orange)
        #expect(Set([red, green, blue, orange]).count == 4)
        // Painted through the theme, a red wire and a green wire stay different colours, neither is ink.
        let wire = VectorFigure.paint(.init(r: 0.9, g: 0.1, b: 0.1), filled: false, share: 0, theme: theme)
        let other = VectorFigure.paint(.init(r: 0.1, g: 0.7, b: 0.2), filled: false, share: 0, theme: theme)
        #expect(wire != other && wire != theme.ink && other != theme.ink)
    }

    @Test func keepsShortLabelsJustOutsideTheDetectedBox() throws {
        let page = try page { context in
            circuit(context)
            label("a", at: CGPoint(x: 8, y: 91), size: 12, in: context)
            // A value at the far edge, its unit a run of its own, and a stray letter far from the drawing.
            label("2 k", at: CGPoint(x: 246, y: 91), size: 12, in: context)
            label("W", at: CGPoint(x: 264, y: 91), size: 12, in: context)
            label("Q", at: CGPoint(x: 285, y: 30), size: 12, in: context)
        }
        let figure = try #require(VectorPage.of(page)?.figure(in: CGRect(x: 30, y: 50, width: 210, height: 110)))
        let texts = figure.labels.map(\.text)
        #expect(texts.contains("a"))
        #expect(texts.contains("2 k") && texts.contains("W"))
        #expect(texts.contains("R1"))
        #expect(!texts.contains("Q"))
    }

    @Test func placesAPictureOnItsPageFromLines() throws {
        // Page = 0.8 × screen, flipped, offset.
        let screen = [CGPoint(x: 100, y: 40), CGPoint(x: 300, y: 90), CGPoint(x: 150, y: 200)]
        let truth: (CGPoint) -> CGPoint = { CGPoint(x: 0.8 * $0.x + 20, y: -0.8 * $0.y + 700) }
        let fit = try #require(PDFFigureSource.fit(screen.map { (screen: $0, page: truth($0)) }))
        #expect(abs(fit.scale - 0.8) < 0.001 && fit.residual < 0.01)
        // One line that is not on the straight fit is dropped.
        var anchors = screen.map { (screen: $0, page: truth($0)) }
        anchors.append((CGPoint(x: 50, y: 300), CGPoint(x: 400, y: 100)))
        let robust = try #require(PDFFigureSource.fit(anchors))
        #expect(abs(robust.scale - 0.8) < 0.001)
    }

    // MARK: Renderer

    private func pictureData() throws -> Data {
        let picture = NSImage(size: CGSize(width: 400, height: 300), flipped: false) { rect in
            NSColor.white.setFill(); rect.fill(); NSColor.black.setStroke()
            NSBezierPath(rect: CGRect(x: 30, y: 30, width: 340, height: 200)).stroke(); return true
        }
        return try #require(picture.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?.representation(using: .jpeg, properties: [:]))
    }

    private func optionBlocks() -> QuestionTranscription {
        let letters = ["A", "B", "C", "D"]
        let boxes: [[Double]] = [[0.05, 0.1, 0.4, 0.3], [0.55, 0.1, 0.4, 0.3], [0.05, 0.55, 0.4, 0.3], [0.55, 0.55, 0.4, 0.3]]
        return QuestionTranscription(blocks: [.init(type: "text", text: "Qual é o gráfico?", box: [0, 0, 1, 0.08])]
            + zip(letters, boxes).map { .init(type: "figure", text: nil, box: $0.1, caption: $0.0) })
    }

    @Test func figureOptionsStayInAnAlignedGrid() throws {
        let data = try pictureData()
        let grid = try #require(RenderedQuestion.make(optionBlocks(), picture: data, detected: [], width: 520, pictureWidth: 400))
        let stacked = try #require(RenderedQuestion.make(
            QuestionTranscription(blocks: optionBlocks().blocks.map { var b = $0; b.caption = nil; return b }),
            picture: data, detected: [], width: 520, pictureWidth: 400
        ))
        #expect(grid.croppedFigureCount == 4)
        // Four options in a grid take far less height than the same four stacked one under another.
        #expect(grid.image.size.height < stacked.image.size.height * 0.75)
        // A mark on option C lands inside C's cell: the lower left of the grid.
        let onC = try #require(grid.focus(.init(x: 0.2, y: 0.65, w: 0.05, h: 0.05, mark: nil, note: nil, on: nil)))
        let onB = try #require(grid.focus(.init(x: 0.7, y: 0.2, w: 0.05, h: 0.05, mark: nil, note: nil, on: nil)))
        #expect(onC.x < 0.5 && onB.x > 0.4)
        #expect(onC.y > onB.y)
    }

    @Test func aVectorFigureReplacesTheCropAndTheOthersFallBack() throws {
        let page = try page(circuit)
        let vector = try #require(VectorPage.of(page))
        let figure = try #require(vector.figure(in: region()))
        // Only the first and last option have vector paths; the others are crops.
        var asked = 0
        let lookup: VectorFigureLookup = { _ in
            asked += 1
            return (asked == 1 || asked == 4) ? VectorPick(figure: figure, scale: 1) : nil
        }
        let made = try #require(RenderedQuestion.make(
            optionBlocks(), picture: pictureData(), detected: [], width: 520, pictureWidth: 400, vector: lookup
        ))
        #expect(made.vectorFigureCount == 2 && made.croppedFigureCount == 2)
        #expect(made.figureKinds.filter { $0.hasPrefix("vector") }.count == 2)
    }

    @Test func overlappingDetectedBoxesAreOneFigureAndGrowToTheirLabels() {
        let lines: [(text: String, rect: CGRect)] = [
            ("CLK", CGRect(x: 10, y: 100, width: 30, height: 12)),
            ("Q1", CGRect(x: 10, y: 150, width: 16, height: 12)),
            ("a) Preencha o seguinte diagrama temporal", CGRect(x: 10, y: 60, width: 250, height: 14)),
        ]
        // Two boxes that overlap are one; a waveform's name left of it and one under it are held.
        let merged = QuestionLocator.consolidated(
            [CGRect(x: 60, y: 100, width: 100, height: 20), CGRect(x: 100, y: 105, width: 100, height: 25)], lines: lines, lineHeight: 12
        )
        #expect(merged.count == 1)
        #expect(merged[0].minX <= 10 && merged[0].maxX >= 200)
        #expect(merged[0].maxY >= 162)
        // A statement line between two figures keeps them apart.
        let apart = QuestionLocator.consolidated(
            [CGRect(x: 60, y: 10, width: 100, height: 40), CGRect(x: 60, y: 80, width: 100, height: 40)], lines: lines, lineHeight: 12
        )
        #expect(apart.count == 2)
    }

    @Test func aTitleSetGlyphByGlyphIsALabelNotASentence() throws {
        let page = try page { context in
            context.stroke(CGRect(x: 100, y: 50, width: 100, height: 100))
            for (index, glyph) in ["S", "R", "G", "4"].enumerated() {
                label(glyph, at: CGPoint(x: 130 + CGFloat(index) * 9, y: 135), size: 10, in: context)
            }
        }
        let figure = try #require(VectorPage.of(page)?.figure(in: CGRect(x: 95, y: 45, width: 110, height: 110)))
        #expect(figure.labels.count == 4)
    }

    @Test func aNameBesideTheDrawingIsKeptButAPieceOfAStatementLineIsNot() throws {
        let page = try page { context in
            circuit(context)
            // A signal name a little left of the drawing, set letter by letter, and the start of a long line above it.
            for (index, glyph) in ["E", "s", "t", "a", "d", "o"].enumerated() {
                label(glyph, at: CGPoint(x: 8 + CGFloat(index) * 7, y: 40), size: 10, in: context)
            }
            label("a)", at: CGPoint(x: 8, y: 150), size: 10, in: context)
            label("Fill in the following diagram assuming", at: CGPoint(x: 20, y: 150), size: 10, in: context)
        }
        let figure = try #require(VectorPage.of(page)?.figure(in: CGRect(x: 60, y: 30, width: 120, height: 100)))
        #expect(figure.labels.filter { $0.rect.midY < 60 }.count == 6)
        #expect(!figure.labels.contains { $0.rect.midY > 140 && $0.rect.minX < 30 })
    }
    /// "3. … (Figure 1)" with "(a) Find …" and "(b) Find …" printed under the drawing and to its left: the parts'
    /// labels are not names of the figure, and its box stops at the drawing (08-physics-en, Q3).
    @Test func partLabelsBelowAndLeftOfTheDrawingAreNotItsLabels() throws {
        let page = try page { context in
            context.setStrokeColor(CGColor(gray: 0, alpha: 1))
            context.setLineWidth(1.5)
            context.move(to: CGPoint(x: 60, y: 100)); context.addLine(to: CGPoint(x: 240, y: 100)); context.strokePath()
            context.move(to: CGPoint(x: 70, y: 100)); context.addLine(to: CGPoint(x: 130, y: 150)); context.strokePath()
            label("30°", at: CGPoint(x: 95, y: 104), size: 10, in: context)
            label("(a)", at: CGPoint(x: 42, y: 72), size: 10, in: context)
            label("Find the maximum height.", at: CGPoint(x: 80, y: 72), size: 10, in: context)
            label("(b)", at: CGPoint(x: 42, y: 60), size: 10, in: context)
            label("Find the horizontal range.", at: CGPoint(x: 80, y: 60), size: 10, in: context)
        }
        let figure = try #require(VectorPage.of(page)?.figure(in: CGRect(x: 58, y: 98, width: 184, height: 54)))
        #expect(figure.labels.contains { $0.text == "30°" })
        #expect(!figure.labels.contains { $0.text.contains("(a)") || $0.text.contains("(b)") })
        #expect(figure.region.minY > 90)
    }

    /// A CID font maps its codes to the embedded program's glyphs through its CIDToGIDMap stream: a Word subset of
    /// Wingdings keeps the full font's glyph numbers, so CIDs 4, 5, 6 are «①②③» (glyphs 99–101), not glyphs 4, 5, 6
    /// (a pencil and scissors).
    @Test func cidFontsDrawTheGlyphsTheirMapNames() throws {
        #expect(GlyphFont.glyphIDs(inCIDToGIDMap: Data([0, 0, 0, 99, 0x01, 0x02])) == [0, 99, 258])
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Tools/TestPDFs/icse-t60.pdf")
        let document = try #require(CGPDFDocument(url as CFURL))
        let page = try #require(document.page(at: 2))
        let pageDictionary = try #require(page.dictionary)
        var resources: CGPDFDictionaryRef?
        var fonts: CGPDFDictionaryRef?
        var object: CGPDFObjectRef?
        var dictionary: CGPDFDictionaryRef?
        #expect(CGPDFDictionaryGetDictionary(pageDictionary, "Resources", &resources))
        let resourceDictionary = try #require(resources)
        #expect(CGPDFDictionaryGetDictionary(resourceDictionary, "Font", &fonts))
        let fontDictionary = try #require(fonts)
        // F10 is BCDNEE+Wingdings-Regular, a CID TrueType subset with a CIDToGIDMap stream.
        #expect(CGPDFDictionaryGetObject(fontDictionary, "F10", &object))
        let fontObject = try #require(object)
        #expect(CGPDFObjectGetValue(fontObject, .dictionary, &dictionary))
        let wingdings = GlyphFont(try #require(dictionary))
        #expect(wingdings.kind == .cid)
        for (cid, glyph) in [(4, 99), (5, 100), (6, 101)] {
            #expect(wingdings.glyphID(ofCID: cid) == glyph)
            // A circled digit is as wide as it is tall; the pencil and scissors are much wider.
            let box = try #require(wingdings.glyph(for: cid)?.path.boundingBox)
            #expect(abs(box.width - box.height) < 0.05)
        }
    }

    /// Problem 6's circuit (ICSE T60): its node labels are the Wingdings circled digits, drawn from the PDF's own font.
    @Test func theCircuitsNodeLabelsAreCircledDigits() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Tools/TestPDFs/icse-t60.pdf")
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 1))
        let six = try #require(QuestionDetector.questions(on: page).first { $0.label == "6" })
        let placement = PDFFigureSource.Placement(page: page, pageUnitsPerPoint: 1, place: .identity, residual: 0, anchors: 0)
        let read = try #require(PDFQuestionRead.make(six, on: page, placement: placement))
        let box = try #require(read.figureBoxes.first)
        let pick = try #require(read.lookup(box))
        // Each glyph of a label is a shape of its own; the circled digits are the only near-square glyphs ≥ 6 pt wide.
        let glyphs = pick.figure.shapes.filter { $0.run != nil }.map(\.bounds)
        let circles = glyphs.filter { $0.width > 6 && abs($0.width - $0.height) < 0.6 }
        #expect(circles.count >= 3)
        // No pencil or scissors: nothing wider than tall by a third among the label glyphs.
        #expect(!glyphs.contains { $0.width > 6 && $0.width > 1.25 * $0.height })
    }
}
