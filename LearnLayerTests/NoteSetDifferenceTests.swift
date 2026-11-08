import Foundation
import Testing
@testable import LearnLayer

/// A step's note says "f is defined on R\{0}": the backslash is the set difference, never dropped.
@Suite
struct NoteSetDifferenceTests {
    @Test func aBackslashBeforeABraceIsTheSetDifference() {
        #expect(NoteMath.setDifferences("f is defined on R\\{0}, so") == "f is defined on R∖{0}, so")
        #expect(NoteMath.setDifferences("on R \\setminus \\{0\\}") == "on R ∖{0}")
        #expect(NoteMath.plainText("f is defined on R\\{0}") == "f is defined on R∖{0}")
        #expect(!NoteMath.pieces("f is defined on R\\{0}, so it extends").map(\.text).joined().contains("R{0}"))
    }

    @Test func otherBackslashesAreLeftAlone() {
        #expect(NoteMath.setDifferences("use $\\{x\\}$ here") == "use $\\{x\\}$ here")
        #expect(NoteMath.setDifferences("a path C:\\temp") == "a path C:\\temp")
    }
}
