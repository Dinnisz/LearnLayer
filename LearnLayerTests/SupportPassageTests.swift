//
//  SupportPassageTests.swift
//  LearnLayerTests
//

import Testing
@testable import LearnLayer

/// "What does the green light symbolize in this passage?" reads the printed passage: it is sent with the question.
@Suite @MainActor
struct SupportPassageTests {
    @Test func thisPassageRefersToTheText() {
        #expect(QuestionSession.refersToText("What does the green light symbolize in this passage?"))
        #expect(QuestionSession.refersToText("Who narrates the passage?"))
        #expect(!QuestionSession.refersToText("Find the area under y = x² from 0 to 2."))
    }
}
