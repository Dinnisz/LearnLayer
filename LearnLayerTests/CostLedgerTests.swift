import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct CostLedgerTests {
    private let haiku = "anthropic/claude-haiku-5.5"

    @Test func missingCostIsPricedFromTheTokenSplit() {
        // 113k Haiku tokens with no cost used to be added as $0 and the cap barely moved.
        let body = #"{"usage":{"prompt_tokens":100000,"completion_tokens":13000,"total_tokens":113000}}"#
        let usage = usage(body)
        #expect(usage.cost == nil)
        #expect(usage.billedTokens == 113_000)
        #expect(abs(usage.billed(for: haiku) - 0.0165) < 1e-9)
    }

    @Test func aReportedCostIsKept() {
        let priced = usage(#"{"usage":{"cost":0.02,"total_tokens":113000}}"#)
        #expect(priced.billed(for: haiku) == 0.02)
        let free = usage(#"{"usage":{"cost":0,"prompt_tokens":1000,"total_tokens":1000}}"#)
        #expect(free.billed(for: haiku) == 0)
        let written = usage(#"{"usage":{"cost":"0.018","total_tokens":2}}"#)
        #expect(written.cost == 0.018)
    }

    @Test func cachedTokensUseTheCacheRate() {
        let body = #"{"usage":{"prompt_tokens":1000,"completion_tokens":0,"total_tokens":1000,"prompt_tokens_details":{"cached_tokens":800}}}"#
        let usage = usage(body)
        #expect(usage.cachedTokens == 800)
        // 200 fresh at $0.10/M plus 800 cached at $0.01/M.
        #expect(abs(usage.billed(for: haiku) - 0.000028) < 1e-12)
    }

    @Test func modelRatesDoNotCollapseTogether() {
        let thousandCached = { (model: String, expected: Double) in
            abs(ModelPrice.estimate(model: model, promptTokens: 1000, completionTokens: 0, cachedTokens: 1000, totalTokens: 1000) - expected) < 1e-12
        }
        #expect(thousandCached("anthropic/claude-sonnet-5.5", 0.0001))
        #expect(thousandCached("anthropic/claude-sonnet-5", 0.0002))
        #expect(abs(ModelPrice.estimate(model: "anthropic/claude-haiku-5.5:batch", promptTokens: 1000, completionTokens: 0, cachedTokens: 0, totalTokens: 1000) - 0.00005) < 1e-12)
        #expect(abs(ModelPrice.estimate(model: "anthropic/unknown", promptTokens: 1_000_000, completionTokens: 0, cachedTokens: 0, totalTokens: 1_000_000) - 2) < 1e-9)
        // No split: the whole total is priced as output, not dropped.
        #expect(abs(ModelPrice.estimate(model: haiku, promptTokens: 0, completionTokens: 0, cachedTokens: 0, totalTokens: 113_000) - 0.0565) < 1e-9)
    }

    @Test func ledgerRoundTrips() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("learnlayer-ledger-\(UUID().uuidString).json")
        var ledger = CostLedger()
        ledger.add(cost: 0.0165, tokens: 113_000)
        ledger.save(to: url)
        #expect(CostLedger.load(from: url) == ledger)
        try? FileManager.default.removeItem(at: url)
    }

    @Test func theServedModelIsReadFromTheReply() {
        let body = Data(#"{"id":"gen-1","model":"anthropic/claude-sonnet-5.5","provider":"Anthropic","usage":{"cost":0.0473465}}"#.utf8)
        #expect(ReportedUsage.servedModel(responseBody: body) == "anthropic/claude-sonnet-5.5")
        #expect(ReportedUsage.servedModel(responseBody: Data(#"{"usage":{}}"#.utf8)) == nil)
        #expect(ReportedUsage.servedModel(responseBody: Data(#"{"model":"  "}"#.utf8)) == nil)
    }

    @Test func aDatedOrVariantIdIsTheSameModel() {
        #expect(!ServedModel.differs(requested: haiku, served: haiku))
        #expect(!ServedModel.differs(requested: haiku, served: "Anthropic/Claude-Haiku-5.5-20261001"))
        #expect(!ServedModel.differs(requested: haiku, served: "anthropic/claude-haiku-5.5:batch"))
        #expect(!ServedModel.differs(requested: haiku, served: nil))
        #expect(ServedModel.differs(requested: haiku, served: "anthropic/claude-sonnet-5.5"))
        #expect(ServedModel.differs(requested: haiku, served: "google/gemini-3.8-flash"))
    }

    @Test func aMissingCostIsPricedAtTheServedModel() {
        let sonnet = "anthropic/claude-sonnet-5.5"
        #expect(ServedModel.pricing(requested: haiku, served: sonnet) == sonnet)
        #expect(ServedModel.pricing(requested: haiku, served: haiku + "-20261001") == haiku)
        // An id the table does not know keeps the requested rate, not the Sonnet fallback.
        #expect(ServedModel.pricing(requested: haiku, served: "acme/new-model") == haiku)
    }

    @Test func aStreamClosedBeforeItsUsageIsEstimatedNotFree() {
        let body = Data(#"{"messages":[{"content":[{"type":"text","text":"Read"},{"type":"image_url","image_url":{"url":"data:image/png;base64,AAAA"}}]}]}"#.utf8)
        let usage = ReportedUsage.estimate(requestBody: body, replyCharacters: 450)
        #expect(usage.estimated)
        #expect(usage.promptTokens == 1_250)
        #expect(usage.completionTokens == 150)
        #expect(usage.billedTokens == 1_400)
        // qwen3.8-flash: 1 250 × $0.15/M + 150 × $0.47/M.
        #expect(abs(usage.billed(for: "qwen/qwen3.8-flash") - 0.0002580) < 1e-9)
        #expect(ReportedUsage.estimate(requestBody: nil, replyCharacters: 0).billedTokens == 251)
    }

    @Test func aLineWrittenBeforeTheServedModelStillReads() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let old = #"{"cost":0.0473465,"date":"2026-11-13T11:11:25Z","model":"anthropic\/claude-haiku-5.5","tokens":12290}"#
        let entry = try decoder.decode(UsageEntry.self, from: Data(old.utf8))
        #expect(entry.model == haiku)
        #expect(entry.requested == nil && entry.served == nil && entry.mismatch == nil)
    }

    #if DEBUG
    @Test func aSwappedReplyIsLoggedUnderTheServedModel() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("learnlayer-usage-\(UUID().uuidString)")
        let url = dir.appendingPathComponent("cost-ledger.json")
        OpenRouterClient.resetLedgerForTesting(fileURL: url)
        defer {
            OpenRouterClient.resetLedgerForTesting(fileURL: nil)
            try? FileManager.default.removeItem(at: dir)
        }
        let sonnet = "anthropic/claude-sonnet-5.5"
        // The 13 Nov 11:11 call: Haiku asked for, Sonnet's price reported.
        let reported = ReportedUsage(cost: 0.0473465, promptTokens: 9_444, completionTokens: 2_846, totalTokens: 12_290)
        #expect(OpenRouterClient.record(reported, model: haiku, served: sonnet) == 0.0473465)
        // No cost reported: priced at Sonnet's rate, not Haiku's.
        let unpriced = ReportedUsage(promptTokens: 1_000_000, completionTokens: 0, totalTokens: 1_000_000)
        #expect(abs(OpenRouterClient.record(unpriced, model: haiku, served: sonnet) - 2) < 1e-9)
        // Same model under a dated id: no swap, the line keeps the requested id.
        OpenRouterClient.record(ReportedUsage(cost: 0.001, promptTokens: 10, completionTokens: 5, totalTokens: 15), model: haiku, served: haiku + "-20261001")

        let lines = UsageLog(url: UsageLog.fileURL(besideLedger: url)).entries()
        #expect(lines.count == 3)
        let swapped = try #require(lines.first)
        #expect(swapped.model == sonnet)
        #expect(swapped.requested == haiku)
        #expect(swapped.served == sonnet)
        #expect(swapped.inputTokens == 9_444 && swapped.outputTokens == 2_846)
        #expect(swapped.tokens == 12_290)
        #expect(swapped.mismatch == true)
        #expect(lines[1].model == sonnet && abs(lines[1].cost - 2) < 1e-9)
        #expect(lines[2].model == haiku && lines[2].mismatch == nil && lines[2].served == haiku + "-20261001")
    }

    @Test func recordedCostSurvivesARelaunch() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("learnlayer-ledger-\(UUID().uuidString).json")
        OpenRouterClient.resetLedgerForTesting(fileURL: url)
        defer { OpenRouterClient.resetLedgerForTesting(fileURL: nil) }
        var usage = ReportedUsage(promptTokens: 100_000, completionTokens: 13_000, totalTokens: 113_000)
        OpenRouterClient.record(usage, model: haiku)
        usage = ReportedUsage(cost: 0.02, totalTokens: 10)
        OpenRouterClient.record(usage, model: haiku)
        let spent = OpenRouterClient.ledger
        #expect(spent.calls == 2)
        #expect(spent.tokens == 113_010)
        #expect(abs(spent.cost - 0.0365) < 1e-9)
        OpenRouterClient.dropLedgerMemoryForTesting()
        let reloaded = OpenRouterClient.ledger
        #expect(reloaded.calls == 2)
        #expect(abs(reloaded.cost - spent.cost) < 1e-9)
    }

    @Test func costCapCountsThisRunWhenTheLedgerAlreadyExceedsIt() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("learnlayer-ledger-\(UUID().uuidString).json")
        OpenRouterClient.resetLedgerForTesting(fileURL: url)
        defer { OpenRouterClient.resetLedgerForTesting(fileURL: nil) }
        var prior = CostLedger()
        prior.add(cost: 5, tokens: 10)
        prior.save(to: url)
        OpenRouterClient.dropLedgerMemoryForTesting()
        OpenRouterClient.costCap = 0.01
        OpenRouterClient.record(ReportedUsage(cost: 0.001, totalTokens: 10), model: haiku)
        #expect(abs(OpenRouterClient.ledger.cost - 5.001) < 1e-9)
        #expect(abs(OpenRouterClient.spentThisRun - 0.001) < 1e-9)
        #expect(!OpenRouterClient.costCapExceeded)
    }

    @Test func reserveRefusesTheCallThatWouldPassTheCap() {
        OpenRouterClient.resetLedgerForTesting(fileURL: nil)
        defer { OpenRouterClient.resetLedgerForTesting(fileURL: nil) }
        OpenRouterClient.costCap = 0.24
        let sonnet = "anthropic/claude-sonnet-5.5"
        // A solution asks for 16 000 tokens. The reservation uses 5 000 of reply,
        // so one page image is $0.07: a real solution was billed near that, and
        // $0.045 left room for a second item the cap could not pay for.
        let estimate = OpenRouterClient.estimatedCallCost(model: sonnet, imageCount: 1, maxTokens: 16_000)
        #expect(abs(estimate - 0.07) < 1e-9)
        for _ in 0..<6 {
            let hold = OpenRouterClient.reserve(estimate: estimate)
            #expect(hold != nil)
            OpenRouterClient.record(ReportedUsage(cost: 0.031, totalTokens: 100), model: sonnet, hold: hold)
        }
        #expect(abs(OpenRouterClient.spentThisRun - 0.186) < 1e-9)
        #expect(OpenRouterClient.reserve(estimate: estimate) == nil)
        #expect(OpenRouterClient.costCapExceeded)
        #expect(OpenRouterClient.spentThisRun <= 0.24)
        #expect(OpenRouterClient.callsThisRun == 6)
        #expect(OpenRouterClient.isCostCap(OpenRouterClient.Failure.costCap))
    }

    @Test func theNextItemStopsWhenItsReserveExceedsWhatIsLeft() {
        OpenRouterClient.resetLedgerForTesting(fileURL: nil)
        defer { OpenRouterClient.resetLedgerForTesting(fileURL: nil) }
        OpenRouterClient.costCap = 0.12
        let sonnet = "anthropic/claude-sonnet-5.5"
        let estimate = OpenRouterClient.estimatedCallCost(model: sonnet, imageCount: 1, maxTokens: 16_000)
        let hold = OpenRouterClient.reserve(estimate: estimate)
        #expect(hold != nil)
        // The first solution was billed near this, under the estimate.
        OpenRouterClient.record(ReportedUsage(cost: 0.069, totalTokens: 100), model: sonnet, hold: hold)
        #expect(OpenRouterClient.exceedsCap(estimate))
        #expect(OpenRouterClient.reserve(estimate: estimate) == nil)
        #expect(OpenRouterClient.spentThisRun < 0.12)
        #expect(OpenRouterClient.costCapExceeded)
    }

    @Test func aSecondReserveCannotPassACapThatFitsOnlyOne() {
        OpenRouterClient.resetLedgerForTesting(fileURL: nil)
        defer { OpenRouterClient.resetLedgerForTesting(fileURL: nil) }
        OpenRouterClient.costCap = 0.05
        let first = OpenRouterClient.reserve(estimate: 0.04)
        let second = OpenRouterClient.reserve(estimate: 0.04)
        #expect(first != nil)
        #expect(second == nil)
        #expect(OpenRouterClient.costCapExceeded)
        #expect(OpenRouterClient.spentThisRun == 0)
        OpenRouterClient.abandon(first)
        // The refused call never left, so its budget is free again.
        #expect(OpenRouterClient.reserve(estimate: 0.04) != nil)
    }

    @Test func stoppingAtTheCapWritesEveryFinishedItem() throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("learnlayer-solutions-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: output) }
        var finished = PaperEvaluation.Record(
            pdf: "HistA623.pdf", label: "1", seconds: 2, images: 1, dependsOnFigure: true, strongerModel: false
        )
        finished.page = 2
        finished.route = "fast"
        finished.routeKind = "reading"
        finished.routeReason = "commentary on a text"
        finished.routeSubject = "História A"
        finished.classifierJSON = #"{"kind":"reading","needs_strong":false,"reason":"commentary on a text"}"#
        finished.keyResult = "1 yes"
        finished.cost = 0.004
        finished.calls = 1
        var strong = PaperEvaluation.Record(
            pdf: "MatA635.pdf", label: "7", seconds: 8, images: 1, dependsOnFigure: false, strongerModel: true
        )
        strong.route = "strong"
        strong.cost = 0.031
        strong.calls = 1
        PaperEvaluation.writeSolutions([finished, strong], to: output, stoppedForCap: true)
        let markdown = try String(contentsOf: output.appendingPathComponent("solutions.md"), encoding: .utf8)
        #expect(markdown.contains("stopped at the cost cap"))
        #expect(markdown.contains("HistA623.pdf"))
        #expect(markdown.contains("kind reading"))
        #expect(markdown.contains("reason commentary on a text"))
        #expect(markdown.contains("hint História A"))
        #expect(markdown.contains("classifier: {\"kind\":\"reading\",\"needs_strong\":false,\"reason\":\"commentary on a text\"}"))
        #expect(markdown.contains("key 1 yes"))
        #expect(markdown.contains("escalated no"))
        #expect(!markdown.contains("escalated yes"))
        #expect(PaperEvaluation.isRight("As sensações são o alívio e a angústia.", expected: "alívio | angústia"))
        #expect(!PaperEvaluation.isRight("devem comparar-se duas sensações identificadas nas linhas 23 a 27", expected: "alívio | angústia"))
        // Extra brackets and scientific notation are still the right answer.
        #expect(PaperEvaluation.isRight("A área é (cos α (1 + sen α)) / (2 sen α).", expected: "cos α(1+sen α)/(2 sen α)"))
        #expect(!PaperEvaluation.isRight("A área é cos α / (2 sen α).", expected: "cos α(1+sen α)/(2 sen α)"))
        #expect(PaperEvaluation.isRight("5,3 × 10² s", expected: "533"))
        #expect(PaperEvaluation.isRight("1.2x10^-3 m", expected: "0.0012"))
        #expect(!PaperEvaluation.isRight("5,3 × 10³ s", expected: "533"))
        let json = try Data(contentsOf: output.appendingPathComponent("solutions.json"))
        let decoded = try JSONDecoder().decode([PaperEvaluation.Record].self, from: json)
        #expect(decoded.count == 2)
        let items = try JSONDecoder().decode(
            [PaperEvaluation.Item].self,
            from: Data(#"[{"pdf":"HistA623.pdf","label":"1"},{"pdf":"Fil714.pdf","label":"3","subject":"Filosofia"}]"#.utf8)
        )
        #expect(items[0].subject == nil)
        #expect(items[1].subject == "Filosofia")
    }
    #endif

    private func usage(_ json: String) -> ReportedUsage {
        ReportedUsage(responseBody: Data(json.utf8))
    }
}
