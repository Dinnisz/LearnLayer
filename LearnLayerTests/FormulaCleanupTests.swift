import Foundation
import Testing
@testable import LearnLayer

/// The formula reader's LaTeX cleaned as Tools/LocalOCR/mathocr_clean.py cleans it, case for case.
@Suite
struct FormulaCleanupTests {
    struct Case: Decodable {
        var id: String
        var raw: String
        var pageText: String?
        var clean: String
    }

    static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/MathOCR")

    @Test func matchesThePythonCleanup() throws {
        let data = try Data(contentsOf: Self.fixtures.appendingPathComponent("cleanup_cases.json"))
        let cases = try JSONDecoder().decode([Case].self, from: data)
        #expect(cases.count == 54)
        for item in cases {
            let cleaned = FormulaCleanup.clean(item.raw, pageText: item.pageText)
            #expect(cleaned == item.clean, "case \(item.id)")
        }
    }
}
