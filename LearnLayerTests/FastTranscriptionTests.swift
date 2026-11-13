import AppKit
import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// Suites that script the network share its global switches (the URL protocol, the session and
/// transport overrides, the cache folder), so only one of them runs at a time.
@MainActor
final class ScriptedNetworkGate {
    static let shared = ScriptedNetworkGate()
    private var busy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func enter() async {
        if busy { await withCheckedContinuation { waiting.append($0) } } else { busy = true }
    }

    func leave() {
        if waiting.isEmpty { busy = false } else { waiting.removeFirst().resume() }
    }
}

/// The question typeset from the fast model or from the solve, whichever comes first; one call per
/// question picture. The solve's network is a scripted URLProtocol and the fast model's reply is
/// scripted too, so nothing is spent and the caches live in a temporary folder.
@Suite(.serialized) @MainActor
struct FastTranscriptionTests {
    private static let solveQuestion = #"[{"type":"text","text":"Calcula 12 e 30 e 4 e 7 no circuito (solve).","box":[0,0,1,0.2],"caption":null}]"#
    private static let solutionJSON = #"{"question":\#(solveQuestion),"subject":"Física","parts":[{"label":"1","asks":"Calcula.","hint":"Pensa.","answer":"42","steps":[],"uses":[]}]}"#
    private static let fastReply = #"{"question":[{"type":"text","text":"Calcula 12 e 30 e 4 e 7 no circuito (fast).","box":[40,20,960,180],"caption":null},{"type":"figure","text":"stray","box":[500,200,900,700],"caption":"Figura 1"}]}"#
    private static let ocr = "Calcula 12 e 30 e 4 e 7 no circuito"

    private func question() -> ExamQuestion {
        let text = "1. Calcula 12 e 30 e 4 e 7 no circuito."
        return ExamQuestion(label: "1", group: "1", pageIndex: 0, labelBounds: .zero, bounds: .zero, text: text, groupText: text, groupLabels: ["1"])
    }

    /// A picture no other test has used, so the question's cache entries are its own.
    private func picture() -> [Data] {
        let images = [Data("picture-\(UUID().uuidString)".utf8)]
        QuestionTranscription.request(for: images)
        return images
    }

    /// Runs `body` with a scripted network and fast model, an empty cache folder and fresh counters.
    private func scripted(
        solveDelay: TimeInterval = 0, fast: (([Data]) async throws -> String)? = { _ in FastTranscriptionTests.fastReply },
        transport: AITransport.Kind = .local, _ body: () async throws -> Void
    ) async throws {
        await ScriptedNetworkGate.shared.enter()
        defer { ScriptedNetworkGate.shared.leave() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ll-fast-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CountingURLProtocol.self]
        CountingURLProtocol.reset(solution: Self.solutionJSON, solutionDelay: solveDelay)
        DiskCacheLocation.override = folder
        DiskCache<ProblemSolution>.solutions.resetForTesting()
        DiskCache<Bool>.escalatedAnswers.resetForTesting()
        DiskCache<VisualAid>.visualAids.resetForTesting()
        FastTranscription.resetForTesting()
        FastTranscription.fetcher = fast
        FastTranscription.isEnabled = true
        OpenRouterClient.sessionOverride = URLSession(configuration: configuration)
        OpenRouterClient.transportOverride = AITransport(url: URL(string: "https://test.invalid/v1")!, bearer: "test", kind: transport)
        QuestionClassifier.mock = nil
        QuestionClassifier.resetForTesting()
        APICallLog.reset()
        defer {
            FastTranscription.fetcher = nil
            FastTranscription.isEnabled = true
            OpenRouterClient.sessionOverride = nil
            OpenRouterClient.transportOverride = nil
            DiskCacheLocation.override = nil
            DiskCache<ProblemSolution>.solutions.resetForTesting()
            DiskCache<Bool>.escalatedAnswers.resetForTesting()
            DiskCache<VisualAid>.visualAids.resetForTesting()
            FastTranscription.resetForTesting()
            QuestionClassifier.resetForTesting()
            try? FileManager.default.removeItem(at: folder)
        }
        try await body()
    }

    /// What the panel is told, and when: the session's one hand-over of the question.
    private final class Handover {
        var received: [QuestionTranscription?] = []
        var text: String? { received.first??.plainText }
    }

    private func listening(_ session: QuestionSession, accepting: ((QuestionTranscription) -> Bool)? = nil) -> Handover {
        let handover = Handover()
        if let accepting { session.acceptsFastTranscription = accepting }
        session.onTranscription = { handover.received.append($0) }
        return handover
    }

    private func wait(_ what: @autoclosure () -> Bool, seconds: Double = 5) async throws {
        var waited = 0.0
        while !what(), waited < seconds {
            try await Task.sleep(for: .milliseconds(20))
            waited += 0.02
        }
    }

    private func settled(_ session: QuestionSession) async throws {
        try await wait({ if case .loading = session.state { return false }; return true }())
        try await Task.sleep(for: .milliseconds(300))
    }

    #if DEBUG
    /// A solve that lands after its test cleared the override wrote "Calcula." / "42"
    /// into the student's solutions.json. With no override, tests write to their own folder.
    @Test func aCacheWriteWithNoOverrideNeverReachesApplicationSupport() async throws {
        await ScriptedNetworkGate.shared.enter()
        defer { ScriptedNetworkGate.shared.leave() }
        #expect(DiskCacheLocation.override == nil)
        let fallback = try #require(DiskCacheLocation.unitTestFallback)
        let name = "probe-\(UUID().uuidString).json"
        let real = try #require(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first)
            .appendingPathComponent("LearnLayer", isDirectory: true).appendingPathComponent(name)
        defer { try? FileManager.default.removeItem(at: fallback.appendingPathComponent(name)) }
        DiskCache<Bool>(fileName: name, maxEntries: 1).store(true, for: "k")
        #expect(FileManager.default.fileExists(atPath: fallback.appendingPathComponent(name).path))
        #expect(!FileManager.default.fileExists(atPath: real.path))
        #expect(!fallback.path.contains("Application Support"))
    }
    #endif

    // MARK: Reading the reply

    @Test func readsTheObjectTheBareArrayAndAFencedReply() throws {
        let object = try #require(FastTranscription.transcription(fromContent: Self.fastReply))
        #expect(object.blocks.count == 2)
        let bare = try #require(FastTranscription.transcription(fromContent: #"[{"type":"text","text":"A) 5 Ω","box":null,"caption":null}]"#))
        #expect(bare.plainText == "A) 5 Ω")
        let fenced = try #require(FastTranscription.transcription(fromContent: "```json\n" + Self.fastReply + "\n```"))
        #expect(fenced == object)
    }

    @Test func boxesComeFromCornersOnAThousandScaleAsShares() throws {
        let found = try #require(FastTranscription.transcription(fromContent: Self.fastReply))
        let text = try #require(found.blocks[0].box)
        #expect(zip(text, [0.04, 0.02, 0.92, 0.16]).allSatisfy { abs($0 - $1) < 1e-9 })
        // A figure carries no text, whatever the model put there, and its box is a usable rectangle.
        #expect(found.blocks[1].text == nil)
        #expect(found.blocks[1].rect != nil)
        // Shares are tolerated; an empty or inverted box is no box.
        let shares = try #require(FastTranscription.share(of: [0.1, 0.2, 0.5, 0.6]))
        #expect(zip(shares, [0.1, 0.2, 0.4, 0.4]).allSatisfy { abs($0 - $1) < 1e-9 })
        #expect(FastTranscription.share(of: [500, 500, 400, 600]) == nil)
        #expect(FastTranscription.share(of: [1, 2, 3]) == nil)
    }

    @Test func aLineInBareLatexIsMarkedAsMaths() throws {
        // A formula block is left as it came: the renderer typesets it whole.
        let bare = #"{"question":[{"type":"formula","text":"\\frac{1}{x}","box":null,"caption":null}]}"#
        let found = try #require(FastTranscription.transcription(fromContent: bare))
        #expect(found.blocks[0].text == #"\frac{1}{x}"#)
        // A text block: only when it is all maths, never a sentence with a command in it.
        let line = try #require(FastTranscription.transcription(fromContent: #"[{"type":"text","text":"g(x) = \\frac{x}{1+x^2}","box":null,"caption":null},{"type":"text","text":"Seja \\alpha o ângulo","box":null,"caption":null}]"#))
        #expect(line.blocks[0].text == #"$g(x) = \frac{x}{1+x^2}$"#)
        #expect(line.blocks[1].text == #"Seja \alpha o ângulo"#)
    }

    @MainActor @Test func aPiecewiseFormulaBlockIsTypesetNotWrittenOut() throws {
        let latex = #"f(x) = \begin{cases} \operatorname{arcsen}\left(\frac{x}{1+x^2}\right), & \text{se } x < 0, \\ (\cosh x)^{\frac{1}{x}}, & \text{se } x > 0. \end{cases}"#
        for text in [latex, "$" + latex + "$", "$$" + latex + "$$"] {
            let transcription = QuestionTranscription(blocks: [.init(type: "formula", text: text)])
            let rendered = try #require(RenderedQuestion.make(transcription, picture: nil, detected: [], width: 500, pictureWidth: 500))
            #expect(rendered.typesetFormulaCount == 1, "\(text)")
            #expect(!rendered.plainText.contains("$"))
        }
        // As the app calls it for a PDF part: the stem, the formula and the part, with boxes, the area's picture,
        // and the panel's width and type size.
        let picture = NSImage(size: CGSize(width: 451, height: 220), flipped: false) { rect in
            NSColor.white.setFill(); rect.fill(); return true
        }
        let jpeg = try #require(picture.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?.representation(using: .jpeg, properties: [:]))
        let reading = QuestionTranscription(blocks: [
            .init(type: "text", text: #"3. Considere a função $f : \mathbb{R} \setminus \{0\} \to \mathbb{R}$ definida por"#, box: [0.15, 0, 0.47, 0.07]),
            .init(type: "formula", text: "$" + latex + "$", box: [0.34, 0.13, 0.55, 0.28]),
            .init(type: "text", text: #"(ii) A função $f$ é diferenciável em $\mathbb{R} \setminus \{0\}$? Justifique."#, box: [0.21, 0.52, 0.72, 0.25]),
        ])
        let rendered = try #require(RenderedQuestion.make(reading, picture: jpeg, detected: [], width: 520, pictureWidth: 451, fontSize: 15))
        #expect(rendered.typesetFormulaCount == 1)
        #expect(!rendered.plainText.contains("arcsen (x/"))
    }

    /// Pix2Text's reading of "3. Considere a função f definida por" (teste1a-CDI-1s-2223.pdf), as it was kept.
    private static let pix2TextPiecewise = #"$f ( x ) = { \left\{ \begin{array} { l l } { \displaystyle { \frac { \pi \cos \left( e ^ { \frac { 1 } { x } } \right) } { 2 } } , } & { \mathrm { ~ s e ~ } x < 0 . } \\ { \arctan \left( \displaystyle { \frac { 1 } { x ^ { 2 } } } \right) , } & { \mathrm { ~ s e ~ } x > 0 ; } \end{array} \right. }$"#

    @MainActor @Test func aFormulaReadersPiecewiseArrayIsTypesetAsCases() throws {
        let normalized = LatexText.normalized(Self.pix2TextPiecewise.replacingOccurrences(of: "$", with: ""))
        #expect(normalized.contains(#"\begin{cases}"#) && normalized.contains(#"\end{cases}"#))
        #expect(!normalized.contains("array") && !normalized.contains("displaystyle") && !normalized.contains("~"))
        let reading = QuestionTranscription(blocks: [
            .init(type: "text", text: "3. Considere a função $f$ definida por"),
            .init(type: "formula", text: Self.pix2TextPiecewise),
        ])
        #expect(RenderedQuestion.untypesetMath(in: reading) == nil)
        let rendered = try #require(RenderedQuestion.make(reading, picture: nil, detected: [], width: 520, pictureWidth: 520, fontSize: 15))
        // Typeset as one formula, not written out (`plainText` keeps a formula's source LaTeX, for quotes to be found in).
        #expect(rendered.typesetFormulaCount == 1)
    }

    private static let undrawable = #"{"question":[{"type":"text","text":"3. Considere a função f definida por","box":null,"caption":null},{"type":"formula","text":"f(x) = \\unknowncommand{x}","box":null,"caption":null}]}"#

    @MainActor @Test func mathTheRendererCantDrawIsNeverShownKeptOrAccepted() async throws {
        let reading = try #require(FastTranscription.transcription(fromContent: Self.undrawable))
        // Not written out as stripped LaTeX: nothing is typeset, and the app shows the placeholder or the crop.
        #expect(RenderedQuestion.untypesetMath(in: reading) != nil)
        #expect(RenderedQuestion.make(reading, picture: nil, detected: [], width: 520, pictureWidth: 520) == nil)
        let calls = Counter()
        try await scripted(fast: { _ in calls.value += 1; return Self.undrawable }) {
            // The cloud's reading is a failed one: not kept, not returned.
            let images = picture()
            #expect(await FastTranscription.transcription(for: images) == nil)
            #expect(FastTranscription.cachedTranscription(for: images) == nil)
            #expect(calls.value == 1)
            // Nor kept when the Mac read it ahead.
            let ahead = picture()
            FastTranscription.store(reading, for: ahead)
            #expect(FastTranscription.cachedTranscription(for: ahead) == nil)
            // A click's reading is not accepted: no reading, so the crop stands in.
            let found = await QuestionReading.read(
                images: picture(), pieces: [], referenceText: nil, useLocal: false, useCloud: true, rejection: { _ in nil }
            )
            #expect(found == nil)
        }
    }

    @Test func aReplyWithNoQuestionInItIsNothing() {
        #expect(FastTranscription.transcription(fromContent: "I cannot help with that.") == nil)
        #expect(FastTranscription.transcription(fromContent: #"{"answer":"42"}"#) == nil)
        #expect(FastTranscription.transcription(fromContent: #"{"question":[]}"#)?.isUsable == false)
    }

    @Test func theFastModelIsToldToReadOnlyThePictureInItsOwnWords() {
        let prompt = FastTranscription.system
        #expect(prompt.contains("Transcribe only what is in the picture"))
        #expect(prompt.contains("never add a part"))
        #expect(prompt.contains("\"arcsen\""))
        #expect(prompt.contains("never \"sin\", \"arcsin\" or \"arcsec\""))
        #expect(prompt.contains("Transcribe only the question"))
        #expect(prompt.contains("No Markdown"))
        // Readings saved under the old prompt are not reused.
        #expect(FastTranscription.promptVersion == "fq5")
    }

    @Test func theFastModelIsPricedAsTheCheapModelItIs() {
        let price = ModelPrice.estimate(model: FastTranscription.model, promptTokens: 10_000, completionTokens: 2_000, cachedTokens: 0, totalTokens: 12_000)
        #expect(price < 0.005)  // unknown models are priced as Sonnet (about $0.04 here)
    }

    // MARK: The race

    @Test func theFastReadingIsShownFirstAndTheSolveDoesNotReplaceIt() async throws {
        try await scripted(solveDelay: 0.6) {
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            let handover = listening(session)
            session.load()
            try await wait(!handover.received.isEmpty)
            // Shown while the solve has not answered yet.
            #expect(handover.received.count == 1)
            #expect(handover.text?.contains("(fast)") == true)
            if case .loading = session.state {} else { Issue.record("the solve should still be loading: \(session.state)") }
            try await settled(session)
            #expect(handover.received.count == 1)
            #expect(handover.text?.contains("(fast)") == true)
            // The solve still runs: its steps quote its own reading.
            // (The existing check of an unconfirmed answer may ask the stronger model once more.)
            #expect(CountingURLProtocol.count("solution") >= 1)
            #expect(session.part?.answer.text == "42")
        }
    }

    @Test func theSolvesReadingIsShownWhenTheFastModelIsSlower() async throws {
        try await scripted(fast: { _ in
            try await Task.sleep(for: .seconds(2))
            return Self.fastReply
        }) {
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            let handover = listening(session)
            session.load()
            try await settled(session)
            #expect(handover.received.count == 1)
            #expect(handover.text?.contains("(solve)") == true)
            // The fast reading arrives after that and changes nothing.
            try await Task.sleep(for: .seconds(2))
            #expect(handover.received.count == 1)
            #expect(handover.text?.contains("(solve)") == true)
        }
    }

    @Test func aFastReadingThatLosesTheMacsNumbersWaitsForTheSolve() async throws {
        let wrongDigits = #"{"question":[{"type":"text","text":"Calcula 18 e 80 e 9 no circuito (fast).","box":[0,0,1000,200],"caption":null}]}"#
        try await scripted(solveDelay: 0.3, fast: { _ in wrongDigits }) {
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            let handover = listening(session, accepting: { $0.isUsable && $0.agrees(withReading: Self.ocr) })
            session.load()
            try await settled(session)
            #expect(handover.received.count == 1)
            #expect(handover.text?.contains("(solve)") == true)
        }
    }

    @Test func aFailedFastCallFallsBackToTheSolve() async throws {
        struct Offline: Error {}
        try await scripted(fast: { _ in throw Offline() }) {
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            let handover = listening(session)
            session.load()
            try await settled(session)
            #expect(handover.received.count == 1)
            #expect(handover.text?.contains("(solve)") == true)
        }
    }

    @Test func anUnreadableFastReplyFallsBackToTheSolve() async throws {
        try await scripted(fast: { _ in "Sorry, I can't read this." }) {
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            let handover = listening(session)
            session.load()
            try await settled(session)
            #expect(handover.text?.contains("(solve)") == true)
        }
    }

    @Test func aReadingThatCameBeforeThePanelWasListeningIsHandedOverOnce() async throws {
        try await scripted(solveDelay: 0.3) {
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            session.load()
            try await Task.sleep(for: .milliseconds(150))
            let handover = listening(session)
            #expect(handover.received.count == 1)
            try await settled(session)
            #expect(handover.received.count == 1)
            #expect(handover.text?.contains("(fast)") == true)
        }
    }

    // MARK: One call per question

    @Test func aQuestionIsReadByTheFastModelOnceHoweverOftenItIsOpened() async throws {
        let calls = Counter()
        try await scripted(fast: { _ in calls.value += 1; return Self.fastReply }) {
            let images = picture()
            for _ in 0..<3 {
                let session = QuestionSession(question: question(), images: images, isPicture: true, subject: "")
                let handover = listening(session)
                session.load()
                try await wait(!handover.received.isEmpty)
                session.cancel()
            }
            #expect(calls.value == 1)
            // A new launch: memory is gone, the saved reading is not.
            FastTranscription.resetForTesting()
            _ = await FastTranscription.transcription(for: images)
            #expect(calls.value == 1)
            // Another picture is another question.
            _ = await FastTranscription.transcription(for: picture())
            #expect(calls.value == 2)
        }
    }

    @Test func twoOpeningsAtOnceShareOneFastCall() async throws {
        let calls = Counter()
        try await scripted(fast: { _ in
            calls.value += 1
            try await Task.sleep(for: .milliseconds(150))
            return Self.fastReply
        }) {
            let images = picture()
            async let first = FastTranscription.transcription(for: images)
            async let second = FastTranscription.transcription(for: images)
            let both = await [first, second]
            #expect(both.allSatisfy { $0?.isUsable == true })
            #expect(calls.value == 1)
        }
    }

    @Test func aFailedFastCallIsNotRepeatedForTheSameQuestion() async throws {
        struct Offline: Error {}
        let calls = Counter()
        try await scripted(fast: { _ in calls.value += 1; throw Offline() }) {
            let images = picture()
            for _ in 0..<3 { #expect(await FastTranscription.transcription(for: images) == nil) }
            #expect(calls.value == 1)
        }
    }

    @Test func aReadingAheadThatFailedStillLetsAClickAsk() async throws {
        struct Offline: Error {}
        let calls = Counter(), offline = Counter()
        try await scripted(fast: { _ in
            calls.value += 1
            if offline.value > 0 { throw Offline() }
            return Self.fastReply
        }) {
            let images = picture()
            offline.value = 1
            // The PDF read ahead (the reader's, or Preview's in front) while the provider failed.
            await QuestionReading.$isPrereading.withValue(true) { _ = await FastTranscription.transcription(for: images) }
            #expect(calls.value == 1)
            // Read ahead again: not asked.
            await FastTranscription.prefetch([images])
            await QuestionReading.$isPrereading.withValue(true) { _ = await FastTranscription.transcription(for: images) }
            #expect(calls.value == 1)
            // The click asks once, and its reading is kept for the next.
            offline.value = 0
            #expect(await FastTranscription.transcription(for: images)?.isUsable == true)
            #expect(await FastTranscription.cachedTranscription(for: images)?.isUsable == true)
            #expect(calls.value == 2)
        }
    }

    @Test func aSavedSolveHasTheQuestionSoTheFastModelIsNotAsked() async throws {
        let calls = Counter()
        try await scripted(fast: { _ in calls.value += 1; return Self.fastReply }) {
            let images = picture()
            // First opening: the race, then both are saved.
            let first = QuestionSession(question: question(), images: images, isPicture: true, subject: "")
            _ = listening(first)
            first.load()
            try await settled(first)
            #expect(calls.value == 1)
            // Reopened with a fresh launch's memory: the saved solve answers, nothing is asked.
            FastTranscription.resetForTesting()
            QuestionClassifier.resetForTesting()
            let before = CountingURLProtocol.requests.count
            let again = QuestionSession(question: question(), images: images, isPicture: true, subject: "")
            let handover = listening(again)
            again.load()
            try await settled(again)
            #expect(calls.value == 1)
            #expect(CountingURLProtocol.requests.count == before)
            #expect(handover.received.count == 1)
        }
    }

    @Test func theRealCallAsksTheFastModelOnceWithThePictureAndNeverThinks() async throws {
        try await scripted(fast: nil) {
            let images = picture()
            let found = await FastTranscription.transcription(for: images)
            #expect(found?.isUsable == true)
            let seen = CountingURLProtocol.requests.filter { $0.kind == "other" }
            #expect(seen.count == 1)
            #expect(seen.first?.model == FastTranscription.model)
            #expect(CountingURLProtocol.requests.count == 1)
            _ = await FastTranscription.transcription(for: images)
            #expect(CountingURLProtocol.requests.count == 1)
        }
    }

    // MARK: When it is not asked

    @Test func aSignedInCopyLeavesItToTheSolve() async throws {
        try await scripted(fast: nil, transport: .backend) {
            let images = picture()
            #expect(!FastTranscription.isAvailable)
            #expect(await FastTranscription.transcription(for: images) == nil)
            #expect(CountingURLProtocol.requests.isEmpty)
        }
    }

    @Test func aPageQuestionNotAskedToTranscribeIsNotRead() async throws {
        let calls = Counter()
        try await scripted(fast: { _ in calls.value += 1; return Self.fastReply }) {
            // Shown as the page itself: no transcription is asked of the solve, nor of the fast model.
            let session = QuestionSession(question: question(), images: [Data("page-\(UUID().uuidString)".utf8)], isPicture: true, subject: "")
            session.load()
            try await settled(session)
            #expect(calls.value == 0)
        }
    }

    @Test func theRaceCanBeSwitchedOff() async throws {
        let calls = Counter()
        try await scripted(fast: { _ in calls.value += 1; return Self.fastReply }) {
            FastTranscription.isEnabled = false
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            let handover = listening(session)
            session.load()
            try await settled(session)
            #expect(calls.value == 0)
            #expect(handover.text?.contains("(solve)") == true)
        }
    }

    // MARK: The clicked part

    private static let partThree = #"{"type":"text","text":"3. Considere a função f definida por","box":[0,0,1000,300],"caption":null}"#
    private static let readsPartThree = #"{"question":[\#(partThree),{"type":"text","text":"(iii) Averigue a existência de extremos locais de $f$ em $x < 0$.","box":[0,300,1000,600],"caption":null}]}"#
    private static let readsPartTwo = #"{"question":[\#(partThree),{"type":"text","text":"(ii) A função f é diferenciável? Determine f' em $x < 0$.","box":[0,300,1000,600],"caption":null}]}"#

    @Test func aReadingIsOfThePartWhoseLabelItCarriesAndOfNoOther() throws {
        let three = try #require(FastTranscription.transcription(fromContent: Self.readsPartThree))
        let two = try #require(FastTranscription.transcription(fromContent: Self.readsPartTwo))
        #expect(three.partLabels == ["iii"])
        #expect(two.partLabels == ["ii"])
        #expect(two.isOf(part: "ii"))
        #expect(!three.isOf(part: "ii"))
        // Nothing to check for a whole question.
        #expect(three.isOf(part: nil))
        // Two parts in one reading, or no label at all, is not the clicked part's.
        #expect(!QuestionTranscription(blocks: two.blocks + [.init(type: "text", text: "(iii) Averigue.")]).isOf(part: "ii"))
        #expect(!QuestionTranscription(blocks: [.init(type: "text", text: "A função f é diferenciável?")]).isOf(part: "ii"))
        // "3(ii)" and "ii)" open a part; "f (x) = …", an option "A) …" and a "(i)" quoted mid-line do not.
        #expect(QuestionTranscription(blocks: [.init(type: "text", text: "3(ii) Determine f'.")]).partLabels == ["ii"])
        #expect(QuestionTranscription(blocks: [.init(type: "text", text: "ii) Determine f'.")]).partLabels == ["ii"])
        #expect(QuestionTranscription(blocks: [.init(type: "text", text: "f (x) = x, se x > 0\nA) 2\nUse o resultado de (i).")]).partLabels.isEmpty)
        #expect(QuestionTranscription.part(ofLabel: "3(ii)", group: "3") == "ii")
        #expect(QuestionTranscription.part(ofLabel: "3", group: "3") == nil)
    }

    @Test func aReadingOfAnotherPartIsAskedForOnceMoreAndTheRightOneIsKept() async throws {
        let calls = Counter()
        try await scripted(fast: { _ in
            calls.value += 1
            return calls.value == 1 ? Self.readsPartThree : Self.readsPartTwo
        }) {
            let images = picture()
            let found = await FastTranscription.transcription(for: images, accepting: { $0.isOf(part: "ii") })
            #expect(found?.partLabels == ["ii"])
            #expect(calls.value == 2)
            // The accepted retry is saved in place of the reading set aside.
            #expect(await FastTranscription.transcription(for: images)?.partLabels == ["ii"])
            #expect(calls.value == 2)
        }
    }

    @Test func aReadingMissingTheNumbersIsAskedForOnceMoreAndTheGoodOneIsShownAndKept() async throws {
        let stemOnly = #"{"question":[{"type":"text","text":"Calcula no circuito (fast).","box":[0,0,1000,200],"caption":null}]}"#
        let calls = Counter()
        try await scripted(fast: { _ in
            calls.value += 1
            return calls.value == 1 ? stemOnly : Self.fastReply
        }) {
            let images = picture()
            let session = QuestionSession(question: question(), images: images, isPicture: true, subject: "")
            let handover = listening(session, accepting: { $0.isUsable && $0.agrees(withReading: Self.ocr) })
            let missed = Counter()
            session.onFastTranscriptionMissed = { missed.value += 1 }
            session.openQuietly()
            try await wait(missed.value > 0 || !handover.received.isEmpty)
            #expect(missed.value == 0)
            #expect(handover.text?.contains("(fast)") == true && handover.text?.contains("12") == true)
            #expect(calls.value == 2)
            // Saved: opening it again asks nothing and finds the good reading.
            FastTranscription.resetForTesting()
            #expect(await FastTranscription.transcription(for: images)?.agrees(withReading: Self.ocr) == true)
            #expect(calls.value == 2)
        }
    }

    @Test func aReadingOfAnotherPartTwiceIsNothing() async throws {
        let calls = Counter()
        try await scripted(fast: { _ in calls.value += 1; return Self.readsPartThree }) {
            let found = await FastTranscription.transcription(for: picture(), accepting: { $0.isOf(part: "ii") })
            #expect(found == nil)
            #expect(calls.value == 2)
        }
    }

    @Test func aQuestionSetAsideTwiceIsNotAskedForAgainOnTheNextClick() async throws {
        let calls = Counter()
        try await scripted(fast: { _ in calls.value += 1; return Self.readsPartThree }) {
            let images = picture()
            #expect(await FastTranscription.transcription(for: images, accepting: { $0.isOf(part: "ii") }) == nil)
            #expect(calls.value == 2)
            // Clicked again (and again): the saved reading is checked, and no third reading is paid for.
            #expect(await FastTranscription.transcription(for: images, accepting: { $0.isOf(part: "ii") }) == nil)
            #expect(await FastTranscription.transcription(for: images, accepting: { $0.isOf(part: "ii") }) == nil)
            #expect(calls.value == 2)
            // A check the saved reading passes still gets it.
            #expect(await FastTranscription.transcription(for: images, accepting: { _ in true }) != nil)
            #expect(calls.value == 2)
        }
    }

    @Test func aReadingOffOnlyByAToleratedSlipIsShownRatherThanNothing() async throws {
        try await scripted(fast: { _ in Self.fastReply }) {
            let lenient = await QuestionReading.read(
                images: picture(), pieces: nil, referenceText: nil, useLocal: false, useCloud: true,
                rejection: { _ in "relation lost (=)" }, tolerated: { _ in "relation lost (=)" }
            )
            #expect(lenient?.transcription.plainText.contains("(fast)") == true)
            #expect(lenient?.source == .cloud)
            // Serious: not tolerated, so nothing (the crop).
            let strict = await QuestionReading.read(
                images: picture(), pieces: nil, referenceText: nil, useLocal: false, useCloud: true,
                rejection: { _ in "numbers lost" }
            )
            #expect(strict == nil)
        }
    }

    @Test func theSessionShowsOnlyTheClickedPartsReading() async throws {
        let calls = Counter()
        try await scripted(solveDelay: 0.6, fast: { _ in
            calls.value += 1
            return calls.value == 1 ? Self.readsPartThree : Self.readsPartTwo
        }) {
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            session.fastTranscriptionPart = "ii"
            let handover = listening(session)
            session.load()
            try await wait(!handover.received.isEmpty)
            #expect(handover.text?.contains("(ii) A função") == true)
            #expect(handover.text?.contains("(iii)") == false)
            try await settled(session)
            #expect(handover.received.count == 1)
        }
    }

    // MARK: Speed

    @Test func theOnClickCallAsksTheQuickestProviderStreamsAndNeverThinks() async throws {
        try await scripted(fast: nil) {
            #expect(await FastTranscription.transcription(for: picture())?.isUsable == true)
            let body = try #require(CountingURLProtocol.requests.first { $0.model == FastTranscription.model }?.body)
            #expect((body["provider"] as? [String: Any])?["sort"] as? String == "latency")
            #expect((body["provider"] as? [String: Any])?["allow_fallbacks"] as? Bool == true)
            let reasoning = try #require(body["reasoning"] as? [String: Any])
            #expect(reasoning["enabled"] as? Bool == false)
            #expect(reasoning["exclude"] as? Bool == true)
            #expect(body["max_tokens"] as? Int == FastTranscription.maxTokens)
            #expect(body["stream"] as? Bool == true)
        }
    }

    @Test func aBusyQuickestProviderIsAskedOnceMoreWithDefaultRouting() async throws {
        try await scripted(fast: nil) {
            CountingURLProtocol.refuseNext(1, status: 429, message: "Provider returned error")
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            let handover = listening(session, accepting: { $0.isUsable && $0.agrees(withReading: Self.ocr) })
            let missed = Counter()
            session.onFastTranscriptionMissed = { missed.value += 1 }
            session.openQuietly()
            try await wait(missed.value > 0 || !handover.received.isEmpty)
            #expect(missed.value == 0)
            #expect(handover.received.count == 1)
            let fast = CountingURLProtocol.requests.filter { $0.model == FastTranscription.model }
            #expect(fast.count == 2)
            #expect((fast.first?.body["provider"] as? [String: Any])?["sort"] as? String == "latency")
            #expect(fast.last?.body["provider"] == nil)
            #expect(fast.last?.body["stream"] as? Bool == true)
        }
    }

    @Test func aRefusalThatIsNotABusyProviderIsNotAskedAgain() async throws {
        try await scripted(fast: nil) {
            CountingURLProtocol.refuseNext(1, status: 400, message: "Bad request")
            #expect(await FastTranscription.transcription(for: picture()) == nil)
            #expect(CountingURLProtocol.requests.filter { $0.model == FastTranscription.model }.count == 1)
        }
    }

    @Test func theSolveIsNotSentToTheQuickestProvider() async throws {
        try await scripted {
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            _ = listening(session)
            session.load()
            try await settled(session)
            let solve = try #require(CountingURLProtocol.requests.first { $0.kind == "solution" })
            #expect(solve.body["provider"] == nil)
        }
    }

    @Test func aModelThatMustThinkKeepsItsBudget() {
        var body: [String: Any] = ["reasoning": OpenRouterClient.reasoning(budget: nil, required: true, maxTokens: FastTranscription.maxTokens)]
        OpenRouterClient.tuneForLatency(&body)
        #expect((body["reasoning"] as? [String: Any])?["exclude"] == nil)
        #expect((body["provider"] as? [String: Any])?["sort"] as? String == "latency")
    }

    private func jpeg(width: Int, height: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        return try #require(NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.9]))
    }

    private final class Sent: @unchecked Sendable {
        var images: [Data] = []
    }

    @Test func picturesLargerThanTheCapAreScaledDownBeforeTheyAreSent() async throws {
        let stem = try jpeg(width: 1190, height: 187), line = try jpeg(width: 1190, height: 39), small = try jpeg(width: 800, height: 120)
        let fitted = FastTranscription.fitted([stem, line, small])
        let sizes = fitted.compactMap(NSBitmapImageRep.init(data:)).map { [$0.pixelsWide, $0.pixelsHigh] }
        #expect(sizes.count == 3)
        #expect(sizes.first?.first == 1000 && abs((sizes.first?.last ?? 0) - 157) <= 1)
        #expect(sizes.dropFirst().first?.first == 1000 && abs((sizes.dropFirst().first?.last ?? 0) - 33) <= 1)
        // One that fits, or anything that is not a picture, goes as it is.
        #expect(fitted.last == small)
        #expect(FastTranscription.fitted([Data("not a picture".utf8)]) == [Data("not a picture".utf8)])
        let sent = Sent()
        try await scripted(fast: { images in sent.images = images; return Self.fastReply }) {
            _ = await FastTranscription.transcription(for: [stem, line])
            #expect(sent.images.count == 2)
            #expect(sent.images.compactMap(NSBitmapImageRep.init(data:)).allSatisfy { max($0.pixelsWide, $0.pixelsHigh) <= 1000 })
        }
    }

    @Test func theReplyIsReadAsSoonAsItsQuestionArrayCloses() async throws {
        let closed = #"{"question":[{"type":"text","text":"Calcula 12.","box":null,"caption":null}]"#
        #expect(FastTranscription.closedQuestion(in: #"{"question":[{"type":"text","text":"Calcula"#) == nil)
        #expect(FastTranscription.closedQuestion(in: #"{"question":[{"type":"text","text":"Calcula 12.","box":[1,2,3,4]"#) == nil)
        #expect(FastTranscription.closedQuestion(in: #"{"question":[{"type":"text","text":"Calcula 12.","box":null,"caption":null}"#) == nil)
        #expect(FastTranscription.closedQuestion(in: closed) != nil)
        let start = Date()
        let content = try await FastTranscription.firstWholeQuestion { onContent in
            onContent(closed)
            try await Task.sleep(for: .seconds(3))
            return closed + "}"
        }
        #expect(Date().timeIntervalSince(start) < 1)
        #expect(FastTranscription.transcription(fromContent: content)?.plainText == "Calcula 12.")
    }

    /// Opens a question quietly (no choice yet) with the fast model scripted: whether the app heard of a miss,
    /// how many readings it was handed, and whether anything else was asked meanwhile.
    private func openedQuietly(fast: @escaping ([Data]) async throws -> String) async throws -> (missed: Bool, received: Int, otherCalls: Int) {
        var result = (missed: false, received: 0, otherCalls: 0)
        try await scripted(fast: fast) {
            let session = QuestionSession(question: question(), images: picture(), isPicture: true, subject: "")
            let handover = listening(session, accepting: { $0.isUsable && $0.agrees(withReading: Self.ocr) })
            let missed = Counter()
            session.onFastTranscriptionMissed = { missed.value += 1 }
            session.openQuietly()
            try await wait(missed.value > 0 || !handover.received.isEmpty)
            try await Task.sleep(for: .milliseconds(100))
            result = (missed.value > 0, handover.received.count, CountingURLProtocol.requests.count)
        }
        return result
    }

    @Test func theAppHearsAtOnceWhenTheFastReadingFailsOrIsSetAsideSoTheCropCanStandIn() async throws {
        struct Offline: Error {}
        let wrongDigits = #"{"question":[{"type":"text","text":"Calcula 18 e 80 e 9 no circuito (fast).","box":[0,0,1000,200],"caption":null}]}"#
        let failed = try await openedQuietly { _ in throw Offline() }
        #expect(failed.missed && failed.received == 0)
        let rejected = try await openedQuietly { _ in wrongDigits }
        #expect(rejected.missed && rejected.received == 0)
        let shown = try await openedQuietly { _ in Self.fastReply }
        #expect(!shown.missed && shown.received == 1)
        // The reading starts at the click and waits on nothing: no classifier, no solve.
        #expect(failed.otherCalls == 0 && rejected.otherCalls == 0 && shown.otherCalls == 0)
    }

    @Test func aPageIsReadAheadTwoAtATimeOnceEachAndAClickJoinsOrFindsIt() async throws {
        let calls = Counter(), running = Counter(), most = Counter()
        try await scripted(fast: { _ in
            calls.value += 1
            running.value += 1
            most.value = max(most.value, running.value)
            try await Task.sleep(for: .milliseconds(150))
            running.value -= 1
            return Self.fastReply
        }) {
            let a = picture(), b = picture(), c = picture()
            let ahead = Task { await FastTranscription.prefetch([a, b, c, a]) }
            // A click on one still on its way joins that call.
            try await Task.sleep(for: .milliseconds(40))
            #expect(await FastTranscription.transcription(for: a)?.isUsable == true)
            await ahead.value
            #expect(calls.value == 3)
            #expect(most.value <= FastTranscription.prefetchWidth)
            // Opened later: already read, nothing asked; reading the page ahead again asks nothing either.
            for images in [a, b, c] { #expect(await FastTranscription.transcription(for: images)?.isUsable == true) }
            await FastTranscription.prefetch([a, b, c])
            #expect(calls.value == 3)
        }
    }

    private final class Counter: @unchecked Sendable {
        var value = 0
    }
}
