//
//  CropExplainEvaluation.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit
import Vision

/// Debug-only: checks the mascot's per-step explanations (say, highlight, focus) on the
/// question's crop. Each listed question is rendered like a window, "⌥-clicked" with the
/// app's QuestionLocator, and (with `-solve`) opened as a QuestionSession on that crop,
/// exactly as the Anywhere flow does. Each step's focus box and highlights are then drawn
/// onto the crop and saved as a PNG next to the step's text. Launch with `-evalCropExplain`:
///   -cropList <list.json>   [{"name","pdf","page"(1-based),"label"(line start to click)}]
///   -outDir <folder>        crops, PNGs and solutions.json go here
///   -solve                  call the model (without it: crops only, free)
///   -only a,b               just these names
///   -costCap <dollars>      this launch stops once it has spent that
/// The PDFs stay outside the repository. Run under `caffeinate -i`.
enum CropExplainEvaluation {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-evalCropExplain") }

    struct Item: Codable {
        var name: String
        var pdf: String
        var page: Int
        var label: String
    }

    struct Record: Codable {
        var name: String
        var label: String?
        var cropText: String
        var hasFigure: Bool
        var seconds: Double
        var cost: Double
        var model: String?
        var state: String
        var solution: ProblemSolution?
        var droppedHighlights: [String]
        var transcription: String?
    }

    private static func argument(_ name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    @MainActor
    static func run() async {
        guard let listPath = argument("-cropList"), let outPath = argument("-outDir"),
              let data = try? Data(contentsOf: URL(fileURLWithPath: listPath)),
              var items = try? JSONDecoder().decode([Item].self, from: data)
        else {
            print("-evalCropExplain: pass -cropList <list.json> -outDir <folder>")
            NSApp.terminate(nil)
            return
        }
        if let only = argument("-only") {
            let names = Set(only.split(separator: ",").map(String.init))
            items = items.filter { names.contains($0.name) }
        }
        if let cap = argument("-costCap").flatMap(Double.init) { OpenRouterClient.costCap = cap }
        let arguments = ProcessInfo.processInfo.arguments
        let solve = arguments.contains("-solve")
        SolutionProvider.bypassCache = true
        let out = URL(fileURLWithPath: outPath, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let listFolder = URL(fileURLWithPath: listPath).deletingLastPathComponent()

        var records: [Record] = []
        for item in items {
            if OpenRouterClient.costCapExceeded { print("cost cap reached before \(item.name)"); break }
            guard let crop = crop(item, in: listFolder) else {
                print("\(item.name): crop not found")
                continue
            }
            try? crop.picture.write(to: out.appendingPathComponent("\(item.name)-crop.jpg"))
            print("\(item.name): crop \(crop.label ?? "-") figure \(crop.hasFigure) text \(crop.text.count) chars")
            if arguments.contains("-fromSaved") {
                if let saved = (try? Data(contentsOf: out.appendingPathComponent("solutions.json"))).flatMap({ try? JSONDecoder().decode([Record].self, from: $0) }),
                   let line = saved.first(where: { $0.name == item.name })?.transcription?.split(separator: "\n").last,
                   let blocks = try? JSONDecoder().decode([QuestionTranscription.Block].self, from: Data(line.utf8)) {
                    let found = QuestionTranscription(blocks: blocks)
                    writeTypeset(found, crop: crop, name: item.name, out: out)
                }
                continue
            }
            guard solve else { continue }
            let estimate = OpenRouterClient.estimatedCallCost(model: AISettings.strongModel, imageCount: 1, maxTokens: 16_000)
            if OpenRouterClient.exceedsCap(estimate) { print("cost cap: not starting \(item.name)"); break }
            let record = await solveItem(item, crop: crop, out: out)
            records.append(record)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            var all = (try? Data(contentsOf: out.appendingPathComponent("solutions.json")))
                .flatMap { try? JSONDecoder().decode([Record].self, from: $0) } ?? []
            all.removeAll { $0.name == record.name }
            all.append(record)
            try? encoder.encode(all).write(to: out.appendingPathComponent("solutions.json"))
            print(String(format: "%@: %@ · %.0f s · $%.4f · run total $%.4f", item.name, record.state, record.seconds, record.cost, OpenRouterClient.spentThisRun))
            fflush(stdout)
        }
        print(String(format: "-evalCropExplain done: %d solved, $%.4f this run", records.count, OpenRouterClient.spentThisRun))
        fflush(stdout)
        NSApp.terminate(nil)
    }

    // MARK: Crop

    struct Crop {
        var picture: Data
        var text: String
        var label: String?
        var hasFigure: Bool
        var frame: CGRect
        var figureBoxes: [CGRect] = []
    }

    /// The page drawn into a 900-point window at 2×, clicked on the line that starts with
    /// `item.label`.
    @MainActor
    private static func crop(_ item: Item, in folder: URL) -> Crop? {
        let url = item.pdf.hasPrefix("/") ? URL(fileURLWithPath: item.pdf) : folder.appendingPathComponent(item.pdf)
        guard let document = PDFDocument(url: url), let page = document.page(at: item.page - 1) else { return nil }
        let box = page.bounds(for: .mediaBox)
        let width: CGFloat = 900, scale = width / box.width, pixels = 2.0
        let size = CGSize(width: width, height: (box.height * scale).rounded())
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * pixels), pixelsHigh: Int(size.height * pixels),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.setFillColor(.white)
        context.cgContext.fill(CGRect(x: 0, y: 0, width: size.width * pixels, height: size.height * pixels))
        context.cgContext.scaleBy(x: scale * pixels, y: scale * pixels)
        context.cgContext.translateBy(x: -box.minX, y: -box.minY)
        page.draw(with: .mediaBox, to: context.cgContext)
        NSGraphicsContext.restoreGraphicsState()
        guard let image = rep.cgImage else { return nil }
        let window = CGRect(x: 100, y: 50, width: size.width, height: size.height)
        let lines = QuestionLocator.readLines(image, size: size, accurate: true)
        let wanted = item.label.lowercased()
        func bare(_ text: String) -> String {
            text.lowercased().drop(while: { "*★✱•▪■ ".contains($0) }).description
        }
        guard let line = lines.first(where: { bare($0.text).hasPrefix(wanted) && QuestionBand.label(of: $0.text) != nil })
                ?? lines.first(where: { bare($0.text).hasPrefix(wanted) }) else {
            print("\(item.name): no line starts with \(item.label); labelled lines: "
                  + lines.filter { $0.text.first?.isNumber == true || $0.text.hasPrefix("*") }.map { String($0.text.prefix(14)) }.joined(separator: " | "))
            return nil
        }
        let tap = CGPoint(x: window.minX + line.rect.minX + min(line.rect.width, 150), y: window.minY + line.rect.midY)
        guard let region = QuestionLocator.locate(in: image, window: window, at: tap, known: nil, wantsFigure: false, accurate: true),
              let picture = region.picture else { return nil }
        return Crop(picture: picture, text: region.text, label: region.label, hasFigure: region.hasFigure, frame: region.frame, figureBoxes: region.figureBoxes)
    }

    // MARK: Solve

    @MainActor
    private static func solveItem(_ item: Item, crop: Crop, out: URL) async -> Record {
        let before = OpenRouterClient.spentThisRun
        let start = Date()
        let found = ScreenQuestion(
            text: crop.text, frame: crop.frame, appName: "Eval", bundleID: nil, hasImage: crop.hasFigure, method: "region"
        )
        QuestionTranscription.request(for: [crop.picture])
        let session = QuestionSession(question: ExamQuestion(screen: found), images: [crop.picture], timing: nil, isPicture: crop.hasFigure)
        session.load()
        var waited = 0.0
        while waited < 300 {
            try? await Task.sleep(for: .milliseconds(250))
            waited += 0.25
            if case .loading = session.state { continue }
            if session.isConfirming { continue }
            break
        }
        var state = "ready"
        switch session.state {
        case .loading: state = "timeout"
        case .needsKey: state = "needsKey"
        case .failed(let message): state = "failed: \(message)"
        case .ready: break
        }
        var dropped: [String] = []
        if let part = session.part, let image = NSImage(data: crop.picture) {
            dropped = render(part: part, crop: image, ocrText: crop.text, statement: session.statementText, name: item.name, out: out)
        }
        var note = "no transcription"
        if let found = session.solution?.question {
            let agrees = found.agrees(withReading: crop.text)
            note = "blocks \(found.blocks.count) usable \(found.isUsable) agreesWithOCR \(agrees)"
            writeTypeset(found, crop: crop, name: item.name, out: out)
            if let data = try? JSONEncoder().encode(found.blocks), let text = String(data: data, encoding: .utf8) { note += "\n" + text }
        }
        print("\(item.name): \(note.prefix(60))")
        return Record(
            name: item.name, label: crop.label, cropText: crop.text, hasFigure: crop.hasFigure,
            seconds: Date().timeIntervalSince(start), cost: OpenRouterClient.spentThisRun - before,
            model: session.firstModel, state: state, solution: session.solution, droppedHighlights: dropped, transcription: note
        )
    }

    /// The transcription typeset as the panel draws it (white ink), on the panel's dark ground.
    @MainActor
    static func writeTypeset(_ found: QuestionTranscription, crop: Crop, name: String, out: URL) {
        guard let typeset = RenderedQuestion.make(
            found, picture: crop.picture, detected: crop.figureBoxes, width: min(max(crop.frame.width, 380), 720),
            pictureWidth: crop.frame.width, fontSize: 18
        ) else { print("\(name): renderer returned nil"); return }
        let size = typeset.image.size
        let pad: CGFloat = 24, scale: CGFloat = 2
        let image = NSImage(size: CGSize(width: size.width + 2 * pad, height: size.height + 2 * pad), flipped: false) { rect in
            NSColor(white: 0.12, alpha: 1).setFill()
            rect.fill()
            typeset.image.draw(in: CGRect(x: pad, y: pad, width: size.width, height: size.height))
            return true
        }
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(image.size.width * scale), pixelsHigh: Int(image.size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let graphics = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        image.draw(in: CGRect(origin: .zero, size: CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)))
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("\(name)-typeset.png"))
    }

    // MARK: Drawing

    /// One PNG per step: the crop with the step's focus and highlights drawn on it, and
    /// under it the step's title, what the mascot says and the highlights. Returns the
    /// highlights the app would drop (not in the statement) or that the crop doesn't show.
    @MainActor
    private static func render(part: ProblemSolution.Part, crop: NSImage, ocrText: String, statement: String, name: String, out: URL) -> [String] {
        guard let cg = crop.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
        let words = recognizedWords(in: cg)
        var problems: [String] = []
        let cards = part.cards ?? []
        for (index, card) in cards.enumerated() {
            let marks = part.stepMarks.indices.contains(index) ? part.stepMarks[index] : []
            let highlights = card.highlight ?? []
            var verified: [(String, [CGRect])] = []
            for quote in marks {
                let inStatement = !StatementQuotes.ranges(of: StatementQuotes.key(quote), in: statement).isEmpty
                let rects = words.rects(of: quote)
                if !inStatement { problems.append("step \(index + 1): not in statement: \(quote)") }
                else if rects.isEmpty { problems.append("step \(index + 1): not found on crop: \(quote)") }
                if inStatement { verified.append((quote, rects)) }
            }
            if let png = stepImage(index: index, count: cards.count, card: card, crop: cg, highlights: verified, isHighlight: Set(highlights.map(StatementQuotes.key))) {
                try? png.write(to: out.appendingPathComponent(String(format: "%@-step%02d.png", name, index + 1)))
            }
        }
        return problems
    }

    private struct Words {
        var text: String
        /// For each character of `text`: the observation and the string index it came from.
        var origin: [(VNRecognizedTextObservation, VNRecognizedText, String.Index)?]

        /// Image-normalised (origin top-left) boxes of `quote`, per line it spans.
        func rects(of quote: String) -> [CGRect] {
            let ranges = StatementQuotes.ranges(of: StatementQuotes.key(quote), in: text)
            guard let range = ranges.first, let swiftRange = Range(range, in: text) else { return [] }
            var perObservation: [ObjectIdentifier: (VNRecognizedText, Range<String.Index>)] = [:]
            var order: [ObjectIdentifier] = []
            var position = text.distance(from: text.startIndex, to: swiftRange.lowerBound)
            for _ in text[swiftRange] {
                defer { position += 1 }
                guard position < origin.count, let entry = origin[position] else { continue }
                let id = ObjectIdentifier(entry.0)
                let next = entry.2
                if var existing = perObservation[id] {
                    existing.1 = existing.1.lowerBound..<entry.1.string.index(after: next)
                    perObservation[id] = existing
                } else {
                    perObservation[id] = (entry.1, next..<entry.1.string.index(after: next))
                    order.append(id)
                }
            }
            return order.compactMap { id in
                guard let (candidate, span) = perObservation[id], let box = try? candidate.boundingBox(for: span) else { return nil }
                let b = box.boundingBox
                return CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height)
            }
        }
    }

    private static func recognizedWords(in image: CGImage) -> Words {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["pt-PT", "en-US"]
        try? VNImageRequestHandler(cgImage: image).perform([request])
        var text = ""
        var origin: [(VNRecognizedTextObservation, VNRecognizedText, String.Index)?] = []
        let observations = (request.results ?? []).sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            for index in candidate.string.indices {
                text.append(candidate.string[index])
                origin.append((observation, candidate, index))
            }
            text.append("\n")
            origin.append(nil)
        }
        return Words(text: text, origin: origin)
    }

    private static let accent = NSColor(srgbRed: 0.04, green: 0.52, blue: 1, alpha: 1)

    private static func stepImage(
        index: Int, count: Int, card: ProblemSolution.Card, crop: CGImage,
        highlights: [(String, [CGRect])], isHighlight: Set<String>
    ) -> Data? {
        let w = CGFloat(crop.width), h = CGFloat(crop.height)
        let panelHeight: CGFloat = 330
        let total = CGSize(width: w, height: h + panelHeight)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(total.width), pixelsHigh: Int(total.height), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let graphics = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        defer { NSGraphicsContext.restoreGraphicsState() }
        let ctx = graphics.cgContext
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(origin: .zero, size: total))
        // Drawing space: origin top-left for the crop and its marks.
        ctx.saveGState()
        ctx.translateBy(x: 0, y: total.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: h)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
        ctx.setStrokeColor(accent.cgColor)
        ctx.setFillColor(accent.cgColor)
        ctx.setLineCap(.round)
        for (_, rects) in highlights {
            for r in rects {
                let rect = CGRect(x: r.minX * w, y: r.minY * h, width: r.width * w, height: r.height * h)
                ctx.setLineWidth(5)
                ctx.move(to: CGPoint(x: rect.minX, y: rect.maxY + 4))
                ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY + 4))
                ctx.strokePath()
            }
        }
        if let focus = card.focus, let region = StepFocusGeometry.rect(focus, in: CGSize(width: w, height: h)) {
            // The honest box the model gave, thin, and the mark the app draws over it.
            ctx.setLineWidth(3)
            ctx.setLineDash(phase: 0, lengths: [10, 6])
            ctx.stroke(region)
            ctx.setLineDash(phase: 0, lengths: [])
            ctx.setLineWidth(6)
            if StepFocusGeometry.isArrow(focus) {
                let fromAbove = region.minY > h - region.maxY
                let tail = CGPoint(x: region.midX - 70, y: fromAbove ? region.minY - 80 : region.maxY + 80)
                let tip = CGPoint(x: region.midX, y: region.midY)
                ctx.move(to: tail)
                ctx.addLine(to: tip)
                ctx.strokePath()
                let angle = atan2(tip.y - tail.y, tip.x - tail.x)
                for side in [-1.0, 1.0] {
                    let wing = angle + .pi + side * 0.45
                    ctx.move(to: tip)
                    ctx.addLine(to: CGPoint(x: tip.x + cos(wing) * 26, y: tip.y + sin(wing) * 26))
                    ctx.strokePath()
                }
            } else {
                ctx.strokeEllipse(in: region.insetBy(dx: -14, dy: -14))
            }
            if let note = focus.note, !note.isEmpty {
                let label = NSAttributedString(string: " \(note) ", attributes: [
                    .font: NSFont.systemFont(ofSize: 26, weight: .semibold), .foregroundColor: NSColor.white, .backgroundColor: accent,
                ])
                ctx.saveGState()
                ctx.translateBy(x: 0, y: h)
                ctx.scaleBy(x: 1, y: -1)
                label.draw(at: CGPoint(x: min(max(region.minX, 8), w - label.size().width - 8), y: min(max(h - region.minY + 18, 8), h - 40)))
                ctx.restoreGState()
            }
        }
        ctx.restoreGState()
        // Caption panel (normal AppKit coordinates, origin bottom-left).
        let focusLine: String
        if let focus = card.focus {
            focusLine = String(format: "focus: x %.2f y %.2f w %.2f h %.2f · %@ · “%@” · on %@", focus.x, focus.y, focus.w, focus.h, focus.mark ?? "circle", focus.note ?? "", focus.on ?? "question")
        } else {
            focusLine = "focus: none"
        }
        let highlightLine = "highlight: " + ((card.highlight ?? []).isEmpty ? "none" : (card.highlight ?? []).map { "“\($0)”" }.joined(separator: " · "))
            + "   quotes: " + ((card.quotes ?? []).isEmpty ? "none" : (card.quotes ?? []).map { "“\($0)”" }.joined(separator: " · "))
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        let body = NSMutableAttributedString()
        body.append(NSAttributedString(string: "Step \(index + 1)/\(count) — \(card.title)\n", attributes: [.font: NSFont.systemFont(ofSize: 30, weight: .bold), .paragraphStyle: paragraph]))
        body.append(NSAttributedString(string: "SAY: \(card.say ?? "(none)")\n", attributes: [.font: NSFont.systemFont(ofSize: 25), .paragraphStyle: paragraph]))
        body.append(NSAttributedString(string: "\(highlightLine)\n\(focusLine)", attributes: [.font: NSFont.monospacedSystemFont(ofSize: 20, weight: .regular), .foregroundColor: NSColor.darkGray, .paragraphStyle: paragraph]))
        body.draw(with: CGRect(x: 24, y: 10, width: w - 48, height: panelHeight - 20), options: [.usesLineFragmentOrigin])
        return rep.representation(using: .png, properties: [:])
    }
}
#endif
