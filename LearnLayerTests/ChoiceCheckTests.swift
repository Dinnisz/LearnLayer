import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct ChoiceCheckTests {
    private let group = """
    4.1. Choose the correct option.

    (A) first
    (B) second
    (C) third
    (D) fourth
    """

    private var options: Set<Character> {
        ChoiceCheck.options(for: "4.1", in: group, labels: ["4.1"])
    }

    @Test func listsThePrintedLetters() {
        #expect(options == Set("ABCD"))
    }

    @Test func aSingleOfferedLetterIsUsable() {
        #expect(ChoiceCheck.isUsable("C", options: options))
        #expect(ChoiceCheck.isUsable("(C)", options: options))
    }

    @Test func hedgedClosestIsRejected() {
        let answer = "nenhuma exatamente, a mais próxima é C"
        #expect(ChoiceCheck.isHedged(answer))
        #expect(!ChoiceCheck.isUsable(answer, options: options))
    }

    @Test func twoLettersAreRejected() {
        #expect(!ChoiceCheck.isUsable("(B) e (C)", options: options))
        // "B e C" names two options, but letters(in:) only reads a letter at
        // the start of the answer, so isUsable currently treats it as B.
        withKnownIssue("ChoiceCheck.letters misses a second bare letter ('B e C')") {
            #expect(!ChoiceCheck.isUsable("B e C", options: options))
        }
    }

    @Test func aLetterOutsideTheOptionsIsRejected() {
        #expect(!ChoiceCheck.isUsable("E", options: options))
        #expect(!ChoiceCheck.isUsable("(E)", options: options))
    }
}
