//
//  PremadeFigureAnimated.swift
//  LearnLayer
//

import Foundation

/// Animated premade figures (calculus and algorithms). The model gives only
/// `{ "type", "params" }`; the app computes the maths and draws. Each figure
/// reveals or moves over the scene's `duration` and rests on its finished
/// picture for the last fifth, so a paused frame at 80 % is complete.
/// Unknown types or invalid params return nil, and free-form generation runs.
extension PremadeFigure {
    enum AnimatedKind: String, CaseIterable {
        // Calculus 1
        case limitApproach, tangentLine, taylorPolynomials, riemannSums, revolutionVolume
        case signTable, variationTable, piecewiseFunction, rationalAsymptotes, expLog
        // Calculus 2
        case seriesPartialSums, slopeField, polarCurve, parametricCurve
        // Calculus 3
        case levelCurves, surface3D, gradientField, doubleIntegralRegion
        case cylindricalSpherical, vectorField2D, characteristicsPDE
        // Algorithms
        case arrayBars, binarySearch, linkedList, stackQueue, binaryTree
        case heap, hashTable, graph, complexityChart
        // Physics scenes (pt-PT labels, stepped playback)
        case motionScene, verticalThrow, inclinedBlock
    }

    /// Animated kinds the model and gallery may use. Compilers for other kinds stay in the app for later.
    static let offeredAnimatedKinds: [AnimatedKind] = AnimatedKind.allCases.filter { kind in
        switch kind {
        case .surface3D, .gradientField: return false
        default: return true
        }
    }

    /// Whether this figure is offered to the model (gallery, prompt, `compile`).
    func isOfferedAnimatedFigure() -> Bool {
        guard let kind = AnimatedKind(rawValue: type) else { return false }
        switch kind {
        case .surface3D, .gradientField: return false
        case .complexityChart: return params["curves"] == nil
        default: return true
        }
    }

    func compileAnimated(title: String, language: String) -> Illustration? {
        guard let kind = AnimatedKind(rawValue: type) else { return compileBatch2(title: title, language: language) }
        guard isOfferedAnimatedFigure() else { return nil }
        let scene: Illustration?
        switch kind {
        case .limitApproach: scene = compileLimitApproach(title: title, language: language)
        case .tangentLine: scene = compileTangentLine(title: title, language: language)
        case .taylorPolynomials: scene = compileTaylor(title: title, language: language)
        case .riemannSums: scene = compileRiemann(title: title, language: language)
        case .revolutionVolume: scene = compileRevolution(title: title, language: language)
        case .signTable: scene = compileSignTable(title: title, language: language)
        case .variationTable: scene = compileVariationTable(title: title, language: language)
        case .piecewiseFunction: scene = compilePiecewise(title: title, language: language)
        case .rationalAsymptotes: scene = compileRationalAsymptotes(title: title, language: language)
        case .expLog: scene = compileExpLog(title: title, language: language)
        case .seriesPartialSums: scene = compileSeries(title: title, language: language)
        case .slopeField: scene = compileSlopeField(title: title, language: language)
        case .polarCurve: scene = compilePolar(title: title, language: language)
        case .parametricCurve: scene = compileParametric(title: title, language: language)
        case .levelCurves: scene = compileLevelCurves(title: title, language: language)
        case .surface3D: scene = compileSurface(title: title, language: language)
        case .gradientField: scene = compileGradientField(title: title, language: language)
        case .doubleIntegralRegion: scene = compileDoubleIntegral(title: title, language: language)
        case .cylindricalSpherical: scene = compileCoordinates(title: title, language: language)
        case .vectorField2D: scene = compileVectorField(title: title, language: language)
        case .characteristicsPDE: scene = compileCharacteristics(title: title, language: language)
        case .arrayBars: scene = compileArrayBars(title: title, language: language)
        case .binarySearch: scene = compileBinarySearch(title: title, language: language)
        case .linkedList: scene = compileLinkedList(title: title, language: language)
        case .stackQueue: scene = compileStackQueue(title: title, language: language)
        case .binaryTree: scene = compileBinaryTree(title: title, language: language)
        case .heap: scene = compileHeap(title: title, language: language)
        case .hashTable: scene = compileHashTable(title: title, language: language)
        case .graph: scene = compileGraph(title: title, language: language)
        case .complexityChart: scene = compileComplexity(title: title, language: language)
        case .motionScene: scene = compileMotionScene(title: title, language: language)
        case .verticalThrow: scene = compileVerticalThrow(title: title, language: language)
        case .inclinedBlock: scene = compileInclinedBlock(title: title, language: language)
        }
        // A figure the renderer could not draw is not offered: free-form runs instead.
        guard let scene, CompiledIllustration(scene).isDrawable, !scene.elements.isEmpty else { return nil }
        return scene
    }

    // MARK: Reading params

    func numberParam(_ key: String) -> Double? {
        guard let value = params[key]?.number, value.isFinite else { return nil }
        return value
    }

    func numbersParam(_ key: String) -> [Double]? {
        guard let entries = params[key]?.asArray else { return nil }
        let values = entries.compactMap(\.number).filter(\.isFinite)
        return values.count == entries.count ? values : nil
    }

    func textParam(_ key: String) -> String? {
        guard let text = params[key]?.string?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        return text
    }

    func objectsParam(_ key: String) -> [[String: PremadeValue]]? {
        guard let entries = params[key]?.asArray else { return nil }
        var objects: [[String: PremadeValue]] = []
        for entry in entries {
            guard case .object(let object) = entry else { return nil }
            objects.append(object)
        }
        return objects
    }

    /// A figure built from JSON params, for samples and tests.
    static func sample(_ type: String, _ json: String) -> PremadeFigure {
        let params = (try? JSONDecoder().decode([String: PremadeValue].self, from: Data(json.utf8))) ?? [:]
        return PremadeFigure(type: type, params: params)
    }
}

// MARK: - Time written as expressions

/// The renderer evaluates these every frame with `t` in seconds, from 0 to
/// `duration`, then repeats.
enum Anim {
    static func n(_ value: Double) -> String { String(format: "%.5f", value) }

    /// A number safe to embed in an expression.
    static func lit(_ value: Double) -> String { value < 0 ? "(\(n(value)))" : n(value) }

    static func clamp01(_ u: String) -> String { "((abs(\(u))-abs(\(u)-1)+1)/2)" }

    /// 0 before t0, 1 after t1, a straight line between.
    static func ramp(_ t0: Double, _ t1: Double) -> String {
        clamp01("((t-\(lit(t0)))/\(n(max(t1 - t0, 0.001))))")
    }

    /// Smooth ease in/out on top of `ramp` (smoothstep).
    static func smoothRamp(_ t0: Double, _ t1: Double) -> String {
        let u = ramp(t0, t1)
        return "(\(u)*\(u)*(3-2*\(u)))"
    }

    /// Sinusoidal ease in/out: gentle at both ends, for calm motion. Short on purpose, since
    /// every expression is parsed whole and the ramp is repeated in many of them.
    static func smootherRamp(_ t0: Double, _ t1: Double) -> String {
        "(0.5-0.5*cos(pi*\(ramp(t0, t1))))"
    }

    /// Calm ease in/out that overshoots 1 by about 1 % near the end and settles: a soft spring.
    static func springRamp(_ t0: Double, _ t1: Double) -> String {
        let u = ramp(t0, t1)
        return "(\(smootherRamp(t0, t1))+0.07*\(u)*sin(pi*\(u)))"
    }

    /// Like `simTime` but on the calm sinusoidal ease.
    static func calmTime(tMax: Double, from: Double, to: Double) -> String {
        "\(lit(tMax))*\(smootherRamp(from, to))"
    }

    /// Simulation time τ in [0, tMax], eased between `from` and `to` on the scene clock `t`.
    static func simTime(tMax: Double, from: Double, to: Double) -> String {
        "\(lit(tMax))*(\(smoothRamp(from, to)))"
    }

    /// Shown (positive) once t passes t0.
    static func after(_ t0: Double) -> String { "t-\(lit(t0))" }

    /// Shown (positive) only while t0 < t < t1.
    static func window(_ t0: Double, _ t1: Double) -> String { "\(n(t1 - t0))-abs(2*t-\(lit(t0 + t1)))" }

    /// `expression` held between `low` and `high`.
    static func clamp(_ expression: String, _ low: Double, _ high: Double) -> String {
        let floored = "((\(expression)) + \(lit(low)) + abs((\(expression)) - \(lit(low))))/2"
        return "((\(floored)) + \(lit(high)) - abs((\(floored)) - \(lit(high))))/2"
    }

    /// A duration that lets the animation end at 80 % and rest.
    static func duration(endingAt end: Double) -> Double { max(4, end / 0.8) }
}

extension Expression {
    /// The expression as text with each variable in `names` replaced by its text.
    func text(replacing names: [String: String]) -> String {
        switch self {
        case .number(let value): return value < 0 ? "(\(String(format: "%.10f", value)))" : String(format: "%.10f", value)
        case .variable(let variable): return names[variable].map { "(\($0))" } ?? variable
        case .unary(let op, let operand): return "(\(op)\(operand.text(replacing: names)))"
        case .binary(let op, let left, let right): return "(\(left.text(replacing: names))\(op)\(right.text(replacing: names)))"
        case .function(let function, let argument): return "\(function)(\(argument.text(replacing: names)))"
        }
    }

    func text(replacing name: String, with replacement: String) -> String { text(replacing: [name: replacement]) }
}

/// A function of x the model wrote, checked and ready to evaluate or draw.
struct PlottedFunction {
    let text: String
    private let expression: Expression

    init?(_ text: String?) {
        guard let text, let parsed = try? Expression(text), parsed.variables.isSubset(of: ["x"]) else { return nil }
        self.text = text
        expression = parsed
    }

    func value(_ x: Double) -> Double { expression.evaluate(["x": x]) }

    /// The expression with `x` replaced, for a curve element in the parameter `s`.
    func text(replacing replacement: String) -> String { expression.text(replacing: "x", with: replacement) }
}

/// An expression in two variables (x, y), for fields and surfaces.
struct PlottedField {
    let text: String
    private let expression: Expression

    init?(_ text: String?) {
        guard let text, let parsed = try? Expression(text), parsed.variables.isSubset(of: ["x", "y"]) else { return nil }
        self.text = text
        expression = parsed
    }

    func value(_ x: Double, _ y: Double) -> Double { expression.evaluate(["x": x, "y": y]) }
}

struct Point2D: Equatable {
    var x: Double
    var y: Double
}

struct Segment2D: Equatable {
    var x1: Double
    var y1: Double
    var x2: Double
    var y2: Double
}

struct CurveRun: Equatable {
    var from: Double
    var to: Double
}

// MARK: - Plot frame

/// Maths coordinates mapped into the 10 × 6 world.
struct PremadeFrame {
    var xLow: Double
    var xHigh: Double
    var yLow: Double
    var yHigh: Double
    var left = 1.4
    var right = 9.2
    var bottom = 1.35
    var top = 5.0

    var kx: Double { (right - left) / (xHigh - xLow) }
    var ky: Double { (top - bottom) / (yHigh - yLow) }
    func x(_ value: Double) -> Double { left + (value - xLow) * kx }
    func y(_ value: Double) -> Double { bottom + (value - yLow) * ky }
    func contains(x value: Double) -> Bool { value >= xLow && value <= xHigh }
    func contains(y value: Double) -> Bool { value >= yLow && value <= yHigh }

    /// World x of an expression written in maths x.
    func xText(_ expression: String) -> String {
        "\(Anim.n(left)) + ((\(expression)) - \(Anim.lit(xLow)))*\(Anim.lit(kx))"
    }

    func yText(_ expression: String) -> String {
        "\(Anim.n(bottom)) + ((\(expression)) - \(Anim.lit(yLow)))*\(Anim.lit(ky))"
    }

    /// World position of the x axis and of the y axis (at zero, else the near edge).
    var axisY: Double { contains(y: 0) ? y(0) : (yLow > 0 ? bottom : top) }
    var axisX: Double { contains(x: 0) ? x(0) : (xLow > 0 ? left : right) }

    /// A frame whose y range holds most of the functions' values over [xLow, xHigh].
    static func fitting(_ functions: [PlottedFunction], xLow: Double, xHigh: Double, include: [Double] = []) -> PremadeFrame {
        var values: [Double] = []
        for function in functions {
            for index in 0...200 {
                values.append(function.value(xLow + (xHigh - xLow) * Double(index) / 200))
            }
        }
        return fitting(values: values, xLow: xLow, xHigh: xHigh, include: include)
    }

    /// A frame whose y range holds the middle 94 % of `values`, and all of `include`.
    static func fitting(values: [Double], xLow: Double, xHigh: Double, include: [Double] = []) -> PremadeFrame {
        let sorted = values.filter { $0.isFinite && abs($0) < 1e6 }.sorted()
        var low = sorted.isEmpty ? -1 : sorted[Int(Double(sorted.count - 1) * 0.03)]
        var high = sorted.isEmpty ? 1 : sorted[Int(Double(sorted.count - 1) * 0.97)]
        for extra in include where extra.isFinite {
            low = min(low, extra)
            high = max(high, extra)
        }
        if high - low < 1e-9 { low -= 1; high += 1 }
        let pad = (high - low) * 0.12
        return PremadeFrame(xLow: xLow, xHigh: xHigh, yLow: low - pad, yHigh: high + pad)
    }

    /// Equal units on both axes, the ranges grown to fill the box.
    static func equalScale(minX: Double, maxX: Double, minY: Double, maxY: Double, left: Double = 1.4, right: Double = 9.2,
                           bottom: Double = 1.35, top: Double = 5.0) -> PremadeFrame {
        var spanX = max(maxX - minX, 1e-6), spanY = max(maxY - minY, 1e-6)
        spanX *= 1.1
        spanY *= 1.1
        let aspect = (right - left) / (top - bottom)
        if spanX / spanY < aspect { spanX = spanY * aspect } else { spanY = spanX / aspect }
        let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
        return PremadeFrame(xLow: cx - spanX / 2, xHigh: cx + spanX / 2, yLow: cy - spanY / 2, yHigh: cy + spanY / 2,
                            left: left, right: right, bottom: bottom, top: top)
    }

    /// Stretches of [from, to] where the function is finite and inside the frame,
    /// found by sampling and bisecting the edges, so a curve never leaves the box.
    func runs(of function: PlottedFunction, from: Double, to: Double, samples: Int = 240) -> [CurveRun] {
        guard to > from else { return [] }
        func inside(_ x: Double) -> Bool {
            let value = function.value(x)
            return value.isFinite && value >= yLow && value <= yHigh
        }
        func edge(inside good: Double, outside bad: Double) -> Double {
            var good = good, bad = bad
            for _ in 0..<40 {
                let middle = (good + bad) / 2
                if inside(middle) { good = middle } else { bad = middle }
            }
            return good
        }
        let step = (to - from) / Double(samples)
        var runs: [CurveRun] = []
        var start: Double?
        var previous = from
        for index in 0...samples {
            let x = index == samples ? to : from + step * Double(index)
            if inside(x) {
                if start == nil { start = index == 0 ? x : edge(inside: x, outside: previous) }
            } else if let begin = start {
                runs.append(CurveRun(from: begin, to: edge(inside: previous, outside: x)))
                start = nil
            }
            previous = x
        }
        if let begin = start { runs.append(CurveRun(from: begin, to: to)) }
        return runs.filter { $0.to - $0.from > step * 0.2 }
    }
}

// MARK: - Label placement

/// Boxes of the labels written so far, so a new one keeps clear of them.
struct LabelBoard {
    struct Box: Equatable {
        var minX: Double
        var maxX: Double
        var minY: Double
        var maxY: Double

        func overlaps(_ other: Box) -> Bool {
            // The boxes are taller than the text, so boxes that only just touch (ticks a label's height apart) do not overlap.
            let margin = 0.01
            return minX < other.maxX - margin && other.minX < maxX - margin && minY < other.maxY - margin && other.minY < maxY - margin
        }
    }

    static let charWidth = 0.13
    static let labelHeight = 0.46
    static let room = Box(minX: 0.12, maxX: 9.88, minY: 0.23, maxY: 5.77)

    private(set) var boxes: [Box] = []
    /// Small boxes along drawn strokes: labels that name something stay off them when they can.
    private(set) var strokes: [Box] = []

    static func box(_ text: String, x: Double, y: Double, anchor: String) -> Box {
        let width = Double(text.count) * charWidth
        let minX = anchor == "trailing" ? x - width : anchor == "center" ? x - width / 2 : x
        return Box(minX: minX, maxX: minX + width, minY: y - labelHeight / 2, maxY: y + labelHeight / 2)
    }

    /// `clearance` keeps the box that far from every label already placed (axis tick numbers included), not just off them.
    func isFree(_ box: Box, avoidingStrokes: Bool = false, clearance: Double = 0) -> Bool {
        guard box.minX >= Self.room.minX, box.maxX <= Self.room.maxX, box.minY >= Self.room.minY, box.maxY <= Self.room.maxY else { return false }
        let apart = Box(minX: box.minX - clearance, maxX: box.maxX + clearance, minY: box.minY - clearance, maxY: box.maxY + clearance)
        if boxes.contains(where: { $0.overlaps(apart) }) { return false }
        return !avoidingStrokes || !strokes.contains { $0.overlaps(box) }
    }

    mutating func reserve(_ box: Box) { boxes.append(box) }

    mutating func reserveStroke(x: Double, y: Double) {
        strokes.append(Box(minX: x - 0.07, maxX: x + 0.07, minY: y - 0.07, maxY: y + 0.07))
    }
}

// MARK: - Canvas

/// Collects a figure's elements in the 10 × 6 world.
protocol WorldValue { var worldText: String { get } }
extension Double: WorldValue { var worldText: String { Anim.n(self) } }
extension Int: WorldValue { var worldText: String { Anim.n(Double(self)) } }
extension String: WorldValue { var worldText: String { self } }

struct FigureCanvas {
    let words: TemplateWords
    let portuguese: Bool
    var elements: [Illustration.Element] = []
    var board = LabelBoard()
    /// Times when each interactive step completes (see `IllustrationStepPlayback`).
    var stepBoundaries: [Double] = []

    init(language: String) {
        words = TemplateWords(language: language)
        portuguese = language.lowercased().contains("portug")
    }

    /// The Portuguese or the English wording.
    func say(_ pt: String, _ en: String) -> String { portuguese ? pt : en }

    /// A number with the language's decimal mark.
    func number(_ value: Double, digits: Int = 3) -> String { words.number(value, digits: digits) }

    /// A whole number without scientific notation (e.g. 230, not 2,30×10²).
    func integer(_ value: Double) -> String {
        let text = String(format: "%.0f", value.rounded())
        return words.decimalComma ? text.replacingOccurrences(of: ".", with: ",") : text
    }

    /// Items in a row, split by "; " where the decimal mark is a comma so the two cannot be confused.
    func list(_ items: [String]) -> String { items.joined(separator: words.decimalComma ? "; " : ", ") }

    mutating func line(_ x: some WorldValue, _ y: some WorldValue, _ x2: some WorldValue, _ y2: some WorldValue,
                       color: String? = nil, dashed: Bool = false, visible: String? = nil) {
        if let ax = Double(x.worldText), let ay = Double(y.worldText), let bx = Double(x2.worldText), let by = Double(y2.worldText) {
            for step in 0...20 { board.reserveStroke(x: ax + (bx - ax) * Double(step) / 20, y: ay + (by - ay) * Double(step) / 20) }
        }
        elements.append(.init(kind: .line, x: x.worldText, y: y.worldText, x2: x2.worldText, y2: y2.worldText,
                              color: color, dashed: dashed ? true : nil, visible: visible))
    }

    mutating func arrow(_ x: some WorldValue, _ y: some WorldValue, _ x2: some WorldValue, _ y2: some WorldValue,
                        color: String? = nil, visible: String? = nil) {
        elements.append(.init(kind: .arrow, x: x.worldText, y: y.worldText, x2: x2.worldText, y2: y2.worldText,
                              color: color, visible: visible))
    }

    mutating func dot(_ x: some WorldValue, _ y: some WorldValue, color: String? = "accent", visible: String? = nil) {
        elements.append(.init(kind: .point, x: x.worldText, y: y.worldText, color: color, visible: visible))
    }

    /// A circle; under about 0.09 it is drawn as an open point.
    mutating func ring(_ x: some WorldValue, _ y: some WorldValue, radius: some WorldValue, text: String? = nil,
                       color: String? = nil, dashed: Bool = false, fill: Double? = nil, stroke: Bool = true, shading: String? = nil,
                       visible: String? = nil) {
        elements.append(.init(kind: .circle, x: x.worldText, y: y.worldText, r: radius.worldText, text: text,
                              color: color, dashed: dashed ? true : nil, fill: fill, stroke: stroke ? nil : false, shading: shading,
                              visible: visible))
    }

    /// A box with its bottom-left corner at (x, y); a negative height hangs below.
    mutating func box(_ x: some WorldValue, _ y: some WorldValue, width: some WorldValue, height: some WorldValue,
                      text: String? = nil, color: String? = nil, dashed: Bool = false, visible: String? = nil) {
        elements.append(.init(kind: .rect, x: x.worldText, y: y.worldText, w: width.worldText, h: height.worldText,
                              text: text, color: color, dashed: dashed ? true : nil, visible: visible))
    }

    mutating func curve(x: String, y: String, from: String, to: String, color: String? = nil, dashed: Bool = false,
                        fill: Double? = nil, stroke: Bool = true, visible: String? = nil) {
        elements.append(.init(kind: .curve, color: color, dashed: dashed ? true : nil, fill: fill, stroke: stroke ? nil : false, curveX: x, curveY: y,
                              from: from, to: to, visible: visible))
    }

    /// Text at an exact spot. With `claim`, it is dropped when it would cover another label. `sentence` is the whole sentence
    /// when `text` is only its first line.
    @discardableResult
    mutating func label(_ text: String, _ x: Double, _ y: Double, anchor: String = "center", color: String? = "white",
                        visible: String? = nil, claim: Bool = true, avoidStrokes: Bool = false, clearance: Double = 0,
                        sentence: String? = nil) -> Bool {
        if claim {
            let box = LabelBoard.box(text, x: x, y: y, anchor: anchor)
            guard board.isFree(box, avoidingStrokes: avoidStrokes, clearance: clearance) else { return false }
            board.reserve(box)
        }
        elements.append(.init(kind: .label, x: Anim.n(x), y: Anim.n(y), text: text, color: color, visible: visible, anchor: anchor,
                              sentence: sentence))
        return true
    }

    /// Text whose position is an expression in time, so it travels with what it names. It is not checked against other labels.
    mutating func movingLabel(_ text: String, _ x: String, _ y: String, anchor: String = "center", color: String? = "white", visible: String? = nil) {
        elements.append(.init(kind: .label, x: x, y: y, text: text, color: color, visible: visible, anchor: anchor))
    }

    /// Text beside a point: to its right, else to its left, nudged up or down until nothing is in the way.
    @discardableResult
    mutating func labelBeside(_ text: String, _ x: Double, _ y: Double, color: String? = "white", visible: String? = nil,
                              clearance: Double = 0) -> Bool {
        for avoid in [true, false] {
            for gap in [0.14, 0.5] {
                for dy in [0.3, -0.3, 0.72, -0.72, 0.0, 1.1, -1.1, 1.6, -1.6] {
                    if label(text, x + gap, y + dy, anchor: "leading", color: color, visible: visible, avoidStrokes: avoid, clearance: avoid ? clearance : 0) { return true }
                    if label(text, x - gap, y + dy, anchor: "trailing", color: color, visible: visible, avoidStrokes: avoid, clearance: avoid ? clearance : 0) { return true }
                }
            }
        }
        return false
    }

    /// A line of words for a result: row 0 above the picture, row 1 below it.
    @discardableResult
    mutating func caption(_ text: String, row: Int = 0, color: String? = "white", visible: String? = nil, claim: Bool = true) -> Bool {
        label(text, 5.3, row == 0 ? 5.5 : 0.5, anchor: "center", color: color, visible: visible, claim: claim)
    }

    /// Axes through zero where it lies in the frame, with a few numbered ticks.
    /// With `xNameBeyond` (or `nameBeyondArrow`), the name of the x axis stands past the arrow's tip instead of above the axis, for curves that end at the right edge.
    mutating func axes(_ frame: PremadeFrame, xName: String = "x", yName: String = "y", ticks: Bool = true, visible: String? = nil,
                       xNameBeyond: Bool = false, nameBeyondArrow: Bool = false, titles: Bool = true) {
        let ay = frame.axisY, ax = frame.axisX
        arrow(frame.left, ay, frame.right + 0.2, ay, color: "muted", visible: visible)
        arrow(ax, frame.bottom, ax, frame.top + 0.2, color: "muted", visible: visible)
        if titles { axisTitles(frame, xName: xName, yName: yName, xNameBeyond: xNameBeyond || nameBeyondArrow, visible: visible) }
        if ticks { axisTicks(frame, visible: visible) }
    }

    /// The names of the axes. A figure with curves calls `axes(titles: false)` first and this after drawing them,
    /// so each name keeps clear of them: past the arrow's tip, above or below the axis, as there is room.
    mutating func axisTitles(_ frame: PremadeFrame, xName: String, yName: String, xNameBeyond: Bool = false, visible: String? = nil) {
        let ay = frame.axisY, ax = frame.axisX
        let beyond = (frame.right + 0.3, ay, "leading"), above = (frame.right + 0.1, ay + 0.3, "trailing"), below = (frame.right + 0.1, ay - 0.8, "trailing")
        let spots = xNameBeyond ? [beyond, above, below] : [above, beyond, below]
        if !spots.contains(where: { label(xName, $0.0, $0.1, anchor: $0.2, color: "white", visible: visible, avoidStrokes: true) }) {
            label(xName, spots[0].0, spots[0].1, anchor: spots[0].2, color: "white", visible: visible)
        }
        let tops = [(ax + 0.18, frame.top - 0.05, "leading"), (ax - 0.18, frame.top - 0.05, "trailing"), (ax + 0.18, frame.top + 0.3, "leading")]
        if !tops.contains(where: { label(yName, $0.0, $0.1, anchor: $0.2, color: "white", visible: visible, avoidStrokes: true) }) {
            label(yName, tops[0].0, tops[0].1, anchor: tops[0].2, color: "white", visible: visible)
        }
    }

    /// The numbered ticks of `axes`. A figure with curves calls `axes(ticks: false)` first and this after drawing them,
    /// so each number finds a spot the curves do not cross.
    mutating func axisTicks(_ frame: PremadeFrame, visible: String? = nil) {
        let ay = frame.axisY, ax = frame.axisX
        let xStep = TemplateBuilder.step(for: frame.xHigh - frame.xLow)
        var value = (frame.xLow / xStep).rounded(.up) * xStep
        while value <= frame.xHigh + 1e-9 {
            if abs(value) > 1e-9 { tick(horizontal: true, at: frame.x(value), on: ay, text: number(value), visible: visible) }
            value += xStep
        }
        let yStep = TemplateBuilder.step(for: frame.yHigh - frame.yLow)
        value = (frame.yLow / yStep).rounded(.up) * yStep
        while value <= frame.yHigh + 1e-9 {
            if abs(value) > 1e-9 { tick(horizontal: false, at: frame.y(value), on: ax, text: number(value), visible: visible) }
            value += yStep
        }
    }

    /// The number beside its tick: under the axis, else above it, else further away (then without the mark).
    private mutating func tick(horizontal: Bool, at position: Double, on axis: Double, text: String, visible: String?) {
        if horizontal {
            for (offset, marked) in [(-0.3, true), (0.3, true), (-0.62, false), (0.62, false)] {
                if label(text, position, axis + offset, anchor: "center", color: "muted", visible: visible, avoidStrokes: true) {
                    if marked { line(position, axis - 0.06, position, axis + 0.06, color: "muted", visible: visible) }
                    return
                }
            }
        } else {
            for (offset, marked) in [(-0.14, true), (0.14, true), (-0.45, false), (0.45, false)] {
                if label(text, axis + offset, position, anchor: offset < 0 ? "trailing" : "leading", color: "muted", visible: visible, avoidStrokes: true) {
                    if marked { line(axis - 0.06, position, axis + 0.06, position, color: "muted", visible: visible) }
                    return
                }
            }
        }
    }

    /// Marks a stretch of a curve as drawn, so labels placed afterwards keep clear of it.
    mutating func reserveStrokes(along points: [Point2D]) {
        for point in points { board.reserveStroke(x: point.x, y: point.y) }
    }

    /// The graph of `function` from `from` to `to`, drawn left to right between the times.
    mutating func plot(_ function: PlottedFunction, in frame: PremadeFrame, from: Double, to: Double, color: String? = "white",
                       dashed: Bool = false, start: Double = 0, end: Double = 0, eased: Bool = false, visible: String? = nil) {
        let runs = frame.runs(of: function, from: from, to: to)
        guard let first = runs.first, let last = runs.last else { return }
        let curveX = frame.xText("s"), curveY = frame.yText(function.text(replacing: "s"))
        // `eased` follows the calm physics clock (`Anim.calmTime`), so a time cursor sits on the drawn head.
        let progress = eased ? Anim.smootherRamp(start, end) : Anim.ramp(start, end)
        let head = end > start ? "\(Anim.n(first.from)) + (\(Anim.n(last.to - first.from)))*\(progress)" : ""
        for run in runs {
            for step in 0...60 {
                let x = run.from + (run.to - run.from) * Double(step) / 60
                board.reserveStroke(x: frame.x(x), y: frame.y(function.value(x)))
            }
            let stop = end > start
                ? "\(Anim.n(run.from)) + (\(Anim.n(run.to - run.from)))*\(Anim.clamp01("((\(head) - \(Anim.lit(run.from)))/\(Anim.n(run.to - run.from)))"))"
                : Anim.n(run.to)
            curve(x: curveX, y: curveY, from: Anim.n(run.from), to: stop, color: color, dashed: dashed, visible: visible)
        }
    }

    mutating func recordSteps(_ boundaries: [Double]) {
        stepBoundaries = boundaries
    }

    func illustration(title: String, duration: Double, parameters: [Illustration.Parameter] = []) -> Illustration {
        var scene = Illustration(title: title, width: 10, height: 6, duration: duration,
                                 parameters: parameters.isEmpty ? nil : parameters, elements: elements)
        if !stepBoundaries.isEmpty {
            scene.stepPlayback = IllustrationStepPlayback(boundaries: stepBoundaries)
        }
        return scene
    }
}
