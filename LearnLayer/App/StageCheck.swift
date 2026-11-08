//
//  StageCheck.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit
import SwiftUI

/// Debug-only: the question stage with written-out solutions (no model
/// call), drawn at a few window sizes and at every step, as PNGs in the
/// temporary folder's StageCheck. Launch with `-stageCheck`.
@MainActor
enum StageCheck {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-stageCheck") }
    nonisolated(unsafe) static var isRunning = false
    /// The lifted question's body text as last drawn, in points.
    nonisolated(unsafe) static var lastQuestionPointSize: CGFloat = 0

    struct Sample {
        let name: String
        let question: String
        let solution: ProblemSolution
        var illustration: Illustration?
        /// The question as the reader finds it on a real page, lifted from its ink.
        var exam: ExamQuestion?
        var page: PDFPage?
    }

    @MainActor
    static func run() {
        isRunning = true
        let output = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("StageCheck")
        try? FileManager.default.removeItem(at: output)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for sample in samples where isWanted(sample.name) {
            for table in sample.solution.parts.compactMap(\.signTable) {
                print("\(sample.name) sign table problems: \(table.problems())")
                // The same table with one sign wrong must be caught.
                var wrong = table
                if let last = wrong.rows.indices.last { wrong.rows[last].cells[3] = "−" }
                print("\(sample.name) with a wrong sign: \(wrong.problems())")
            }
            solutionSnapshots(sample, lines: [], to: output)
        }
        textSamples(to: output)
        print("StageCheck: \(output.path)")
        DebugExit.finish()
    }

    /// Saved answers, from `<-evalDir>/stagecheck/*.json` (kept with the exam
    /// papers, never in the repository), or the folder after `-stageSamples`:
    /// each names a paper and the pages whose text is the passage, so the
    /// quotes are looked for in the real PDF. A text answer is drawn at each
    /// moment of its sequence, any other at each step.
    private static func textSamples(to output: URL) {
        struct TextSample: Decodable {
            let name: String
            let pdf: String
            let pages: [Int]
            let question: String
            let solution: ProblemSolution
            var illustration: Illustration?
            /// With these, the question is lifted from the PDF's own ink.
            var label: String?
            var questionPage: Int?
        }
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-evalDir"), index + 1 < arguments.count else { return }
        let folder = URL(fileURLWithPath: arguments[index + 1])
        let samples = arguments.firstIndex(of: "-stageSamples").flatMap { $0 + 1 < arguments.count ? URL(fileURLWithPath: arguments[$0 + 1]) : nil }
            ?? folder.appendingPathComponent("stagecheck")
        let files = (try? FileManager.default.contentsOfDirectory(at: samples, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard isWanted(file.deletingPathExtension().lastPathComponent), let data = try? Data(contentsOf: file) else { continue }
            let sample: TextSample
            do { sample = try JSONDecoder().decode(TextSample.self, from: data) } catch {
                print("\(file.lastPathComponent): \(error)")
                continue
            }
            guard let document = PDFDocument(url: folder.appendingPathComponent(sample.pdf)) else { continue }
            let lines = Passage.lines(of: sample.pages.compactMap { document.page(at: $0 - 1) })
            var base = Sample(name: sample.name, question: sample.question, solution: sample.solution)
            if let label = sample.label, let number = sample.questionPage, let page = document.page(at: number - 1) {
                base.page = page
                base.exam = QuestionDetector.questions(on: page).first { $0.label == label }
                if base.exam == nil { print("\(sample.name): no question \(label) found on page \(number)") }
            }
            guard let count = sample.solution.parts.first?.evidence?.count else {
                for table in sample.solution.parts.compactMap(\.signTable) {
                    print("\(sample.name) sign table problems: \(table.problems()), realigned: \(table.realigned().problems())")
                }
                for part in sample.solution.parts {
                    // The app's own figures: kept when they check out, dropped when a value is wrong.
                    if let space = part.space {
                        var wrong = space
                        let shifted = (space.plane?.point ?? []).map { $0 + 1 }
                        wrong.plane?.point = shifted
                        wrong.line?.direction = [1, 2, 0]
                        let checked = space.validated(), broken = wrong.validated()
                        print("\(sample.name) \(part.label) space: line \(checked?.line != nil), plane \(checked?.plane != nil); wrong ones kept: line \(broken?.line != nil), plane \(broken?.plane != nil)")
                    }
                    if let complex = part.complex {
                        var wrong = complex
                        wrong.resultArgument = complex.argument
                        print("\(sample.name) \(part.label) complex: power checks \(complex.checkedPower != nil); with a wrong argument \(wrong.checkedPower != nil)")
                    }
                    print("\(sample.name) \(part.label) topic: \(FigureTopic.of(questionText: sample.question, part: part)?.rawValue ?? "none") (rules: \(FigureTopic.detect(in: sample.question)?.rawValue ?? "none"))")
                }
                var withDrawing = base
                withDrawing.illustration = sample.illustration
                solutionSnapshots(withDrawing, lines: lines, to: output)
                streamSnapshots(base, lines: lines, to: output)
                continue
            }
            streamSnapshots(base, lines: lines, to: output)
            let moments: [(String, EvidenceAnswerView.Moment)] = [
                ("a-passage", .init(marked: 0, marking: 0, flown: 0, showsAnswer: false)),
                ("b-marking", .init(marked: 0, marking: 0.55, flown: 0, showsAnswer: false)),
                ("c-marked", .init(marked: 1, marking: 0, flown: 0, showsAnswer: false)),
                ("d-flown", .init(marked: 2, marking: 0.4, flown: 1, showsAnswer: false)),
                ("e-points", .init(marked: count, marking: 0, flown: count, showsAnswer: false)),
                ("f-answer", .init(marked: count, marking: 0, flown: count, showsAnswer: true)),
            ]
            for size in [CGSize(width: 1440, height: 900), CGSize(width: 1100, height: 800), CGSize(width: 480, height: 360)] {
                for (name, moment) in moments {
                    let session = QuestionSession(question: question(base), passageLines: lines)
                    session.debugShow(sample.solution)
                    session.choose(.solution)
                    session.frozenMoment = moment
                    if name == "a-passage", size.width == 1440 {
                        let found = session.evidenceAnswer?.located.map(\.index) ?? []
                        print("\(sample.name): quotes found \(found) of \(count); chunks \(session.evidenceAnswer?.chunks.map { $0.markers.map(\.number) } ?? [])")
                    }
                    snapshot(session: session, sample: base, size: size,
                             to: output.appendingPathComponent("\(sample.name)-\(Int(size.width))-\(name).png"))
                }
            }
        }
    }

    /// The solution while it streams, cut where a reply written in the
    /// prompt's order would be: nothing yet, the first quote, two quotes and
    /// their points, the answer complete.
    private static func streamSnapshots(_ sample: Sample, lines: [PassageLine], to output: URL) {
        guard let data = try? JSONEncoder().encode(sample.solution), let object = try? JSONSerialization.jsonObject(with: data) else { return }
        let json = ordered(object)
        func after(_ key: String, occurrence: Int) -> String.Index? {
            var from = json.startIndex
            var found: Range<String.Index>?
            for _ in 0..<occurrence {
                guard let range = json.range(of: "\"\(key)\":", range: from..<json.endIndex) else { return nil }
                found = range
                from = range.upperBound
            }
            // The end of that value's string.
            guard let start = found?.upperBound, let open = json[start...].firstIndex(of: "\"") else { return nil }
            var index = json.index(after: open), escaped = false
            while index < json.endIndex {
                if escaped { escaped = false } else if json[index] == "\\" { escaped = true } else if json[index] == "\"" { return json.index(after: index) }
                index = json.index(after: index)
            }
            return nil
        }
        let cuts: [(String, String.Index?)] = [
            ("s0-waiting", json.startIndex),
            ("s1-first-quote", after("quote", occurrence: 1)),
            ("s2-two-points", after("point", occurrence: 2)),
            ("s3-answer", after("answerLatex", occurrence: 1) ?? after("text", occurrence: 1)),
        ]
        for size in [CGSize(width: 1440, height: 900), CGSize(width: 1100, height: 800)] {
            for (name, cut) in cuts {
                guard let cut else { continue }
                let session = QuestionSession(question: question(sample), passageLines: lines)
                session.choose(.solution)
                session.debugStream(String(json[..<cut]))
                snapshot(session: session, sample: sample, size: size,
                         to: output.appendingPathComponent("\(sample.name)-\(Int(size.width))-\(name).png"))
            }
        }
    }

    /// JSON with its keys in the order the prompt asks the reply to be written.
    private static func ordered(_ value: Any) -> String {
        let order = ["subject", "figure", "parts", "label", "topic", "figureTopic", "asks", "evidence", "quote", "source", "point", "why",
                     "paragraphs", "answer", "text", "answerLatex", "cards"]
        if let dictionary = value as? [String: Any] {
            let keys = dictionary.keys.sorted { (order.firstIndex(of: $0) ?? 99, $0) < (order.firstIndex(of: $1) ?? 99, $1) }
            return "{" + keys.map { ordered($0) + ": " + ordered(dictionary[$0]!) }.joined(separator: ", ") + "}"
        }
        if let array = value as? [Any] { return "[" + array.map(ordered).joined(separator: ", ") + "]" }
        let data = (try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])) ?? Data("null".utf8)
        return String(data: data, encoding: .utf8) ?? "null"
    }

    /// `-stageOnly a,b`: only the samples whose names contain one of these.
    private static func isWanted(_ name: String) -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-stageOnly"), index + 1 < arguments.count else { return true }
        return arguments[index + 1].split(separator: ",").contains { name.contains($0) }
    }

    /// The whole solution, then with each step picked, at each window size;
    /// whether it fits (whole, scaled down, or only scrolled) is printed.
    private static func solutionSnapshots(_ sample: Sample, lines: [PassageLine], to output: URL) {
        // The MacBook's screen and a 1440p monitor's too (`StageScale`).
        for size in [
            CGSize(width: 1440, height: 900), CGSize(width: 1370, height: 830), CGSize(width: 1100, height: 800), CGSize(width: 480, height: 360),
            CGSize(width: 1470, height: 956), CGSize(width: 2560, height: 1440),
        ] {
            // Before the solution: the question at its reading size.
            let reading = QuestionSession(question: question(sample), passageLines: lines)
            reading.debugShow(sample.solution, illustration: sample.illustration)
            snapshot(session: reading, sample: sample, size: size,
                     to: output.appendingPathComponent("\(sample.name)-\(Int(size.width))-choices.png"))
            let readingSize = lastQuestionPointSize
            let session = QuestionSession(question: question(sample), passageLines: lines)
            session.debugShow(sample.solution, illustration: sample.illustration)
            session.choose(.solution)
            var fits: [String] = []
            // Asked for at the stage's scale (`StageScale`): larger on a big screen.
            let nominalAnswer: CGFloat = (session.part?.answerLatex.map { LatexText.isProse($0) ? 17.25 : 23 } ?? 17) * StageScale.factor(height: size.height)
            var renderedAnswer = nominalAnswer
            // A short window may shrink the panel by a few percent instead of scrolling.
            let floor: CGFloat = Stage.isCompact(size) ? CGFloat(PanelFit.compactFloor) : 1
            for picked in [nil] + Array(0..<session.totalSteps).map(Optional.some) {
                if let picked { session.select(step: picked) }
                FitReport.last = nil
                RenderedMath.reset()
                snapshot(session: session, sample: sample, size: size,
                         to: output.appendingPathComponent("\(sample.name)-\(Int(size.width))-\(picked.map { "step\($0 + 1)" } ?? "all").png"))
                fits.append(FitReport.describe(floor: floor))
                let drawn = nominalAnswer * RenderedMath.scale * FitReport.panelScale(floor: floor)
                renderedAnswer = min(renderedAnswer, drawn)
            }
            // The size on screen: the nominal point size times how far the
            // formula was squeezed to the column and how far the panel scaled.
            let question = lastQuestionPointSize
            let answerClause = abs(renderedAnswer - nominalAnswer) < 0.4
                ? String(format: "%.1f pt", renderedAnswer)
                : String(format: "%.1f pt rendered (nominal %.1f)", renderedAnswer, nominalAnswer)
            print(String(format: "%@ %d×%d: question %.1f pt reading, %.1f pt with the solution; answer %@ (%@); %@",
                         sample.name, Int(size.width), Int(size.height), readingSize, question, answerClause,
                         renderedAnswer >= 1.15 * question ? "≥ 1.15× question" : "TOO SMALL", fits.joined(separator: ", ")))
        }
    }

    private static func question(_ sample: Sample) -> ExamQuestion {
        if let exam = sample.exam { return exam }
        let label = sample.solution.parts.first?.label ?? "1"
        return ExamQuestion(
            label: label, group: String(label.prefix { $0 != "." }), pageIndex: 0, labelBounds: .zero,
            bounds: CGRect(x: 0, y: 0, width: 500, height: 80), text: sample.question, groupText: sample.question,
            groupLabels: [label]
        )
    }

    static func snapshot(session: QuestionSession, sample: Sample, size: CGSize, to url: URL) {
        snapshot(session: session, question: sample.question, exam: sample.exam, page: sample.page, size: size, to: url)
    }

    /// PNG bytes copied while the renderer still owns the image. The CGImage
    /// ImageRenderer hands back is not safe to use after the next pool drain.
    @MainActor
    static func png(of view: some View, scale: CGFloat = 2) -> Data? {
        autoreleasepool { () -> Data? in
            let renderer = ImageRenderer(content: view)
            renderer.scale = scale
            guard let image = renderer.cgImage else { return nil }
            let width = image.width
            let height = image.height
            guard width > 0, height > 0 else { return nil }
            let space = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            guard let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            guard let copy = context.makeImage() else { return nil }
            return NSBitmapImageRep(cgImage: copy).representation(using: .png, properties: [:])
        }
    }

    /// The question is lifted from the PDF's ink when its page is given (as
    /// the reader shows it at 130 %), else written out.
    @MainActor
    static func snapshot(
        session: QuestionSession, question: String, exam: ExamQuestion? = nil, page: PDFPage? = nil, size: CGSize, to url: URL,
        pose: ((LessonSource) -> Void)? = nil, settlePasses: Int = 6, viaRenderer: Bool = false
    ) {
        let png: Data? = autoreleasepool { () -> Data? in
        var active: ActiveQuestion
        if let exam, let page {
            let zoom: CGFloat = 1.3
            let block = Equation(page: page, pageIndex: exam.pageIndex, bounds: exam.bounds, text: exam.text, context: "")
            active = ActiveQuestion(session: session, sourceFrame: CGRect(x: 40, y: 200, width: exam.bounds.width * zoom, height: exam.bounds.height * zoom),
                                    block: block, backdrop: NSImage(size: size))
            if let bounds = exam.statementBounds {
                active.statement = exam.statement(on: page)
                active.statementFrame = CGRect(x: 40, y: 40, width: bounds.width * zoom, height: bounds.height * zoom)
            }
        } else {
            // Set as the screen would set it: larger on a big one.
            let scale = StageScale.factor(height: size.height)
            let inkWidth = min(640 * scale, size.width - 80)
            let ink = WrittenInk.image(of: question, width: inkWidth, fontSize: 17 * scale)
            active = ActiveQuestion(session: session, sourceFrame: CGRect(origin: CGPoint(x: 40, y: 40), size: ink.size), ink: ink)
            active.inkBodySize = 17 * scale
        }
        pose?(LessonSource(active: active, fallbackText: question))
        let view = QuestionOverlay(active: active, isClosing: false, onRequestClose: {}, onClosed: {})
            .frame(width: size.width, height: size.height)
            .background(Color(white: 0.12))
        if viaRenderer { return Self.png(of: view) }
        let host = NSHostingView(rootView: view)
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // A few passes, so measured heights settle. `run(until:)` from
        // applicationDidFinishLaunching never returns; this loop is bounded
        // and only runs after launch has returned to the main run loop.
        for _ in 0..<settlePasses {
            host.layoutSubtreeIfNeeded()
            // Never pump RunLoop.main from @MainActor code: Release builds can deadlock at 0% CPU.
            Thread.sleep(forTimeInterval: 0.12)
            host.layoutSubtreeIfNeeded()
        }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = rep.representation(using: .png, properties: [:])
        window.contentView = nil
        window.isReleasedWhenClosed = false
        window.orderOut(nil)
        window.close()
        return data
        }
        if let png { try? png.write(to: url) }
    }

    // MARK: Written-out solutions

    private static func decode(_ json: String) -> ProblemSolution {
        do {
            return try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        } catch {
            fatalError("StageCheck sample: \(error)")
        }
    }

    static var samples: [Sample] {
        let continuity = decode(#"""
        {"subject": "Matemática A", "drawing": false, "needsFigure": false, "checks": [], "parts": [{
          "label": "2.1", "topic": "Continuidade", "asks": "Averiguar se f é contínua em x = 3.",
          "hint": "Compare os limites laterais com f(3).", "steps": [], "uses": [],
          "answer": {"text": "f não é contínua em x = 3: lim(x→3⁻) f = −9/2 e lim(x→3⁺) f = 1/6.", "expression": null},
          "answerLatex": "\\text{f não é contínua em } x=3",
          "continuity": {"point": 3, "pointText": "3", "left": "4 - exp(3-x)*(x+1) - x^2/2", "right": "(exp(x-3)-1)/(x^2-9)", "value": -4.5, "closedSide": "left"},
          "cards": [
            {"title": "O que é preciso mostrar", "note": "f é contínua em x = 3 se os limites laterais existirem, forem iguais e coincidirem com f(3).", "latex": "\\lim_{x\\to3^-}f(x)=\\lim_{x\\to3^+}f(x)=f(3)"},
            {"title": "Valor no ponto", "note": "Para x ≤ 3 a função é dada pelo primeiro ramo, por isso f(3) calcula-se nele.", "latex": "f(3)=4-e^{0}\\cdot 4-\\tfrac{9}{2}=-\\tfrac92"},
            {"title": "Limite à esquerda", "note": "À esquerda de 3 vale o mesmo ramo, que é contínuo (soma e produto de funções contínuas), logo o limite é f(3).", "latex": "\\lim_{x\\to3^-}f(x)=f(3)=-\\tfrac92"},
            {"title": "Limite à direita", "note": "À direita surge 0/0: fatoriza-se x² − 9 e usa-se o limite notável (eʸ − 1)/y → 1, com y = x − 3.", "latex": "\\lim_{x\\to3^+}\\frac{e^{x-3}-1}{(x-3)(x+3)}=1\\cdot\\frac16=\\frac16"},
            {"title": "Conclusão", "note": "Os limites laterais são diferentes, logo não existe limite em x = 3 e f não é contínua nesse ponto.", "latex": "-\\tfrac92\\neq\\tfrac16"}
          ]}]}
        """#)
        let monotony = decode(#"""
        {"subject": "Matemática A", "drawing": false, "needsFigure": false, "checks": [], "parts": [{
          "label": "2.2", "topic": "Monotonia e extremos", "asks": "Estudar f em ]−∞, 3] quanto à monotonia e aos extremos relativos.",
          "hint": "Derive o primeiro ramo e estude o sinal de f'.", "steps": [], "uses": [],
          "answer": {"text": "f é decrescente em ]−∞, 0] e crescente em [0, 3]; mínimo relativo f(0) = 4 − e³ e máximo relativo f(3) = −9/2.", "expression": null},
          "answerLatex": "\\text{decrescente em }]-\\infty,0],\\ \\text{crescente em }[0,3];\\ \\min f=f(0)=4-e^3",
          "signTable": {"variable": "x",
            "points": [{"text": "−∞", "value": null}, {"text": "0", "value": 0}, {"text": "3", "value": 3}],
            "rows": [
              {"name": "x", "expression": "x", "cells": ["", "−", "0", "+", "+"]},
              {"name": "e^{3−x} − 1", "expression": "exp(3-x)-1", "cells": ["", "+", "+", "+", "0"]},
              {"name": "f'(x)", "expression": "x*(exp(3-x)-1)", "cells": ["", "−", "0", "+", "0"]}],
            "variation": {"name": "f", "expression": null, "cells": ["", "↘", "4 − e³", "↗", "−9/2"]}},
          "cards": [
            {"title": "Derivar o ramo", "note": "Em ]−∞, 3] f é dada pelo primeiro ramo; deriva-se com a regra do produto.", "latex": "f'(x)=e^{3-x}(x+1)-e^{3-x}-x=x\\left(e^{3-x}-1\\right)"},
            {"title": "Zeros da derivada", "note": "Um produto anula-se quando um dos fatores se anula.", "latex": "f'(x)=0\\iff x=0\\ \\vee\\ e^{3-x}=1\\iff x=0\\ \\vee\\ x=3"},
            {"title": "Sinal de cada fator", "note": "Para x < 3, 3 − x > 0, logo e^{3−x} > 1 e o segundo fator é positivo; o sinal de f' é o de x.", "latex": ""},
            {"title": "Monotonia", "note": "f' < 0 em ]−∞, 0[ e f' > 0 em ]0, 3[: f decresce e depois cresce, como mostra o quadro.", "latex": ""},
            {"title": "Extremos", "note": "Em x = 0 a derivada muda de sinal de − para +, por isso há um mínimo relativo.", "latex": "f(0)=4-e^{3}\\cdot1-0=4-e^3"}
          ]}]}
        """#)
        let data = decode(#"""
        {"subject": "Física", "drawing": true, "needsFigure": false, "checks": [], "parts": [{
          "label": "8.1", "topic": "Movimento num plano inclinado", "asks": "Determinar g a partir da reta de ajuste.",
          "hint": "Num plano sem atrito a = g·h/L, e d = ½·a·t² com t = 1,0 s.", "steps": [], "uses": [],
          "answer": {"text": "g ≈ 9,1 m s⁻²", "expression": null}, "answerLatex": "g\\approx 9{,}1\\ \\text{m s}^{-2}",
          "cards": [
            {"title": "Aceleração na tábua", "note": "Sem atrito, a resultante é a componente do peso ao longo da tábua, P sen θ, e sen θ = h/1,50.", "latex": "a=g\\sin\\theta=g\\,\\frac{h}{1{,}50}"},
            {"title": "Distância em 1,0 s", "note": "A esfera parte do repouso com aceleração constante, logo d = ½ a t².", "latex": "d=\\tfrac12\\,a\\,(1{,}0)^2=\\frac{g}{2}\\cdot\\frac{h}{1{,}50}"},
            {"title": "Reta de ajuste", "note": "O declive do gráfico de d em função de h/1,50 é g/2; a calculadora dá a reta de ajuste.", "latex": "d=4{,}53\\,\\frac{h}{1{,}50}"},
            {"title": "Valor de g", "note": "Igualando o declive a g/2.", "latex": "\\frac{g}{2}=4{,}53\\Rightarrow g=9{,}1\\ \\text{m s}^{-2}"}
          ]}]}
        """#)
        let fit = Illustration(
            title: "d em função de h/1,50", width: 10, height: 6, duration: nil, parameters: [], elements: [],
            template: try? JSONDecoder().decode(IllustrationTemplate.self, from: Data(#"""
            {"kind": "series", "points": [{"x": 0.10, "y": 0.47}, {"x": 0.13, "y": 0.59}, {"x": 0.18, "y": 0.77}, {"x": 0.25, "y": 1.16}, {"x": 0.31, "y": 1.40}],
             "xName": "h/1,50", "yName": "d", "yUnit": "m", "connect": false, "fit": "linear"}
            """#.utf8))
        ).compilingTemplate(language: "Portuguese (Portugal)")
        // The notes the live 2.3 answer wrote, and the 4.1 figure a live reply
        // sent with only D, H and G of the box.
        let bolzano = decode(#"""
        {"subject": "Matemática A", "drawing": false, "needsFigure": false, "checks": [], "parts": [{
          "label": "2.3", "topic": "Teorema de Bolzano", "asks": "Mostrar que existe um ponto do gráfico de f, com abcissa em ]−1, 0[, cuja ordenada é simétrica da abcissa.",
          "hint": "Escreva a condição como um zero de uma função.", "steps": [], "uses": [],
          "answer": {"text": "Pelo teorema de Bolzano, g(x) = f(x) + x tem um zero em ]−1, 0[, logo f(x) = −x para algum x desse intervalo.", "expression": null},
          "answerLatex": "\\exists\\, c\\in\\,]-1,0[:\\ f(c)=-c",
          "cards": [
            {"title": "A condição", "note": "A ordenada ser simétrica da abcissa significa f(x) = −x. Define-se g(x) = f(x) + x e procura-se um zero de g em ]−1, 0[.", "latex": "g(x)=4-e^{3-x}(x+1)-\\frac{x^2}{2}+x"},
            {"title": "Continuidade", "note": "g é contínua em [−1, 0], por ser a soma de funções contínuas.", "latex": "g(-1)=\\frac{5}{2}>0"},
            {"title": "Sinal em 0", "note": "Usa-se e³ > 4 (e³ ≈ 20,09), pois e > 2.", "latex": "g(0)=4-e^{3}<0"},
            {"title": "Conclusão", "note": "Como g(0) < 0 < g(−1), o teorema de Bolzano garante um zero de g em ]−1, 0[.", "latex": "g(c)=0"}
          ]}]}
        """#)
        let box = decode(#"""
        {"subject": "Matemática A", "drawing": false, "needsFigure": false, "checks": [], "parts": [{
          "label": "4.1", "topic": "Geometria no espaço", "asks": "Escolher a equação do plano perpendicular à reta DH que passa em G.",
          "hint": "O vetor diretor de DH é um vetor normal ao plano.", "steps": [], "uses": [],
          "answer": {"text": "(B) x + 3y − 33 = 0", "expression": null},
          "answerLatex": "x+3y-33=0",
          "space": {"points": [{"name": "D", "x": 3, "y": 0, "z": 4}, {"name": "H", "x": 6, "y": 9, "z": 4}, {"name": "G", "x": 6, "y": 9, "z": 0}],
                    "line": {"point": [2, -3, 4], "direction": [1, 3, 0], "through": ["D", "H"]},
                    "plane": {"normal": [1, 3, 0], "point": [6, 9, 0], "through": ["G"], "step": 2}},
          "cards": [
            {"title": "Vetor normal", "note": "O plano é perpendicular a DH, por isso o vetor diretor (1, 3, 0) é normal ao plano.", "latex": "x+3y+d=0"},
            {"title": "Passa em G", "note": "Substituindo G(6, 9, 0) obtém-se 6 + 27 + d = 0, logo d = −33.", "latex": "x+3y-33=0"},
            {"title": "Opção", "note": "É a equação da opção (B).", "latex": "\\text{(B)}"}
          ]}]}
        """#)
        return [
            Sample(name: "mat-2.3", question: "2.3. Mostre que existe, pelo menos, um ponto do gráfico da função f, de abcissa pertencente ao intervalo ]−1, 0[, cuja ordenada é simétrica da abcissa.", solution: bolzano),
            Sample(name: "mat-4.1", question: "4. Na Figura 2, está representado, em referencial o.n. Oxyz, o paralelepípedo retângulo [ABCDEFGH]. O ponto A pertence ao eixo Ox, o ponto B pertence ao eixo Oy, C(0, 6, 4) e G(6, 9, 0). A reta DH é definida por (x, y, z) = (2, −3, 4) + k(1, 3, 0), k ∈ ℝ.\n4.1. Qual das equações seguintes define o plano perpendicular à reta DH e que passa no ponto G?\n(A) 3x − y − 9 = 0   (B) x + 3y − 33 = 0   (C) 6x − 2y + 27 = 0   (D) 2x + 6y + 15 = 0", solution: box),
            Sample(name: "mat-2.1", question: "2.1. Averigue se a função f é contínua em x = 3.", solution: continuity),
            Sample(name: "mat-2.2", question: "2.2. Estude, no intervalo ]−∞, 3], a função f quanto à monotonia e quanto à existência de extremos relativos.", solution: monotony),
            Sample(name: "fqa-8.1", question: "8.1. Determine o módulo da aceleração gravítica nas condições em que Galileu realizou a experiência, a partir da equação da reta de ajuste.", solution: data, illustration: fit),
        ]
    }
}
#endif
