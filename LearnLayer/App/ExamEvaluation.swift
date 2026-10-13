//
//  ExamEvaluation.swift
//  LearnLayer
//

#if DEBUG
import AppKit

/// Debug-only: solves the groups of a real exam with each model and compares
/// the final answers numerically with a hand-written answer key. The exam is
/// the student's own material, so it is read from the app's temporary
/// directory (EvalExam.json), never from the repository. Launch with
/// `-evalExam`; the report is written to Eval/exam-report.md, then the app quits.
/// Keep the Mac awake for the whole run: `caffeinate -i` around the launch.
enum ExamEvaluation {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-evalExam") }

    struct Exam: Codable {
        var language: String
        var groups: [Group]
    }

    struct Group: Codable {
        var name: String
        var text: String
        var key: [KeyAnswer]
    }

    struct KeyAnswer: Codable {
        var label: String
        var expression: String
        /// Variables that may be negative (z below the disc).
        var signed: [String]?
        /// Variables sampled outside a radius: name → the radius's name (r > R).
        var outside: [String: String]?
    }

    static func run() async {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
        let output = directory.appendingPathComponent("Eval")
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let report = output.appendingPathComponent("exam-report.md")
        let examURL = directory.appendingPathComponent("EvalExam.json")
        let expected = #"JSON {"language", "groups": [{"name", "text", "key"}]}"#
        guard FileManager.default.fileExists(atPath: examURL.path) else {
            stop(EvalInputs.missingFile(command: "-evalExam", fileName: "EvalExam.json", directory: directory, expected: expected), report: report)
            return
        }
        guard let data = try? Data(contentsOf: examURL),
              let exam = try? JSONDecoder().decode(Exam.self, from: data) else {
            stop(EvalInputs.unreadableFile(command: "-evalExam", url: examURL, expected: expected), report: report)
            return
        }
        guard let key = KeychainStore.openRouterKey else {
            stop(EvalInputs.missingAPIKey(command: "-evalExam"), report: report)
            return
        }
        var lines = ["# Exam evaluation", ""]
        var saved: [String: ProblemSolution] = [:]
        for model in [AISettings.defaultModel, AISettings.strongModel] {
            lines.append("## \(model)")
            for group in exam.groups {
                let start = Date()
                do {
                    let (solution, cost) = try await OpenRouterClient(apiKey: key, model: model)
                        .solution(groupText: group.text, figureNote: nil, language: exam.language)
                    saved["\(model) \(group.name)"] = solution
                    let outcomes = solution.checks.map { Verifier.outcome(of: $0) }
                    lines.append(
                        "- **\(group.name)** \(String(format: "%.1f", Date().timeIntervalSince(start))) s, "
                        + "$\(String(format: "%.4f", cost ?? 0)), parts \(solution.parts.map(\.label).joined(separator: " ")), "
                        + "checks passed \(outcomes.filter { $0 == .passed }.count) / failed \(outcomes.filter { $0 == .failed }.count) "
                        + "/ unreadable \(outcomes.filter { $0 == .unreadable }.count), needsFigure \(solution.needsFigure), "
                        + "graph \(solution.graph?.expression ?? "none")"
                    )
                    for answer in group.key {
                        let given = solution.part(answer.label)?.answer.expression
                        let verdict = given.map { compare($0, with: answer) } ?? "no expression"
                        lines.append("  - \(answer.label): \(verdict) · model: `\(given ?? "nil")` · key: `\(answer.expression)`")
                    }
                } catch {
                    lines.append("- **\(group.name)** error: \(error.localizedDescription) \((error as? OpenRouterClient.Failure)?.rawReply.prefix(300) ?? "")")
                }
            }
            lines.append("")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try? encoder.encode(saved).write(to: output.appendingPathComponent("exam-solutions.json"))
        try? (lines.joined(separator: "\n") + "\n").write(to: report, atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    private static func stop(_ message: String, report: URL) {
        print(message)
        try? (message + "\n").write(to: report, atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    /// "match", "opposite sign" or "differs", over random values of every name.
    static func compare(_ given: String, with key: KeyAnswer) -> String {
        guard let a = try? Expression(given), let b = try? Expression(key.expression) else { return "unreadable" }
        var same = 0, opposite = 0, compared = 0
        for _ in 0..<20 {
            var values: [String: Double] = [:]
            for name in a.variables.union(b.variables) {
                let magnitude = Double.random(in: 0.3...2.7)
                values[name] = (key.signed ?? []).contains(name) && Bool.random() ? -magnitude : magnitude
            }
            for (name, radius) in key.outside ?? [:] {
                values[name] = (values[radius] ?? 1) * Double.random(in: 1.2...3)
            }
            let x = a.evaluate(values), y = b.evaluate(values)
            guard x.isFinite, y.isFinite else { continue }
            compared += 1
            let tolerance = 1e-6 * max(1, abs(y))
            if abs(x - y) <= tolerance { same += 1 } else if abs(x + y) <= tolerance { opposite += 1 }
        }
        guard compared > 0 else { return "not comparable" }
        if same == compared { return "✅ match" }
        if opposite == compared { return "↔️ opposite sign" }
        return "❌ differs (\(same)/\(compared) equal)"
    }
}
#endif
