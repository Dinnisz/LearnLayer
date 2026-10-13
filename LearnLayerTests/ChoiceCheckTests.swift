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
        #expect(!ChoiceCheck.isUsable("B e C", options: options))
        #expect(!ChoiceCheck.isUsable("B, C", options: options))
        #expect(!ChoiceCheck.isUsable("B and C", options: options))
        #expect(!ChoiceCheck.isUsable("b e c", options: options))
        #expect(ChoiceCheck.letters(in: "B e C") == Set("BC"))
        #expect(ChoiceCheck.letters(in: "B, C e D") == Set("BCD"))
        // The conjunction "e" is not option E; a real E still counts.
        #expect(ChoiceCheck.letters(in: "B e E") == Set("BE"))
        #expect(ChoiceCheck.letters(in: "B e E") == Set("BE"))
    }

    @Test func oneNamedOptionStaysUsable() {
        #expect(ChoiceCheck.isUsable("Opção B", options: options))
        #expect(ChoiceCheck.isUsable("B, que está correta", options: options))
        #expect(ChoiceCheck.letters(in: "B e") == Set("B"))
    }

    @Test func aLetterOutsideTheOptionsIsRejected() {
        #expect(!ChoiceCheck.isUsable("E", options: options))
        #expect(!ChoiceCheck.isUsable("(E)", options: options))
    }
}
