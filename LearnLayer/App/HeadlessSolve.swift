//
//  HeadlessSolve.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit
import SceneKit
import SwiftUI

/// Solves one exam item with no window and writes what the student would see.
/// `-solveHeadless <pdfPath> <label> <outDir>` → outDir/result.json and outDir/figure.png.
/// `-fresh` asks the model again instead of reusing a saved answer (and saves nothing).
/// Same session as `-openQuestion` (reading, solve, figure choice, premade drawing); exits 0, or 1 with `error` set.
enum HeadlessSolve {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-solveHeadless") }

    struct Result: Encodable {
        var pdf = ""
        var label = ""
        var question: String?
        var figureKind: String?
        var figureId: String?
        var premade: PremadeFigure?
        var is3D = false
        var wants3D = false
        var figureTopic: String?
        var illustrationState: String?
        var answer: String?
        var stepTitles: [String] = []
        /// Every part's answer, "label: answer", for questions with several parts.
        var answers: [String] = []
        var model: String?
        var solvedByStrongerModel = false
        var elapsed = 0.0
        var error: String?
    }

    private static let size = CGSize(width: 1200, height: 800)

    /// `-render3DHooks "R1,R2"`: a step's highlight applied to the figure before the picture.
    static var debugHooks: Figure3DStepHooks? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-render3DHooks"), index + 1 < arguments.count else { return nil }
        return Figure3DStepHooks(highlight: arguments[index + 1], assembleUpTo: nil)
    }

    static var rendersOnly: Bool { ProcessInfo.processInfo.arguments.contains("-render3D") }

    /// `-render3D <outDir> name=<premade json> …`: each premade's 3D figure to outDir/name.png,
    /// with no API call; a premade that is not 3D (or fails its checks) is reported, not drawn.
    static func renderOnly() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-render3D"), index + 1 < arguments.count else {
            fputs("render3D: pass -render3D <outDir> name=<premade json> …\n", stderr)
            exit(EXIT_FAILURE)
        }
        let output = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
        var failures = 0
        for entry in arguments[(index + 2)...] where entry.contains("=") {
            let name = String(entry.prefix { $0 != "=" })
            let json = String(entry.dropFirst(name.count + 1))
            let folder = output.appendingPathComponent(name, isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let started = Date()
            guard let premade = try? JSONDecoder().decode(PremadeFigure.self, from: Data(json.utf8)),
                  let spec = Figure3DSpec(premade: premade), render3D(spec, to: folder) else {
                fputs("render3D: \(name): not drawn (2D fallback)\n", stderr)
                failures += 1
                continue
            }
            let target = output.appendingPathComponent("\(name).png")
            try? FileManager.default.removeItem(at: target)
            try? FileManager.default.moveItem(at: folder.appendingPathComponent("figure.png"), to: target)
            try? FileManager.default.removeItem(at: folder)
            print("render3D: \(name) \(Int(Date().timeIntervalSince(started) * 1000)) ms → \(target.path)")
        }
        exit(failures == 0 ? EXIT_SUCCESS : EXIT_FAILURE)
    }

    static func run() async {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-solveHeadless"), index + 3 < arguments.count else {
            fputs("solveHeadless: pass -solveHeadless <pdfPath> <label> <outDir>\n", stderr)
            exit(EXIT_FAILURE)
        }
        let output = URL(fileURLWithPath: arguments[index + 3], isDirectory: true)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var result = Result(pdf: arguments[index + 1], label: arguments[index + 2])
        if arguments.contains("-fresh") { SolutionProvider.bypassCache = true }
        let start = Date()
        func finish(_ error: String? = nil) -> Never {
            result.error = error
            result.elapsed = (Date().timeIntervalSince(start) * 10).rounded() / 10
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try? encoder.encode(result).write(to: output.appendingPathComponent("result.json"))
            if let error {
                fputs("solveHeadless: \(error)\n", stderr)
                exit(EXIT_FAILURE)
            }
            // exit() can hang in the voice and model libraries' teardown: leave at once.
            print("solveHeadless: \(output.path)")
            fflush(stdout)
            fflush(stderr)
            _exit(EXIT_SUCCESS)
        }
        // SwiftUI still makes the home window at launch: nothing is meant to show.
        for window in NSApp.windows { window.orderOut(nil) }

        guard let document = PDFDocument(url: URL(fileURLWithPath: result.pdf)) else { finish("can't open PDF \(result.pdf)") }
        var found: (ExamQuestion, PDFPage)?
        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            if let question = QuestionDetector.questions(on: page).first(where: { $0.label == result.label }) {
                found = (question, page)
                break
            }
        }
        guard let found else { finish("label \(result.label) not found") }
        let (question, page) = found
        result.question = question.text
        result.wants3D = FigureTopic.wants3D(question.figureTopicText)

        // As `ReaderModel.work` builds it, then "Solution" as the student would tap it.
        let pages = QuestionPages.pages(for: question, on: page)
        let session = QuestionSession(
            question: question,
            images: QuestionImageCache.modelImages(for: question, on: page, pages: pages),
            timing: TimingDetector.diagram(on: page, near: question.bounds),
            sendsMaterial: QuestionPages.sendsMaterial(pages, for: question),
            passageLines: Passage.lines(of: pages)
        )
        session.openQuietly()
        session.choose(.solution)
        await waitWhile { if case .loading = session.state { return true }; return false }
        switch session.state {
        case .needsKey: finish("no API credentials (Keychain key or signed-in session)")
        case .failed(let message): finish("solve failed: \(message)")
        default: break
        }
        // The figure is asked for once a part is known: choose again, as the overlay does when it arrives.
        session.choose(.solution)
        await waitWhile { session.isConfirming || session.illustrationState == .loading }
        // A stronger model's answer drops the old drawing: ask for it once more.
        if session.illustration == nil, session.illustrationState == nil {
            session.choose(.solution)
            await waitWhile { session.illustrationState == .loading }
        }

        result.model = session.firstModel
        result.solvedByStrongerModel = session.solvedByStrongerModel
        result.figureTopic = session.figureTopic?.rawValue
        result.illustrationState = session.illustrationState.map { "\($0)" }
        if let part = session.part {
            result.answer = part.answer.text
            result.stepTitles = part.cards.map { $0.map(\.title) } ?? part.steps
        }
        result.answers = session.solution?.parts.map { "\($0.label): \($0.answer.text)" } ?? []
        switch session.solutionFigure {
        case nil:
            result.figureKind = "none"
        case .table(let table):
            result.figureKind = "table"
            write(SignTableView(table: table).padding(24), to: output)
        case .space(let space):
            result.figureKind = "space"
            if Space3DScene(space) != nil {
                result.is3D = true
                guard render3D(Figure3DSpec(id: Figure3DSpec.spaceType, shape: .space(space)), to: output) else { finish("3D snapshot failed") }
            } else {
                write(SpaceFigureView(figure: space), to: output)
            }
        case .drawing(let drawing):
            let scene = drawing.scene
            result.figureKind = "drawing"
            result.figureId = scene.premade?.type ?? scene.title
            result.premade = scene.premade
            if let spec = Figure3DSpec(premade: scene.premade) {
                result.is3D = true
                guard render3D(spec, to: output) else { finish("3D snapshot failed") }
            } else {
                var values: [String: Double] = [:]
                for parameter in scene.parameters ?? [] { values[parameter.name] = parameter.value }
                let time = scene.duration ?? 0
                values["t"] = time
                write(Canvas { context, size in
                    IllustrationRenderer(compiled: drawing, values: values, size: size, time: time).draw(in: &context)
                }, to: output)
            }
        }
        finish()
    }

    private static func waitWhile(_ busy: () -> Bool) async {
        // Ten minutes: a slow solve plus a confirmation and a drawing.
        for _ in 0..<1200 where busy() { try? await Task.sleep(for: .milliseconds(500)) }
    }

    private static func write(_ view: some View, to output: URL) {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).background(Color(white: 0.12)))
        if let image = renderer.cgImage { save(image, to: output) }
    }

    private static func save(_ image: CGImage, to output: URL) {
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: output.appendingPathComponent("figure.png"))
    }

    /// The explain-mode stage, still: the same camera, light and turn as `Figure3DSceneView`.
    private static func render3D(_ spec: Figure3DSpec, to output: URL) -> Bool {
        let scene = SCNScene()
        scene.background.contents = NSColor(white: 0.12, alpha: 1)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 35
        scene.rootNode.addChildNode(camera)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 350
        scene.rootNode.addChildNode(ambient)
        let tilt = SCNNode()
        let spin = SCNNode()
        tilt.simdEulerAngles = SIMD3(0.32, 0, 0)
        scene.rootNode.addChildNode(tilt)
        tilt.addChildNode(spin)
        var distance: Float = 10
        var circuit: Circuit3DController?
        var generic: GenericFigure3DController?
        var space: Space3DController?
        if case .circuit(let netlist) = spec.shape {
            let controller = Circuit3DController(spec: netlist)
            controller.apply(hooks: Self.debugHooks, reduceMotion: Self.debugHooks == nil)
            spin.addChildNode(controller.root)
            circuit = controller
            // Square on, the board filling the frame.
            let tanV = tan(Float(35) * .pi / 360) * 0.9
            let tanH = tanV * Float(size.width / size.height)
            distance = controller.frameCorners.reduce(0) { needed, corner in
                let p = tilt.simdTransform * SIMD4(corner, 1)
                return max(needed, p.z + abs(p.x) / tanH, p.z + abs(p.y) / tanV)
            }
        } else if case .space(let figure) = spec.shape, let model = Space3DScene(figure) {
            spin.simdEulerAngles = SIMD3(0, -0.55, 0)
            let controller = Space3DController(model: model)
            controller.apply(hooks: Self.debugHooks, reduceMotion: true)
            spin.addChildNode(controller.root)
            space = controller
        } else if case .generic(let solid) = spec.shape {
            spin.simdEulerAngles = SIMD3(0, -0.55, 0)
            let controller = GenericFigure3DController(solid: solid)
            controller.apply(hooks: Self.debugHooks, reduceMotion: Self.debugHooks == nil)
            spin.addChildNode(controller.root)
            generic = controller
        } else {
            spin.simdEulerAngles = SIMD3(0, -0.55, 0)
            spin.addChildNode(Figure3DScene.content(spec: spec))
        }
        if circuit == nil {
            // As the app frames it: the corners before the still's own turn, any turn fitting.
            let turn = spin.simdEulerAngles
            spin.simdEulerAngles = .zero
            let corners = Figure3DFraming.corners(of: spin)
            spin.simdEulerAngles = turn
            distance = Figure3DFraming.distance(for: corners, pitch: tilt.simdEulerAngles.x, aspect: Float(size.width / size.height))
        }
        camera.simdPosition = SIMD3(0, 0, distance)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        renderer.autoenablesDefaultLighting = true
        // With hooks, the step's own animations (a part popping in, a join) play before the picture.
        var time: TimeInterval = 0
        if debugHooks != nil {
            for _ in 0..<40 {
                time += 0.05
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                renderer.render(atTime: time)
            }
        }
        let image = renderer.snapshot(atTime: time, with: size, antialiasingMode: .multisampling4X)
        withExtendedLifetime((circuit, generic, space)) {}
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return false }
        save(cgImage, to: output)
        return true
    }
}
#endif
