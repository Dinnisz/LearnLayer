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

    private func reading(_ raw: String = "x", minLogprob: Double = -0.1, meanLogprob: Double? = nil, stop: FormulaReader.Stop = .end) -> FormulaReader.Reading {
        .init(raw: raw, minLogprob: minLogprob, meanLogprob: meanLogprob ?? minLogprob, seconds: 0, stop: stop)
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

    /// The decoder with a KV cache reads what the pinned one reads, with the same confidence.
    @Test(.enabled(if: FormulaReader.isAvailable && FormulaReader.hasCachedDecoder && FormulaReader.hasPlainDecoder))
    func theCachedDecoderReadsAsThePlainOne() async throws {
        let crops = try [crop("crop_002.png"), crop("crop_004.png")]
        let (cached, plain) = try await Task.detached {
            let cached = FormulaReader(decoding: .cached), plain = FormulaReader(decoding: .plain)
            return (try crops.map { try cached.read($0) }, try crops.map { try plain.read($0) })
        }.value
        for (fast, slow) in zip(cached, plain) {
            #expect(fast.raw == slow.raw)
            #expect(fast.stop == slow.stop)
            #expect(abs(fast.minLogprob - slow.minLogprob) < 0.01)
            #expect(abs(fast.meanLogprob - slow.meanLogprob) < 0.01)
        }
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

    /// teste1a: one doubtful token in an otherwise sure reading is shown only when a second crop agrees.
    @Test func aSlightlyUnsureReadingNeedsASecondReadingThatAgrees() {
        let latex = "\\tan ( \\arccos ( x ) ) \\, ,"
        let doubtful = reading(minLogprob: -1.35, meanLogprob: -0.08)
        #expect(FormulaConfidence.verdict(latex, reading: doubtful, referenceText: nil) == .unsure(.lowConfidence))
        #expect(!FormulaConfidence.accepts(latex, reading: doubtful, referenceText: nil))
        #expect(FormulaConfidence.accepts(latex, reading: doubtful, referenceText: nil, confirmed: true))
        // Many shaky tokens, or one far too unsure: not even with a second reading.
        #expect(!FormulaConfidence.accepts(latex, reading: reading(minLogprob: -1.35, meanLogprob: -0.6), referenceText: nil, confirmed: true))
        #expect(!FormulaConfidence.accepts(latex, reading: reading(minLogprob: -2.5, meanLogprob: -0.1), referenceText: nil, confirmed: true))
        #expect(FormulaConfidence.agree("\\tan ( \\arccos ( x ) ) \\, ,", "\\tan(\\arccos(x)),"))
        #expect(!FormulaConfidence.agree("\\frac { 1 } { x }", "\\frac { 1 } { \\pi }"))
    }

    /// teste1a: crops that cut a fraction, a brace or a split line give readings with nothing in them.
    @Test func aCutFormulaIsNotShownHoweverSure() {
        let incomplete = [
            "\\frac { \\pi \\cos ( e ^ { \\frac { 1 } { x } } ) } { }",
            "f ( x ) = \\left\\{ \\right.",
            "f ( x ) = \\begin{cases}\\end{cases}",
            "A = \\{ x \\in \\mathbb { R } :",
            "\\geq 0 \\}",
            "\\underbrace { \\bar { \\arctan \\left( \\frac { 1 } { x ^ { 2 } } \\right) } }",
            "x ^ { } + 1",
            "y = 2 x +",
        ]
        for latex in incomplete {
            let verdict = FormulaConfidence.verdict(latex, reading: reading(minLogprob: -0.01), referenceText: nil)
            guard case .unsure(.incomplete) = verdict else { Issue.record("\(latex): \(verdict)"); continue }
        }
        #expect(FormulaConfidence.incompleteness("A = \\{ x \\in \\mathbb { R } : \\frac { x ^ { 2 } - 2 } { x + 1 } \\geq 0 \\}") == nil)
        #expect(FormulaConfidence.incompleteness("+ \\infty") == nil)
        #expect(FormulaConfidence.incompleteness("\\underbrace { x + x } _ { n }") == nil)
    }

    /// teste1a 2: the crop missed the ∑ and its upper limit, and the reading put the lower one as a power with no base
    /// (truth: \sum_{k=1}^{n} k(k-1) = \frac{n(n+1)(2n-2)}{6}, n \in N). It was accepted; now it is read again wider.
    @Test func limitsWithoutTheirSignAreIncomplete() {
        let orphan = "^ { k = 1 } k ( k - 1 ) \\, = \\, \\frac{n(n+1)(2n-2)}{6} n \\in \\mathbb{N}."
        #expect(FormulaConfidence.incompleteness(orphan) == "orphan script")
        #expect(FormulaConfidence.verdict(orphan, reading: reading(minLogprob: -0.01), referenceText: nil) == .unsure(.incomplete("orphan script")))
        #expect(!FormulaConfidence.accepts(orphan, reading: reading(minLogprob: -0.01), referenceText: nil))
        #expect(FormulaConfidence.incompleteness("_ { n } x") == "orphan script")
        #expect(FormulaConfidence.incompleteness("y = ^ { 2 }") == "orphan script")
        let whole = "\\sum _ { k = 1 } ^ { n } k ( k - 1 ) \\, = \\, \\frac{n(n+1)(2n-2)}{6} , \\, n \\in \\mathbb{N}"
        #expect(FormulaConfidence.incompleteness(whole) == nil)
        #expect(FormulaConfidence.incompleteness("{ } ^ { n } C _ { k }") == nil)
        // Vision saw the sign; a reading without it lost it.
        let lost = "k ( k - 1 ) = \\frac { n ( n + 1 ) ( 2 n - 2 ) } { 6 }"
        #expect(FormulaConfidence.verdict(lost, reading: reading(), referenceText: nil, regionText: "Σ k(k − 1) = n(n+1)(2n−2) 6") == .unsure(.incomplete("no Σ")))
        #expect(FormulaConfidence.verdict(whole, reading: reading(), referenceText: nil, regionText: "Σ k(k − 1) = n(n+1)(2n−2) 6 n ∈ N") == .sure)
    }

    /// teste1a 4(i), 1(i): a brace whose second row was read as words, with nothing before its `&`; an array whose
    /// second row is a piece of the sentence. The whole brace of 4(ii) and 3 is not touched.
    @Test func aCasesWithARowOfWordsOnlyIsIncomplete() {
        let broken = "g ( x ) = \\begin{cases}x e ^ { 1 - x ^ { 2 } } \\\\ & \\text{sen ( ard )}\\end{cases}"
        #expect(FormulaConfidence.incompleteness(broken) == "hollow row")
        #expect(!FormulaConfidence.accepts(broken, reading: reading(minLogprob: -0.05), referenceText: nil))
        let sentence = "\\begin{array} { c } { A \\cup B \\, = ] - \\sqrt { 2 } , \\sqrt { 2 } [ \\cup \\{ 2 \\} . } \\\\ { \\text{u \\, minorados \\, e \\, caso \\, sejam , \\, ind} } \\\\ \\end{array}"
        #expect(FormulaConfidence.incompleteness(sentence) == "hollow row")
        #expect(FormulaConfidence.incompleteness("f ( x ) = \\begin{cases}\\\\ x , & \\text{se } x > 0\\end{cases}") == "hollow row")
        #expect(FormulaConfidence.incompleteness("f ( x ) = \\begin{cases}x , & \\text{se } x > 0 \\\\ \\, & \\text{se } x \\leq 0\\end{cases}") == "hollow row")

        let whole = "g ( x ) = \\begin{cases}x e ^ { 1 - x ^ { 2 } } \\, , & \\text{se } x \\leq 0 . \\\\ \\operatorname{sen} ( \\arccos ( x ) ) \\, , & \\text{se } 0 < x < 1 ;\\end{cases}"
        #expect(FormulaConfidence.incompleteness(whole) == nil)
        let three = "f ( x ) = \\begin{cases}\\frac { \\pi \\cos ( e ^ { \\frac { 1 } { x } } ) } { 2 } \\, , & \\text{se } x < 0 . \\\\ \\arctan \\left( \\frac { 1 } { x ^ { 2 } } \\right) \\, , & \\text{se } x > 0 ;\\end{cases}"
        #expect(FormulaConfidence.incompleteness(three) == nil)
        // An aligned row starts on its `&`; a last `\\` before `\end` leaves no row.
        #expect(FormulaConfidence.incompleteness("\\begin{aligned} & x = 1 \\\\ & y = 2 \\\\ \\end{aligned}") == nil)
        #expect(FormulaConfidence.textWordList("x \\leq 0 \\text{ se } \\text{sen ( ard )}") == ["se", "sen", "ard"])
    }

    /// A function name Vision read ("f(") that the reading lost: the crop left it out.
    @Test func aFormulaWithoutTheNameVisionReadIsNotShown() {
        let cases = "( x ) = \\begin{cases}x e ^ { - x } , & \\text{se } x \\leq 0 \\\\ 1 , & \\text{se } x > 0\\end{cases}"
        #expect(!FormulaConfidence.accepts(cases, reading: reading(), referenceText: nil, regionText: "f(x) = {"))
        #expect(FormulaConfidence.accepts("f " + cases, reading: reading(), referenceText: nil, regionText: "f(x) = {"))
        #expect(FormulaConfidence.accepts("k ( k - 1 ) \\, = \\, 0", reading: reading(minLogprob: -0.83), referenceText: nil, regionText: "k(k − l) = O"))
    }

    @Test func aLoopedOrProseReadingIsNotShown() {
        #expect(FormulaConfidence.verdict("A , B", reading: reading(stop: .repeated), referenceText: nil) == .unsure(.looped))
        #expect(FormulaConfidence.verdict("A , B", reading: reading(stop: .limit), referenceText: nil) == .unsure(.cutOff))
        let prose = "\\text{Mostre que } A \\cup B \\text{Verifique se os conjuntos}"
        #expect(FormulaConfidence.verdict(prose, reading: reading(), referenceText: nil) == .unsure(.prose))
    }

    /// Vision reads 0 as "O" and 1 as "l" in a formula; the digits still come from the page.
    @Test func digitLookalikesInVisionsTextCount() {
        #expect(FormulaConfidence.digits("x ^ { 2 } = 1 0", within: "x2 = lO"))
        #expect(!FormulaConfidence.digits("x ^ { 2 } = 1 0", within: "x2 = 1"))
    }

    /// The decoder stops when it says one long run over and over, not at its cap.
    @Test func aLoopingDecoderStops() {
        let eight: [Int64] = [11, 12, 13, 14, 15, 16, 17, 18]
        #expect(FormulaReader.endsInLoop([9, 9] + Array(repeating: eight, count: 3).flatMap { $0 }))
        #expect(!FormulaReader.endsInLoop([9, 9] + Array(repeating: eight, count: 2).flatMap { $0 }))
        // A short run is a loop only once said as long: a token 24 times, three tokens 9 times.
        #expect(!FormulaReader.endsInLoop(Array(repeating: 4 as Int64, count: 23)))
        #expect(FormulaReader.endsInLoop(Array(repeating: 4 as Int64, count: 24)))
        #expect(!FormulaReader.endsInLoop(Array(repeating: [7, 8, 5] as [Int64], count: 8).flatMap { $0 }))
        #expect(FormulaReader.endsInLoop(Array(repeating: [7, 8, 5] as [Int64], count: 9).flatMap { $0 }))
        #expect(FormulaReader.maxTokens >= 512)
    }

    /// teste1a 4, 1, 3: whole formulas full of «{ », «} }», «^ {» and «\frac» were cut and called looped. Fed token
    /// by token as the decoder does, none of their prefixes ends in a loop.
    @Test func aRealFormulaWithManyBracesIsNotALoop() {
        let formulas = [
            "g ( x ) = \\begin{cases} { x e ^ { 1 - x ^ { 2 } } \\, , } & { \\text{se} ~ x \\leq 0 . } \\\\ { \\operatorname{sen} ( \\arccos ( x ) ) \\, , } & { \\text{se} ~ 0 < x < 1 ; } \\end{cases}",
            "A = \\{ x \\in \\mathbb { R } : \\, \\frac { | x - 2 | } { ( 2 - x ^ { 2 } ) } \\geq 0 \\} \\qquad \\quad B = \\{ \\frac { ( - 1 ) ^ { n } } { n } : \\, n \\in \\mathbb { N } \\}",
            "f ( x ) = \\left\\{ \\begin{aligned} { } & { { } \\frac { \\pi \\, \\cos ( e ^ { \\frac { 1 } { x } } ) } { 2 } \\, , } & { \\text{se} ~ x < 0 } \\\\ { } & { { } \\arctan \\left( \\frac { 1 } { x ^ { 2 } } \\right) \\, , } & { \\text{se} ~ x > 0 } \\end{aligned} \\right.",
            "e ^ { e ^ { e ^ { e ^ { x } } } } + \\frac { \\frac { \\frac { 1 } { 2 } } { 3 } } { 4 } + { { { { { { { { x } } } } } } } }",
        ]
        for formula in formulas {
            var vocabulary: [Substring: Int64] = [:]
            let ids = formula.split(separator: " ").map { token in
                if let id = vocabulary[token] { return id }
                let id = Int64(vocabulary.count + 3)
                vocabulary[token] = id
                return id
            }
            #expect(ids.count < FormulaReader.maxTokens)
            let looped = (1...ids.count).first { FormulaReader.endsInLoop(ids.prefix($0)) }
            #expect(looped == nil, "\(formula) stopped after \(looped ?? 0) tokens")
        }
    }
}
