//
//  IllustrationCheck.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit
import SwiftUI

/// Debug-only: draws scenes off screen at a few moments, as PNGs, so the
/// drawings can be checked without taking over the screen. Draws the sample
/// scenes, or `Scenes.json` from the app's temporary directory when present.
/// Launch with `-illustrationCheck`, with `-premadeGallery` to draw the animated premade figures.
enum IllustrationCheck {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-illustrationCheck") }

    struct Item: Codable {
        var pdf: String
        var page: Int
        var label: String
    }

    static func run() async {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
        let output = directory.appendingPathComponent("Illustrations")
        try? FileManager.default.removeItem(at: output)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var scenes = Illustration.loadSamples()
        if let data = try? Data(contentsOf: directory.appendingPathComponent("Illustrations.json")),
           let own = try? JSONDecoder().decode([Illustration].self, from: data) {
            scenes = own
        }
        var report = ""
        if let data = try? Data(contentsOf: directory.appendingPathComponent("EvalIllustrations.json")),
           let items = try? JSONDecoder().decode([Item].self, from: data) {
            scenes = []
            for item in items {
                guard let document = PDFDocument(url: directory.appendingPathComponent(item.pdf)),
                      let page = document.page(at: item.page),
                      let question = QuestionDetector.questions(on: page).first(where: { $0.label == item.label })
                else { report += "\(item.label): question not found\n"; continue }
                let session = QuestionSession(question: question)
                session.load()
                for _ in 0..<300 where session.solution == nil { try? await Task.sleep(for: .seconds(0.5)) }
                guard let part = session.part else { report += "\(item.label): no solution\n"; continue }
                let start = Date()
                do {
                    let illustration = try await IllustrationProvider.illustration(
                        groupText: question.groupText, part: part, figure: session.solution?.figure
                    )
                    report += "\(item.pdf) \(item.label): \(String(format: "%.1f", Date().timeIntervalSince(start))) s\n"
                    scenes.append(illustration)
                } catch {
                    report += "\(item.pdf) \(item.label): failed \(error)\n"
                }
            }
        }
        // `-premadeGallery` draws one sample of every animated premade type (and its variants) instead.
        if ProcessInfo.processInfo.arguments.contains("-premadeGallery") {
            scenes = PremadeFigure.galleryEverything.compactMap { figure in
                figure.compile(title: figure.type, language: "Portuguese (Portugal)")
            }
        }
        for (index, scene) in scenes.enumerated() {
            let compiled = CompiledIllustration(scene)
            report += "\(index) \(scene.title): drawable=\(compiled.isDrawable) unreadable=\(compiled.unreadable) undefined=\(compiled.undefinedNames.sorted())\n"
            let duration = scene.duration ?? 0
            for time in duration > 0 ? [0, duration * 0.4, duration * 0.8] : [0] {
                var values = ["t": time]
                for parameter in scene.parameters ?? [] { values[parameter.name] = parameter.value }
                let view = Canvas { context, size in
                    IllustrationRenderer(compiled: compiled, values: values, size: size, time: time).draw(in: &context)
                }
                .frame(width: 440, height: 440 * scene.height / scene.width)
                .padding(16)
                .background(Color(white: 0.28))
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                if let image = renderer.cgImage {
                    let bitmap = NSBitmapImageRep(cgImage: image)
                    try? bitmap.representation(using: .png, properties: [:])?
                        .write(to: output.appendingPathComponent(String(format: "%02d-t%.1f.png", index, time)))
                }
            }
        }
        if let data = try? JSONEncoder().encode(scenes) { try? data.write(to: output.appendingPathComponent("drawn.json")) }
        try? report.write(to: output.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }
}
#endif
