//
//  PassageMarginNumberTests.swift
//  LearnLayerTests
//

import Testing
@testable import LearnLayer

/// Margin numbers a PDF glues to their line («5 somewhere back…»), the source under a passage,
/// and the support text's name in the tutor's language. No network.
@Suite @MainActor
struct PassageMarginNumberTests {
    @Test func gluedNumbersComeOff() {
        #expect(Passage.gluedMarginNumbers("5 somewhere back in that vast obscurity")?.numbers == [5])
        #expect(Passage.gluedMarginNumbers("5 somewhere back in that vast obscurity")?.text == "somewhere back in that vast obscurity")
        #expect(Passage.gluedMarginNumbers("10 15 20 E também as memórias gloriosas")?.numbers == [10, 15, 20])
        #expect(Passage.gluedMarginNumbers("2. What does the green light symbolize?") == nil)
        #expect(Passage.gluedMarginNumbers("3 apples and 4 pears") == nil)
    }

    @Test func citationsAreNotLines() {
        #expect(PDFQuestionRead.isCitation("F. Scott Fitzgerald, The Great Gatsby (1925), Chapter 9"))
        #expect(PDFQuestionRead.isCitation("Luís de Camões, Os Lusíadas (1572), Canto I"))
        #expect(!PDFQuestionRead.isCitation("So we beat on, boats against the current, borne back ceaselessly into the past."))
        let lines = QuestionSession.passageLines(ofSupport: "10\tSo we beat on.\nF. Scott Fitzgerald, The Great Gatsby (1925), Chapter 9\n1. Who narrates this passage?")
        #expect(lines.map(\.text) == ["So we beat on."])
    }

    @Test func supportIsNamedInTheTutorLanguage() {
        #expect(QuestionSession.supportHeading(verse: false, english: true).contains("Source text ("))
        #expect(QuestionSession.supportHeading(verse: false).contains("Texto de apoio ("))
    }
}
