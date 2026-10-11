// Finds a question's region in a picture of a window, as ⌥-click does, without the app.
// Build: swiftc -O region.swift ../../LearnLayer/Anywhere/QuestionRegion.swift -o /tmp/axregion
// Use:   axregion <window.png> <x> <y> [--scale 2] [--figure] [--accurate]
//        x, y in points from the picture's top left; the region is saved to /tmp/axregion.jpg.
import AppKit
import ImageIO

@main
enum Region {
    static func main() {
        let args = CommandLine.arguments
        guard args.count >= 4, let x = Double(args[2]), let y = Double(args[3]),
              let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { print("use: axregion <window.png> <x> <y> [--scale 2] [--figure] [--accurate]"); exit(1) }
        let scale = args.firstIndex(of: "--scale").flatMap { Double(args[$0 + 1]) } ?? 2
        let window = CGRect(x: 0, y: 0, width: Double(image.width) / scale, height: Double(image.height) / scale)
        let started = Date()
        guard let region = QuestionLocator.locate(
            in: image, window: window, at: CGPoint(x: x, y: y), known: nil,
            wantsFigure: args.contains("--figure"), accurate: args.contains("--accurate")
        ) else { print("no region"); exit(2) }
        print(String(format: "took %.2fs", Date().timeIntervalSince(started)))
        print("label: \(region.label ?? "-")  frame: \(region.frame)  figure: \(region.hasFigure)  picture: \((region.picture?.count ?? 0) / 1024) KB")
        print("---\n\(region.text)\n---")
        try? region.picture?.write(to: URL(fileURLWithPath: "/tmp/axregion.jpg"))
    }
}
