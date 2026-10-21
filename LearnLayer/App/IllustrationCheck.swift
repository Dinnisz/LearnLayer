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
        let gallery = ProcessInfo.processInfo.arguments.contains("-premadeGallery")
        func render(_ scene: Illustration, compiled: CompiledIllustration, values: [String: Double], time: Double, name: String) {
            var values = values
            values["t"] = time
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
                    .write(to: output.appendingPathComponent(name))
            }
        }
        for (index, scene) in scenes.enumerated() {
            let compiled = CompiledIllustration(scene)
            report += "\(index) \(scene.title): drawable=\(compiled.isDrawable) unreadable=\(compiled.unreadable) undefined=\(compiled.undefinedNames.sorted())\n"
            let duration = scene.duration ?? 0
            var defaults: [String: Double] = [:]
            for parameter in scene.parameters ?? [] { defaults[parameter.name] = parameter.value }
            // The gallery looks at a figure through its whole reveal; other runs keep the three moments.
            let fractions: [Double] = gallery ? [0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 1] : [0, 0.4, 0.8]
            for fraction in duration > 0 ? fractions : [0] {
                let time = duration * fraction
                render(scene, compiled: compiled, values: defaults, time: time, name: String(format: "%02d-t%.1f.png", index, time))
            }
            // Sliders at their extremes, on the finished picture: redrawn from the params where the figure is rebuilt by them.
            guard gallery, duration > 0 else { continue }
            for parameter in scene.parameters ?? [] {
                for (suffix, value) in [("min", parameter.min), ("max", parameter.max)] {
                    var values = defaults
                    values[parameter.name] = value
                    var drawn = scene
                    if let premade = scene.premade, premade.needsParameterRecompile,
                       let rebuilt = premade.mergingParameters([parameter.name: value]).compile(title: scene.title, language: "Portuguese (Portugal)") {
                        drawn = rebuilt
                        for other in rebuilt.parameters ?? [] where other.name == parameter.name { values[other.name] = value }
                    }
                    let end = (drawn.duration ?? duration) * 0.8
                    render(drawn, compiled: CompiledIllustration(drawn), values: values, time: end,
                           name: String(format: "%02d-", index) + "\(parameter.name)-\(suffix).png")
                    report += "\(index) \(scene.title): \(parameter.name)=\(suffix) \(value)\n"
                }
            }
        }
        if let data = try? JSONEncoder().encode(scenes) { try? data.write(to: output.appendingPathComponent("drawn.json")) }
        try? report.write(to: output.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }
}
#endif
