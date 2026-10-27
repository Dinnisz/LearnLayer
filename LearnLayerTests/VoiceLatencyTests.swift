import Foundation
import Testing
@testable import LearnLayer

/// The voice starts on the first finished sentence of a streaming reply, after an instant
/// opener chosen from the student's words, and the marks stay on their words.
@Suite @MainActor
struct VoiceLatencyTests {
    private static let mark = #"{"op":"circle","term":"a","from":null,"to":null,"latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null,"segment":null,"anchor":null,"point":null}"#
    private static let spoken = "Primeiro olha para a fórmula. A letra [[0]]a é a aceleração, em metros por segundo ao quadrado. Depois substituis os valores e fazes a conta. No fim dá doze metros por segundo."
    private static let json = #"{"opening":"Vamos por partes.","drawing":["# + mark + #"],"spoken":""# + spoken + #""}"#

    private func chunks(_ text: String, size: Int) -> [String] {
        var out: [String] = []
        var current = ""
        for c in text {
            current.append(c)
            if current.count == size { out.append(current); current = "" }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    // MARK: Parser

    @Test func nothingIsReadyBeforeTheFirstSentenceEnds() {
        #expect(VoiceTutorStream.readyPrefix(#"{"opening":null,"drawing":[],"spo"#) == nil)
        #expect(VoiceTutorStream.readyPrefix(#"{"opening":null,"drawing":[],"spoken":"Primeiro olha"#) == nil)
        // A full stop with nothing after it may still be a decimal ("9.8"): wait for the space.
        #expect(VoiceTutorStream.readyPrefix(#"{"opening":null,"drawing":[],"spoken":"Vale 9."#) == nil)
        let ready = VoiceTutorStream.readyPrefix(#"{"opening":null,"drawing":[],"spoken":"Olha. Depois"#)
        #expect(ready == #"{"opening":null,"drawing":[],"spoken":"Olha.""#)
    }

    @Test func aMarkerSplitAcrossChunksWaitsForItsOtherHalf() {
        let head = #"{"opening":null,"drawing":[],"spoken":"Olha. A letra [["#
        #expect(VoiceTutorStream.readyPrefix(head) == #"{"opening":null,"drawing":[],"spoken":"Olha.""#)
        // "[[0. " would be a cut inside a marker: never.
        let inside = #"{"opening":null,"drawing":[],"spoken":"A letra [[0. x"#
        #expect(VoiceTutorStream.readyPrefix(inside) == nil)
        let whole = VoiceTutorStream.partialReply(#"{"opening":null,"drawing":["# + Self.mark + #"],"spoken":"A letra [[0]]a é a aceleração. E"#)
        #expect(whole?.spoken == "A letra a é a aceleração.")
        #expect(whole?.drawing.first?.mentionUTF16 == 8)
    }

    @Test func escapedQuotesDoNotEndTheSpokenText() {
        let text = #"{"opening":null,"drawing":[],"spoken":"Diz \"olá\". E"#
        #expect(VoiceTutorStream.partialReply(text)?.spoken == "Diz \"olá\".")
    }

    @Test func aClosedSpokenStringIsReadWhole() {
        let text = #"{"opening":null,"drawing":[],"spoken":"Só isto"#
        #expect(VoiceTutorStream.partialReply(text + "\"")?.spoken == "Só isto")
    }

    // MARK: Feed

    @Test func streamedPiecesAddUpToTheReplyAndKeepTheirOffsets() throws {
        for size in [1, 3, 7, 40] {
            let feed = VoiceTutorStreamFeed(keepOpening: true)
            var content = ""
            var pieces: [VoiceTutorStreamFeed.Segment] = []
            for chunk in chunks(Self.json, size: size) {
                content += chunk
                if let piece = feed.feed(content) { pieces.append(piece) }
            }
            let final = try VoiceTutorReply.decode(from: Self.json).speakingTheOpening()
            if let rest = feed.finish(final) { pieces.append(rest) }
            #expect(pieces.count >= 3, "size \(size)")
            #expect(pieces.first?.text.hasPrefix("Vamos por partes.") == true)
            let joined = pieces.map(\.text).joined()
            #expect(joined == final.spoken)
            var at = 0
            for piece in pieces {
                #expect(piece.startUTF16 == at)
                at += (piece.text as NSString).length
            }
        }
    }

    @Test func marksArriveBeforeTheirWordsAndStayOnThem() throws {
        let feed = VoiceTutorStreamFeed(keepOpening: false)
        var content = ""
        var marked: VoiceTutorReply?
        for chunk in chunks(Self.json, size: 5) {
            content += chunk
            if let piece = feed.feed(content), piece.text.contains("letra a") { marked = feed.partial }
        }
        let partial = try #require(marked)
        let final = try VoiceTutorReply.decode(from: Self.json)
        let at = try #require(partial.drawing.first?.mentionUTF16)
        #expect(at == final.drawing.first?.mentionUTF16)
        #expect((partial.spoken as NSString).substring(from: at).hasPrefix("a é a aceleração"))
        let cues = SpeechSync.schedule(spoken: partial.spoken, drawing: partial.drawing, alignment: nil)
        #expect(cues.contains { $0.index == 0 })
    }

    @Test func theModelOpeningIsDroppedWhenTheAppSaidItsOwn() throws {
        let feed = VoiceTutorStreamFeed(keepOpening: false)
        let first = try #require(feed.feed(String(Self.json.prefix(Self.json.count - 60))))
        #expect(!first.text.contains("Vamos por partes"))
        #expect(first.text.hasPrefix("Primeiro olha"))
    }

    @Test func aRestartedJSONStopsTheStreamAndTheMergedReplyFinishesIt() throws {
        let feed = VoiceTutorStreamFeed(keepOpening: false)
        _ = feed.feed(#"{"opening":null,"drawing":[],"spoken":"Primeiro olha. Depois"#)
        // A continuation call starts a new JSON: it is not read while it streams.
        #expect(feed.feed(#"{"opening":null,"drawing":[],"spoken":"O resto. E"#) == nil)
        let merged = VoiceTutorReply(spoken: "Primeiro olha. Depois o resto.", drawing: [])
        #expect(feed.finish(merged)?.text == " Depois o resto.")
        let other = VoiceTutorStreamFeed(keepOpening: false)
        _ = other.feed(#"{"opening":null,"drawing":[],"spoken":"Primeiro olha. Depois"#)
        #expect(other.finish(VoiceTutorReply(spoken: "Outra coisa.", drawing: [])) == nil)
    }

    // MARK: Time to first audio (stubbed stream, no network)

    /// A stubbed provider: first token after `firstToken`, then a chunk every `perChunk` seconds.
    /// Before: the voice waited for the whole JSON. After: the opener at once, the answer on its first sentence.
    @Test func timeToFirstAudioDropsWithStreamingAndTheOpener() throws {
        let firstToken = 0.9, perChunk = 0.02, size = 4
        let pieces = chunks(Self.json, size: size)
        let before = firstToken + Double(pieces.count - 1) * perChunk
        let feed = VoiceTutorStreamFeed(keepOpening: false)
        var content = ""
        var afterAnswer: Double?
        for (i, chunk) in pieces.enumerated() {
            content += chunk
            if feed.feed(content) != nil { afterAnswer = firstToken + Double(i) * perChunk; break }
        }
        let answer = try #require(afterAnswer)
        let opener = VoiceTutorOpener.line(for: "explica-me") != nil ? 0.0 : answer
        print(String(format: "time-to-first-audio (stub): before %.2fs, after %.2fs (answer words), %.2fs (opener)", before, answer, opener))
        #expect(answer < before)
        #expect(opener == 0)
        #expect(before - answer > 0.5)
    }

    @Test func latencyMetricRecordsTheFirstSoundAndTheFirstAnswer() {
        VoiceLatency.begin(now: 100)
        VoiceLatency.heard(answer: false, now: 100.05)
        VoiceLatency.heard(answer: true, now: 101.2)
        VoiceLatency.heard(answer: true, now: 105)
        #expect(abs((VoiceLatency.lastFirstAudio ?? 0) - 0.05) < 0.001)
        #expect(abs((VoiceLatency.lastFirstAnswer ?? 0) - 1.2) < 0.001)
    }

    // MARK: Opener

    @Test func theOpenerFollowsWhatWasAsked() {
        let exercise = "Calcula a aceleração do bloco no plano inclinado."
        #expect(VoiceTutorOpener.intent(of: "explica o ponto 2") == .step(.number(2)))
        #expect(VoiceTutorOpener.line(for: "explica o ponto 2") == "Vamos ao ponto 2.")
        #expect(VoiceTutorOpener.line(for: "não percebi o passo dois") == "Vamos ao ponto 2.")
        #expect(VoiceTutorOpener.line(for: "dá-me uma pista") == "Dou-te só uma pista.")
        #expect(VoiceTutorOpener.line(for: "Explica-me") == "Vamos lá ver isto.")
        #expect(VoiceTutorOpener.line(for: "explica isto") == "Vamos lá ver isto.")
        #expect(VoiceTutorOpener.line(for: "explica melhor") == "Vou explicar de outra forma.")
        #expect(VoiceTutorOpener.line(for: "não percebi") == "Vou explicar de outra forma.")
        #expect(VoiceTutorOpener.line(for: "porque é que a aceleração é negativa?", questionText: exercise) == "Boa pergunta, vamos ver.")
        #expect(VoiceTutorOpener.line(for: "o que é o bloco", questionText: exercise) == "Boa pergunta, vamos ver.")
        #expect(VoiceTutorOpener.line(for: "Explica-me só esta parte que selecionei: «x»") == "Vamos lá ver isto.")
    }

    @Test func smallTalkOrUnclearWordsGetNoOpener() {
        let exercise = "Calcula a aceleração do bloco no plano inclinado."
        for words in ["qual o teu nome?", "olá", "como estás?", "obrigado", "és um robô?", "hmm", "?", "", "quem és tu?", "que horas são?"] {
            #expect(VoiceTutorOpener.line(for: words, questionText: exercise) == nil, "\(words)")
        }
    }

    @Test func eachIntentHasAFewPortugueseVariants() {
        let intents: [VoiceTutorOpener.Intent] = [.step(.number(1)), .step(.last), .hint, .explainAgain, .explain, .question]
        for intent in intents {
            let lines = VoiceTutorOpener.allLines(for: intent)
            #expect(Set(lines).count == 3)
            #expect(lines.allSatisfy { !$0.isEmpty && $0.count < 40 })
        }
        #expect(VoiceTutorOpener.line(for: .explain, variant: 3) == VoiceTutorOpener.line(for: .explain, variant: 0))
        #expect(VoiceTutorOpener.locale == "pt-PT")
    }

    // MARK: Prompt

    @Test func theSchemaAsksForTheMarksBeforeTheWords() throws {
        let required = try #require(VoiceTutorPrompt.schema["required"] as? [String])
        #expect(required == ["opening", "drawing", "spoken"])
        #expect(VoiceTutorPrompt.system(language: "Portuguese").contains("\"opening\", then \"drawing\", then \"spoken\""))
    }
}
