import Foundation
import Testing
@testable import LearnLayer

/// What every batch 3 figure must satisfy, measured the way the renderer reads a scene.
/// The per-type semantic tests live in the Batch3 maths, physics and chemistry suites.
@Suite @MainActor struct PremadeFigureBatch3Tests {
    @Test func galleryHasEveryBatch3Type() {
        let sampled = Set(PremadeFigure.batch3Gallery.map(\.type))
        #expect(sampled == Set(PremadeFigure.Batch3Kind.allCases.map(\.rawValue)))
        // The debug gallery (-premadeGallery) draws these together with the earlier figures.
        #expect(Set(PremadeFigure.galleryEverything.map(\.type)).isSuperset(of: sampled))
    }

    @Test func theModelIsToldAboutEveryBatch3Type() {
        let prompt = IllustrationPrompt.system(language: "English")
        for kind in PremadeFigure.Batch3Kind.allCases { #expect(prompt.contains(kind.rawValue), "\(kind.rawValue) missing from the prompt") }
    }

    @Test func everyBatch3FigureFitsDrawsAndMoves() {
        for figure in PremadeFigure.batch3Gallery {
            let name = "\(figure.type) \(figure.params)"
            guard let scene = AnimatedFigureCheck.scene(figure) else {
                Issue.record("\(name) did not compile")
                continue
            }
            #expect((scene.duration ?? 0) > 0, "\(name) has no duration")
            #expect(CompiledIllustration(scene).isDrawable, "\(name) is not drawable")
            #expect(AnimatedFigureCheck.animates(scene), "\(name) does not change over its duration")
            #expect(PremadeFigure.withinBounds(scene), "\(name) leaves the picture")
            #expect((scene.stepPlayback?.stepCount ?? 0) >= 3, "\(name) has no teaching steps")
            if let steps = scene.stepPlayback?.boundaries {
                #expect(steps == steps.sorted() && steps.first == 0, "\(name) has steps out of order")
                #expect((steps.last ?? 0) <= (scene.duration ?? 0) * 0.8 + 1e-9, "\(name) is not finished when it rests")
            }
            for time in AnimatedFigureCheck.times(scene) {
                let outside = AnimatedFigureCheck.boundsProblems(scene, at: time)
                #expect(outside.isEmpty, "\(name): \(outside.prefix(3))")
                let covered = AnimatedFigureCheck.overlapProblems(scene, at: time)
                #expect(covered.isEmpty, "\(name): \(covered.prefix(3))")
            }
        }
    }

    @Test func everyTeachingStepChangesThePicture() {
        for figure in PremadeFigure.batch3Gallery {
            guard let scene = AnimatedFigureCheck.scene(figure), let steps = scene.stepPlayback?.boundaries else { continue }
            for index in 1..<steps.count {
                let before = AnimatedFigureCheck.signature(scene, at: steps[index - 1])
                let after = AnimatedFigureCheck.signature(scene, at: steps[index])
                #expect(before != after, "\(figure.type): step \(index) at \(steps[index]) adds nothing")
            }
        }
    }

    @Test func sliderExtremesStayDrawableAndClear() throws {
        var sliderFigures = 0
        for figure in PremadeFigure.batch3Gallery {
            guard let base = AnimatedFigureCheck.scene(figure), let sliders = base.parameters, !sliders.isEmpty else { continue }
            sliderFigures += 1
            #expect(figure.needsParameterRecompile, "\(figure.type) has sliders but does not recompile")
            #expect(base.premade?.type == figure.type)
            let settings: [[String: Double]] = [
                Dictionary(uniqueKeysWithValues: sliders.map { ($0.name, $0.min) }),
                Dictionary(uniqueKeysWithValues: sliders.map { ($0.name, $0.max) }),
                Dictionary(uniqueKeysWithValues: sliders.map { ($0.name, $0.value) }),
            ]
            // Each slider alone at both ends, the others where they are.
            var single: [[String: Double]] = []
            for slider in sliders {
                var low = Dictionary(uniqueKeysWithValues: sliders.map { ($0.name, $0.value) })
                var high = low
                low[slider.name] = slider.min
                high[slider.name] = slider.max
                single += [low, high]
            }
            for values in settings + single {
                let label = "\(figure.type) \(values.sorted { $0.key < $1.key })"
                guard let scene = figure.mergingParameters(values).compile(title: "t", language: AnimatedFigureCheck.language) else {
                    Issue.record("\(label) did not compile")
                    continue
                }
                #expect(CompiledIllustration(scene).isDrawable, "\(label)")
                #expect(PremadeFigure.withinBounds(scene), "\(label) leaves the picture")
                for time in AnimatedFigureCheck.times(scene) {
                    let outside = AnimatedFigureCheck.boundsProblems(scene, at: time)
                    #expect(outside.isEmpty, "\(label) t=\(time): \(outside.prefix(2))")
                    let overlaps = AnimatedFigureCheck.overlapProblems(scene, at: time)
                    #expect(overlaps.isEmpty, "\(label) t=\(time): \(overlaps.prefix(2))")
                }
            }
        }
        #expect(sliderFigures > 0)
    }

    @Test func everyBatch3FigureIsAlsoReachableThroughTheModelsIllustration() {
        for figure in PremadeFigure.batch3Gallery {
            var free = Illustration(title: "t", width: 10, height: 6, parameters: [], elements: [])
            free.premade = figure
            let built = free.applyingPremadeFigure(language: "English")
            #expect(!built.elements.isEmpty, "\(figure.type)")
        }
    }

    @Test func englishAndPortugueseBothCompile() {
        for figure in PremadeFigure.batch3Gallery {
            let english = figure.compile(title: "t", language: "English")
            let portuguese = figure.compile(title: "t", language: "Portuguese (Portugal)")
            #expect(english != nil && portuguese != nil, "\(figure.type)")
            guard let english, let portuguese else { continue }
            let en = AnimatedFigureCheck.finalLabels(english).joined(separator: "|")
            let pt = AnimatedFigureCheck.finalLabels(portuguese).joined(separator: "|")
            // Words are written in the exam's language: some text differs between the two.
            #expect(en != pt, "\(figure.type) is not translated")
        }
    }

    @Test func englishTextFitsAndDoesNotOverlapEither() {
        // The tests above read Portuguese, the longer language; English has its own words and must fit as well.
        for figure in PremadeFigure.batch3Gallery {
            guard let scene = figure.compile(title: "t", language: "English") else { continue }
            for time in AnimatedFigureCheck.times(scene) {
                let outside = AnimatedFigureCheck.boundsProblems(scene, at: time)
                #expect(outside.isEmpty, "\(figure.type) in English: \(outside.prefix(2))")
                let covered = AnimatedFigureCheck.overlapProblems(scene, at: time)
                #expect(covered.isEmpty, "\(figure.type) in English: \(covered.prefix(2))")
            }
        }
    }

    /// The sample as it is, and with each slider alone at both ends and all of them at both ends: the scenes a student can reach.
    private func scenesAtSliderExtremes(_ figure: PremadeFigure) -> [(name: String, scene: Illustration)] {
        var result: [(name: String, scene: Illustration)] = []
        guard let base = AnimatedFigureCheck.scene(figure) else { return result }
        result.append(("\(figure.type)", base))
        let sliders = base.parameters ?? []
        guard !sliders.isEmpty else { return result }
        var settings: [[String: Double]] = [
            Dictionary(uniqueKeysWithValues: sliders.map { ($0.name, $0.min) }),
            Dictionary(uniqueKeysWithValues: sliders.map { ($0.name, $0.max) }),
        ]
        for slider in sliders {
            var low = Dictionary(uniqueKeysWithValues: sliders.map { ($0.name, $0.value) })
            var high = low
            low[slider.name] = slider.min
            high[slider.name] = slider.max
            settings += [low, high]
        }
        for values in settings {
            if let scene = figure.mergingParameters(values).compile(title: "t", language: AnimatedFigureCheck.language) {
                result.append(("\(figure.type) \(values.sorted { $0.key < $1.key })", scene))
            }
        }
        return result
    }

    /// What the figure plots at `time`: its curves, and the short coloured segments a polyline is made of (not ticks or dashed guides).
    private func plottedPaths(_ scene: Illustration, at time: Double) -> [[Point2D]] {
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: time)
        var paths: [[Point2D]] = []
        for element in scene.elements {
            if let visible = element.visible {
                guard let value = compiled.value(visible, values), value.isFinite, value > 0 else { continue }
            }
            switch element.kind {
            case .curve:
                let points = AnimatedFigureCheck.curvePoints(element, scene, at: time, samples: 240)
                if points.count > 1 { paths.append(points) }
            case .line:
                guard element.color != "muted", element.dashed != true,
                      let x = compiled.value(element.x, values), let y = compiled.value(element.y, values),
                      let x2 = compiled.value(element.x2, values), let y2 = compiled.value(element.y2, values),
                      hypot(x2 - x, y2 - y) <= 0.2 else { continue }
                paths.append([Point2D(x: x, y: y), Point2D(x: x2, y: y2)])
            default:
                break
            }
        }
        return paths
    }

    /// True when the path passes through the box. A jump between two far apart samples (an asymptote) is not a stroke.
    private func path(_ points: [Point2D], touches box: LabelBoard.Box) -> Bool {
        for index in 1..<points.count {
            let a = points[index - 1], b = points[index]
            let length = hypot(b.x - a.x, b.y - a.y)
            if length > 0.5 { continue }
            let steps = max(1, Int((length / 0.02).rounded(.up)))
            for step in 0...steps {
                let x = a.x + (b.x - a.x) * Double(step) / Double(steps), y = a.y + (b.y - a.y) * Double(step) / Double(steps)
                if x >= box.minX && x <= box.maxX && y >= box.minY && y <= box.maxY { return true }
            }
        }
        return false
    }

    @Test func labelsNeverTouchPlottedCurvesAtTheEndOrAtTheSliderExtremes() {
        var checked = 0
        for figure in PremadeFigure.batch3Gallery {
            for (name, scene) in scenesAtSliderExtremes(figure) {
                let time = 0.95 * (scene.duration ?? 0)
                let paths = plottedPaths(scene, at: time)
                guard !paths.isEmpty else { continue }
                checked += 1
                let compiled = CompiledIllustration(scene)
                let values = AnimatedFigureCheck.values(at: time)
                for element in scene.elements where element.kind == .label {
                    if let visible = element.visible, (compiled.value(visible, values) ?? 0) <= 0 { continue }
                    guard let box = AnimatedFigureCheck.labelBox(element, compiled, values) else { continue }
                    // The text itself is about 0.3 tall; the box the labels reserve for each other is taller.
                    let middle = (box.minY + box.maxY) / 2
                    let text = LabelBoard.Box(minX: box.minX, maxX: box.maxX, minY: middle - 0.15, maxY: middle + 0.15)
                    for points in paths {
                        #expect(!path(points, touches: text), "\(name): “\(element.text ?? "")” touches a plotted curve")
                    }
                }
            }
        }
        #expect(checked > 0)
    }

    @Test func invalidBatch3FigureFallsBackToTheModelsOwnDrawing() {
        let free = Illustration(title: "t", width: 10, height: 6, parameters: [], elements: [.init(kind: .point, x: "1", y: "1")])
        var withBadPremade = free
        withBadPremade.premade = PremadeFigure.sample("modulus", #"{"f": "1/x", "xMin": -1, "xMax": 1}"#)
        #expect(withBadPremade.applyingPremadeFigure(language: "English").elements.count == 1)
    }
}

extension AnimatedFigureCheck {
    /// Shown elements and labels at `time`, for tests that only need a count.
    static func shownCount(_ scene: Illustration, at time: Double) -> Int {
        let compiled = CompiledIllustration(scene)
        return scene.elements.filter { element in
            guard let visible = element.visible else { return true }
            guard let value = compiled.value(visible, values(at: time)), value.isFinite else { return false }
            return value > 0
        }.count
    }
}
