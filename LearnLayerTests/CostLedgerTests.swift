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

    #if DEBUG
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
    }
    #endif

    private func usage(_ json: String) -> ReportedUsage {
        ReportedUsage(responseBody: Data(json.utf8))
    }
}
