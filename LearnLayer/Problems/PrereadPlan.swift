//
//  PrereadPlan.swift
//  LearnLayer
//

import Foundation

/// What a PDF's questions are read ahead in (`DocumentPreread`), before any click: the whole document when it is a
/// short test, else only the pages in view and their neighbours; pages in view first, then outward; and the most a
/// PDF may cost. Pure, so it is tested on its own.
nonisolated enum PrereadPlan {
    /// Longer than this and the PDF is never read whole: a book or a set of notes, not a test.
    static let maxPages = 12
    /// Pages on each side of the ones in view that are read when the PDF is not read whole.
    static let neighbours = 1
    /// Questions per page (as `QuestionDetector` finds them) from which a short PDF is a test even with no keyword.
    static let testDensity = 4.0
    /// Distinct test words from which a short PDF is a test.
    static let minKeywords = 2
    /// Cloud calls and dollars one PDF may spend on reading ahead, per launch.
    static let maxCalls = 40
    static let maxCost = 0.05

    enum Scope: String, Equatable { case document, window }

    /// The whole document only if it has at most `maxPages` pages and looks like a test; else the window in view.
    static func scope(pageCount: Int, pageTexts: [String], questionCounts: [Int]) -> Scope {
        guard pageCount > 0, pageCount <= maxPages else { return .window }
        return looksLikeTest(pageTexts: pageTexts, questionCounts: questionCounts, pageCount: pageCount) ? .document : .window
    }

    /// A test's words (Exame, Teste, Cotação, "val.", Duração, Grupo, Questão; at least `minKeywords` of them), or
    /// many numbered questions per page.
    static func looksLikeTest(pageTexts: [String], questionCounts: [Int], pageCount: Int) -> Bool {
        if keywords(in: pageTexts.joined(separator: "\n")).count >= minKeywords { return true }
        let questions = questionCounts.reduce(0, +)
        return pageCount > 0 && Double(questions) / Double(pageCount) >= testDensity
    }

    /// The test words found in `text`, folded (no case, no accents), each counted once.
    static func keywords(in text: String) -> Set<String> {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt_PT"))
        var found: Set<String> = []
        for (name, pattern) in keywordPatterns where folded.range(of: pattern, options: .regularExpression) != nil {
            found.insert(name)
        }
        return found
    }

    private static let keywordPatterns: [(String, String)] = [
        ("exame", #"\bexames?\b"#),
        ("teste", #"\btestes?\b"#),
        ("cotacao", #"\bcotac(ao|oes)\b"#),
        ("val", #"\bval\."#),
        ("duracao", #"\bduracao\b"#),
        ("grupo", #"\bgrupo\b"#),
        ("questao", #"\bquest(ao|oes)\b"#),
    ]

    /// The pages to read, in order: those in view (as given), then the pages after them, then those before; the whole document for `.document`, up to `neighbours` steps for `.window`. Pages out of range are
    /// dropped; with none in view, the first page stands in.
    static func order(pageCount: Int, visible: [Int], scope: Scope) -> [Int] {
        guard pageCount > 0 else { return [] }
        var seen: Set<Int> = []
        var out = visible.filter { (0..<pageCount).contains($0) && seen.insert($0).inserted }
        if out.isEmpty { out = [0]; seen = [0] }
        let low = out.min() ?? 0, high = out.max() ?? 0
        let reach = scope == .document ? pageCount : neighbours
        // The questions after the clicked one come first: the student works forward.
        let after = (1...max(reach, 1)).map { high + $0 }
        let before = (1...max(reach, 1)).map { low - $0 }
        for page in after + before where (0..<pageCount).contains(page) && seen.insert(page).inserted {
            out.append(page)
        }
        return out
    }

    /// Whether one more question may be read: the PDF's recorded calls, plus those that may still be on their way
    /// (`inFlight`), under `maxCalls`, and its recorded cost under `maxCost`.
    static func allows(calls: Int, inFlight: Int = 0, cost: Double) -> Bool {
        calls + inFlight < maxCalls && cost < maxCost
    }
}
