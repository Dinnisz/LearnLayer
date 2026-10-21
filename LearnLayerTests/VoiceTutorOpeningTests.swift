import Foundation
import Testing
@testable import LearnLayer

/// The optional `opening` of a spoken answer: read from the reply JSON, left out when it is
/// missing or would repeat the answer, and said in the same utterance as the rest.
@Suite @MainActor
struct VoiceTutorOpeningTests {
    private static let answer = """
        "spoken":"A aceleração, o [[0]]a, diz quão depressa muda a velocidade. Esse [[0]]a é constante.",
        "drawing":[{"op":"circle","term":"a","from":null,"to":null,"latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null,"segment":1,"anchor":null,"point":null}]
        """

    private func reply(opening: String?) throws -> VoiceTutorReply {
        let field = opening.map { "\"opening\":\($0)," } ?? ""
        return try VoiceTutorReply.decode(from: "{" + field + Self.answer + "}")
    }

    // MARK: Decoding

    @Test func readsTheOpeningBesideTheAnswer() throws {
        let reply = try reply(opening: "\"Vamos por partes.\"")
        #expect(reply.opening == "Vamos por partes.")
        // The answer itself is untouched until the opening is folded in.
        #expect(reply.spoken.hasPrefix("A aceleração"))
    }

    @Test func aMissingOrEmptyOpeningIsNil() throws {
        #expect(try reply(opening: nil).opening == nil)
        #expect(try reply(opening: "null").opening == nil)
        #expect(try reply(opening: "\"\"").opening == nil)
        #expect(try reply(opening: "\"   \"").opening == nil)
        #expect(try reply(opening: "\"…\"").opening == nil)
        #expect(try reply(opening: "42").opening == nil)
    }

    @Test func anOpeningIsCleanedLikeTheSpokenText() throws {
        let reply = try reply(opening: "\"[[0]]Boa **pergunta**!\"")
        #expect(reply.opening == "Boa pergunta!")
    }

    @Test func anOpeningThatRepeatsTheAnswerOrRunsLongIsDropped() throws {
        #expect(try reply(opening: "\"A aceleração,\"").opening == nil)
        let long = String(repeating: "muito ", count: 40)
        #expect(try reply(opening: "\"\(long)\"").opening == nil)
    }

    @Test func aReplyWithoutAnOpeningDecodesAsBefore() throws {
        let plain = try reply(opening: nil)
        let withNull = try reply(opening: "null")
        #expect(plain == withNull)
        #expect(plain.speakingTheOpening() == plain)
    }

    // MARK: One utterance, one voice

    @Test func theOpeningIsSaidFirstInTheSameText() throws {
        let original = try reply(opening: "\"Vamos por partes.\"")
        let spoken = original.speakingTheOpening()
        #expect(spoken.opening == nil)
        #expect(spoken.spoken == "Vamos por partes. " + original.spoken)
        // `speak` sends exactly this text to the one voice path: the opening is not a separate clip.
        let text = SpokenText.forSpeech(spoken.spoken)
        #expect(text.hasPrefix("Vamos por partes."))
        #expect(text.hasSuffix("constante."))
    }

    @Test func anOpeningWithoutFullStopBecomesItsOwnSentence() throws {
        let spoken = try reply(opening: "\"Vamos lá\"").speakingTheOpening()
        #expect(spoken.spoken.hasPrefix("Vamos lá. A aceleração"))
    }

    @Test func marksStillLightOnTheirWordsAfterTheOpening() throws {
        let original = try reply(opening: "\"Vamos por partes.\"")
        let spoken = original.speakingTheOpening()
        let shift = ("Vamos por partes. " as NSString).length
        let before = try #require(original.drawing.first)
        let after = try #require(spoken.drawing.first)
        #expect(after.mentionsUTF16 == before.mentionsUTF16.map { $0 + shift })
        #expect(after.mentionUTF16 == before.mentionUTF16.map { $0 + shift })
        #expect(spoken.markerOffsets == original.markerOffsets.map { $0 + shift })
        #expect(!before.mentionsUTF16.isEmpty)
        for offset in before.mentionsUTF16 {
            #expect(SpeechSync.word(at: offset + shift, in: spoken.spoken) == SpeechSync.word(at: offset, in: original.spoken))
        }
        // The opening is one more sentence in front.
        #expect(after.segment == before.segment.map { $0 + 1 })
        // Nothing lights while the opening is said.
        let cues = SpeechSync.schedule(spoken: spoken.spoken, drawing: spoken.drawing, alignment: nil)
        #expect(!cues.isEmpty)
        #expect(cues.allSatisfy { $0.startUTF16 >= shift })
    }

    // MARK: Prompt and schema

    @Test func theSchemaAsksForANullableOpening() throws {
        let required = try #require(VoiceTutorPrompt.schema["required"] as? [String])
        #expect(required.contains("opening"))
        #expect(required.contains("spoken"))
        let properties = try #require(VoiceTutorPrompt.schema["properties"] as? [String: Any])
        let opening = try #require(properties["opening"] as? [String: Any])
        #expect(opening["type"] as? [String] == ["string", "null"])
    }

    @Test func thePromptAsksForAVariedOrOmittedOpening() {
        let system = VoiceTutorPrompt.system(language: "Portuguese")
        #expect(system.contains("\"opening\""))
        #expect(system.contains("never the same stock phrase every time"))
        #expect(system.contains("Use null when an opening adds nothing"))
    }
}
