//
//  FigureEvaluation.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit

/// Debug-only: solves real exam questions that rely on a figure with each
/// model, exactly as the app would (page pictures, timing diagram), and
/// reports time, cost and answers side by side. The PDFs and the list
/// (EvalFigures.json) are read from the app's temporary directory, so the
/// student's exams never enter the repository. Launch with `-evalFigures`.
/// Keep the Mac awake for the whole run: `caffeinate -i` around the launch.
enum FigureEvaluation {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-evalFigures") }

    struct Item: Codable {
        var pdf: String
        var page: Int
        var label: String
        /// What a correct answer looks like, for whoever reads the report.
        var expect: String
    }

    struct Setup: Codable {
        var models: [String]
        var items: [Item]
    }

    static func run() async {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
        let output = directory.appendingPathComponent("Eval")
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let report = output.appendingPathComponent("figures-report.md")
        let listURL = directory.appendingPathComponent("EvalFigures.json")
        let expected = #"JSON {"models", "items": [{"pdf", "page", "label", "expect"}]}"#
        guard FileManager.default.fileExists(atPath: listURL.path) else {
            stop(EvalInputs.missingFile(command: "-evalFigures", fileName: "EvalFigures.json", directory: directory, expected: expected), report: report)
            return
        }
        guard let data = try? Data(contentsOf: listURL),
              let setup = try? JSONDecoder().decode(Setup.self, from: data) else {
            stop(EvalInputs.unreadableFile(command: "-evalFigures", url: listURL, expected: expected), report: report)
            return
        }
        guard let key = KeychainStore.openRouterKey else {
            stop(EvalInputs.missingAPIKey(command: "-evalFigures"), report: report)
            return
        }
        var lines = ["# Figure questions: models compared", ""]
        for item in setup.items {
            guard let document = PDFDocument(url: directory.appendingPathComponent(item.pdf)),
                  let page = document.page(at: item.page),
                  let question = QuestionDetector.questions(on: page).first(where: { $0.label == item.label })
            else {
                lines.append("## \(item.pdf) \(item.label): question not found\n")
                continue
            }
            var pages = [page]
            if question.startsOnPreviousPage, item.page > 0, let previous = document.page(at: item.page - 1) { pages.insert(previous, at: 0) }
            let images = pages.compactMap { PageImage.jpeg(of: $0.bounds(for: .mediaBox), on: $0) }
            let timing = TimingDetector.diagram(on: page, near: question.bounds)
            let text = question.groupText + (timing.map { "\n\nFor \(question.label): " + $0.description } ?? "")
            lines.append("## \(item.pdf) · \(item.label)")
            lines.append("Expected: \(item.expect)\n")

            await withTaskGroup(of: String.self) { group in
                for model in setup.models {
                    group.addTask { @MainActor in
                        let start = Date()
                        do {
                            let language = SolutionProvider.language(of: question.groupText)
                            var solution: ProblemSolution
                            var cost: Double?
                            if model.hasPrefix("two-step:") {
                                // "two-step:<reader>+<solver>": one model reads, another solves.
                                let names = model.dropFirst("two-step:".count).split(separator: "+").map(String.init)
                                let (figure, readCost) = try await OpenRouterClient(apiKey: key, model: names[0])
                                    .transcribeFigure(questions: text, images: images, language: language)
                                let (solved, solveCost) = try await OpenRouterClient(apiKey: key, model: names[1]).solution(
                                    groupText: text + "\n\nThe figure, as transcribed by a careful reader:\n" + figure,
                                    labels: question.groupLabels, figureNote: nil, images: [], language: language
                                )
                                solution = solved
                                solution.figure = figure
                                cost = (readCost ?? 0) + (solveCost ?? 0)
                            } else {
                                (solution, cost) = try await OpenRouterClient(apiKey: key, model: model).solution(
                                    groupText: text, labels: question.groupLabels, figureNote: nil, images: images, language: language
                                )
                            }
                            let part = solution.part(question.label) ?? solution.parts.first
                            var timingNote = ""
                            if let timing, let answer = solution.timing {
                                let simulated = TimingSimulator.simulate(timing, answer: answer)
                                let expected = Dictionary(answer.signals.map { ($0.name, $0.levels) }, uniquingKeysWith: { a, _ in a })
                                let agrees = simulated != nil && timing.rowsToFill.allSatisfy { simulated?[$0.name] == expected[$0.name] }
                                timingNote = "\n  - timing: \(expected.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")) · simulation agrees: \(agrees)"
                            }
                            return """
                            ### \(model) — \(String(format: "%.1f", Date().timeIntervalSince(start))) s, $\(String(format: "%.4f", cost ?? 0))
                              - answer: \(part?.answer.text ?? "–")
                              - figure: \((solution.figure ?? "–").prefix(600).replacingOccurrences(of: "\n", with: " / "))\(timingNote)
                            """
                        } catch {
                            return "### \(model) — error after \(String(format: "%.1f", Date().timeIntervalSince(start))) s: \(error.localizedDescription) \((error as? OpenRouterClient.Failure)?.rawReply.prefix(200) ?? "")"
                        }
                    }
                }
                for await result in group { lines.append(result) }
            }
            lines.append("")
        }
        try? (lines.joined(separator: "\n") + "\n").write(to: report, atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    private static func stop(_ message: String, report: URL) {
        print(message)
        try? (message + "\n").write(to: report, atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }
}
#endif
