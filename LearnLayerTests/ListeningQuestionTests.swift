import Foundation
import Testing
@testable import LearnLayer

@Suite
struct ListeningQuestionTests {
    @Test func aListeningItemWithNoTranscriptIsNotAnswered() {
        let english = """
        You will hear a conversation about a school trip.
        1. The speaker is calling to
        (A) cancel a booking
        (B) change a date
        """
        #expect(QuestionSession.isListeningWithoutSource(english))
        let portuguese = """
        Compreensão do oral
        Vai ouvir um texto duas vezes.
        2.1. Qual é o tema principal?
        """
        #expect(QuestionSession.isListeningWithoutSource(portuguese))
        let french = "Vous allez entendre un document sonore. Choisissez la bonne réponse."
        #expect(QuestionSession.isListeningWithoutSource(french))
        #expect(QuestionSession.isListeningWithoutSource("Compréhension de l’oral. Répondez aux questions."))
    }

    @Test func aPrintedTranscriptOrDialogueIsTheSource() {
        let headed = """
        You will hear a conversation.
        Transcript
        Anna: We leave at eight.
        Ben: I'll be there.
        """
        #expect(QuestionSession.isListeningWithoutSource(headed) == false)
        let dialogue = """
        You will hear this dialogue.
        Anna: Hello, is that the station?
        Ben: Yes, how can I help?
        Anna: I'd like the time of the next train.
        Ben: It leaves at six.
        """
        #expect(QuestionSession.isListeningWithoutSource(dialogue) == false)
    }

    @Test func aReadingPassageThatMentionsListeningIsNotOne() {
        let passage = "She was listening to music when the letter arrived, and she read it twice."
        #expect(QuestionSession.isListeningWithoutSource(passage) == false)
        let narrative = "No fim da história ele vai ouvir a verdade."
        #expect(QuestionSession.isListeningWithoutSource(narrative) == false)
    }
}
