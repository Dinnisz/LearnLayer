//
//  IllustrationCheck.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import SwiftUI

/// Debug-only: draws scenes off screen at a few moments, as PNGs, so the
/// drawings can be checked without taking over the screen. Draws the sample
/// scenes, or `Scenes.json` from the app's temporary directory when present.
/// Launch with `-illustrationCheck`.
enum IllustrationCheck {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-illustrationCheck") }

    static func run() {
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
        try? report.write(to: output.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }
}
#endif
