//
//  Evaluation.swift
//  LearnLayer
//

#if DEBUG
import AppKit

/// Debug-only: runs Resources/EvalEquations.json through each model and
/// checks every answer automatically, so models are compared on numbers,
/// not impressions. Launch with `-eval` (and optionally
/// `-evalModels a,b`); the report is written to the app's temporary
/// directory as Eval/report.md and Eval/results.json, then the app quits.
enum Evaluation {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-eval") }

    struct Item: Codable {
        let equation: String
        let context: String
    }

    struct Result: Codable {
        let model: String
        let equation: String
        var seconds: Double = 0
        var cost: Double?
        var error: String?
        /// What the model sent when it couldn't be read.
        var raw: String?
        /// Has a question, a hint and at least one explaining step.
        var hasAllParts = false
        var marks = 0
        var marksFound = 0
        var answerFound: Bool?
        var hasGraph = false
        var graphDrawable = false
        var checksPassed = 0
        var checksFailed = 0
        var checksUnreadable = 0
        var script: ExplanationScript?

        var isClean: Bool {
            error == nil && hasAllParts && marksFound == marks && answerFound != false
                && (!hasGraph || graphDrawable) && checksFailed == 0
        }
    }

    static func run() async {
        let output = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Eval")
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let arguments = ProcessInfo.processInfo.arguments
        let models = arguments.firstIndex(of: "-evalModels").flatMap { index in
            arguments.indices.contains(index + 1) ? arguments[index + 1].split(separator: ",").map(String.init) : nil
        } ?? [AISettings.defaultModel, AISettings.strongModel]

        let limit = arguments.firstIndex(of: "-evalLimit").flatMap { index in
            arguments.indices.contains(index + 1) ? Int(arguments[index + 1]) : nil
        }
        guard let url = Bundle.main.url(forResource: "EvalEquations", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let allItems = try? JSONDecoder().decode([Item].self, from: data),
              let key = KeychainStore.openRouterKey
        else {
            try? "Missing equations or API key.\n".write(to: output.appendingPathComponent("report.md"), atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
            return
        }
        let items = Array(allItems.prefix(limit ?? allItems.count))

        var results: [Result] = []
        for model in models {
            let client = OpenRouterClient(apiKey: key, model: model)
            // A few at a time keeps it quick without hammering the API.
            for batch in stride(from: 0, to: items.count, by: 5) {
                let slice = items[batch..<min(batch + 5, items.count)]
                let batchResults = await withTaskGroup(of: Result.self) { group in
                    for item in slice {
                        group.addTask { await evaluate(item, model: model, client: client) }
                    }
                    var collected: [Result] = []
                    for await result in group { collected.append(result) }
                    return collected
                }
                results += batchResults
            }
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(results).write(to: output.appendingPathComponent("results.json"))
        try? report(results, models: models).write(to: output.appendingPathComponent("report.md"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    private static func evaluate(_ item: Item, model: String, client: OpenRouterClient) async -> Result {
        var result = Result(model: model, equation: item.equation)
        let start = Date()
        do {
            let (script, cost) = try await client.explanationWithUsage(
                equation: item.equation, context: item.context, history: "", language: "English"
            )
            result.seconds = Date().timeIntervalSince(start)
            result.cost = cost
            result.script = script
            let kinds = script.steps.map(\.kind)
            result.hasAllParts = kinds.contains(.question) && kinds.contains(.hint) && kinds.contains(.step)
            let marks = script.steps.flatMap { $0.marks ?? [] }
            result.marks = marks.count
            result.marksFound = marks.filter { item.equation.contains($0.target) }.count
            if let answer = script.steps.first(where: { $0.kind == .question })?.answer {
                result.answerFound = item.equation.contains(answer)
            }
            if let graph = script.graph {
                result.hasGraph = true
                result.graphDrawable = graph.isDrawable
            }
            for outcome in Verifier.outcomes(for: script) {
                switch outcome {
                case .passed: result.checksPassed += 1
                case .failed: result.checksFailed += 1
                case .unreadable: result.checksUnreadable += 1
                }
            }
        } catch {
            result.seconds = Date().timeIntervalSince(start)
            result.error = error.localizedDescription
            result.raw = (error as? OpenRouterClient.Failure)?.rawReply
        }
        return result
    }

    private static func report(_ results: [Result], models: [String]) -> String {
        var lines = ["# LearnLayer evaluation", ""]
        lines.append("| Model | Clean | Errors | Missing parts | Marks found | Graphs drawable | Checks failed / passed | Avg s | Total $ |")
        lines.append("|---|---|---|---|---|---|---|---|---|")
        for model in models {
            let rows = results.filter { $0.model == model }
            let ok = rows.filter { $0.error == nil }
            let average = ok.isEmpty ? 0 : ok.map(\.seconds).reduce(0, +) / Double(ok.count)
            let total = rows.compactMap(\.cost).reduce(0, +)
            let graphs = ok.filter(\.hasGraph)
            lines.append(
                "| \(model) | \(rows.filter(\.isClean).count)/\(rows.count) | \(rows.count - ok.count) "
                + "| \(ok.filter { !$0.hasAllParts }.count) "
                + "| \(ok.map(\.marksFound).reduce(0, +))/\(ok.map(\.marks).reduce(0, +)) "
                + "| \(graphs.filter(\.graphDrawable).count)/\(graphs.count) "
                + "| \(ok.map(\.checksFailed).reduce(0, +)) / \(ok.map(\.checksPassed).reduce(0, +)) "
                + "| \(String(format: "%.1f", average)) | \(String(format: "%.4f", total)) |"
            )
        }
        lines += ["", "## Problems", ""]
        for result in results where !result.isClean {
            var problems: [String] = []
            if let error = result.error { problems.append("error: \(error)") }
            if result.error == nil, !result.hasAllParts { problems.append("missing question/hint/step") }
            if result.marksFound < result.marks { problems.append("\(result.marks - result.marksFound) marks not in the equation") }
            if result.answerFound == false { problems.append("answer not in the equation") }
            if result.hasGraph, !result.graphDrawable { problems.append("graph not drawable: \(result.script?.graph?.expression ?? "")") }
            if result.checksFailed > 0 { problems.append("\(result.checksFailed) checks failed") }
            lines.append("- **\(result.model)** · `\(result.equation)`: " + problems.joined(separator: "; "))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
#endif
