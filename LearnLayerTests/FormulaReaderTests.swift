import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import LearnLayer

/// The Pix2Text model on two crops of a real exam, and the checks that decide whether its reading is shown.
@Suite @MainActor
struct FormulaReaderTests {
    private func crop(_ name: String) throws -> CGImage {
        let url = FormulaCleanupTests.fixtures.appendingPathComponent(name)
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    private func reading(_ raw: String = "x", minLogprob: Double = -0.1) -> FormulaReader.Reading {
        .init(raw: raw, minLogprob: minLogprob, meanLogprob: minLogprob, seconds: 0)
    }

    /// Read off the main actor, as the app does: the model's load would otherwise hold the main thread for seconds.
    @Test(.enabled(if: FormulaReader.isAvailable)) func readsTwoExamCrops() async throws {
        let crops = try (crop("crop_002.png"), crop("crop_004.png"))
        let (first, second) = try await Task.detached {
            (try FormulaReader.shared.read(crops.0), try FormulaReader.shared.read(crops.1))
        }.value
        #expect(FormulaCleanup.clean(first.raw, pageText: "se x ≤0.") == "\\text{se } x \\leq 0 .")
        #expect(FormulaCleanup.clean(second.raw, pageText: "B = A \\ Q.") == "B = A \\setminus \\mathbb { Q } .")
        #expect(first.minLogprob >= FormulaConfidence.minLogprob)
    }

    @Test func unbalancedParenthesesAreNotShown() {
        #expect(FormulaConfidence.accepts("( 1 - x ) \\, e ^ { x } < 1", reading: reading(), referenceText: "(1 −x) ex < 1"))
        #expect(!FormulaConfidence.accepts("1 ) ~ ( x + \\sqrt { x } ) ^ { 2 }", reading: reading(), referenceText: nil))
        #expect(!FormulaConfidence.accepts("\\frac { 1 } { 2", reading: reading(), referenceText: nil))
    }

    @Test func digitsMustComeFromTheReferenceText() {
        #expect(FormulaConfidence.accepts("y = x ^ { 2 } - x - 6", reading: reading(), referenceText: "y = x2 −x −6"))
        #expect(!FormulaConfidence.accepts("y = x ^ { 2 } - x - 8", reading: reading(), referenceText: "y = x2 −x −6"))
        #expect(!FormulaConfidence.accepts("1 1", reading: reading(), referenceText: "1 + x"))
        // No digits to compare with: not checked.
        #expect(FormulaConfidence.accepts("y = 8", reading: reading(), referenceText: "y igual a oito"))
    }

    @Test func anUnsureReadingIsNotShown() {
        #expect(!FormulaConfidence.accepts("y = x", reading: reading(minLogprob: -1.5), referenceText: nil))
    }
}
