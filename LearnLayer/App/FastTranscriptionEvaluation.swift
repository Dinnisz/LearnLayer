//
//  FastTranscriptionEvaluation.swift
//  LearnLayer
//

#if DEBUG
import AppKit

/// Debug-only: times the fast model's reading of ⌥-clicked questions against the solve's own
/// `question` field. The crops are made as in `CropExplainEvaluation` (the app's QuestionLocator on
/// a PDF page). Launch with `-evalFastTranscription`:
///   -cropList <list.json>   [{"name","pdf","page","label"}], as `-evalCropExplain`
///   -outDir <folder>        each reading as JSON and typeset as PNG
///   -only a,b               just these names
///   -fastModel <id>         the fast model (default `FastTranscription.model`)
///   -withSolve              also open a QuestionSession with the race off and stop it the moment its
///                           transcription arrives (the rest of the solve is not paid for)
///   -costCap <dollars>      this launch stops once it has spent that
/// Environment: LL_EVAL_KEY, the OpenRouter key, instead of the Keychain item. Run under `caffeinate -i`.
enum FastTranscriptionEvaluation {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-evalFastTranscription") }

    struct Record: Codable {
        var name: String
        var arm: String
        var model: String
        var seconds: Double
        var cost: Double
        var agreesWithOCR: Bool
        var blocks: [QuestionTranscription.Block]?
        var note: String
    }

    @MainActor
    static func run() async {
        let argument = CropExplainEvaluation.argument
        guard let listPath = argument("-cropList"), let outPath = argument("-outDir"),
              let data = try? Data(contentsOf: URL(fileURLWithPath: listPath)),
              var items = try? JSONDecoder().decode([CropExplainEvaluation.Item].self, from: data)
        else {
            print("-evalFastTranscription: pass -cropList <list.json> -outDir <folder>")
            NSApp.terminate(nil)
            return
        }
        if let only = argument("-only") {
            let names = Set(only.split(separator: ",").map(String.init))
            items = items.filter { names.contains($0.name) }
        }
        if let cap = argument("-costCap").flatMap(Double.init) { OpenRouterClient.costCap = cap }
        // The key can come in the environment (LL_EVAL_KEY, read from the Keychain by the shell and never
        // printed), so a fresh build does not stop on the Keychain's permission prompt.
        if let key = ProcessInfo.processInfo.environment["LL_EVAL_KEY"], !key.isEmpty {
            OpenRouterClient.transportOverride = AITransport(
                url: URL(string: "https://openrouter.ai/api/v1/chat/completions")!, bearer: key, kind: .local
            )
        }
        let model = argument("-fastModel") ?? FastTranscription.model
        let withSolve = ProcessInfo.processInfo.arguments.contains("-withSolve")
        SolutionProvider.bypassCache = true
        FastTranscription.isEnabled = false
        let out = URL(fileURLWithPath: outPath, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let folder = URL(fileURLWithPath: listPath).deletingLastPathComponent()
        var records: [Record] = []
        for item in items {
            if OpenRouterClient.costCapExceeded { print("cost cap reached before \(item.name)"); break }
            guard let crop = CropExplainEvaluation.crop(item, in: folder) else { print("\(item.name): crop not found"); continue }
            QuestionTranscription.request(for: [crop.picture])
            let fast = await fastArm(item, crop: crop, model: model, out: out)
            records.append(fast)
            print(String(format: "%@ fast %@: %.1f s · $%.5f · digits %@ · %@", item.name, model, fast.seconds, fast.cost, fast.agreesWithOCR ? "ok" : "LOST", fast.note))
            fflush(stdout)
            if withSolve, !OpenRouterClient.costCapExceeded {
                let solve = await solveArm(item, crop: crop, out: out)
                records.append(solve)
                print(String(format: "%@ solve %@: %.1f s · digits %@ · %@", item.name, solve.model, solve.seconds, solve.agreesWithOCR ? "ok" : "LOST", solve.note))
                fflush(stdout)
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let file = out.appendingPathComponent("fast-\(model.replacingOccurrences(of: "/", with: "_")).json")
        try? encoder.encode(records).write(to: file)
        print(String(format: "-evalFastTranscription done: $%.5f spent by this launch (as reported)", OpenRouterClient.spentThisRun))
        fflush(stdout)
        NSApp.terminate(nil)
    }

    @MainActor
    private static func fastArm(_ item: CropExplainEvaluation.Item, crop: CropExplainEvaluation.Crop, model: String, out: URL) async -> Record {
        let before = OpenRouterClient.spentThisRun
        let start = Date()
        var content = ""
        var note = ""
        do {
            let client = OpenRouterClient(apiKey: try AIGateway.requireCredential(), model: model)
            // Scaled as the app sends it.
            content = try await client.fastQuestion(images: FastTranscription.fitted([crop.picture]))
        } catch {
            note = "failed: \(error.localizedDescription)"
        }
        let seconds = Date().timeIntervalSince(start)
        let found = FastTranscription.transcription(fromContent: content)
        if let found {
            CropExplainEvaluation.writeTypeset(found, crop: crop, name: item.name + "-fast", out: out)
            note = "blocks \(found.blocks.count)"
        } else if note.isEmpty { note = "unreadable reply" }
        return Record(
            name: item.name, arm: "fast", model: model, seconds: seconds, cost: OpenRouterClient.spentThisRun - before,
            agreesWithOCR: found?.agrees(withReading: crop.text) ?? false, blocks: found?.blocks, note: note
        )
    }

    /// The solve as the app runs it, stopped when its transcription arrives: the time the student
    /// waits for the question today.
    @MainActor
    private static func solveArm(_ item: CropExplainEvaluation.Item, crop: CropExplainEvaluation.Crop, out: URL) async -> Record {
        let before = OpenRouterClient.spentThisRun
        let found = ScreenQuestion(text: crop.text, frame: crop.frame, appName: "Eval", bundleID: nil, hasImage: crop.hasFigure, method: "region")
        let session = QuestionSession(question: ExamQuestion(screen: found), images: [crop.picture], timing: nil, isPicture: crop.hasFigure)
        var arrived: QuestionTranscription?
        var done = false
        let start = Date()
        var seconds = 0.0
        session.onTranscription = { transcription in
            guard !done else { return }
            done = true
            seconds = Date().timeIntervalSince(start)
            arrived = transcription
        }
        session.load()
        var waited = 0.0
        while !done, waited < 120 {
            try? await Task.sleep(for: .milliseconds(100))
            waited += 0.1
            if case .failed = session.state { break }
        }
        session.cancel()
        if !done { seconds = Date().timeIntervalSince(start) }
        if let arrived { CropExplainEvaluation.writeTypeset(arrived, crop: crop, name: item.name + "-solve", out: out) }
        return Record(
            name: item.name, arm: "solve", model: session.firstModel, seconds: seconds, cost: OpenRouterClient.spentThisRun - before,
            agreesWithOCR: arrived?.agrees(withReading: crop.text) ?? false, blocks: arrived?.blocks,
            note: arrived == nil ? "no transcription (\(done ? "nil" : "timeout"))" : "blocks \(arrived?.blocks.count ?? 0)"
        )
    }
}
#endif
