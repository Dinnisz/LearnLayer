//
//  TryEvaluation.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit

/// Debug-only: solves real exam questions and checks typed answers with
/// "Let me try", as the app would. Reads `EvalTry.json` ([{pdf, page, label,
/// attempts}]) and the PDFs from the app's temporary directory. Launch with
/// `-evalTry`.
enum TryEvaluation {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-evalTry") }

    struct Item: Codable {
        var pdf: String
        var page: Int
        var label: String
        var attempts: [String]
    }

    static func run() async {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
        let output = directory.appendingPathComponent("Eval")
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var report = "# Let me try\n\n"
        defer {
            try? report.write(to: output.appendingPathComponent("try-report.md"), atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
        }
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("EvalTry.json")),
              let items = try? JSONDecoder().decode([Item].self, from: data)
        else { report += "Missing EvalTry.json\n"; return }
        for item in items {
            report += "## \(item.pdf) \(item.label)\n\n"
            guard let document = PDFDocument(url: directory.appendingPathComponent(item.pdf)),
                  let page = document.page(at: item.page),
                  let question = QuestionDetector.questions(on: page).first(where: { $0.label == item.label })
            else { report += "Question not found.\n\n"; continue }
            let session = QuestionSession(question: question)
            session.load()
            for _ in 0..<240 where session.solution == nil { try? await Task.sleep(for: .seconds(0.5)) }
            let part = session.part
            report += "topic: \(part?.topic ?? "-"); equation: \(part?.equation.map { "\($0.left) = \($0.right) in \($0.variable)" } ?? "-"); answer: \(part?.answer.expression ?? "-")\n"
            report += "formulas: \(session.solution?.formulas?.map(\.name) ?? [])\n\n"
            for attempt in item.attempts {
                session.check(attempt: attempt)
                report += "- `\(attempt)` → \(session.attemptResult.map { "\($0)" } ?? "nil")\n"
            }
            report += "\n"
        }
    }
}
#endif
