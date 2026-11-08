import AppKit
import Foundation
import PDFKit
import Testing
@testable import LearnLayer

/// The questions a click picks on real worksheets Dinis tried (Tools/TestPDFs): labels the text layer stores on
/// another question's line, parts in a grid, a group's statement clicked with its parts under it.
@Suite @MainActor
struct QuestionPickExamplesTests {
    private static var documents: [PDFDocument] = []

    private func page(_ name: String) throws -> PDFPage {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tools/TestPDFs/\(name).pdf")
        let document = try #require(PDFDocument(url: url))
        Self.documents.append(document)
        return try #require(document.page(at: 0))
    }

    private func read(_ label: String, on page: PDFPage) throws -> PDFQuestionRead {
        let question = try #require(QuestionDetector.questions(on: page).first { $0.label == label })
        let placement = PDFFigureSource.Placement(page: page, pageUnitsPerPoint: 1, place: .identity, residual: 0, anchors: 9)
        return try #require(PDFQuestionRead.make(question, on: page, placement: placement))
    }

    /// "1. Evaluate … dx. 2. Let F(x) …": four questions stored on one line are four questions.
    @Test func labelsStoredOnOneLineAreEachAQuestion() throws {
        let sameLine = try page("same-line-labels")
        let labels = QuestionDetector.questions(on: sameLine).map(\.label)
        #expect(Set(["1", "2", "3", "4", "5", "6"]).isSubset(of: Set(labels)))
        let first = try read("1", on: sameLine)
        #expect(first.exam.text.contains("Evaluate"))
        #expect(!first.exam.text.contains("Let F"))
    }

    /// "1.1. 1.2. Determine … Indique …": each part has its own words.
    @Test func partsWhoseLabelsAreStoredTogetherKeepTheirOwnWords() throws {
        let dotted = try page("subparts-dotted")
        let labels = QuestionDetector.questions(on: dotted).map(\.label)
        #expect(Set(["1.1", "1.2", "5.1", "5.2"]).isSubset(of: Set(labels)))
        let part = try read("1.1", on: dotted)
        #expect(part.exam.text.contains("Determine as coordenadas"))
        #expect(!part.exam.text.contains("Indique"))
        #expect(!(try read("5.2", on: dotted)).exam.text.contains("Página"))
    }

    /// Clicking a group's statement brings its parts with it, in order, each on a line of its own.
    @Test func aGroupStatementComesWithItsParts() throws {
        let trig = try read("5", on: try page("subparts-trig"))
        #expect(trig.exam.text.contains("período positivo mínimo"))
        #expect(trig.exam.text.contains("contradomínio"))
        let dotted = try read("1", on: try page("subparts-dotted"))
        let text = dotted.exam.text
        let determine = try #require(text.range(of: "Determine as coordenadas"))
        let indique = try #require(text.range(of: "Indique uma equação"))
        #expect(determine.lowerBound < indique.lowerBound)
        #expect(dotted.transcription.blocks.count >= 3)
    }

    /// Parts set three to a row: every letter is a part, and a part's area stops before its neighbour.
    @Test func partsInAGridAreEachTheirOwn() throws {
        let gridA = try page("parts-grid-a")
        let labels = Set(QuestionDetector.questions(on: gridA).map(\.label))
        #expect(Set(["3(a)", "3(b)", "3(d)", "3(f)", "3(i)"]).isSubset(of: labels))
        let b = try read("3(b)", on: gridA)
        #expect(!b.exam.text.contains("(e)"))
        #expect(!b.exam.text.contains("(h)"))
        let grid = try page("parts-grid-b")
        #expect(QuestionDetector.questions(on: grid).contains { $0.label == "6(i)" })
        let f = try read("6(f)", on: grid)
        #expect(f.exam.text.contains("arcsen"))
        #expect(!f.exam.text.contains("arctg(x4)"))
    }

    /// "(a) (b) Figure 1 … Find the maximum height … Find the range": parts whose labels the text layer stores
    /// before the caption keep their own words, and the group shows them.
    @Test func partsStoredBeforeTheirWordsKeepThem() throws {
        let projectile = try page("projectile-parts")
        let labels = Set(QuestionDetector.questions(on: projectile).map(\.label))
        #expect(Set(["3(a)", "3(b)", "4"]).isSubset(of: labels))
        let a = try read("3(a)", on: projectile)
        #expect(a.exam.text.contains("maximum height"))
        #expect(!a.exam.text.contains("horizontal range"))
        let group = try read("3", on: projectile).exam.text
        #expect(group.contains("maximum height") && group.contains("horizontal range"))
        #expect(!group.contains("projectile is launched straight up"))
    }

    /// A Core Graphics PDF's figure text is Mac Roman: «30°», never «30¡».
    @Test func macRomanFigureTextKeepsTheDegreeSign() {
        #expect(GlyphFont.unicode(of: 0xA1, symbol: false, macRoman: true) == "°")
        #expect(GlyphFont.unicode(of: 0xA1, symbol: false) == "¡")
    }

    /// A TeX paper's broken symbols send the question to its picture instead of showing «SejaA2Mn».
    @Test func lostTeXSymbolsAreReadFromThePicture() throws {
        let garbled = try page("garbled-latex")
        #expect(try read("5", on: garbled).textIsFlattened)
        #expect(try read("6", on: garbled).textIsFlattened)
        #expect(try read("3(d)", on: try page("parts-grid-a")).textIsFlattened)
    }

    /// The stanzas printed above a reading question go with it.
    @Test func thePoemAboveGoesWithTheQuestion() throws {
        let read = try read("1", on: try page("poem-reading"))
        let support = try #require(QuestionSession.supportPassage(read.supportText, for: read.exam.groupText))
        #expect(support.contains("Cessem do sábio Grego"))
    }
}

/// The question found on a picture of the window (a viewer whose PDF can't be placed, a scan).
@Suite
struct QuestionRegionGutterTests {
    /// Numbers in a margin column ("1.", "3.") that the page-wide reading drops are read again from the margin,
    /// so question 2 stops above question 3 instead of running to the foot of the page.
    @Test func marginNumbersEndTheQuestionAbove() throws {
        // Preview showing the physics worksheet on a Retina screen (two pixels to the point).
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tools/TestPDFs/preview-physics-window.png")
        let image = try #require(NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let window = CGRect(x: 0, y: 0, width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)
        // On question 2's label.
        let region = try #require(QuestionLocator.locate(
            in: image, window: window, at: CGPoint(x: 113, y: 351), known: nil, wantsFigure: false, accurate: true
        ))
        #expect(region.text.contains("bloco"))
        #expect(!region.text.contains("carrinho"))
    }
}
