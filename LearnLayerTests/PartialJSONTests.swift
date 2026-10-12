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
}
