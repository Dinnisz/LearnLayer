//
//  Illustration.swift
//  LearnLayer
//

import Foundation

/// An illustration the model describes and the app draws and animates: a
/// projectile, charges and their field lines, a circuit with its current, a
/// counter's states. Positions are expressions in the time `t` and in the
/// scene's parameters, which the student can drag; the model never writes
/// drawing code.
///
/// World coordinates: x to the right, y up, from (0, 0) to (width, height).
struct Illustration: Codable {
    var title: String
    var width: Double
    var height: Double
    /// Seconds before the motion repeats; nil or 0 for a still picture.
    var duration: Double?
    var parameters: [Parameter]?
    var elements: [Element]
    /// A drawing the app lays out itself (a function, a data series…); its
    /// elements are compiled from it.
    var template: IllustrationTemplate?
    /// A verified premade figure (`type` + `params`); the app draws it locally.
    var premade: PremadeFigure?
    /// The model needs a free-form picture and no premade or template fit.
    var needsFigure: Bool?
    /// The model drew free-form what must come as a template, twice: not drawn.
    var rejected: Bool?
    /// Marks whose coordinates as written aren't on the curve: the solution may be wrong.
    var disagreements: [String]?
    /// Step times for interactive premades (previous / next in the illustration view).
    var stepPlayback: IllustrationStepPlayback?
    /// Set when the figure's sphere is the tutor's own body on a trip: until this second the
    /// stage keeps its body hidden and passes its resting point in as `mascotX`, `mascotY`.
    var mascotHoldsUntil: Double?

    struct Parameter: Codable {
        var name: String
        var label: String?
        var value: Double
        var min: Double
        var max: Double
    }

    struct Element: Codable {
        enum Kind: String, Codable {
            /// A dot at (x, y).
            case point
            /// From (x, y) to (x2, y2); a wire when it has a current.
            case line
            /// A vector from (x, y) to (x2, y2): a force, a velocity, a field.
            case arrow
            /// Centre (x, y), radius r.
            case circle
            /// Bottom-left corner (x, y), size w × h.
            case rect
            /// Text at (x, y).
            case label
            /// The points (curveX(s), curveY(s)) for s from `from` to `to`.
            case curve
            /// A spring from (x, y) to (x2, y2).
            case spring
            /// A point charge q at (x, y); field lines start or end on it.
            case charge
            /// The electric field lines of every charge in the scene.
            case fieldLines
            /// A circuit component from (x, y) to (x2, y2), named by `component`.
            case component
            /// A state of a state machine: a circle at (x, y) with `text`.
            case state
            /// An arrow between two states' centres (x, y) → (x2, y2), with `text`.
            case transition
            /// A fixed outline (`points`, local units) placed at (x, y), scaled by (w, h), and
            /// blended from a circle of radius r as `morph` goes 0 → 1; `from`/`to` (0–1) draw part of it.
            case shape
        }

        var kind: Kind
        var x: String?
        var y: String?
        /// For a label: the point it names, which it stays beside.
        var x2: String?
        var y2: String?
        var r: String?
        var w: String?
        var h: String?
        var text: String?
        /// "white" (default), "accent", "second", "muted", or "shadow" (black, for soft shadows).
        var color: String?
        var dashed: Bool?
        /// For a circle or a closed curve: also fill it with its colour at this opacity (0–1).
        var fill: Double?
        /// False: a curve is only filled, with no outline (soft bands and shadows).
        var stroke: Bool?
        /// For a filled circle: 0 is flat, 1 a shaded sphere (radial gradient lit from the upper left).
        var shading: String?
        var curveX: String?
        var curveY: String?
        var from: String?
        var to: String?
        /// For a shape: 0 is a circle of radius `r`, 1 the outline.
        var morph: String?
        /// For a shape: the outline, evenly spaced along its length so a circle can flow into it.
        var points: [[Double]]?
        /// For a charge.
        var q: String?
        /// resistor, capacitor, inductor, source, battery, switch, lamp, ground.
        var component: String?
        /// Current along a line or component, in the direction (x, y) → (x2, y2):
        /// dots move along it at a speed in proportion.
        var current: String?
        /// Highlighted while this is > 0 (the current state).
        var active: String?
        /// Drawn only while this is > 0.
        var visible: String?
        /// For a label: which point of the text is (x, y), "leading" (the
        /// default), "trailing" or "center". A label that names it is drawn
        /// exactly there (an axis's numbers and name); any other steps aside
        /// when it would cover a label, a dot or a stroke.
        var anchor: String?
        /// For the first line of a sentence drawn over several lines: the whole sentence, so it can be read back as one label.
        var sentence: String?
    }

    static func loadSamples() -> [Illustration] {
        guard let url = Bundle.main.url(forResource: "MockIllustrations", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { return [] }
        return (try? JSONDecoder().decode([Illustration].self, from: data)) ?? []
    }
}

/// A scene with its expressions parsed once, evaluated every frame.
final class CompiledIllustration {
    let scene: Illustration
    private var parsed: [String: Expression] = [:]
    /// Expressions that failed to read, so the scene can say it is broken.
    private(set) var unreadable: [String] = []
    /// Expressions that start from where the tutor's body rests (`mascotX`, `mascotY`).
    private var startsAtMascot: Set<String> = []

    /// The names a scene uses for the point where the tutor's body is when a figure begins;
    /// the stage supplies them, and a view with no tutor falls back to `defaultMascotStart`.
    static let mascotStartNames = ["mascotX", "mascotY"]
    static let defaultMascotStart = Point2D(x: 0.7, y: 5.0)

    init(_ scene: Illustration) {
        self.scene = scene
        for element in scene.elements {
            for text in [element.x, element.y, element.x2, element.y2, element.r, element.w, element.h,
                         element.curveX, element.curveY, element.from, element.to, element.morph, element.shading, element.q,
                         element.current, element.active, element.visible].compactMap({ $0 }) {
                if parsed[text] == nil {
                    if let expression = try? Expression(text) {
                        parsed[text] = expression
                        if text.contains(Self.mascotStartNames[0]) || text.contains(Self.mascotStartNames[1]) { startsAtMascot.insert(text) }
                    } else {
                        unreadable.append(text)
                    }
                }
            }
        }
    }

    /// Nil when absent or unreadable; NaN when undefined at these values.
    func value(_ text: String?, _ values: [String: Double]) -> Double? {
        guard let text, let expression = parsed[text] else { return nil }
        if startsAtMascot.contains(text), values[Self.mascotStartNames[0]] == nil {
            var filled = values
            filled[Self.mascotStartNames[0]] = Self.defaultMascotStart.x
            filled[Self.mascotStartNames[1]] = Self.defaultMascotStart.y
            return expression.evaluate(filled)
        }
        return expression.evaluate(values)
    }

    /// Every name the expressions use that isn't t, s or a parameter: the
    /// scene can't be drawn with these left undefined.
    var undefinedNames: Set<String> {
        let known = Set(["t", "s", "revealed", "step"] + Self.mascotStartNames + (scene.parameters ?? []).map(\.name))
        return parsed.values.reduce(into: Set<String>()) { $0.formUnion($1.variables) }.subtracting(known)
    }

    /// Readable and complete: every expression parses and uses only known names.
    var isDrawable: Bool { unreadable.isEmpty && undefinedNames.isEmpty && scene.width > 0 && scene.height > 0 }
}

// A template the app can't read is dropped, not the whole drawing.
extension Illustration {
    private enum CodingKeys: String, CodingKey {
        case title, width, height, duration, parameters, elements, template, premade, needsFigure, rejected, disagreements, stepPlayback, mascotHoldsUntil
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        width = try container.decodeIfPresent(Double.self, forKey: .width) ?? 10
        height = try container.decodeIfPresent(Double.self, forKey: .height) ?? 6
        duration = try? container.decodeIfPresent(Double.self, forKey: .duration)
        parameters = try? container.decodeIfPresent([Parameter].self, forKey: .parameters)
        elements = try container.decodeIfPresent([Element].self, forKey: .elements) ?? []
        template = try? container.decodeIfPresent(IllustrationTemplate.self, forKey: .template)
        premade = try? container.decodeIfPresent(PremadeFigure.self, forKey: .premade)
        needsFigure = try? container.decodeIfPresent(Bool.self, forKey: .needsFigure)
        rejected = try? container.decodeIfPresent(Bool.self, forKey: .rejected)
        disagreements = try? container.decodeIfPresent([String].self, forKey: .disagreements)
        stepPlayback = try? container.decodeIfPresent(IllustrationStepPlayback.self, forKey: .stepPlayback)
        mascotHoldsUntil = try? container.decodeIfPresent(Double.self, forKey: .mascotHoldsUntil)
    }

    /// Free-form elements are trusted only where no template applies:
    /// circuits, charges and their field, state machines, and bar charts.
    var isAllowedFreeForm: Bool {
        let kinds = Set(elements.map(\.kind))
        if !kinds.isDisjoint(with: [.component, .charge, .fieldLines, .state, .transition]) { return true }
        return elements.filter { $0.kind == .rect }.count >= 2 && kinds.isSubset(of: [.rect, .label, .line])
    }

    /// Parts that give the answer away (shown "revealed") tied to the solution
    /// step that first writes their value: a label's number found in a step's
    /// formula or words makes it appear with that step; the rest wait for the answer.
    func gatedBySteps(_ cards: [ProblemSolution.Card]) -> Illustration {
        let steps = cards.map { Self.digits(LatexText.unicode($0.latex) + " " + ($0.note ?? "")) }
        var scene = self
        scene.elements = elements.map { element in
            guard element.visible == "revealed", let text = element.text else { return element }
            // The value: what follows "=", else the whole label.
            let value = Self.digits(text.components(separatedBy: "=").last ?? text)
            // A lone digit would match too early: it waits for the answer.
            guard value.count >= 2, let index = steps.firstIndex(where: { $0.contains(value) }) else { return element }
            var gated = element
            gated.visible = "step - \(index + 1) + 0.5"
            return gated
        }
        return scene
    }

    /// The digits and fraction bars of a text, for matching a value: "−9/2" → "9/2".
    private static func digits(_ text: String) -> String {
        let superscripts = Dictionary(uniqueKeysWithValues: zip("⁰¹²³⁴⁵⁶⁷⁸⁹", "0123456789"))
        return String(text.compactMap { character -> Character? in
            if let digit = superscripts[character] { return digit }
            return character.isASCII && (character.isNumber || character == "/" || character == ",") ? character : nil
        })
    }

    /// The solution applies the theorem to an auxiliary function, `g(x) = f(x) + x`,
    /// while the drawing still shows f and the line y = −x. Plot g itself:
    /// its signed endpoints and the crossing. A template that already draws
    /// that sum is left as the model wrote it.
    func plottingAuxiliarySum(using part: ProblemSolution.Part) -> Illustration {
        guard var template, template.kind == .function, let fText = template.f, !fText.isEmpty else { return self }
        var pieces = FunctionGraph.pieces(question: "", part: part)
        pieces.append(FunctionGraph.Piece(text: "f(x)=\(fText)", step: nil))
        guard let spec = FunctionGraph.spec(pieces: pieces), spec.name != "f" || !Self.sameCurve(spec.expression, fText) else { return self }
        if Self.sameCurve(spec.expression, fText) { return self }
        if let other = template.g, Self.sameCurve(spec.expression, other) { return self }
        template.f = spec.expression
        template.g = nil
        template.xMin = spec.xMin
        template.xMax = spec.xMax
        // Endpoint values only. A crossing label "g = 0" sits a hair off zero
        // and is reported as a mark off the curve; the compiler already dots
        // the sign change between those ends.
        let marks = spec.marks.filter { $0.role == "value" }
        if !marks.isEmpty {
            template.marks = marks.map { mark in
                IllustrationTemplate.Mark(x: Self.literal(mark.x), text: mark.label)
            }
        }
        // A sum that does not compile must not wipe the drawing that was there.
        let trial = template.compile(language: "English")
        guard !trial.elements.isEmpty else { return self }
        let check = Illustration(
            title: title, width: 10, height: 6,
            parameters: trial.parameters, elements: trial.elements, template: template
        )
        guard CompiledIllustration(check).isDrawable else { return self }
        var copy = self
        copy.template = template
        return copy
    }

    private static func sameCurve(_ left: String, _ right: String) -> Bool {
        guard let a = try? Expression(left), let b = try? Expression(right) else { return false }
        for x in [-1.0, -0.5, 0, 0.5, 1] {
            let ya = a.evaluate(["x": x]), yb = b.evaluate(["x": x])
            guard ya.isFinite, yb.isFinite else { return false }
            if abs(ya - yb) > max(0.02 * max(abs(ya), abs(yb)), 1e-6) { return false }
        }
        return true
    }

    private static func literal(_ value: Double) -> String {
        if abs(value - value.rounded()) < 1e-9 { return String(Int(value.rounded())) }
        return String(format: "%g", value)
    }

    /// With a template, its elements as the app lays them out (none when its
    /// data doesn't compile); otherwise unchanged.
    func compilingTemplate(language: String) -> Illustration {
        guard let template else { return self }
        var scene = self
        let compiled = template.compile(language: language)
        scene.width = 10
        scene.height = 6
        scene.duration = nil
        scene.elements = compiled.elements
        scene.parameters = compiled.parameters
        scene.disagreements = compiled.disagreements.isEmpty ? nil : compiled.disagreements
        if compiled.elements.isEmpty { scene.rejected = true }
        return scene
    }
}

// The model often writes plain numbers where an expression is expected
// ("x": 1.2); read either.
extension Illustration.Element {
    private enum CodingKeys: String, CodingKey {
        case kind, x, y, x2, y2, r, w, h, text, color, dashed, fill, stroke, shading, curveX, curveY, from, to, morph, points, q, component, current, active, visible, anchor
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func expression(_ key: CodingKeys) -> String? {
            if let text = try? container.decodeIfPresent(String.self, forKey: key) { return text }
            if let number = try? container.decodeIfPresent(Double.self, forKey: key) { return String(number) }
            return nil
        }
        kind = try container.decode(Kind.self, forKey: .kind)
        x = expression(.x)
        y = expression(.y)
        x2 = expression(.x2)
        y2 = expression(.y2)
        r = expression(.r)
        w = expression(.w)
        h = expression(.h)
        text = try? container.decodeIfPresent(String.self, forKey: .text)
        color = try? container.decodeIfPresent(String.self, forKey: .color)
        dashed = try? container.decodeIfPresent(Bool.self, forKey: .dashed)
        fill = try? container.decodeIfPresent(Double.self, forKey: .fill)
        stroke = try? container.decodeIfPresent(Bool.self, forKey: .stroke)
        shading = expression(.shading)
        curveX = expression(.curveX)
        curveY = expression(.curveY)
        from = expression(.from)
        to = expression(.to)
        morph = expression(.morph)
        points = try? container.decodeIfPresent([[Double]].self, forKey: .points)
        q = expression(.q)
        component = try? container.decodeIfPresent(String.self, forKey: .component)
        current = expression(.current)
        active = expression(.active)
        visible = expression(.visible)
        anchor = try? container.decodeIfPresent(String.self, forKey: .anchor)
    }
}

// MARK: - Shapes

extension CompiledIllustration {
    /// A `.shape`'s outline in world coordinates at these values: the circle of
    /// radius `r` at (x, y) blended into the scaled outline by `morph`, and
    /// trimmed to the fraction from `from` to `to` of its length.
    func shapePoints(_ element: Illustration.Element, _ values: [String: Double]) -> [Point2D] {
        guard let outline = element.points, outline.count > 1, outline.allSatisfy({ $0.count == 2 }) else { return [] }
        func number(_ text: String?, _ fallback: Double) -> Double? {
            guard text != nil else { return fallback }
            guard let value = value(text, values), value.isFinite else { return nil }
            return value
        }
        guard let ox = number(element.x, 0), let oy = number(element.y, 0), let sx = number(element.w, 1), let sy = number(element.h, 1),
              let morph = number(element.morph, 1), let radius = number(element.r, 0),
              let from = number(element.from, 0), let to = number(element.to, 1) else { return [] }
        let segments = outline.count - 1
        let phase = atan2(outline[0][1], outline[0][0])
        let blended = outline.enumerated().map { index, point -> Point2D in
            let angle = phase + 2 * Double.pi * Double(index) / Double(segments)
            return Point2D(x: ox + (1 - morph) * radius * cos(angle) + morph * sx * point[0],
                           y: oy + (1 - morph) * radius * sin(angle) + morph * sy * point[1])
        }
        let start = max(0, min(1, from)) * Double(segments), end = max(0, min(1, to)) * Double(segments)
        guard end > start else { return [] }
        func at(_ position: Double) -> Point2D {
            let index = min(segments - 1, Int(position))
            let along = position - Double(index)
            return Point2D(x: blended[index].x + (blended[index + 1].x - blended[index].x) * along,
                           y: blended[index].y + (blended[index + 1].y - blended[index].y) * along)
        }
        var result = [at(start)]
        var index = Int(start) + 1
        while Double(index) < end { result.append(blended[index]); index += 1 }
        result.append(at(end))
        return result
    }
}
