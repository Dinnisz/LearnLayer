import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct PartialJSONTests {
    @Test func completeObjectIsUnchanged() {
        let json = #"{"a":1,"b":[true,null]}"#
        #expect(PartialJSON.repaired(json) == json)
    }

    @Test func cutsAfterLastCompleteValue() {
        #expect(PartialJSON.repaired(#"{"a": 1, "b":"#) == #"{"a": 1}"#)
        #expect(PartialJSON.repaired(#"{"a": 1,"#) == #"{"a": 1}"#)
        #expect(PartialJSON.repaired(#"["x", 2, "#) == #"["x", 2]"#)
    }

    @Test func dropsAnUnfinishedString() {
        #expect(PartialJSON.repaired(#"{"a": "hel"#) == #"{"a":}"# || PartialJSON.repaired(#"{"a": "hel"#) == #"{}"#)
        let value = PartialJSON.value(of: #"{"a": "hel"#) as? [String: Any]
        #expect(value?["a"] == nil)
    }

    @Test func keepsEscapedQuotesInsideACompleteString() {
        let complete = #"{"quote": "he said \"hi\"", "n": 2}"#
        #expect(PartialJSON.repaired(complete) == complete)
        let value = PartialJSON.value(of: complete) as? [String: Any]
        #expect(value?["quote"] as? String == #"he said "hi""#)
        // A number still arriving is left out, never cut short.
        #expect(PartialJSON.repaired(#"{"quote": "he said \"hi\"", "n": 2"#) == #"{"quote": "he said \"hi\""}"#)
    }

    @Test func unfinishedEscapeDoesNotCutTheStringShort() {
        #expect(PartialJSON.repaired(#"{"a": "hello\"#) == #"{}"#)
    }

    @Test func nestedContainersClose() {
        let prefix = #"{"parts":[{"label":"1","answer":{"text":"ok"}}"#
        let repaired = PartialJSON.repaired(prefix)
        #expect(repaired == #"{"parts":[{"label":"1","answer":{"text":"ok"}}]}"#)
        let streamed = StreamedPart(partialSolution: prefix, label: "1")
        #expect(streamed?.answerText == "ok")
    }

    @Test func nothingBeforeTheFirstContainer() {
        #expect(PartialJSON.repaired("   ") == nil)
        #expect(PartialJSON.repaired("not json") == nil)
    }

    @Test func jsonIsForwardedWhileItStreams() {
        #expect(StreamedReply.event(for: #"{"a":"#) == .forward)
        #expect(StreamedReply.event(for: #"{"subject":"Physics","parts":[]}"#) == .forward)
        #expect(ToolCallMarkup.looksLikeToolCall(#"{"note":"not an <invoke>"}"#) == false)
    }

    @Test func toolCallIsHeldUntilItCanBeRead() {
        #expect(StreamedReply.event(for: "<inv") == .hold)
        #expect(StreamedReply.event(for: "<invoke name=\"respond\"><parameter name=\"subject\">Phy") == .hold)
    }

    @Test func finishedToolCallWithNoObjectIsRejected() {
        #expect(StreamedReply.event(for: "<invoke name=\"respond\"></invoke>") == .reject)
        #expect(ToolCallMarkup.jsonObject(in: "<invoke name=\"respond\"></invoke>") == nil)
    }

    @Test func parametersBecomeOneJSONObject() throws {
        let xml = """
        <invoke name="respond">
        <parameter name="subject">see {fig}</parameter>
        <parameter name="parts">[{"label":"1.1","answer":{"text":"2 m/s"}}]</parameter>
        </invoke>
        """
        guard case .json(let json) = StreamedReply.event(for: xml) else {
            Issue.record("Expected the tool call to be read as JSON")
            return
        }
        let solution = try OpenRouterClient.decode(ProblemSolution.self, fromContent: json)
        #expect(solution.subject == "see {fig}")
        #expect(solution.part("1.1")?.answer.text == "2 m/s")
    }

    @Test func wrappedObjectIsTheSolutionItself() throws {
        let xml = #"<INVOKE name="respond"><parameter name="response">{"subject":"Math","parts":[{"label":"2","answer":{"text":"B"}}]}</parameter></INVOKE>"#
        let solution = try OpenRouterClient.decode(ProblemSolution.self, fromContent: xml)
        #expect(solution.subject == "Math")
        #expect(solution.part("2")?.answer.text == "B")
    }

    @Test func plainAndFencedJSONStillDecode() throws {
        let json = #"{"subject":"Physics","parts":[{"label":"1","answer":{"text":"2"}}]}"#
        let plain = try OpenRouterClient.decode(ProblemSolution.self, fromContent: json)
        let fenced = try OpenRouterClient.decode(ProblemSolution.self, fromContent: "```json\n\(json)\n```")
        #expect(plain.part("1")?.answer.text == "2")
        #expect(fenced.part("1")?.answer.text == "2")
    }
}
