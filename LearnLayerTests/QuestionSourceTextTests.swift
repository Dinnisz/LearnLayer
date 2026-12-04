import AppKit
import Foundation
import PDFKit
import Testing
@testable import LearnLayer

/// A reading question goes with the text it reads. Português 639 (2026, 1.ª fase), Parte B: the five stanzas of
/// «O Sentimento dum Ocidental» on the left page of a spread, questions 4–6 on the right (Tools/TestPDFs).
@Suite @MainActor
struct QuestionSourceTextTests {
    private static var documents: [PDFDocument] = []

    private func document() throws -> PDFDocument {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tools/TestPDFs/port639-parte-b.pdf")
        let document = try #require(PDFDocument(url: url))
        Self.documents.append(document)
        return document
    }

    private func read(_ label: String) throws -> PDFQuestionRead {
        let page = try #require(try document().page(at: 1))
        let question = try #require(QuestionDetector.questions(on: page).first { $0.label == label })
        let placement = PDFFigureSource.Placement(page: page, pageUnitsPerPoint: 1, place: .identity, residual: 0, anchors: 9)
        return try #require(PDFQuestionRead.make(question, on: page, placement: placement))
    }

    /// Question 4 gets the poem from the page before, numbered as the exam numbers it, with its notes.
    @Test func theStanzasOnThePageBeforeGoWithQuestion4() throws {
        let read = try read("4")
        let support = try #require(read.supportText)
        #expect(support.hasPrefix("Leia as cinco estrofes seguintes"))
        #expect(support.contains("1\tE o fim da tarde inspira-me; e incomoda!"))
        #expect(support.contains("5\tNum trem de praça arengam3 dois dentistas;"))
        #expect(support.contains("20\tE o peixe podre gera os focos de infeção!"))
        #expect(support.contains("NOTAS") && support.contains("pilastras – pilares; colunas."))
        // The page footer and the source line are not numbered lines of the poem.
        #expect(!support.contains("Prova 639"))
        #expect(!support.contains("\tCesário Verde, Cânticos"))
        #expect(support.count <= PDFQuestionRead.supportLimit)

        let session = QuestionSession(question: read.exam, images: read.modelImages, subject: "", supportText: read.supportText)
        #expect(session.requestText.hasPrefix("4. Refira duas situações"))
        #expect(session.requestText.contains(TutorLanguage.current == .pt ? "Texto de apoio (" : "Source text ("))
        #expect(session.requestText.contains("Às portas, em cabelo, enfadam-se os lojistas!"))
        // What is shown is the question alone.
        #expect(!read.exam.text.contains("lojistas"))
        #expect(!read.transcription.blocks.contains { ($0.text ?? "").contains("lojistas") })
        // A follow-up question reads the poem too, and the answer's quotes are found in it.
        #expect(session.exerciseWithSource.contains("assomam as varinas"))
        #expect(session.passageLines.contains { $0.number == 12 && $0.text.contains("assomam as varinas") })
    }

    /// The poem's numbers are verses: the answer cites «v. 14», not «linha 14». A prose excerpt keeps «l. 12».
    @Test func aPoemIsCitedByVerseAndProseByLine() throws {
        let read = try read("5")
        let session = QuestionSession(question: read.exam, images: read.modelImages, subject: "", supportText: read.supportText)
        let section = try #require(session.supportSection)
        #expect(section.contains("cite verses as \"v. 14\""))
        #expect(!section.contains("cite lines as"))

        let prose = (1...6).map { "\($0)\tO narrador descreve longamente a praia ao entardecer, enquanto as gaivotas se afastam do cais e a luz cai." }
            .joined(separator: "\n")
        #expect(!QuestionSession.isVerse("Leia o texto seguinte.\n" + prose, question: "1. Segundo o texto, o que observa o narrador?"))
        #expect(QuestionSession.isVerse("1\tE o fim da tarde inspira-me; e incomoda!\n2\tDe um couraçado inglês vogam os escaleres;\n3\tE em terra num tinir de louças e talheres\n4\tFlamejam, ao jantar, alguns hotéis da moda.", question: "2. Explique o sentido do texto."))
        #expect(QuestionSession.supportHeading(verse: false).contains("cite lines as \"l. 12\""))
    }

    @Test func questions5And6GetThePoemToo() throws {
        for label in ["5", "6"] {
            let read = try read(label)
            let support = try #require(QuestionSession.supportPassage(read.supportText, for: read.exam.groupText))
            #expect(support.contains("Correndo com firmeza, assomam as varinas."))
        }
    }

    /// Preview showing pages 6 and 7 side by side: most lines read on the window are the poem's page, and a click on
    /// question 4, on the right page, is placed on that page, not lost off the left one.
    @Test func aClickOnTheRightPageOfASpreadReadsThatPage() throws {
        let document = try document()
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tools/TestPDFs/preview-port639-spread.png")
        let image = try #require(NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let size = CGSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)
        let lines = QuestionLocator.readLines(QuestionLocator.opaque(image), size: size, accurate: false)
        for (point, label) in [(CGPoint(x: 834, y: 117), "4"), (CGPoint(x: 847, y: 179), "5"), (CGPoint(x: 900, y: 250), "6")] {
            let read = try #require(PDFQuestionRead.read(lines: lines, at: point, in: document))
            #expect(read.exam.label == label)
            #expect(document.index(for: read.page) == 1)
            #expect(read.supportText?.contains("assomam as varinas") == true)
        }
        // The poem's own page is still placed for a click on it.
        let left = PDFQuestionRead.read(lines: lines, at: CGPoint(x: 300, y: 300), in: document)
        #expect(left == nil || document.index(for: left!.page) == 0)
    }

    /// The same spread in a smaller Preview window (9-point lines): the right page is read too roughly to match by
    /// text («Rofrfa duas situaO85 obswvadas»), so it is placed beside the left one, level with it, by its lines'
    /// heights and left edges.
    @Test func aClickOnASmallSpreadIsPlacedBesideTheLeftPage() throws {
        let document = try document()
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tools/TestPDFs/preview-port639-spread-small.png")
        let image = try #require(NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let size = CGSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)
        let lines = QuestionLocator.readLines(QuestionLocator.opaque(image), size: size, accurate: false)
        for (point, label) in [(CGPoint(x: 1005, y: 111), "4"), (CGPoint(x: 1005, y: 175), "5"), (CGPoint(x: 1100, y: 268), "6")] {
            let read = try #require(PDFQuestionRead.read(lines: lines, at: point, in: document))
            #expect(read.exam.label == label)
            #expect(document.index(for: read.page) == 1)
            #expect(read.supportText?.contains("assomam as varinas") == true)
        }
    }

    /// Reading the support text adds little to a click: the text layer only.
    @Test func theSupportTextIsQuick() throws {
        let page = try #require(try document().page(at: 1))
        let question = try #require(QuestionDetector.questions(on: page).first { $0.label == "4" })
        _ = PDFQuestionRead.supportText(before: question, on: page)
        let start = Date()
        for _ in 0..<5 { _ = PDFQuestionRead.supportText(before: question, on: page) }
        let each = Date().timeIntervalSince(start) / 5
        print("supportText: \(Int(each * 1000)) ms each")
        #expect(each < 0.15)
    }

    /// Two passages on the page: the last one introduced before the question, or both for a question about both.
    @Test func theLastPassageOrBothForAComparison() {
        let lines = [
            "GRUPO I", "Texto A", "Leia o texto seguinte.", "O mar enrola na areia.", "1. Explique o verso 1.",
            "Texto B", "A tarde cai sobre a cidade.", "Prova 639 • Página 3/ 12",
        ].map { PassageLine(number: nil, text: $0) }
        let last = PDFQuestionRead.supportText(from: lines, for: "2. Explique o sentido do texto.")
        #expect(last == "Texto B\nA tarde cai sobre a cidade.")
        let both = PDFQuestionRead.supportText(from: lines, for: "3. Compare os textos A e B.")
        #expect(both?.hasPrefix("Texto A\nLeia o texto seguinte.") == true)
        #expect(both?.contains("A tarde cai") == true)
        #expect(both?.contains("Página") == false)
    }

    @Test func sourceStartsAndFooters() {
        #expect(PDFQuestionRead.isSourceStart("Leia as cinco estrofes seguintes, extraídas da primeira parte"))
        #expect(PDFQuestionRead.isSourceStart("Lê o excerto de Os Maias."))
        #expect(PDFQuestionRead.isSourceStart("Read the text below and answer the questions."))
        #expect(PDFQuestionRead.isSourceStart("TEXTO B"))
        #expect(!PDFQuestionRead.isSourceStart("Le soleil se lève sur la ville."))
        #expect(!PDFQuestionRead.isSourceStart("Leiria fica no centro do país."))
        #expect(PDFQuestionRead.isPageFooter("Prova 639.V1/1.ª F. • Página 6/ 14"))
        #expect(PDFQuestionRead.isPageFooter("Page 3 of 12"))
        #expect(!PDFQuestionRead.isPageFooter("Num trem de praça arengam dois dentistas;"))
    }

    /// A long excerpt is capped: about 1 500 input tokens at most.
    @Test func aLongPassageIsCapped() {
        let lines = [PassageLine(number: nil, text: "Leia o texto.")] + (1...400).map { PassageLine(number: $0, text: "Linha \($0) de um texto longo em prosa.") }
        let support = PDFQuestionRead.supportText(from: lines, for: "1. Segundo o texto, …")
        #expect((support?.count ?? 0) <= PDFQuestionRead.supportLimit)
        #expect(support?.hasPrefix("Leia o texto.") == true)
    }

    /// The solving prompt asks for an exam-style answer from the source, and never for the text again.
    @Test func thePromptAsksForAnExamAnswerFromTheSource() {
        let system = ProblemPrompt.system(language: "Portuguese (Portugal)")
        #expect(system.contains("Texto de apoio"))
        #expect(system.contains("never say the text is missing"))
        #expect(system.contains("give exactly those"))
        #expect(system.contains("v. 5"))
    }
}
