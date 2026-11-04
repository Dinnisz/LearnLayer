// Raw Vision dump of crops: dump <image>... → JSON lines with observations, boxes, timing.
import Foundation
import Vision
import AppKit

func recognize(_ cg: CGImage, correction: Bool, level: VNRequestTextRecognitionLevel) -> [[String: Any]] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = level
    request.recognitionLanguages = ["pt-PT", "en-US"]
    request.usesLanguageCorrection = correction
    request.revision = VNRecognizeTextRequestRevision3
    let handler = VNImageRequestHandler(cgImage: cg)
    try? handler.perform([request])
    return (request.results ?? []).compactMap { obs in
        guard let top = obs.topCandidates(1).first else { return nil }
        let b = obs.boundingBox
        return ["text": top.string, "conf": Double(top.confidence), "x": Double(b.minX), "y": Double(1 - b.maxY), "w": Double(b.width), "h": Double(b.height)]
    }
}

for path in CommandLine.arguments.dropFirst() {
    guard let image = NSImage(contentsOfFile: path), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
    for (corr, level, tag) in [(true, VNRequestTextRecognitionLevel.accurate, "acc+corr"), (false, .accurate, "acc"), (false, .fast, "fast")] {
        let t0 = Date()
        let r = recognize(cg, correction: corr, level: level)
        print("== \(URL(fileURLWithPath: path).lastPathComponent) \(tag) \(cg.width)x\(cg.height) \(String(format: "%.0f ms", Date().timeIntervalSince(t0) * 1000))")
        if tag == "acc" || tag == "acc+corr" { for o in r { print(String(format: "  [%.3f %.3f %.3f %.3f] %@", o["x"] as! Double, o["y"] as! Double, o["w"] as! Double, o["h"] as! Double, o["text"] as! String)) } }
    }
}
