//
//  PaperEvaluation.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit
import SwiftUI

/// Debug-only: runs whole exam papers through the app as a student would.
/// Lists every question the detector finds on every page (free), and with
/// `-solve` works the questions in `items.json` exactly as a click in the
/// reader would (page pictures, timing diagram, fast model, stronger model
/// when a check fails), then draws each one's illustration as PNGs.
/// Papers are read from `-evalDir <folder>` (never the repository); the
/// report goes to `<folder>/out`. Launch with `-evalPapers`.
/// Keep the Mac awake for the whole run (`caffeinate -i` around the launch):
/// waiting on the network does not count as activity, so the Mac may sleep.
enum PaperEvaluation {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-evalPapers") }

    struct Item: Codable {
        var pdf: String
        var label: String
        /// 1-based page, when the same label appears on several pages.
        var page: Int?
        /// Draw it even when the solver says a drawing doesn't help.
        var draw: Bool?
        /// The paper's subject ("História A", "Filosofia"). When omitted, the PDF name is used.
        /// A reading paper can set it here; it never forces the fast model.
        var subject: String?
        /// The expected answer per part. A choice is "B". A number or range is "9.0..9.2".
        /// A written answer is a phrase that must appear, or several phrases separated by " | ".
        var key: [String: String]?
    }

    struct Record: Codable {
        var pdf: String
        var label: String
        /// The 1-based page the question was found on.
        var page: Int?
        var seconds: Double
        var question: String?
        var groupText: String?
        var images: Int
        /// The 1-based pages sent as pictures.
        var pages: [Int] = []
        var dependsOnFigure: Bool
        var strongerModel: Bool
        /// The model that wrote the first answer, and the routing config (A current, B cheapFirst).
        var firstModel: String? = nil
        var routing: String? = nil
        /// "Draw It" is offered (the solver's call, gated by subject).
        var drawing = false
        /// The recording is not in the paper, so nothing was sent to a model.
        var audioNeeded = false
        /// fast or strong: the model that solved it first.
        var route: String?
        /// reading, calculation, figure_data, mixed, or unclassified.
        var routeKind: String?
        /// Why that route was chosen ("equation", or the classifier's sentence).
        var routeReason: String?
        /// The classifier's JSON, when that call ran.
        var classifierJSON: String? = nil
        /// The subject name passed to the route. The solution's own subject can differ.
        var routeSubject: String?
        /// "1 yes, 2 no" when the item has an answer key.
        var keyResult: String?
        /// What this item's model calls cost, and how many there were.
        var cost = 0.0
        var calls = 0
        var tokens = 0
        /// The new solution layout: sign-table problems, continuity, quotes found.
        var signTableProblems: [String]?
        var hasContinuity = false
        var quotesFound: String?
        /// Marks the drawing found off the curve, and whether that re-solved it.
        var disagreements: [String]?
        var resolvedAfterDrawing = false
        var solution: ProblemSolution?
        var illustration: Illustration?
        var error: String?
    }

    /// The fast model answered first and the stronger model replaced it.
    /// A question that started on the strong model is not an escalation, even
    /// when that one call is recorded as the stronger model.
    private static func didEscalate(_ record: Record) -> Bool {
        if let first = record.firstModel { return first != AISettings.strongModel && record.strongerModel }
        return record.route == "fast" && record.strongerModel
    }

    private static var directory: URL {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-evalDir"), index + 1 < arguments.count {
            return URL(fileURLWithPath: arguments[index + 1])
        }
        return URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Papers")
    }

    @MainActor
    static func run() async {
        let folder = directory
        let output = folder.appendingPathComponent("out")
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let papers = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "pdf" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var lines = ["# Questions found", ""]
        for url in papers {
            guard let document = PDFDocument(url: url) else {
                lines.append("## \(url.lastPathComponent): can't open\n")
                continue
            }
            lines.append("## \(url.lastPathComponent) (\(document.pageCount) pages)")
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { continue }
                for question in QuestionDetector.questions(on: page) {
                    let head = question.text.prefix(90).replacingOccurrences(of: "\n", with: " ")
                    let sent = QuestionPages.pages(for: question, on: page).map { document.index(for: $0) + 1 }
                    lines.append(
                        "- p\(index + 1) **\(question.label)** group \(question.group) [\(question.groupLabels.joined(separator: " "))]"
                        + "\(question.startsOnPreviousPage ? " ↑" : "")\(sent == [index + 1] ? "" : " pages \(sent)") \(head)"
                    )
                }
            }
            lines.append("")
        }
        try? (lines.joined(separator: "\n") + "\n").write(to: output.appendingPathComponent("detection.md"), atomically: true, encoding: .utf8)
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-route"), index + 1 < arguments.count {
            SolutionProvider.routeOverride = SolverRoute(rawValue: arguments[index + 1])
        }
        if let index = arguments.firstIndex(of: "-costCap"), index + 1 < arguments.count {
            // This launch only. cost-ledger.json keeps the lifetime total.
            OpenRouterClient.costCap = Double(arguments[index + 1])
        }
        if let index = arguments.firstIndex(of: "-templates"), index + 1 < arguments.count {
            drawTemplates(from: URL(fileURLWithPath: arguments[index + 1]), language: "Portuguese (Portugal)", to: output)
        }
        writeCrops(folder: folder, output: output)
        if let index = arguments.firstIndex(of: "-repeat"), index + 1 < arguments.count, let times = Int(arguments[index + 1]) {
            let model = arguments.firstIndex(of: "-model").flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
            await replay(folder: folder, output: output, times: times, model: model)
        } else if ProcessInfo.processInfo.arguments.contains("-solve") {
            await solve(folder: folder, output: output)
        }
        let questionCount = lines.filter { $0.hasPrefix("- p") }.count
        let solved = ProcessInfo.processInfo.arguments.contains("-solve")
        print("-evalPapers: \(papers.count) papers, \(questionCount) questions"
              + (solved ? ", solved" : ", detection only")
              + ". Output: \(output.path)")
        fflush(stdout)
        NSApp.terminate(nil)
    }

    // MARK: Solving

    /// Seeds the disk cache from a previous `-solve`, so `-stage` re-renders
    /// without calling the model again.
    private static func preloadStageIllustrations(output: URL) {
        guard let data = try? Data(contentsOf: output.appendingPathComponent("solutions.json")),
              let records = try? JSONDecoder().decode([Record].self, from: data) else { return }
        for record in records {
            guard let illustration = record.illustration, let groupText = record.groupText,
                  let solution = record.solution,
                  let part = solution.parts.first(where: { $0.label == record.label }) else { continue }
            IllustrationProvider.seedStageCache(groupText: groupText, part: part, illustration: illustration)
        }
    }

    private static func preloadStageSolutions(output: URL) {
        guard let data = try? Data(contentsOf: output.appendingPathComponent("solutions.json")),
              let records = try? JSONDecoder().decode([Record].self, from: data) else { return }
        for record in records {
            guard let solution = record.solution, let groupText = record.groupText else { continue }
            let route = SolverRoute(rawValue: record.route ?? "") ?? .strong
            let model = SolutionProvider.modelName(route: route, hasImages: record.images > 0)
            let stageKey = SolutionProvider.cacheIdentity(
                groupText: groupText, figureNote: nil, images: [], route: route,
                model: model, promptVersion: ProblemPrompt.version, renderingOnly: true
            )
            DiskCache<ProblemSolution>.solutions.store(solution, for: stageKey)
        }
    }

    /// `-items Port639.pdf:1:3,MatA635.pdf:2.2`: just these (paper, label,
    /// optional page) instead of items.json, asked afresh, one at a time, and
    /// drawn only when the Solution view would draw them.
    private static var listedItems: [Item]? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-items"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1].split(separator: ",").compactMap { entry in
            let fields = entry.split(separator: ":").map(String.init)
            guard fields.count >= 2 else { return nil }
            return Item(pdf: fields[0], label: fields[1], page: fields.count > 2 ? Int(fields[2]) : nil)
        }
    }

    @MainActor
    private static func solve(folder: URL, output: URL) async {
        let listed = listedItems
        guard let items = listed ?? (try? Data(contentsOf: folder.appendingPathComponent("items.json")))
            .flatMap({ try? JSONDecoder().decode([Item].self, from: $0) })
        else {
            try? "Missing or unreadable items.json\n".write(to: output.appendingPathComponent("solutions.md"), atomically: true, encoding: .utf8)
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-stage") {
            preloadStageSolutions(output: output)
            preloadStageIllustrations(output: output)
        }
        if listed != nil, !ProcessInfo.processInfo.arguments.contains("-stage") { SolutionProvider.refreshesOnce = true }
        saved = []
        var records: [Record] = []
        // A few at a time: the models answer in parallel.
        // With a cap, one item at a time: the next item's reserve has to see
        // what the previous call actually billed, not start beside it.
        let batchSize = listed == nil && OpenRouterClient.costCap == nil ? 4 : 1
        var stoppedForCap = false
        for batch in stride(from: 0, to: items.count, by: batchSize).map({ Array(items[$0..<min($0 + batchSize, items.count)]) }) {
            if OpenRouterClient.costCapExceeded {
                stoppedForCap = true
                break
            }
            var runnable: [Item] = []
            for item in batch {
                if OpenRouterClient.costCapExceeded { break }
                // A page solution. Refuse the item before its task starts
                // when this reserve does not fit in what is left.
                let estimate = OpenRouterClient.estimatedCallCost(
                    model: AISettings.strongModel, imageCount: 1, maxTokens: 16_000
                )
                if OpenRouterClient.exceedsCap(estimate) { break }
                runnable.append(item)
            }
            if runnable.count < batch.count { stoppedForCap = true }
            guard !runnable.isEmpty else { break }
            await withTaskGroup(of: Record.self) { group in
                for item in runnable {
                    group.addTask { @MainActor in
                        await work(item, folder: folder, output: output, drawing: !ProcessInfo.processInfo.arguments.contains("-noDraw"))
                    }
                }
                for await record in group { records.append(record) }
            }
            if OpenRouterClient.costCapExceeded { stoppedForCap = true; break }
        }
        writeSolutions(records, to: output, stoppedForCap: stoppedForCap)
        if stoppedForCap {
            let cap = OpenRouterClient.costCap ?? 0
            print(String(format: "Cost cap reached: $%.4f of $%.4f after %d calls. Finished items are in %@.",
                         OpenRouterClient.spentThisRun, cap, OpenRouterClient.callsThisRun, output.path))
            fflush(stdout)
            exit(3)
        }
    }

    /// solutions.md and solutions.json, without the stdout summary.
    /// Called as each item finishes, so a crash during the next snapshot
    /// does not throw away the answers already in hand.
    static func writeFiles(_ records: [Record], to output: URL, stoppedForCap: Bool) {
        let sorted = records.sorted { ($0.pdf, $0.page ?? 0, $0.label) < ($1.pdf, $1.page ?? 0, $1.label) }
        let capNote = stoppedForCap ? " · stopped at the cost cap" : ""
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try? encoder.encode(sorted).write(to: output.appendingPathComponent("solutions.json"))
        let runCost = sorted.reduce(0.0) { $0 + $1.cost }
        let runCalls = sorted.reduce(0) { $0 + $1.calls }
        let runTokens = sorted.reduce(0) { $0 + $1.tokens }
        let escalated = sorted.filter(didEscalate).count
        var lines = ["# Solutions", "", "\(sorted.count) items · \(runCalls) calls · \(runTokens) tokens · $\(String(format: "%.4f", runCost)) this run · escalated \(escalated)\(capNote)", ""]
        for record in sorted {
            lines.append(contentsOf: markdown(record))
        }
        try? (lines.joined(separator: "\n") + "\n").write(to: output.appendingPathComponent("solutions.md"), atomically: true, encoding: .utf8)
    }

    /// Items written this solve. Kept in memory so a later snapshot crash
    /// cannot lose them, and a bad decode of solutions.json cannot replace
    /// the list with only the item that just finished.
    @MainActor
    private static var saved: [Record] = []

    /// Merges one finished item into the in-memory list and rewrites the files.
    @MainActor
    static func store(_ record: Record, to output: URL) {
        if let index = saved.firstIndex(where: { $0.pdf == record.pdf && $0.label == record.label && $0.page == record.page }) {
            saved[index] = record
        } else {
            saved.append(record)
        }
        writeFiles(saved, to: output, stoppedForCap: OpenRouterClient.costCapExceeded)
        print(String(format: "saved %@ p%d %@ · route %@ · $%.4f", record.pdf, record.page ?? 0, record.label, record.route ?? "-", record.cost))
        fflush(stdout)
    }

    /// solutions.md, solutions.json, and one stdout line per finished item.
    static func writeSolutions(_ records: [Record], to output: URL, stoppedForCap: Bool) {
        writeFiles(records, to: output, stoppedForCap: stoppedForCap)
        let sorted = records.sorted { ($0.pdf, $0.page ?? 0, $0.label) < ($1.pdf, $1.page ?? 0, $1.label) }
        let capNote = stoppedForCap ? " · stopped at the cost cap" : ""
        let runCost = sorted.reduce(0.0) { $0 + $1.cost }
        let runCalls = sorted.reduce(0) { $0 + $1.calls }
        let runTokens = sorted.reduce(0) { $0 + $1.tokens }
        let escalated = sorted.filter(didEscalate).count
        print(String(format: "-evalPapers solve: %d items · %d calls · %d tokens · $%.4f this run · escalated %d%@",
                     sorted.count, runCalls, runTokens, runCost, escalated, capNote))
        for record in sorted {
            print(String(format: "  %@ p%d %@: route %@ kind %@ reason %@ hint %@ escalated %@ $%.4f (%d calls)",
                         record.pdf, record.page ?? 0, record.label, record.route ?? "-",
                         record.routeKind ?? "-", record.routeReason ?? "-",
                         record.routeSubject ?? "-", didEscalate(record) ? "yes" : "no", record.cost, record.calls))
            if let json = record.classifierJSON, !json.isEmpty {
                print("    classifier \(json.replacingOccurrences(of: "\n", with: " "))")
            }
        }
        fflush(stdout)
    }

    private static func markdown(_ record: Record) -> [String] {
        var lines: [String] = []
        lines.append("## \(record.pdf) · p\(record.page ?? 0) · \(record.label)")
        lines.append(
            "\(String(format: "%.0f", record.seconds)) s · $\(String(format: "%.4f", record.cost)) · \(record.calls) calls"
            + " · pages \(record.pages) · figure \(record.dependsOnFigure)"
            + " · route \(record.route ?? "-")"
            + " · kind \(record.routeKind ?? "-")"
            + " · reason \(record.routeReason ?? "-")"
            + " · hint \(record.routeSubject ?? "-")"
            + " · escalated \(didEscalate(record) ? "yes" : "no")"
            + (record.keyResult.map { " · key \($0)" } ?? "")
            + " · needsFigure \(record.solution?.needsFigure ?? false)"
            + " · subject \(record.solution?.subject ?? "-") · drawing \(record.drawing)"
        )
        if let json = record.classifierJSON, !json.isEmpty {
            lines.append("- classifier: \(json.replacingOccurrences(of: "\n", with: " "))")
        }
        if record.audioNeeded {
            lines.append("- **\(QuestionSession.audioNeededTitle).** \(QuestionSession.audioNeededDetail)")
        }
        if let error = record.error { lines.append("**Error:** \(error)") }
        if let figure = record.solution?.figure, !figure.isEmpty {
            lines.append("- figure read: \(figure.prefix(700).replacingOccurrences(of: "\n", with: " / "))")
            let answers = (record.solution?.parts ?? []).map { part in
                ([part.answer.text] + part.steps + (part.cards ?? []).compactMap(\.note)).joined(separator: " ")
            }.joined(separator: " ")
            if let clash = FigureConsistency.disagreement(figure: figure, answer: answers) {
                lines.append("- figure disagrees with the answer: \(clash)")
            }
        }
        for part in record.solution?.parts ?? [] {
            lines.append("- **\(part.label)** \(part.answer.text.replacingOccurrences(of: "\n", with: " "))")
        }
        if let problems = record.signTableProblems {
            lines.append("- sign table: " + (problems.isEmpty ? "all signs check out" : problems.joined(separator: "; ")))
        }
        if record.hasContinuity { lines.append("- continuity graph: yes") }
        if let quotes = record.quotesFound { lines.append("- quotes found in the source: \(quotes)") }
        if let disagreements = record.disagreements {
            lines.append("- marks off the curve: \(disagreements.joined(separator: "; "))" + (record.resolvedAfterDrawing ? " → re-solved by the stronger model and redrawn" : ""))
        }
        if let illustration = record.illustration, illustration.rejected == true {
            lines.append("- drawing: \"\(illustration.title)\", **free-form rejected twice** (Draw It says it couldn't draw)")
        } else if let illustration = record.illustration, illustration.elements.isEmpty {
            lines.append("- drawing: \"\(illustration.title)\", **0 elements** (the stage would show nothing)")
        } else if let illustration = record.illustration {
            let compiled = CompiledIllustration(illustration)
            lines.append(
                "- drawing: \"\(illustration.title)\", \(figureRoute(of: illustration))"
                + (illustration.template?.fitDescription.map { ", fit \($0)" } ?? "")
                + ", \(illustration.elements.count) elements, animated \((illustration.duration ?? 0) > 0)"
                + ", parameters \((illustration.parameters ?? []).map(\.name)), drawable \(compiled.isDrawable)"
                + (compiled.undefinedNames.isEmpty ? "" : ", undefined \(compiled.undefinedNames.sorted())")
            )
        }
        lines.append("")
        return lines
    }

    /// How the drawing was made: "premade truthTable", "template series" or "template none" (free-form).
    /// A premade is recorded by its type, so the routing can be checked in the report.
    static func figureRoute(of illustration: Illustration) -> String {
        if let premade = illustration.premade { return "premade \(premade.type)" }
        return "template \(illustration.template?.kind.rawValue ?? "none")"
    }

    /// The pictures each keyed item sends, as JPEGs in out/crops, with their
    /// sizes against whole pages (free: no model call).
    private static func writeCrops(folder: URL, output: URL) {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("items.json")),
              let items = try? JSONDecoder().decode([Item].self, from: data) else { return }
        let crops = output.appendingPathComponent("crops")
        try? FileManager.default.createDirectory(at: crops, withIntermediateDirectories: true)
        var lines = ["# Crops sent vs whole pages", ""]
        for item in items where item.key != nil {
            guard let prepared = prepare(item, folder: folder),
                  let document = PDFDocument(url: folder.appendingPathComponent(item.pdf)) else { continue }
            let pages = prepared.pages.compactMap { document.page(at: $0 - 1) }
            let whole = pages.compactMap { PageImage.jpeg(of: $0.bounds(for: .mediaBox), on: $0) }
            var parts: [String] = []
            for (index, (image, page)) in zip(prepared.images, pages).enumerated() {
                let name = "\(item.pdf.prefix(8))-\(item.label)-p\(prepared.pages[index]).jpg"
                try? image.write(to: crops.appendingPathComponent(name))
                let size = NSBitmapImageRep(data: image).map { "\($0.pixelsWide)×\($0.pixelsHigh)" } ?? "?"
                let full = index < whole.count ? whole[index] : Data()
                let fullSize = NSBitmapImageRep(data: full).map { "\($0.pixelsWide)×\($0.pixelsHigh)" } ?? "?"
                let cropped = QuestionPages.region(of: page, for: prepared.question, questionPage: prepared.page) != page.bounds(for: .mediaBox)
                parts.append("p\(prepared.pages[index]) \(size) \(image.count / 1024) KB\(cropped ? " (crop)" : "") vs \(fullSize) \(full.count / 1024) KB")
            }
            lines.append("- \(item.pdf) · \(item.label): " + parts.joined(separator: "; "))
        }
        try? (lines.joined(separator: "\n") + "\n").write(to: output.appendingPathComponent("crops.md"), atomically: true, encoding: .utf8)
    }

    // MARK: Repeated runs

    /// `-repeat N`: solves each item that has a key N times, the saved
    /// answers bypassed, one at a time so each run's cost is its own; with
    /// `-model <id>`, that model answers straight from the pages instead of
    /// the app's path. Writes out/repeat.md.
    private static func replay(folder: URL, output: URL, times: Int, model: String?) async {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("items.json")),
              let items = try? JSONDecoder().decode([Item].self, from: data)
        else { return }
        SolutionProvider.bypassCache = true
        let startLedger = OpenRouterClient.ledger
        var lines = ["# Repeated runs (\(times)×, \(model.map { "\($0) directly from the pages" } ?? "the app's path"))", ""]
        var totalRight = 0, totalChecked = 0
        for item in items where item.key != nil {
            let key = item.key ?? [:]
            var runs: [(answers: [String: String], seconds: Double, cost: Double, path: String)] = []
            for _ in 0..<times {
                let before = OpenRouterClient.ledger
                let start = Date()
                var answers: [String: String] = [:]
                var path = ""
                if let model {
                    if let prepared = prepare(item, folder: folder) {
                        let session = QuestionSession(question: prepared.question, images: prepared.images)
                        let solution = try? await SolutionProvider.directSolution(
                            groupText: prepared.question.groupText, labels: session.partLabels, images: prepared.images, model: model
                        )
                        for label in key.keys { answers[label] = solution?.part(label)?.answer.text ?? "—" }
                    }
                    path = model
                } else {
                    let record = await work(item, folder: folder, output: output, drawing: false, persist: false)
                    for label in key.keys { answers[label] = record.solution?.part(label)?.answer.text ?? (record.error ?? "—") }
                    path = (record.route ?? "?") + (record.route == "fast" && record.strongerModel ? " → stronger" : "")
                }
                let after = OpenRouterClient.ledger
                runs.append((answers, Date().timeIntervalSince(start), after.cost - before.cost, path))
            }
            let seconds = runs.map(\.seconds).sorted()
            let cost = runs.map(\.cost).reduce(0, +)
            lines.append("## \(item.pdf) · \(item.page.map { "p\($0) · " } ?? "")\(item.label)")
            lines.append("p50 \(String(format: "%.0f", seconds[seconds.count / 2])) s · cost $\(String(format: "%.4f", cost)) for \(times) runs")
            for label in key.keys.sorted() {
                let given = runs.map { $0.answers[label] ?? "—" }
                let right = given.filter { isRight($0, expected: key[label] ?? "") }.count
                let normalized = given.map(normalizedAnswer)
                let agreement = Dictionary(grouping: normalized, by: { $0 }).values.map(\.count).max() ?? 0
                totalRight += right
                totalChecked += given.count
                lines.append("- **\(label)** key `\(key[label] ?? "")` · right \(right)/\(times) · agree \(agreement)/\(times)")
                for (index, answer) in given.enumerated() {
                    lines.append("  - \(isRight(answer, expected: key[label] ?? "") ? "✓" : "✗") [\(runs[index].path)] \(answer.prefix(140).replacingOccurrences(of: "\n", with: " "))")
                }
            }
            lines.append("")
            try? (lines.joined(separator: "\n") + "\n").write(to: output.appendingPathComponent("repeat.md"), atomically: true, encoding: .utf8)
        }
        let spent = OpenRouterClient.ledger
        lines.append("Total: right \(totalRight)/\(totalChecked) · \(spent.calls - startLedger.calls) calls · \(spent.tokens - startLedger.tokens) tokens · $\(String(format: "%.4f", spent.cost - startLedger.cost))")
        try? (lines.joined(separator: "\n") + "\n").write(to: output.appendingPathComponent("repeat.md"), atomically: true, encoding: .utf8)
    }

    /// Letters for a choice ("B", "II III V"), else the answer squeezed.
    private static func normalizedAnswer(_ answer: String) -> String {
        let letters = ChoiceCheck.letters(in: answer)
        if letters.count == 1 { return String(letters.first!) }
        let romans = romanNumerals(in: answer)
        if romans.count >= 2 { return romans.sorted().joined(separator: ",") }
        return squeezed(answer).prefix(40).description
    }

    /// Whether an answer matches the key: one letter, a set of numerals
    /// ("II,III,V"), a number (within 1 %) or range ("9.0..9.2"), else the
    /// key's text inside the answer, spaces and symbols evened out.
    static func isRight(_ answer: String, expected: String) -> Bool {
        let key = expected.trimmingCharacters(in: .whitespaces)
        if key.count == 1, let letter = key.first, ("A"..."H").contains(String(letter)) {
            return ChoiceCheck.letters(in: answer) == [letter] && !ChoiceCheck.isHedged(answer)
        }
        if key.range(of: #"^[IVX]+(,[IVX]+)+$"#, options: .regularExpression) != nil {
            return Set(romanNumerals(in: answer)) == Set(key.split(separator: ",").map(String.init))
        }
        let numbers = numbersIn(answer)
        let bounds = key.components(separatedBy: "..")
        if bounds.count == 2, let low = Double(bounds[0]), let high = Double(bounds[1]) {
            return numbers.contains { $0 >= low - 1e-9 && $0 <= high + 1e-9 }
        }
        if let value = Double(key) {
            return numbers.contains { abs($0 - value) <= max(abs(value) * 0.01, 1e-9) }
        }
        if key.contains(" | ") {
            let parts = key.components(separatedBy: " | ").map { squeezed($0) }.filter { !$0.isEmpty }
            let given = squeezed(answer)
            return !parts.isEmpty && parts.allSatisfy { given.contains($0) }
        }
        if squeezed(answer).contains(squeezed(key)) { return true }
        // Extra brackets ("cos α(1+sen α)/(2(sen α))") don't make an answer wrong.
        return unbracketed(squeezed(answer)).contains(unbracketed(squeezed(key)))
    }

    private static func romanNumerals(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"\b([IVX]{1,4})\b"#) else { return [] }
        let string = text as NSString
        return Array(Set(regex.matches(in: text, range: NSRange(location: 0, length: string.length)).map { string.substring(with: $0.range(at: 1)) }))
    }

    private static func numbersIn(_ text: String) -> [Double] {
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:[.,]\d+)?"#) else { return [] }
        let string = text as NSString
        let plain = regex.matches(in: text, range: NSRange(location: 0, length: string.length)).compactMap {
            Double(string.substring(with: $0.range).replacingOccurrences(of: ",", with: "."))
        }
        return plain + scientific(in: text)
    }

    /// "5,3 × 10² s", "1.2x10^-3": the value, so a key of 533 matches 5,3 × 10².
    private static func scientific(in text: String) -> [Double] {
        let pattern = #"(\d+(?:[.,]\d+)?)\s*[×x·*]\s*10\s*\^?\s*([-−⁻]?[0-9⁰¹²³⁴⁵⁶⁷⁸⁹]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let superscripts: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-", "−": "-"]
        let string = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: string.length)).compactMap { match in
            guard let mantissa = Double(string.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: ".")),
                  let exponent = Int(String(string.substring(with: match.range(at: 2)).map { superscripts[$0] ?? $0 }))
            else { return nil }
            return mantissa * pow(10, Double(exponent))
        }
    }

    /// Lowercase, no spaces, Unicode maths as ASCII (² → ^2, − → -, sin → sen).
    /// Without round, square or curly brackets.
    private static func unbracketed(_ text: String) -> String {
        text.filter { !"()[]{}".contains($0) }
    }

    private static func squeezed(_ text: String) -> String {
        var text = text.lowercased()
        for (from, to) in [("²", "^2"), ("³", "^3"), ("−", "-"), ("·", ""), ("*", ""), ("×", ""), ("sin", "sen"), (" ", ""), ("\u{2009}", "")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        return text
    }

    /// The question, its page and the pictures a click would send.
    private static func prepare(_ item: Item, folder: URL) -> (question: ExamQuestion, page: PDFPage, images: [Data], pages: [Int])? {
        guard let document = PDFDocument(url: folder.appendingPathComponent(item.pdf)) else { return nil }
        for index in item.page.map({ [$0 - 1] }) ?? Array(0..<document.pageCount) {
            guard let page = document.page(at: index),
                  let question = QuestionDetector.questions(on: page).first(where: { $0.label == item.label }) else { continue }
            let pictured = QuestionPages.pages(for: question, on: page)
            return (question, page, QuestionImageCache.modelImages(for: question, on: page, pages: pictured),
                    pictured.map { document.index(for: $0) + 1 })
        }
        return nil
    }

    @MainActor
    private static func work(_ item: Item, folder: URL, output: URL, drawing: Bool = true, persist: Bool = true) async -> Record {
        let spend = ItemSpend()
        var record = await OpenRouterClient.tracking(spend) {
            await solveItem(item, folder: folder, output: output, drawing: drawing, persist: persist)
        }
        record.cost = spend.cost
        record.calls = spend.calls
        record.tokens = spend.tokens
        if persist { store(record, to: output) }
        return record
    }

    @MainActor
    private static func solveItem(_ item: Item, folder: URL, output: URL, drawing: Bool, persist: Bool) async -> Record {
        let start = Date()
        var record = Record(pdf: item.pdf, label: item.label, seconds: 0, images: 0, dependsOnFigure: false, strongerModel: false)
        guard let document = PDFDocument(url: folder.appendingPathComponent(item.pdf)) else {
            record.error = "can't open the paper"
            return record
        }
        let pages = item.page.map { [$0 - 1] } ?? Array(0..<document.pageCount)
        var found: (ExamQuestion, PDFPage)?
        for index in pages {
            guard let page = document.page(at: index) else { continue }
            if let question = QuestionDetector.questions(on: page).first(where: { $0.label == item.label }) {
                found = (question, page)
                break
            }
        }
        guard let found else {
            record.error = "question not found"
            return record
        }
        let (question, page) = found
        record.page = document.index(for: page) + 1
        // The same pictures as a click in the reader.
        let pictured = QuestionPages.pages(for: question, on: page)
        let images = QuestionImageCache.modelImages(for: question, on: page, pages: pictured)
        record.pages = pictured.map { document.index(for: $0) + 1 }
        let session = QuestionSession(
            question: question, images: images, timing: TimingDetector.diagram(on: page, near: question.bounds),
            sendsMaterial: QuestionPages.sendsMaterial(pictured, for: question),
            passageLines: Passage.lines(of: pictured),
            subject: ExamFileSubject.resolve(explicit: item.subject, pdfName: item.pdf) ?? ""
        )
        record.question = question.text
        record.groupText = question.groupText
        record.images = images.count
        record.dependsOnFigure = session.dependsOnFigure
        // A dropped connection is not an answer. Retry the same question before recording it.
        var networkRetries = 0
        while true {
            session.load()
            for _ in 0..<600 {
                if case .loading = session.state { try? await Task.sleep(for: .seconds(0.5)) } else { break }
            }
            if case .failed(let message) = session.state,
               networkRetries < 2,
               OpenRouterClient.isTransientMessage(message) {
                networkRetries += 1
                print("solve \(item.pdf) \(item.label): \(message) — retrying (\(networkRetries)/2)")
                try? await Task.sleep(for: .seconds(Double(networkRetries) * 2))
                continue
            }
            break
        }
        if session.needsTranscript {
            record.audioNeeded = true
            print("solve \(item.pdf) p\(record.page ?? 0) \(item.label): \(QuestionSession.audioNeededTitle). \(QuestionSession.audioNeededDetail)")
        }
        record.route = session.route.rawValue
        record.firstModel = session.firstModel
        record.routing = ModelRouting.config.rawValue
        record.routeKind = session.routeKind
        record.routeReason = session.routeReason
        record.routeSubject = session.routeSubject
        record.classifierJSON = session.classifierJSON.isEmpty ? nil : session.classifierJSON
        if case .failed(let message) = session.state { record.error = message }
        // The stronger model, when a check failed, replaces the answer.
        for _ in 0..<600 where session.isConfirming { try? await Task.sleep(for: .seconds(0.5)) }
        record.solution = session.solution
        record.strongerModel = session.solvedByStrongerModel
        if let key = item.key, !key.isEmpty {
            record.keyResult = key.keys.sorted().map { label in
                let answer = session.solution?.part(label)?.answer.text ?? ""
                let mark = isRight(answer, expected: key[label] ?? "") ? "yes" : "no"
                return "\(label) \(mark)"
            }.joined(separator: ", ")
        }
        record.drawing = session.canDraw
        record.signTableProblems = session.part?.signTable.map { $0.problems() }
        record.hasContinuity = session.part?.continuity != nil
        if let evidence = session.part?.evidence {
            record.quotesFound = "\(session.evidenceAnswer?.located.count ?? 0)/\(evidence.count)"
        }
        record.question = QuestionText.displayed(extracted: question.text, asks: session.part?.asks)
        // On disk before the snapshots: a render crash must not drop this answer.
        // A repeated run (`-repeat`) must not rewrite solutions.md.
        record.seconds = Date().timeIntervalSince(start)
        if persist { store(record, to: output) }
        // `-stage`: the first card, then the whole answer, at 1440 × 900.
        if ProcessInfo.processInfo.arguments.contains("-stage"), session.solution != nil {
            StageCheck.isRunning = true
            let name = "\(item.pdf.prefix(8))-p\(document.index(for: page) + 1)-\(item.label)"
            let shown = record.question ?? question.text
            session.showFirstStep()
            StageCheck.snapshot(session: session, question: shown, size: CGSize(width: 1440, height: 900),
                                to: output.appendingPathComponent("stage-\(name)-first.png"))
            session.choose(.solution)
            session.frozenMoment = .init(marked: 99, marking: 0, flown: 99, showsAnswer: true)
            StageCheck.snapshot(session: session, question: shown, size: CGSize(width: 1440, height: 900),
                                to: output.appendingPathComponent("stage-\(name)-answer.png"))
        }
        let viewDraws = listedItems == nil || (session.part?.signTable == nil && session.part?.continuity == nil)
        if drawing, viewDraws, session.canDraw || item.draw == true, let part = session.part {
            do {
                var illustration = try await IllustrationProvider.illustration(groupText: question.groupText, part: part, figure: session.solution?.figure)
                record.disagreements = illustration.disagreements
                // As the app does: a mark off the curve has the stronger model solve it again, then redraws.
                session.drawingChecked(illustration)
                if session.resolvedAfterDrawing {
                    for _ in 0..<600 where session.isConfirming { try? await Task.sleep(for: .seconds(0.5)) }
                    record.resolvedAfterDrawing = true
                    record.solution = session.solution
                    record.strongerModel = session.solvedByStrongerModel
                    if let newPart = session.part {
                        illustration = try await IllustrationProvider.illustration(groupText: question.groupText, part: newPart, figure: session.solution?.figure)
                    }
                }
                record.illustration = illustration
                draw(illustration, name: "\(item.pdf.prefix(14))-p\(document.index(for: page) + 1)-\(item.label)", to: output)
            } catch {
                record.error = (record.error.map { $0 + "; " } ?? "") + "drawing: \(error.localizedDescription)"
            }
        }
        record.seconds = Date().timeIntervalSince(start)
        return record
    }

    /// The drawing at a few moments, as the stage shows it, before and after
    /// the solution is revealed.
    @MainActor
    static func draw(_ scene: Illustration, name: String, to output: URL) {
        guard !scene.elements.isEmpty else { return }
        let compiled = CompiledIllustration(scene)
        let duration = scene.duration ?? 0
        for revealed in [0.0, 1.0] {
        for time in duration > 0 ? [0, duration * 0.5] : [0] {
            var values = ["t": time, "revealed": revealed]
            for parameter in scene.parameters ?? [] { values[parameter.name] = parameter.value }
            let view = Canvas { context, size in
                IllustrationRenderer(compiled: compiled, values: values, size: size, time: time).draw(in: &context)
            }
            .frame(width: 440, height: 440 * scene.height / scene.width)
            .padding(16)
            .background(Color(white: 0.16))
            let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: " ", with: "_")
            let url = output.appendingPathComponent(String(format: "%@-t%.1f-r%.0f.png", safe, time, revealed))
            if let png = StageCheck.png(of: view) { try? png.write(to: url) }
        }
        }
    }

    /// Debug: `-templates <file.json>` compiles the illustrations in the file
    /// (each with a "template") and draws them, with no model call.
    @MainActor
    static func drawTemplates(from url: URL, language: String, to output: URL) {
        guard let data = try? Data(contentsOf: url) else { return }
        do {
            let scenes = try JSONDecoder().decode([Illustration].self, from: data)
            for (index, scene) in scenes.enumerated() {
                let compiled = scene.compilingTemplate(language: language)
                let check = CompiledIllustration(compiled)
                print("template \(index) \(scene.template?.kind.rawValue ?? "none"): \(compiled.elements.count) elements, drawable \(check.isDrawable)"
                      + " unreadable \(check.unreadable) undefined \(check.undefinedNames.sorted())"
                      + (scene.template?.fitDescription.map { " fit \($0)" } ?? ""))
                draw(compiled, name: "template-\(index)-\(scene.template?.kind.rawValue ?? "none")", to: output)
            }
        } catch {
            print("templates: \(error)")
        }
    }
}
#endif
