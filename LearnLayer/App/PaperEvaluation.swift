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
enum PaperEvaluation {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-evalPapers") }

    struct Item: Codable {
        var pdf: String
        var label: String
        /// 1-based page, when the same label appears on several pages.
        var page: Int?
        /// Draw it even when the solver says a drawing doesn't help.
        var draw: Bool?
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
        /// "Draw It" is offered (the solver's call, gated by subject).
        var drawing = false
        var solution: ProblemSolution?
        var illustration: Illustration?
        var error: String?
    }

    private static var directory: URL {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-evalDir"), index + 1 < arguments.count {
            return URL(fileURLWithPath: arguments[index + 1])
        }
        return URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Papers")
    }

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
        if let index = arguments.firstIndex(of: "-templates"), index + 1 < arguments.count {
            drawTemplates(from: URL(fileURLWithPath: arguments[index + 1]), language: "Portuguese (Portugal)", to: output)
        }
        if ProcessInfo.processInfo.arguments.contains("-solve") {
            await solve(folder: folder, output: output)
        }
        NSApp.terminate(nil)
    }

    // MARK: Solving

    private static func solve(folder: URL, output: URL) async {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("items.json")),
              let items = try? JSONDecoder().decode([Item].self, from: data)
        else {
            try? "Missing or unreadable items.json\n".write(to: output.appendingPathComponent("solutions.md"), atomically: true, encoding: .utf8)
            return
        }
        var records: [Record] = []
        // A few at a time: the models answer in parallel.
        for batch in stride(from: 0, to: items.count, by: 4).map({ Array(items[$0..<min($0 + 4, items.count)]) }) {
            await withTaskGroup(of: Record.self) { group in
                for item in batch {
                    group.addTask { @MainActor in await work(item, folder: folder, output: output) }
                }
                for await record in group { records.append(record) }
            }
        }
        records.sort { ($0.pdf, $0.page ?? 0, $0.label) < ($1.pdf, $1.page ?? 0, $1.label) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try? encoder.encode(records).write(to: output.appendingPathComponent("solutions.json"))
        var lines = ["# Solutions", ""]
        for record in records {
            lines.append("## \(record.pdf) · p\(record.page ?? 0) · \(record.label)")
            lines.append(
                "\(String(format: "%.0f", record.seconds)) s · pages \(record.pages) · figure \(record.dependsOnFigure)"
                + " · stronger model \(record.strongerModel) · needsFigure \(record.solution?.needsFigure ?? false)"
                + " · subject \(record.solution?.subject ?? "-") · drawing \(record.drawing)"
            )
            if let error = record.error { lines.append("**Error:** \(error)") }
            if let figure = record.solution?.figure, !figure.isEmpty {
                lines.append("- figure read: \(figure.prefix(700).replacingOccurrences(of: "\n", with: " / "))")
            }
            for part in record.solution?.parts ?? [] {
                lines.append("- **\(part.label)** \(part.answer.text.replacingOccurrences(of: "\n", with: " "))")
            }
            if let illustration = record.illustration, illustration.elements.isEmpty {
                lines.append("- drawing: \"\(illustration.title)\", **0 elements** (the stage would show nothing)")
            } else if let illustration = record.illustration {
                let compiled = CompiledIllustration(illustration)
                lines.append(
                    "- drawing: \"\(illustration.title)\", template \(illustration.template?.kind.rawValue ?? "none")"
                    + (illustration.template?.fitDescription.map { ", fit \($0)" } ?? "")
                    + ", \(illustration.elements.count) elements, animated \((illustration.duration ?? 0) > 0)"
                    + ", parameters \((illustration.parameters ?? []).map(\.name)), drawable \(compiled.isDrawable)"
                    + (compiled.undefinedNames.isEmpty ? "" : ", undefined \(compiled.undefinedNames.sorted())")
                )
            }
            lines.append("")
        }
        try? (lines.joined(separator: "\n") + "\n").write(to: output.appendingPathComponent("solutions.md"), atomically: true, encoding: .utf8)
    }

    private static func work(_ item: Item, folder: URL, output: URL) async -> Record {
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
        let images = pictured.compactMap { PageImage.jpeg(of: $0.bounds(for: .mediaBox), on: $0) }
        record.pages = pictured.map { document.index(for: $0) + 1 }
        let session = QuestionSession(question: question, images: images, timing: TimingDetector.diagram(on: page, near: question.bounds))
        record.question = question.text
        record.groupText = question.groupText
        record.images = images.count
        record.dependsOnFigure = session.dependsOnFigure
        session.load()
        for _ in 0..<600 {
            if case .loading = session.state { try? await Task.sleep(for: .seconds(0.5)) } else { break }
        }
        if case .failed(let message) = session.state { record.error = message }
        // The stronger model, when a check failed, replaces the answer.
        for _ in 0..<600 where session.isConfirming { try? await Task.sleep(for: .seconds(0.5)) }
        record.solution = session.solution
        record.strongerModel = session.solvedByStrongerModel
        record.drawing = session.canDraw
        if session.canDraw || item.draw == true, let part = session.part {
            do {
                let illustration = try await IllustrationProvider.illustration(groupText: question.groupText, part: part, figure: session.solution?.figure)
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
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let image = renderer.cgImage else { continue }
            let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: " ", with: "_")
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                .write(to: output.appendingPathComponent(String(format: "%@-t%.1f-r%.0f.png", safe, time, revealed)))
        }
        }
    }

    /// Debug: `-templates <file.json>` compiles the illustrations in the file
    /// (each with a "template") and draws them, with no model call.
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
