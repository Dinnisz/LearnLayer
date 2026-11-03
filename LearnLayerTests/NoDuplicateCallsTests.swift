import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// Serves scripted replies to the model and voice calls and records every request that reaches it.
nonisolated final class CountingURLProtocol: URLProtocol, @unchecked Sendable {
    struct Seen {
        var kind: String
        var model: String
        /// The request's JSON body.
        var body: [String: Any] = [:]
    }

    private nonisolated(unsafe) static var seen: [Seen] = []
    private nonisolated(unsafe) static var solutionJSON = "{}"
    private nonisolated(unsafe) static var refusal: (status: Int, message: String)?
    private nonisolated(unsafe) static var solutionDelay: TimeInterval = 0
    /// How many more requests the refusal answers; nil: all of them.
    private nonisolated(unsafe) static var refusalsLeft: Int?
    private static let lock = NSLock()

    static func reset(solution: String, refusal: (status: Int, message: String)? = nil, solutionDelay: TimeInterval = 0) {
        lock.withLock {
            seen = []
            solutionJSON = solution
            Self.refusal = refusal
            Self.solutionDelay = solutionDelay
            refusalsLeft = nil
        }
    }

    /// The next `times` requests get `status`; the ones after are answered as usual.
    static func refuseNext(_ times: Int, status: Int, message: String) {
        lock.withLock {
            refusal = (status, message)
            refusalsLeft = times
        }
    }

    static var requests: [Seen] { lock.withLock { seen } }
    static func count(_ kind: String) -> Int { requests.filter { $0.kind == kind }.count }

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    nonisolated override func stopLoading() {}

    private func bodyData() -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }

    nonisolated override func startLoading() {
        let body = (try? JSONSerialization.jsonObject(with: bodyData())) as? [String: Any] ?? [:]
        let model = body["model"] as? String ?? ""
        let isSpeech = body["messages"] == nil && body["input"] != nil
        let maxTokens = body["max_tokens"] as? Int ?? 0
        // A solve's budget depends on how many parts it asks for (`ProblemPrompt.maxTokens`).
        let isSolution = maxTokens == 7000 || maxTokens == 16000
        let kind = isSpeech ? "speech" : maxTokens == 180 ? "classify" : isSolution ? "solution" : maxTokens == 500 ? "visual" : "other"
        let (refusal, solution, delay) = Self.lock.withLock {
            Self.seen.append(Seen(kind: kind, model: model, body: body))
            var refusal = Self.refusal
            if let left = Self.refusalsLeft {
                if left > 0 { Self.refusalsLeft = left - 1 } else { refusal = nil }
            }
            return (refusal, Self.solutionJSON, kind == "solution" ? Self.solutionDelay : 0)
        }
        if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        func finish(_ status: Int, _ data: Data, type: String = "application/json") {
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://test.invalid")!, statusCode: status, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": type]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
        if let refusal {
            finish(refusal.status, Data(#"{"error":{"message":"\#(refusal.message)"}}"#.utf8))
            return
        }
        if isSpeech {
            finish(200, Data([0x49, 0x44, 0x33, 0x04, 0x00, 0x00, 0x00, 0x01, 0x02, 0x03]), type: "audio/mpeg")
            return
        }
        let content = kind == "classify" ? #"{"kind":"reading","needs_strong":false,"reason":"commentary on a text"}"#
            : kind == "visual" ? #"{"kind":"none"}"# : solution
        let usage: [String: Any] = ["prompt_tokens": 10, "completion_tokens": 5, "cost": 0.0001]
        if body["stream"] as? Bool == true {
            func line(_ object: [String: Any]) -> String {
                "data: " + String(decoding: (try? JSONSerialization.data(withJSONObject: object)) ?? Data(), as: UTF8.self) + "\n\n"
            }
            let text = line(["choices": [["delta": ["content": content]]]])
                + line(["choices": [["delta": [String: Any](), "finish_reason": "stop"]], "usage": usage])
                + "data: [DONE]\n\n"
            finish(200, Data(text.utf8), type: "text/event-stream")
            return
        }
        let reply: [String: Any] = ["choices": [["message": ["content": content], "finish_reason": "stop"]], "usage": usage]
        finish(200, (try? JSONSerialization.data(withJSONObject: reply)) ?? Data())
    }
}

/// One paid call per student action. The network is a scripted URLProtocol, so nothing is spent,
/// and the caches live in a temporary folder.
@Suite(.serialized) @MainActor
struct NoDuplicateCallsTests {
    private static let solutionJSON = #"{"subject":"História A","parts":[{"label":"1","asks":"Comenta o texto.","hint":"Lê a primeira linha.","answer":"O autor defende a mudança.","steps":[],"uses":[]}]}"#
    private static let text = "1. Comenta o texto do primeiro documento sobre a revolução liberal em Portugal."

    private func question(_ text: String = NoDuplicateCallsTests.text) -> ExamQuestion {
        ExamQuestion(label: "1", group: "1", pageIndex: 0, labelBounds: .zero, bounds: .zero, text: text, groupText: text, groupLabels: ["1"])
    }

    /// Runs `body` with a scripted network, an empty cache folder and fresh counters, then puts everything back.
    private func scripted(
        refusal: (status: Int, message: String)? = nil, _ body: () async throws -> Void
    ) async throws {
        await ScriptedNetworkGate.shared.enter()
        defer { ScriptedNetworkGate.shared.leave() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ll-dedupe-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CountingURLProtocol.self]
        CountingURLProtocol.reset(solution: Self.solutionJSON, refusal: refusal)
        DiskCacheLocation.override = folder
        DiskCache<ProblemSolution>.solutions.resetForTesting()
        DiskCache<Bool>.escalatedAnswers.resetForTesting()
        SpeechAudioCache.resetForTesting()
        OpenRouterClient.sessionOverride = URLSession(configuration: configuration)
        OpenRouterClient.transportOverride = AITransport(url: URL(string: "https://test.invalid/v1")!, bearer: "test", kind: .local)
        QuestionClassifier.mock = nil
        QuestionClassifier.resetForTesting()
        DiskCache<VisualAid>.visualAids.resetForTesting()
        APICallLog.reset()
        defer {
            OpenRouterClient.sessionOverride = nil
            OpenRouterClient.transportOverride = nil
            DiskCacheLocation.override = nil
            DiskCache<ProblemSolution>.solutions.resetForTesting()
            DiskCache<Bool>.escalatedAnswers.resetForTesting()
            DiskCache<VisualAid>.visualAids.resetForTesting()
            QuestionClassifier.resetForTesting()
            SpeechAudioCache.resetForTesting()
            try? FileManager.default.removeItem(at: folder)
        }
        try await body()
    }

    private func opened(_ session: QuestionSession) async throws {
        session.load()
        for _ in 0..<200 {
            if case .ready = session.state { break }
            if case .failed(let message) = session.state { Issue.record("failed: \(message)"); break }
            try await Task.sleep(for: .milliseconds(25))
        }
        // A second call (a background confirmation, the diagram check) would show up shortly after the answer.
        try await Task.sleep(for: .milliseconds(400))
        guard case .ready = session.state else { Issue.record("not ready: \(session.state)"); return }
    }

    @Test func oneClickIsOneClassifierCallAndOneSolveCall() async throws {
        try await scripted {
            let session = QuestionSession(question: question(), subject: "")
            try await opened(session)
            #expect(CountingURLProtocol.count("classify") == 1)
            #expect(CountingURLProtocol.count("solution") == 1)
            #expect(CountingURLProtocol.count("visual") <= 1)
            #expect(CountingURLProtocol.count("other") == 0)
            #expect(APICallLog.count("classify") == 1)
            #expect(APICallLog.count("solution") == 1)
        }
    }

    /// Waits for the solve a choice started, then a moment more so a stray second call would show.
    private func settle(_ session: QuestionSession) async throws {
        for _ in 0..<200 {
            if case .ready = session.state { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        try await Task.sleep(for: .milliseconds(400))
    }

    @Test func openingWithoutAChoiceMakesNoCall() async throws {
        try await scripted {
            let session = QuestionSession(question: question(), subject: "")
            session.openQuietly()
            try await Task.sleep(for: .milliseconds(600))
            #expect(CountingURLProtocol.requests.isEmpty)
            #expect(APICallLog.count("classify") == 0)
            #expect(APICallLog.count("solution") == 0)
            #expect(session.mode == nil)
            #expect(session.hasStartedSolve == false)
            session.cancel()
        }
    }

    @Test func theFirstChoiceStartsOneSolveAndLaterChoicesReuseIt() async throws {
        try await scripted {
            let session = QuestionSession(question: question(), subject: "")
            defer { session.cancel() }
            session.openQuietly()
            session.choose(.hint)
            session.choose(.solution)
            session.choose(.tryIt)
            try await settle(session)
            #expect(CountingURLProtocol.count("classify") == 1)
            #expect(CountingURLProtocol.count("solution") == 1)
            #expect(session.part?.answer.text == "O autor defende a mudança.")
        }
    }

    @Test func aHintAloneNeverCallsTheStrongerModel() async throws {
        try await scripted {
            // An unfinished answer ("2,2xx %") is not confirmed, so the stronger model would be asked to redo it.
            CountingURLProtocol.reset(
                solution: #"{"subject":"História A","parts":[{"label":"1","asks":"Calcula.","hint":"Soma.","answer":"2,2xx %","steps":[],"uses":[]}]}"#
            )
            let session = QuestionSession(question: question(), subject: "")
            defer { session.cancel() }
            session.openQuietly()
            session.choose(.hint)
            try await settle(session)
            #expect(CountingURLProtocol.count("solution") == 1)
            #expect(!session.isConfirming)
            #expect(!session.isConfirmed)
            // Asking for the answer now sends the one check.
            session.choose(.solution)
            try await settle(session)
            #expect(CountingURLProtocol.count("solution") == 2)
        }
    }

    @Test func aSavedAnswerOpensWithoutACall() async throws {
        try await scripted {
            try await opened(QuestionSession(question: question(), subject: ""))
            let before = CountingURLProtocol.requests.count
            QuestionClassifier.resetForTesting()
            let again = QuestionSession(question: question(), subject: "")
            defer { again.cancel() }
            again.openQuietly()
            try await settle(again)
            #expect(again.part?.answer.text == "O autor defende a mudança.")
            #expect(CountingURLProtocol.requests.count == before)
        }
    }

    @Test func aPassageAskedAboutMakesNoCallUntilAChoice() async throws {
        try await scripted {
            let session = SelectionSession(passage: "Texto \(UUID().uuidString)", context: "")
            try await Task.sleep(for: .milliseconds(400))
            #expect(CountingURLProtocol.requests.isEmpty)
            #expect(session.hasStartedLoading == false)
            session.choose(.hint)
            #expect(session.hasStartedLoading)
            session.cancel()
        }
    }

    @Test func reopeningTheQuestionUsesTheSavedAnswerAndAsksNothing() async throws {
        try await scripted {
            try await opened(QuestionSession(question: question(), subject: ""))
            let before = CountingURLProtocol.requests.count
            #expect(before >= 2)
            // A new launch: the classifier's memory is gone, only the saved answer is left.
            QuestionClassifier.resetForTesting()
            for _ in 0..<3 {
                let again = QuestionSession(question: question(), subject: "")
                try await opened(again)
                #expect(again.part?.answer.text == "O autor defende a mudança.")
            }
            #expect(CountingURLProtocol.requests.count == before)
        }
    }

    @Test func hintThenSolutionReusesTheFirstSolve() async throws {
        try await scripted {
            let session = QuestionSession(question: question(), subject: "")
            try await opened(session)
            session.choose(.hint)
            // Opening a mode may ask the one diagram check; it is the only call a mode may make.
            try await Task.sleep(for: .milliseconds(300))
            let before = CountingURLProtocol.requests.count
            session.choose(.solution)
            try await Task.sleep(for: .milliseconds(300))
            #expect(CountingURLProtocol.count("solution") == 1)
            #expect(CountingURLProtocol.count("visual") <= 1)
            #expect(CountingURLProtocol.requests.count == before)
        }
    }

    @Test func theMascotAskingAboutAnOpenQuestionAddsNoClassifierCall() async throws {
        try await scripted {
            let session = QuestionSession(question: question(), subject: "")
            try await opened(session)
            // A question is open, so the turn is told its route and does not classify.
            let open = VoiceTutorContext(
                transcript: "não percebi", questionText: Self.text, pageText: "", subject: nil, knownNeedsStrong: false
            )
            #expect(try await VoiceTutorProvider.model(for: open) == AISettings.defaultModel)
            // With nothing open, the same text asked twice is classified once.
            let page = VoiceTutorContext(transcript: "explica", questionText: Self.text, pageText: "", subject: nil)
            _ = try await VoiceTutorProvider.model(for: page)
            _ = try await VoiceTutorProvider.model(for: page)
            #expect(CountingURLProtocol.count("classify") == 1)
        }
    }

    @Test func twoClassificationsAtOnceShareOneCall() async throws {
        try await scripted {
            let text = "Descreve o contexto histórico do documento apresentado, sem usar números."
            async let first = SolutionProvider.classifiedRoute(groupText: text, images: [], subject: nil)
            async let second = SolutionProvider.classifiedRoute(groupText: text, images: [], subject: nil)
            let (a, b) = try await (first, second)
            #expect(a == b)
            #expect(CountingURLProtocol.count("classify") == 1)
        }
    }

    @Test func aClassifiedQuestionIsNotClassifiedAgain() async throws {
        try await scripted {
            let text = "Explica a importância do documento apresentado para o período estudado."
            _ = try await SolutionProvider.classifiedRoute(groupText: text, images: [], subject: nil)
            _ = try await SolutionProvider.classifiedRoute(groupText: text, images: [], subject: nil)
            #expect(CountingURLProtocol.count("classify") == 1)
        }
    }

    @Test func closingAndReopeningWhileTheStrongerModelWorksAsksItOnce() async throws {
        try await scripted {
            let text = Self.text
            async let first = SolutionProvider.confirmedSolution(groupText: text, labels: ["1"], figureNote: nil, images: [], route: .fast)
            async let second = SolutionProvider.confirmedSolution(groupText: text, labels: ["1"], figureNote: nil, images: [], route: .fast)
            _ = try await (first, second)
            #expect(CountingURLProtocol.count("solution") == 1)
            #expect(SolutionProvider.wasEscalated(groupText: text, figureNote: nil, images: [], route: .fast))
        }
    }

    @Test func aRefusalThatWouldRepeatIsNotSentAgain() async throws {
        try await scripted(refusal: (400, "Reasoning is mandatory for this endpoint")) {
            let client = OpenRouterClient(apiKey: "", model: "test/thinker-\(UUID().uuidString)")
            await #expect(throws: (any Error).self) {
                _ = try await client.briefJSON(
                    system: "s", user: "u", images: [], schemaName: "classify", schema: ["type": "object"], maxTokens: 180, timeout: 5
                )
            }
            // The first refusal changes the request (reasoning is added) and it is sent once more. The
            // second refusal is final.
            #expect(CountingURLProtocol.requests.count == 2)
        }
    }

    @Test func theSameSpokenTextIsBoughtOnce() async throws {
        try await scripted {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [CountingURLProtocol.self]
            let voices = OpenRouterSpeech(session: URLSession(configuration: configuration))
            let text = "Primeiro passo \(UUID().uuidString)."
            func buy() async throws -> Bool {
                try await SpeechAudioCache.audio(text: text, voice: "voice-a") {
                    try await voices.synthesize(text: text, model: "elevenlabs/eleven-flash-v2.5", voiceID: "voice-a", apiKey: "", languageCode: "pt-PT")
                }.fresh
            }
            async let first = buy()
            async let second = buy()
            let both = try await [first, second]
            #expect(both.filter { $0 }.count == 1)
            // Said again later: the saved clip, no request.
            #expect(try await buy() == false)
            #expect(CountingURLProtocol.count("speech") == 1)
            #expect(APICallLog.count("speech") == 1)
            // Another voice is another clip.
            _ = try await SpeechAudioCache.audio(text: text, voice: "voice-b") {
                try await voices.synthesize(text: text, model: "elevenlabs/eleven-flash-v2.5", voiceID: "voice-b", apiKey: "", languageCode: "pt-PT")
            }
            #expect(CountingURLProtocol.count("speech") == 2)
        }
    }

    @Test func aRequestAlreadyOnItsWayIsSharedWithTheClick() async throws {
        let cache = DiskCache<String>(fileName: "dedupe-\(UUID().uuidString).json", maxEntries: 4)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ll-dedupe-\(UUID().uuidString)", isDirectory: true)
        DiskCacheLocation.override = folder
        defer { DiskCacheLocation.override = nil; try? FileManager.default.removeItem(at: folder) }
        var calls = 0
        let fetch: () async throws -> String = {
            calls += 1
            try await Task.sleep(for: .milliseconds(40))
            return "explained"
        }
        async let prefetch = cache.script(for: "k", fetch: fetch)
        async let click = cache.script(for: "k", fetch: fetch)
        _ = try await (prefetch, click)
        _ = try await cache.script(for: "k", fetch: fetch)
        #expect(calls == 1)
    }
}
