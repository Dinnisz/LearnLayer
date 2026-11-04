// Runs the local transcriber over crops and writes blocks + timings as JSON, for score.py.
//   localocr <naive|rules|hybrid> <out.json> [--formulas formulas.json] <crop-image>...
// formulas.json: {"<crop name>": [{"box": [x, y, w, h] (shares), "latex": "...", "display": false}]}
import AppKit
import Foundation

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 3 else { print("usage: localocr <naive|rules|hybrid> <out.json> [--formulas f.json] crops..."); exit(1) }
let mode = args[0], outPath = args[1]
var rest = Array(args.dropFirst(2))
var formulasByCrop: [String: [[String: Any]]] = [:]
if let i = rest.firstIndex(of: "--formulas") {
    let data = try! Data(contentsOf: URL(fileURLWithPath: rest[i + 1]))
    formulasByCrop = (try! JSONSerialization.jsonObject(with: data)) as! [String: [[String: Any]]]
    rest.removeSubrange(i...(i + 1))
}
var results: [String: Any] = [:]
if mode == "lines" {
    for path in rest {
        let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        guard let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
        results[name] = LocalTranscriber.read(image).flatMap(\.words).map { ["text": $0.text, "box": [$0.rect.minX, $0.rect.minY, $0.rect.width, $0.rect.height]] as [String: Any] }
    }
    try! JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: outPath))
    exit(0)
}
if mode == "figures" {
    for path in rest {
        let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        guard let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
        results[name] = LocalTranscriber.figures(in: image, lines: LocalTranscriber.read(image)).map { [$0.minX, $0.minY, $0.width, $0.height] }
    }
    try! JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: outPath))
    exit(0)
}
let encoder = JSONEncoder()
// Warm Vision once, as the app would have.
if let first = rest.first, let img = NSImage(contentsOfFile: first)?.cgImage(forProposedRect: nil, context: nil, hints: nil) { _ = LocalTranscriber.read(img) }
for path in rest {
    let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    guard let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
    var times: [Double] = []
    var transcription = QuestionTranscription(blocks: [])
    for _ in 0..<3 {
        let t0 = Date()
        switch mode {
        case "naive":
            let lines = LocalTranscriber.read(image)
            transcription = QuestionTranscription(blocks: lines.sorted { $0.rect.midY < $1.rect.midY }.map {
                .init(type: "text", text: $0.text, box: [$0.rect.minX, $0.rect.minY, $0.rect.width, $0.rect.height].map(Double.init))
            })
        case "rules":
            transcription = LocalTranscriber.transcribe(image, lines: LocalTranscriber.restoringFirstLetters(LocalTranscriber.read(image)), rules: true)
        default:
            let formulas = (formulasByCrop[name] ?? []).map { f -> LocalTranscriber.Formula in
                let b = (f["box"] as! [Double])
                return .init(rect: CGRect(x: b[0], y: b[1], width: b[2], height: b[3]), latex: f["latex"] as! String, isDisplay: (f["display"] as? Bool) ?? false)
            }
            transcription = LocalTranscriber.transcribe(image, lines: LocalTranscriber.restoringFirstLetters(LocalTranscriber.read(image)), formulas: formulas, rules: true)
        }
        times.append(Date().timeIntervalSince(t0))
    }
    let blocks = try! JSONSerialization.jsonObject(with: encoder.encode(transcription.blocks))
    results[name] = ["blocks": blocks, "seconds": times.sorted()[1]]
}
try! JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: outPath))
print("wrote \(outPath)")
