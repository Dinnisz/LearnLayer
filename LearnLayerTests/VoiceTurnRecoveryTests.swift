import Foundation
import Testing
@testable import LearnLayer

/// Replays recorded and simulated model replies through `OpenRouterClient.voiceTurn`. No network.
@Suite
struct VoiceTurnRecoveryTests {
    typealias Failure = OpenRouterClient.Failure

    private static let good = #"{"spoken":"Primeiro escrevemos a fórmula da velocidade. Depois substituímos os valores dados.","drawing":[]}"#

    /// Plays the scripted outcomes in order and records what each call was asked.
    private final class Script: @unchecked Sendable {
        enum Outcome { case content(String), cutOff(String), empty }
        var outcomes: [Outcome]
        var budgets: [Int] = []
        var users: [String] = []
        init(_ outcomes: [Outcome]) { self.outcomes = outcomes }
        func send(_ user: String, _ maxTokens: Int) throws -> String {
            users.append(user)
            budgets.append(maxTokens)
            guard !outcomes.isEmpty else { throw Failure.http(status: 500, message: "script exhausted") }
            switch outcomes.removeFirst() {
            case .content(let text): return text
            case .cutOff(let partial): throw Failure.cutOff(maxTokens, partial: partial)
            case .empty: throw Failure.emptyReply("{}")
            }
        }
    }

    private func run(_ script: Script) async throws -> VoiceTutorReply {
        try await OpenRouterClient.voiceTurn(user: "Explica-me este exercício", send: script.send)
    }

    @Test func emptyCutOffIsRetriedShorterInsteadOfFailingEmpty() async throws {
        let script = Script([.cutOff(""), .content(Self.good)])
        let reply = try await run(script)
        #expect(reply.spoken.contains("fórmula da velocidade"))
        #expect(script.users.count == 2)
        #expect(script.users[1].contains(VoiceTutorPrompt.shortNote))
        #expect(script.budgets == [VoiceTutorPrompt.initialMaxTokens, VoiceTutorPrompt.initialMaxTokens])
    }

    @Test func emptyCutOffTwiceSurfacesTheFinishReason() async {
        let script = Script([.cutOff(""), .cutOff("")])
        do {
            _ = try await run(script)
            Issue.record("expected a failure")
        } catch let failure as Failure {
            guard case .cutOff(let tokens, let partial) = failure else { Issue.record("got \(failure)"); return }
            #expect(tokens == VoiceTutorPrompt.initialMaxTokens)
            #expect(partial.isEmpty)
            #expect(failure.rawReply.contains("finish_reason=length"))
            #expect(failure.rawReply.contains("content empty"))
        } catch {
            Issue.record("got \(error)")
        }
    }

    @Test func emptyContentWithStopIsRetriedWithTheRetryNote() async throws {
        let script = Script([.empty, .content(Self.good)])
        _ = try await run(script)
        #expect(script.users[1].contains(VoiceTutorPrompt.retryNote))
    }

    @Test func emptyContentTwiceReportsAnEmptyReplyNotAnUnreadableOne() async {
        let script = Script([.empty, .content("")])
        do {
            _ = try await run(script)
            Issue.record("expected a failure")
        } catch let failure as Failure {
            guard case .emptyReply(let raw) = failure else { Issue.record("got \(failure)"); return }
            #expect(raw.contains("finish_reason"))
        } catch {
            Issue.record("got \(error)")
        }
    }

    @Test func cutOffJSONWithoutClosingBracesStillGivesItsCompleteSpokenLine() async throws {
        let cut = #"{"spoken":"Primeiro escrevemos a fórmula da velocidade. Depois substituímos os valores.","drawing":[{"op":"circle","term":"v","from":nu"#
        let script = Script([.cutOff(cut), .content(#"{"spoken":"Por fim, o resultado é doze metros por segundo.","drawing":[]}"#)])
        let reply = try await run(script)
        #expect(reply.spoken.contains("Primeiro escrevemos"))
        #expect(reply.spoken.contains("doze metros por segundo"))
        #expect(script.budgets == [VoiceTutorPrompt.initialMaxTokens, VoiceTutorPrompt.continuationMaxTokens])
        #expect(script.users[1].contains("Partial JSON so far"))
    }

    @Test func aLongStepByStepReplyIsReturnedWhole() async throws {
        let steps = (1...12).map { "Passo \($0): calculamos o valor seguinte com cuidado." }.joined(separator: " ")
        let marks = (0..<8).map { _ in #"{"op":"highlight","term":"v","from":null,"to":null,"latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null,"segment":0,"anchor":null,"point":null}"# }
        let long = #"{"spoken":"\#(steps)","drawing":[\#(marks.joined(separator: ","))]}"#
        let script = Script([.content(long)])
        let reply = try await run(script)
        #expect(script.users.count == 1)
        #expect(reply.spoken.contains("Passo 12"))
        #expect(reply.drawing.count == 8)
    }

    @Test func aContinuationThatIsCutOffTooKeepsWhatWasSaid() async throws {
        let first = #"{"spoken":"Primeiro escrevemos a fórmula da velocidade e os dados.","drawing":[]}"#
        let second = #"{"spoken":"Depois substituímos todos os valores conhecidos.","drawing":[]"#
        let script = Script([.cutOff(first), .cutOff(second), .content(#"{"spoken":"No fim, a velocidade é doze metros por segundo.","drawing":[]}"#)])
        let reply = try await run(script)
        #expect(reply.spoken.contains("Primeiro"))
        #expect(reply.spoken.contains("Depois substituímos"))
        #expect(reply.spoken.contains("doze metros"))
    }

    @Test func budgetsFitAWholeSolutionAndStayUnderTheVoiceCostCap() {
        #expect(VoiceTutorPrompt.initialMaxTokens >= 3_000)
        #expect(VoiceTutorPrompt.continuationMaxTokens >= 1_000)
        for model in [AISettings.defaultModel, AISettings.strongModel] {
            #expect(OpenRouterClient.estimatedVoiceTutorCallCost(model: model, maxTokens: VoiceTutorPrompt.initialMaxTokens) < 0.05)
        }
    }
}
