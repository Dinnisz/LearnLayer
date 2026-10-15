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
            found += fitProblems(scene, at: time).prefix(3).map { "\(name): \($0)" }
        }
        return found
    }

    // MARK: Text in boxes, and labels between boxes

    /// Width of one character as it is drawn: a little more than `LabelBoard.charWidth`, which real text exceeds.
    static let drawnCharWidth = 0.14
    /// Clear space that text keeps from the sides of the box that holds it.
    static let boxPadding = 0.05

    struct Span: Equatable {
        var minX: Double
        var maxX: Double
        var minY: Double
        var maxY: Double

        var centreX: Double { (minX + maxX) / 2 }
        var centreY: Double { (minY + maxY) / 2 }

        func contains(x: Double, y: Double) -> Bool { x > minX && x < maxX && y > minY && y < maxY }
        func intersects(_ other: Span) -> Bool { minX < other.maxX && other.minX < maxX && minY < other.maxY && other.minY < maxY }
    }

    /// The boxes (rectangles) shown at `time`.
    static func boxSpans(_ scene: Illustration, at time: Double) -> [Span] {
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: time)
        var result: [Span] = []
        for element in shownElements(scene, kind: .rect, at: time) {
            guard let x = compiled.value(element.x, values), let y = compiled.value(element.y, values),
                  let width = compiled.value(element.w, values), let height = compiled.value(element.h, values),
                  [x, y, width, height].allSatisfy(\.isFinite) else { continue }
            result.append(Span(minX: min(x, x + width), maxX: max(x, x + width), minY: min(y, y + height), maxY: max(y, y + height)))
        }
        return result
    }

    /// The text of every label shown at `time` with the room it takes, at the width it is drawn.
    static func labelSpans(_ scene: Illustration, at time: Double) -> [(text: String, span: Span)] {
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: time)
        var result: [(text: String, span: Span)] = []
        for element in shownElements(scene, kind: .label, at: time) {
            guard let text = element.text, let x = compiled.value(element.x, values), let y = compiled.value(element.y, values),
                  x.isFinite, y.isFinite else { continue }
            let width = Double(text.count) * drawnCharWidth
            let anchor = element.anchor ?? "leading"
            let minX = anchor == "trailing" ? x - width : anchor == "center" ? x - width / 2 : x
            result.append((text, Span(minX: minX, maxX: minX + width, minY: y - LabelBoard.labelHeight / 2, maxY: y + LabelBoard.labelHeight / 2)))
        }
        return result
    }

    /// Two kinds of problem at `time`. Text whose middle lies inside a box must fit between the box's sides with some
    /// padding. A label that belongs to no box but sits between two of them (one on each side, or one above and one
    /// below) must clear both boxes and every other label outside the boxes.
    static func fitProblems(_ scene: Illustration, at time: Double) -> [String] {
        let boxes = boxSpans(scene, at: time)
        let labels = labelSpans(scene, at: time)
        var problems: [String] = []
        var loose: [(text: String, span: Span)] = []
        for label in labels {
            let holders = boxes.filter { $0.contains(x: label.span.centreX, y: label.span.centreY) }
            if holders.isEmpty {
                loose.append(label)
            } else if holders.allSatisfy({ label.span.minX < $0.minX + boxPadding || label.span.maxX > $0.maxX - boxPadding }) {
                problems.append("“\(label.text)” does not fit inside its box with padding when t = \(time)")
            }
        }
        var between: [(text: String, span: Span)] = []
        for label in loose {
            let x = label.span.centreX, y = label.span.centreY
            let acrossRow = boxes.contains { $0.maxX <= x && $0.minY < y && y < $0.maxY } && boxes.contains { $0.minX >= x && $0.minY < y && y < $0.maxY }
            let acrossColumn = boxes.contains { $0.maxY <= y && $0.minX < x && x < $0.maxX } && boxes.contains { $0.minY >= y && $0.minX < x && x < $0.maxX }
            if acrossRow || acrossColumn { between.append(label) }
        }
        for label in between {
            if boxes.contains(where: { $0.intersects(label.span) }) {
                problems.append("“\(label.text)” runs into a box when t = \(time)")
            }
            for other in loose where other.text != label.text || other.span != label.span {
                let shrunk = Span(minX: other.span.minX + 0.02, maxX: other.span.maxX - 0.02, minY: other.span.minY + 0.02, maxY: other.span.maxY - 0.02)
                if label.span.intersects(shrunk) { problems.append("“\(label.text)” runs into “\(other.text)” when t = \(time)") }
            }
        }
        return problems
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

    /// Whole sentences drawn over several lines (the label of each carries the sentence), at the position of their first line.
    static func shownSentences(_ scene: Illustration, at time: Double) -> [(text: String, x: Double, y: Double)] {
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: time)
        var result: [(text: String, x: Double, y: Double)] = []
        for element in scene.elements where element.kind == .label {
            if let visible = element.visible {
                guard let shown = compiled.value(visible, values), shown.isFinite, shown > 0 else { continue }
            }
            guard let sentence = element.sentence, let x = compiled.value(element.x, values), let y = compiled.value(element.y, values) else { continue }
            result.append((sentence, x, y))
        }
        return result
    }

    /// The labels of the finished picture.
    static func finalShown(_ scene: Illustration) -> [(text: String, x: Double, y: Double)] {
        let time = 0.95 * (scene.duration ?? 0)
        return shownLabels(scene, at: time) + shownSentences(scene, at: time)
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
        #expect(everything.count == PremadeFigure.animatedGallery.count + PremadeFigure.batch2Gallery.count + PremadeFigure.batch3Gallery.count + PremadeFigure.batch4Gallery.count)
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

    @Test func textFitsItsBoxAndLabelsBetweenBoxesStayClearAtTheEndAndAtTheExtremes() {
        for language in ["Portuguese (Portugal)", "English"] {
            for figure in PremadeFigure.batch4Gallery {
                guard let scene = Batch4Check.compile(figure, language: language) else {
                    Issue.record("\(figure.type) \(figure.params) did not compile in \(language)")
                    continue
                }
                var variants: [(String, PremadeFigure)] = [("as given", figure)]
                variants += Batch4Check.extremes(figure, scene)
                for (label, variant) in variants {
                    let name = "\(figure.type) \(figure.params) with \(label) in \(language)"
                    guard let built = Batch4Check.compile(variant, language: language) else {
                        // The slider extremes are checked to compile in Portuguese elsewhere.
                        if label == "as given" { Issue.record("\(name) did not compile") }
                        continue
                    }
                    let end = built.duration ?? 0
                    for time in [0.95 * end, end] {
                        let found = Batch4Check.fitProblems(built, at: time)
                        #expect(found.isEmpty, "\(name): \(found.prefix(4))")
                    }
                }
            }
        }
    }

    @Test func theFitCheckSeesTextThatSpillsOutOfItsBoxAndLabelsThatTouchBoxes() {
        var spilling = FigureCanvas(language: "English")
        spilling.box(1, 1, width: 2, height: 1)
        spilling.box(6, 1, width: 2, height: 1)
        spilling.label("far too much text for this box", 2, 1.5, anchor: "center", claim: false)
        spilling.label("a label that is much too wide for the gap", 5, 1.5, anchor: "center", claim: false)
        let found = Batch4Check.fitProblems(spilling.illustration(title: "t", duration: 1), at: 0.5)
        #expect(found.contains { $0.contains("far too much text") && $0.contains("does not fit") })
        #expect(found.contains { $0.contains("a label that is much too wide") && $0.contains("runs into a box") })

        var tidy = FigureCanvas(language: "English")
        tidy.box(1, 1, width: 2, height: 1)
        tidy.box(6, 1, width: 2, height: 1)
        tidy.label("fits", 2, 1.5, anchor: "center", claim: false)
        tidy.label("between", 5, 1.5, anchor: "center", claim: false)
        #expect(Batch4Check.fitProblems(tidy.illustration(title: "t", duration: 1), at: 0.5).isEmpty)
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
