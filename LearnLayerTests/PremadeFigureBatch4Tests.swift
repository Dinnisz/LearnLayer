import Foundation
import Testing
@testable import LearnLayer

/// What every batch 4 figure must satisfy, measured the way the renderer reads a scene.
@MainActor enum Batch4Check {
    /// Problems with a compiled scene: it must draw, move, stay inside the picture and keep labels apart,
    /// at the sampled moments and at every step of the step-by-step playback.
    static func problems(_ scene: Illustration, name: String) -> [String] {
        var found: [String] = []
        if (scene.duration ?? 0) <= 0 { found.append("\(name) has no duration") }
        if !CompiledIllustration(scene).isDrawable { found.append("\(name) is not drawable") }
        if !AnimatedFigureCheck.animates(scene) { found.append("\(name) does not change over its duration") }
        if !PremadeFigure.withinBounds(scene) { found.append("\(name) leaves the picture") }
        var times = AnimatedFigureCheck.times(scene)
        if let playback = scene.stepPlayback {
            if playback.stepCount < 2 { found.append("\(name) has fewer than two steps") }
            for (index, time) in playback.boundaries.enumerated() {
                if index > 0, time <= playback.boundaries[index - 1] { found.append("\(name): steps are not increasing at \(index)") }
                if time > (scene.duration ?? 0) { found.append("\(name): step \(index) is after the end") }
            }
            times += playback.boundaries
        } else {
            found.append("\(name) has no step playback")
        }
        for time in times {
            found += AnimatedFigureCheck.boundsProblems(scene, at: time).prefix(3).map { "\(name): \($0)" }
            found += AnimatedFigureCheck.overlapProblems(scene, at: time).prefix(3).map { "\(name): \($0)" }
        }
        return found
    }

    /// The figure with every slider moved to its lowest, or highest, value (and each alone).
    static func extremes(_ figure: PremadeFigure, _ scene: Illustration) -> [(String, PremadeFigure)] {
        var result: [(String, PremadeFigure)] = []
        let parameters = scene.parameters ?? []
        guard !parameters.isEmpty else { return result }
        result.append(("all low", figure.mergingParameters(Dictionary(uniqueKeysWithValues: parameters.map { ($0.name, $0.min) }))))
        result.append(("all high", figure.mergingParameters(Dictionary(uniqueKeysWithValues: parameters.map { ($0.name, $0.max) }))))
        for parameter in parameters {
            result.append(("\(parameter.name) low", figure.mergingParameters([parameter.name: parameter.min])))
            result.append(("\(parameter.name) high", figure.mergingParameters([parameter.name: parameter.max])))
        }
        return result
    }

    /// Positions of each slider, one slider at a time: every integer stop when there are few, else eight spread from end to end.
    static func everyStop(_ figure: PremadeFigure, _ scene: Illustration) -> [(String, PremadeFigure)] {
        var result: [(String, PremadeFigure)] = []
        for parameter in scene.parameters ?? [] {
            let span = Int((parameter.max - parameter.min).rounded())
            let stops: [Double] = span <= 8
                ? (0...max(span, 0)).map { parameter.min + Double($0) }
                : (0..<8).map { (parameter.min + Double(span) * Double($0) / 7).rounded() }
            for value in stops {
                result.append(("\(parameter.name) = \(value)", figure.mergingParameters([parameter.name: value])))
            }
        }
        return result
    }

    static func compile(_ figure: PremadeFigure, language: String = "Portuguese (Portugal)") -> Illustration? {
        figure.compile(title: "t", language: language)
    }

    /// The text and position of every label shown at `time`.
    static func shownLabels(_ scene: Illustration, at time: Double) -> [(text: String, x: Double, y: Double)] {
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: time)
        var result: [(text: String, x: Double, y: Double)] = []
        for element in scene.elements where element.kind == .label {
            if let visible = element.visible {
                guard let shown = compiled.value(visible, values), shown.isFinite, shown > 0 else { continue }
            }
            guard let text = element.text, let x = compiled.value(element.x, values), let y = compiled.value(element.y, values) else { continue }
            result.append((text, x, y))
        }
        return result
    }

    /// The labels of the finished picture.
    static func finalShown(_ scene: Illustration) -> [(text: String, x: Double, y: Double)] {
        shownLabels(scene, at: 0.95 * (scene.duration ?? 0))
    }

    /// Elements of a kind shown at `time`, with their evaluated geometry.
    static func shownElements(_ scene: Illustration, kind: Illustration.Element.Kind, at time: Double) -> [Illustration.Element] {
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: time)
        return scene.elements.filter { element in
            guard element.kind == kind else { return false }
            guard let visible = element.visible else { return true }
            guard let shown = compiled.value(visible, values), shown.isFinite else { return false }
            return shown > 0
        }
    }

    static func number(_ text: String?, _ scene: Illustration, at time: Double = 0) -> Double? {
        CompiledIllustration(scene).value(text, AnimatedFigureCheck.values(at: time))
    }
}

@Suite @MainActor struct PremadeFigureBatch4Tests {
    @Test func galleryHasEveryBatch4Type() {
        let sampled = Set(PremadeFigure.batch4Gallery.map(\.type))
        #expect(sampled == Set(PremadeFigure.Batch4Kind.allCases.map(\.rawValue)))
        // The debug gallery (-premadeGallery) draws these together with the earlier figures.
        let everything = PremadeFigure.galleryEverything
        #expect(everything.count == PremadeFigure.animatedGallery.count + PremadeFigure.batch2Gallery.count + PremadeFigure.batch4Gallery.count)
        #expect(Set(everything.map(\.type)).isSuperset(of: sampled))
    }

    @Test func theModelIsToldAboutEveryBatch4Type() {
        let prompt = IllustrationPrompt.system(language: "English")
        for kind in PremadeFigure.Batch4Kind.allCases { #expect(prompt.contains(kind.rawValue), "\(kind.rawValue) missing from the prompt") }
    }

    @Test func everyBatch4FigureFitsDrawsAndMoves() {
        for figure in PremadeFigure.batch4Gallery {
            let name = "\(figure.type) \(figure.params)"
            guard let scene = Batch4Check.compile(figure) else {
                Issue.record("\(name) did not compile")
                continue
            }
            let found = Batch4Check.problems(scene, name: name)
            #expect(found.isEmpty, "\(found.prefix(4))")
        }
    }

    @Test func everyBatch4FigureFitsAtTheExtremesOfItsSliders() {
        for figure in PremadeFigure.batch4Gallery {
            guard let scene = Batch4Check.compile(figure) else { continue }
            for (label, variant) in Batch4Check.extremes(figure, scene) {
                let name = "\(figure.type) \(figure.params) with \(label)"
                guard let built = Batch4Check.compile(variant) else {
                    Issue.record("\(name) did not compile")
                    continue
                }
                let found = Batch4Check.problems(built, name: name)
                #expect(found.isEmpty, "\(found.prefix(4))")
            }
        }
    }

    @Test func everyBatch4SliderStopWorks() {
        for figure in PremadeFigure.batch4Gallery {
            guard let scene = Batch4Check.compile(figure) else { continue }
            for (label, variant) in Batch4Check.everyStop(figure, scene) {
                let name = "\(figure.type) \(figure.params) with \(label)"
                guard let built = Batch4Check.compile(variant) else {
                    Issue.record("\(name) did not compile")
                    continue
                }
                let found = Batch4Check.problems(built, name: name)
                #expect(found.isEmpty, "\(found.prefix(4))")
            }
        }
    }

    @Test func slidersAreOfferedAndRecompileLocally() {
        for figure in PremadeFigure.batch4Gallery {
            guard let scene = Batch4Check.compile(figure), !(scene.parameters ?? []).isEmpty else { continue }
            #expect(figure.needsParameterRecompile, "\(figure.type) has sliders but never recompiles")
            #expect(scene.premade?.type == figure.type, "\(figure.type) is not tagged for recompiling")
        }
        for kind in PremadeFigure.Batch4Kind.allCases {
            #expect(PremadeFigure.interactiveStepTypes.contains(kind.rawValue), "\(kind.rawValue) has steps but is not listed as interactive")
        }
    }

    @Test func everyBatch4FigureIsAlsoReachableThroughTheModelsIllustration() {
        for figure in PremadeFigure.batch4Gallery {
            var free = Illustration(title: "t", width: 10, height: 6, parameters: [], elements: [])
            free.premade = figure
            let built = free.applyingPremadeFigure(language: "English")
            #expect(!built.elements.isEmpty, "\(figure.type)")
        }
    }

    @Test func englishAndPortugueseBothCompile() {
        for figure in PremadeFigure.batch4Gallery {
            let english = Batch4Check.compile(figure, language: "English")
            #expect(english != nil, "\(figure.type) in English")
            if let english { #expect(Batch4Check.problems(english, name: "\(figure.type) en").isEmpty) }
        }
    }

    @Test func englishFiguresHaveNoPortugueseInThem() {
        // Terms given in the params are the model's own words; everything else is the figure's, and must be English.
        let accents = Set("áàâãçéêíóôõúü")
        var figures = PremadeFigure.batch4Gallery.filter { !["syllogismVenn", "squareOfOpposition", "argumentMap"].contains($0.type) }
        figures += [
            PremadeFigure.sample("syllogismVenn", #"{"mood": "EIO-1", "S": "athlete", "M": "idler", "P": "champion"}"#),
            PremadeFigure.sample("syllogismVenn", #"{"mood": "AAI-3", "S": "cat", "M": "mammal", "P": "animal"}"#),
            PremadeFigure.sample("squareOfOpposition", #"{"S": "cat", "P": "black", "given": "O", "value": true}"#),
            PremadeFigure.sample("squareOfOpposition", #"{"S": "cat", "P": "black", "given": "A", "value": false, "existentialImport": false}"#),
        ]
        for index in 0..<PremadeFigure.argumentForms.count { figures.append(PremadeFigure.sample("argumentMap", "{\"form\": \(index)}")) }
        for index in 0..<11 { figures.append(PremadeFigure.sample("fallacies", "{\"fallacy\": \(index)}")) }
        for program in PremadeFigure.flowchartPrograms { figures.append(PremadeFigure.sample("flowchart", "{\"program\": \"\(program)\"}")) }
        for task in PremadeFigure.arrayLoopTasks { figures.append(PremadeFigure.sample("arrayLoop", "{\"task\": \"\(task)\", \"values\": [3, 8, 1, 6]}")) }
        for figure in figures {
            guard let scene = Batch4Check.compile(figure, language: "English") else {
                Issue.record("\(figure.type) \(figure.params) did not compile in English")
                continue
            }
            let labels = scene.elements.compactMap(\.text)
            let sliders = (scene.parameters ?? []).compactMap(\.label)
            for text in labels + sliders {
                #expect(!text.contains { accents.contains($0) }, "\(figure.type) \(figure.params): “\(text)” is not English")
            }
            // And the English words of the Portuguese ones are not left behind.
            for word in ["Passo", "Saída", "Início", "Logo", "Falácia", "Silogismo", "Válido", "Inválido", "Tautologia", "chamadas", "não", "verdadeira"] {
                #expect(!labels.contains { $0.contains(word) }, "\(figure.type): “\(word)” left in English")
            }
        }
    }

    @Test func invalidParamsFallBack() {
        let invalid: [(String, String)] = [
            ("truthTable", "{}"),
            ("truthTable", #"{"expression": "p"}"#),
            ("truthTable", #"{"expression": "p ^^ q"}"#),
            ("truthTable", #"{"expression": "p & q & r & s"}"#),
            ("truthTable", #"{"law": "nonsense"}"#),
            ("truthTable", #"{"law": 99}"#),
            ("truthTable", #"{"connective": "maybe"}"#),
            ("logicGates", "{}"),
            ("logicGates", #"{"expression": "p -> q"}"#),
            ("logicGates", #"{"expression": "p & q", "inputs": 4}"#),
            ("logicGates", #"{"expression": "!!!!!p"}"#),
            ("flowchart", "{}"),
            ("flowchart", #"{"program": "sum", "n": 0}"#),
            ("flowchart", #"{"program": "sum", "n": 99}"#),
            ("flowchart", #"{"program": "gcd", "a": 0, "b": 5}"#),
            ("flowchart", #"{"program": "teleport"}"#),
            ("arrayLoop", "{}"),
            ("arrayLoop", #"{"task": "sum", "values": [1]}"#),
            ("arrayLoop", #"{"task": "sum", "values": [1, 2, 3, 4, 5, 6, 7, 8, 9]}"#),
            ("arrayLoop", #"{"task": "sum", "values": [1.5, 2, 3]}"#),
            ("arrayLoop", #"{"task": "sum", "values": [1, 2, 3], "length": 9}"#),
            ("arrayLoop", #"{"task": "sort", "values": [3, 1, 2]}"#),
            ("recursionTree", "{}"),
            ("recursionTree", #"{"function": "fibonacci", "n": 9}"#),
            ("recursionTree", #"{"function": "ackermann", "n": 2}"#),
            ("argumentMap", "{}"),
            ("argumentMap", #"{"form": "nonsense"}"#),
            ("argumentMap", #"{"premises": ["p -> q"], "conclusion": "q &"}"#),
            ("argumentMap", #"{"premises": ["p", "q", "r"], "conclusion": "p"}"#),
            ("argumentMap", #"{"premises": ["p"], "conclusion": "q", "premisesTrue": [true, false]}"#),
            ("syllogismVenn", "{}"),
            ("syllogismVenn", #"{"mood": "XYZ-1", "S": "a", "M": "b", "P": "c"}"#),
            ("syllogismVenn", #"{"mood": "AAA-5", "S": "a", "M": "b", "P": "c"}"#),
            ("syllogismVenn", #"{"mood": "AAA-1"}"#),
            ("syllogismVenn", #"{"major": 1, "S": "a", "M": "b", "P": "c"}"#),
            ("fallacies", "{}"),
            ("fallacies", #"{"fallacy": "nonsense"}"#),
            ("fallacies", #"{"fallacy": 11}"#),
            ("squareOfOpposition", "{}"),
            ("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": "Z", "value": true}"#),
            ("squareOfOpposition", #"{"S": "gato", "given": "A", "value": true}"#),
        ]
        for (type, json) in invalid {
            #expect(PremadeFigure.sample(type, json).compile(title: "t", language: "English") == nil, "\(type) \(json) was accepted")
        }
    }

    @Test func invalidBatch4FigureFallsBackToTheModelsOwnDrawing() {
        let free = Illustration(title: "t", width: 10, height: 6, parameters: [], elements: [.init(kind: .point, x: "1", y: "1")])
        var withBadPremade = free
        withBadPremade.premade = PremadeFigure.sample("truthTable", #"{"expression": "p ^^ q"}"#)
        #expect(withBadPremade.applyingPremadeFigure(language: "English").elements.count == 1)
    }
}
