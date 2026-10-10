//
//  VariantEvaluation.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit

/// Debug-only: makes practice variants of real exam questions and checks
/// them as the app would. Reads `EvalVariants.json` ([{pdf, page, label}])
/// and the PDFs from the app's temporary directory, so exams never enter the
/// repository. Launch with `-evalVariants`.
enum VariantEvaluation {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-evalVariants") }

    struct Item: Codable {
        var pdf: String
        var page: Int
        var label: String
        /// Answers to try on the variant, to see which ones the app accepts.
        var attempts: [String]?
    }

    static func run() async {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
        let output = directory.appendingPathComponent("Eval")
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var report = "# Variants\n\n"
        defer {
            try? report.write(to: output.appendingPathComponent("variants-report.md"), atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
        }
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("EvalVariants.json")),
              let items = try? JSONDecoder().decode([Item].self, from: data)
        else { report += "Missing EvalVariants.json\n"; return }

        for item in items {
            report += "## \(item.pdf) \(item.label)\n\n"
            guard let document = PDFDocument(url: directory.appendingPathComponent(item.pdf)),
                  let page = document.page(at: item.page),
                  let question = QuestionDetector.questions(on: page).first(where: { $0.label == item.label })
            else { report += "Question not found.\n\n"; continue }
            report += "statementBounds: \(question.statementBounds.map { "\($0)" } ?? "none")\n\n"
            let session = QuestionSession(question: question)
            session.load()
            for _ in 0..<240 where session.solution == nil { try? await Task.sleep(for: .seconds(0.5)) }
            report += "answer: \(session.part?.answer.expression ?? "nil")\n\n"
            for round in 1...2 {
                session.tryVariant()
                let start = Date()
                for _ in 0..<240 where session.variantState == .loading { try? await Task.sleep(for: .seconds(0.5)) }
                report += "### Variant \(round) (\(String(format: "%.1f", Date().timeIntervalSince(start))) s): \(String(describing: session.variantState))\n\n"
                guard let variant = session.variant else { continue }
                report += "\(session.variantText)\n\nkind \(variant.kind), equation \(variant.left ?? "-") = \(variant.right ?? "-"), example \(variant.example ?? "-"), answer \(session.variantAnswer.map { "\($0)" } ?? "-")\n\n"
                for attempt in (variant.example.map { [$0] } ?? []) + (item.attempts ?? []) + ["0", "exp(t)"] {
                    session.checkVariant(attempt)
                    report += "- `\(attempt)` → \(session.variantResult.map { "\($0)" } ?? "nil")\n"
                }
                report += "\n"
            }
        }
    }
}
#endif
