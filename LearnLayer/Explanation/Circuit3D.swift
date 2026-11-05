//
//  Circuit3D.swift
//  LearnLayer
//

import AppKit
import SceneKit
import simd

/// A circuit the app lays out and builds from a small netlist alone: components between
/// named nodes, each with its value and the current through it (passed in, never solved).
/// Drawn by `Figure3DView` like the solids (`Figure3DSpec.Shape.circuit`).
struct CircuitSpec: Hashable {
    enum Kind: String, CaseIterable {
        case battery, resistor, capacitor, lamp, `switch`, wire
        /// A coil (a short in DC).
        case inductor
        /// An ideal current source: `value` amperes from `from` through itself to `to`.
        case currentSource = "currentsource"

        /// The kind a model wrote, in any case, with underscores or a common synonym.
        init?(written: String) {
            let key = written.lowercased().replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")
            let synonyms = ["coil": "inductor", "bobina": "inductor", "resistance": "resistor", "isource": "currentsource",
                            "voltagesource": "battery", "source": "battery", "cell": "battery", "bulb": "lamp", "condensador": "capacitor"]
            self.init(rawValue: synonyms[key] ?? key)
        }
    }

    struct Component: Hashable {
        var id: String
        var kind: Kind
        var from: String
        var to: String
        /// Volts, ohms or farads by kind; unused for lamps, switches and wires.
        var value: Double?
        /// Amperes from `from` to `to`; negative runs the other way. A battery's `+` is at `to`.
        var current: Double?
        /// A resistor's bands by colour name, in place of those its ohms give.
        var bands: [String]?
        /// A switch: closed (the default) or open.
        var isClosed = true
    }

    static let seriesRC = "circuit_series_rc"
    static let parallelResistors = "circuit_parallel_resistors"
    static let seriesLampSwitch = "circuit_series_lamp_switch"
    /// Takes its netlist from params (`netlist`, an object or a JSON string, or `components` directly).
    static let generic = "circuit"

    var nodes: [String]
    var components: [Component]
    /// With a capacitor: it charges on screen with this time constant, in seconds of
    /// animation (the real RC is usually far too quick to watch). Nil: no charging.
    var chargeTau: Double?
    /// The two open ends the question looks in from ("visto dos terminais a e b"), if any.
    var terminals: [String]?

    static let templates: [String: CircuitSpec] = [
        seriesRC: CircuitSpec(nodes: ["a", "b", "c", "d"], components: [
            .init(id: "B1", kind: .battery, from: "d", to: "a", value: 9, current: 0.019),
            .init(id: "R1", kind: .resistor, from: "a", to: "b", value: 470, current: 0.019),
            .init(id: "C1", kind: .capacitor, from: "b", to: "c", value: 100e-6, current: 0.019),
            .init(id: "W1", kind: .wire, from: "c", to: "d", current: 0.019),
        ], chargeTau: 2.5),
        parallelResistors: CircuitSpec(nodes: ["a", "b", "c", "d"], components: [
            .init(id: "B1", kind: .battery, from: "d", to: "a", value: 6, current: 0.0873),
            .init(id: "W1", kind: .wire, from: "a", to: "b", current: 0.0873),
            .init(id: "R1", kind: .resistor, from: "b", to: "c", value: 100, current: 0.06),
            .init(id: "R2", kind: .resistor, from: "b", to: "c", value: 220, current: 0.0273),
            .init(id: "W2", kind: .wire, from: "c", to: "d", current: 0.0873),
        ]),
        seriesLampSwitch: CircuitSpec(nodes: ["a", "b", "c", "d"], components: [
            .init(id: "B1", kind: .battery, from: "d", to: "a", value: 3, current: 0.3),
            .init(id: "S1", kind: .switch, from: "a", to: "b", current: 0.3),
            .init(id: "L1", kind: .lamp, from: "b", to: "c", current: 0.3),
            .init(id: "W1", kind: .wire, from: "c", to: "d", current: 0.3),
        ]),
    ]
    static var ids: [String] { (Array(templates.keys) + [generic]).sorted() }

    init(nodes: [String], components: [Component], chargeTau: Double? = nil) {
        self.nodes = nodes
        self.components = components
        self.chargeTau = chargeTau
    }

    /// The circuit a premade id names, or nil (also for `circuit` without a usable netlist).
    init?(premade: PremadeFigure) {
        let p = premade.params
        if premade.type == Self.generic {
            guard let parsed = CircuitSpec(params: p) else { return nil }
            self = parsed
        } else if let template = Self.templates[premade.type] {
            self = template
        } else {
            return nil
        }
        if let closed = p["closed"]?.bool ?? p["open"]?.bool.map({ !$0 }) {
            for index in components.indices where components[index].kind == .switch { components[index].isClosed = closed }
        }
        if let tau = p["tau"]?.number, tau.isFinite, tau > 0, hasCapacitor { chargeTau = tau }
    }

    /// `{ nodes?, components: [{id, kind, from, to, value?, current?, bands?, closed?}], tau?, charging? }`,
    /// under `netlist` (an object or a JSON string) or at the top of params.
    init?(params: [String: PremadeFigure.PremadeValue]) {
        typealias Value = PremadeFigure.PremadeValue
        var source = params
        if let netlist = params["netlist"] {
            if let object = netlist.asObject {
                source = object
            } else if let text = netlist.string, let object = try? JSONDecoder().decode([String: Value].self, from: Data(text.utf8)) {
                source = object
            } else {
                return nil
            }
        }
        guard let list = source["components"]?.asArray else { return nil }
        var parts: [Component] = []
        var used: Set<String> = []
        for (index, item) in list.prefix(24).enumerated() {
            guard let object = item.asObject,
                  let kind = object["kind"]?.string.flatMap({ Kind(written: $0) }),
                  let from = object["from"]?.string, let to = object["to"]?.string, !from.isEmpty, !to.isEmpty, from != to
            else { continue }
            var id = object["id"]?.string.flatMap { $0.isEmpty ? nil : $0 } ?? "\(kind.rawValue)\(index + 1)"
            if used.contains(id) { id += "_\(index + 1)" }
            used.insert(id)
            let isClosed = object["closed"]?.bool ?? object["open"]?.bool.map { !$0 }
                ?? (object["state"]?.string?.lowercased() == "open" ? false : true)
            parts.append(Component(
                id: id, kind: kind, from: from, to: to,
                value: object["value"]?.number.flatMap { $0.isFinite ? $0 : nil },
                current: object["current"]?.number.flatMap { $0.isFinite ? $0 : nil },
                bands: object["bands"]?.asArray?.compactMap(\.string),
                isClosed: isClosed
            ))
        }
        guard !parts.isEmpty else { return nil }
        var names = (source["nodes"]?.asArray ?? []).compactMap(\.string)
        for part in parts {
            for node in [part.from, part.to] where !names.contains(node) { names.append(node) }
        }
        names = names.filter { name in parts.contains { $0.from == name || $0.to == name } }
        // A terminal joined to nothing is still a node: it is where the question looks in.
        let ends = (source["terminals"]?.asArray ?? []).compactMap(\.string)
        guard names.count <= 16 else { return nil }
        self.init(nodes: names, components: parts)
        if ends.count == 2, ends.allSatisfy(names.contains) { terminals = ends }
        // The app's own currents where it can solve the circuit, not the model's.
        if parts.contains(where: { $0.kind == .battery || $0.kind == .currentSource }), let solved = CircuitSolver.currents(self) {
            for index in components.indices { components[index].current = solved[components[index].id] }
        }
        if hasCapacitor {
            if let tau = source["tau"]?.number, tau.isFinite, tau > 0 {
                chargeTau = tau
            } else if source["charging"]?.bool == true {
                chargeTau = 2.5
            }
        }
    }

    var hasCapacitor: Bool { components.contains { $0.kind == .capacitor } }

    /// Back to a premade the illustration pipeline carries (`circuit` with its netlist).
    var premade: PremadeFigure {
        typealias Value = PremadeFigure.PremadeValue
        let parts: [Value] = components.map { part in
            var object: [String: Value] = ["id": .string(part.id), "kind": .string(part.kind.rawValue),
                                           "from": .string(part.from), "to": .string(part.to)]
            if let value = part.value { object["value"] = .number(value) }
            if let current = part.current { object["current"] = .number(current) }
            if let bands = part.bands { object["bands"] = .array(bands.map(Value.string)) }
            if !part.isClosed { object["closed"] = .bool(false) }
            return .object(object)
        }
        var netlist: [String: Value] = ["nodes": .array(nodes.map(Value.string)), "components": .array(parts)]
        if let terminals { netlist["terminals"] = .array(terminals.map(Value.string)) }
        if let chargeTau { netlist["tau"] = .number(chargeTau) }
        return PremadeFigure(type: Self.generic, params: ["netlist": .object(netlist)])
    }

    /// One loop: as many components as nodes, every node joining exactly two.
    var isSingleLoop: Bool {
        guard components.count == nodes.count, nodes.count >= 2 else { return false }
        return nodes.allSatisfy { node in components.reduce(0) { $0 + ($1.from == node ? 1 : 0) + ($1.to == node ? 1 : 0) } == 2 }
    }

    /// The current through `id` in amperes: zero through an open switch (and round a single
    /// loop it opens), the loop's current where a part of one gives none, and, while the
    /// capacitor charges (`chargeFraction` of the way), dying away as e^(−t/τ).
    func current(of id: String, chargeFraction: Double? = nil) -> Double {
        guard let part = components.first(where: { $0.id == id }) else { return 0 }
        if part.kind == .switch, !part.isClosed { return 0 }
        if isSingleLoop, components.contains(where: { $0.kind == .switch && !$0.isClosed }) { return 0 }
        var value = part.current ?? (isSingleLoop ? components.lazy.compactMap(\.current).first ?? 0 : 0)
        guard value.isFinite else { return 0 }
        if let chargeFraction, chargeTau != nil, hasCapacitor, isSingleLoop || part.kind == .capacitor {
            value *= 1 - min(max(chargeFraction, 0), 1)
        }
        return value
    }

    /// Written beside the figure (values, not interface text): "B1 = 9 V, R1 = 470 Ω, …".
    var label: String {
        let values = components.compactMap { part in Self.valueText(part).map { "\(part.id) = \($0)" } }
        return values.isEmpty ? components.map(\.id).joined(separator: ", ") : values.joined(separator: ", ")
    }

    static func valueText(_ part: Component) -> String? {
        guard let value = part.value, value.isFinite else { return nil }
        switch part.kind {
        case .battery: return engineering(value, unit: "V")
        case .resistor: return engineering(value, unit: "Ω")
        case .capacitor: return engineering(value, unit: "F")
        case .inductor: return engineering(value, unit: "H")
        case .currentSource: return engineering(value, unit: "A")
        case .lamp, .switch, .wire: return nil
        }
    }

    /// 470 → "470 Ω", 0.0001 → "100 µF", 4700 → "4.7 kΩ".
    static func engineering(_ value: Double, unit: String) -> String {
        let prefixes: [(Double, String)] = [(1e9, "G"), (1e6, "M"), (1e3, "k"), (1, ""), (1e-3, "m"), (1e-6, "µ"), (1e-9, "n"), (1e-12, "p")]
        let magnitude = abs(value)
        let (scale, prefix) = magnitude == 0 ? (1, "") : prefixes.first { magnitude >= $0.0 * 0.9995 } ?? (1e-12, "p")
        return "\(String(format: "%g", value / scale)) \(prefix)\(unit)"
    }
}

/// The resistor colour code. The bands are the one place a circuit uses colours other than
/// white and the accent: they are the value itself, as code colours are in a code block.
enum ResistorBand: String, CaseIterable {
    case black, brown, red, orange, yellow, green, blue, violet, grey, white, gold, silver

    init?(name: String) {
        let name = name.lowercased()
        self.init(rawValue: name == "gray" ? "grey" : name == "purple" ? "violet" : name)
    }

    /// Two digits and a multiplier (4.7 Ω → yellow, violet, gold), or nil out of the code's range.
    static func bands(ohms: Double) -> [ResistorBand]? {
        guard ohms.isFinite, ohms >= 0.1 else { return nil }
        var exponent = Int(floor(log10(ohms))) - 1
        var digits = Int((ohms / pow(10, Double(exponent))).rounded())
        if digits >= 100 {
            digits = Int((Double(digits) / 10).rounded())
            exponent += 1
        }
        guard (10...99).contains(digits), (-2...9).contains(exponent) else { return nil }
        let digitBands = Self.allCases.prefix(10)
        let multiplier: ResistorBand = exponent == -2 ? .silver : exponent == -1 ? .gold : digitBands[exponent]
        return [digitBands[digits / 10], digitBands[digits % 10], multiplier]
    }

    var color: NSColor {
        switch self {
        case .black: NSColor(white: 0.08, alpha: 1)
        case .brown: NSColor(red: 0.45, green: 0.26, blue: 0.12, alpha: 1)
        case .red: NSColor(red: 0.85, green: 0.12, blue: 0.1, alpha: 1)
        case .orange: NSColor(red: 0.98, green: 0.5, blue: 0.08, alpha: 1)
        case .yellow: NSColor(red: 0.98, green: 0.85, blue: 0.1, alpha: 1)
        case .green: NSColor(red: 0.1, green: 0.6, blue: 0.2, alpha: 1)
        case .blue: NSColor(red: 0.1, green: 0.3, blue: 0.9, alpha: 1)
        case .violet: NSColor(red: 0.55, green: 0.2, blue: 0.75, alpha: 1)
        case .grey: NSColor(white: 0.55, alpha: 1)
        case .white: NSColor(white: 0.97, alpha: 1)
        case .gold: NSColor(red: 0.83, green: 0.66, blue: 0.22, alpha: 1)
        case .silver: NSColor(white: 0.78, alpha: 1)
        }
    }
}

/// Where everything goes on the board, in grid units (x right, y toward the viewer): the
/// nodes round a rectangle in order (top row left to right, bottom row back), each
/// component an orthogonal path between its nodes, parallel ones stepped outward.
struct CircuitLayout: Equatable {
    struct Placement: Equatable {
        var center: SIMD2<Double>
        /// Unit, from `from` toward `to`.
        var direction: SIMD2<Double>
    }

    static let spacing = 2.4
    /// How far apart parallel components between the same nodes run.
    static let parallelStep = 1.2
    /// A component's body along its path; the wire leaves a gap this long for it.
    static let bodyLength = 1.0

    var nodes: [String: SIMD2<Double>] = [:]
    var routes: [String: [SIMD2<Double>]] = [:]
    var bodies: [String: Placement] = [:]

    init(_ spec: CircuitSpec) {
        let placement = CircuitPlacement.best(spec)
        for (node, cell) in placement.cells { nodes[node] = cell * Self.spacing }
        let middle = nodes.values.reduce(SIMD2<Double>(0, 0), +) / Double(max(nodes.count, 1))
        var pairs: [Set<String>: Int] = [:]
        for part in spec.components {
            guard let a = nodes[part.from], let b = nodes[part.to] else { continue }
            let pair: Set<String> = [part.from, part.to]
            let rank = pairs[pair, default: 0]
            pairs[pair] = rank + 1
            var offset = SIMD2<Double>(0, 0)
            if rank > 0 {
                // Outward from the middle of the board, across the pair.
                let across = abs(a.x - b.x) < 1e-9 ? SIMD2<Double>(1, 0) : SIMD2<Double>(0, 1)
                let side = simd_dot((a + b) / 2 - middle, across) < 0 ? -1.0 : 1.0
                offset = across * side * Self.parallelStep * Double(rank)
            }
            var points = [a, a + offset]
            if abs(a.x - b.x) > 1e-9, abs(a.y - b.y) > 1e-9 {
                // The same L the search chose, which it drew from the pair's first name (sorted).
                let first = [part.from, part.to].sorted()[0] == part.from
                let (p, q) = first ? (a, b) : (b, a)
                let corner = placement.verticalFirst.contains(pair) ? SIMD2(p.x, q.y) : SIMD2(q.x, p.y)
                points.append(corner + offset)
            }
            points += [b + offset, b]
            points = points.reduce(into: []) { kept, point in
                if kept.last.map({ simd_distance($0, point) < 1e-9 }) != true { kept.append(point) }
            }
            routes[part.id] = points
            guard part.kind != .wire else { continue }
            let segments = Array(zip(points, points.dropFirst()))
            // A parallel branch carries its body on the leg that runs beside the others, not on a connecting wire.
            let along = simd_length(b - a) > 0 ? simd_normalize(b - a) : SIMD2<Double>(1, 0)
            let parallel = segments.filter { segment in
                let d = segment.1 - segment.0
                return simd_length(d) > 0 && abs(simd_dot(simd_normalize(d), along)) > 0.99
            }
            if let longest = (rank > 0 && !parallel.isEmpty ? parallel : segments)
                .max(by: { simd_distance($0.0, $0.1) < simd_distance($1.0, $1.1) }), simd_distance(longest.0, longest.1) > 0 {
                bodies[part.id] = Placement(center: (longest.0 + longest.1) / 2, direction: simd_normalize(longest.1 - longest.0))
            }
        }
    }

    /// The board's corners round every node and path.
    var bounds: (min: SIMD2<Double>, max: SIMD2<Double>) {
        let points = Array(nodes.values) + routes.values.flatMap { $0 }
        guard let first = points.first else { return (.zero, .zero) }
        let corners = points.reduce((first, first)) { (simd_min($0.0, $1), simd_max($0.1, $1)) }
        return (corners.0, corners.1)
    }

    /// The path's length in grid units.
    static func length(_ points: [SIMD2<Double>]) -> Double {
        zip(points, points.dropFirst()).reduce(0) { $0 + simd_distance($1.0, $1.1) }
    }

    /// The wire of `id`'s path, without the gap its body fills.
    func wires(of id: String) -> [(SIMD2<Double>, SIMD2<Double>)] {
        guard let points = routes[id] else { return [] }
        let segments = Array(zip(points, points.dropFirst()))
        guard let body = bodies[id] else { return segments }
        let half = body.direction * Self.bodyLength / 2
        return segments.flatMap { start, end -> [(SIMD2<Double>, SIMD2<Double>)] in
            guard simd_distance((start + end) / 2, body.center) < 1e-9 else { return [(start, end)] }
            return [(start, body.center - half), (body.center + half, end)]
        }
    }
}

/// How current shows: dots along the wires, faster and deeper blue the larger |I|.
enum CircuitFlow {
    /// Grid units per second; 0 with no current, then rising (slowly) with |I| in amperes.
    static func speed(current: Double) -> Double {
        let magnitude = abs(current)
        guard magnitude.isFinite, magnitude > 1e-9 else { return 0 }
        return 0.6 * log1p(magnitude / 0.005)
    }

    /// 0 for a trickle, 1 from about 2 A: how far a dot's colour is from white toward the accent.
    static func level(current: Double) -> Double {
        let magnitude = abs(current)
        guard magnitude.isFinite else { return 0 }
        return min(max(log1p(magnitude / 0.005) / log1p(2 / 0.005), 0), 1)
    }

    /// Dots on a path `length` grid units long: none without current.
    static func dotCount(length: Double, current: Double) -> Int {
        guard speed(current: current) > 0, length.isFinite, length > 0 else { return 0 }
        return max(2, Int(length / 0.6))
    }

    /// How charged the capacitor is after `time` seconds: 1 − e^(−t/τ).
    static func chargeFraction(time: Double, tau: Double) -> Double {
        guard tau.isFinite, tau > 0 else { return 1 }
        return 1 - exp(-max(time, 0) / tau)
    }

    static func dotColor(current: Double) -> NSColor {
        let accent = NSColor.controlAccentColor.usingColorSpace(.deviceRGB) ?? .systemBlue
        return accent.blended(withFraction: 0.75 * (1 - level(current: current)), of: .white) ?? accent
    }
}

/// What a mascot step asks of a figure built in parts (a circuit): the part it is about and
/// how many parts are on the board.
struct Figure3DStepHooks: Equatable {
    var highlight: String?
    /// The first this many components, in order; nil for all.
    var assembleUpTo: Int?
    /// Which of the highlighted resistors are joined into one ("R2,R3"); nil joins all of them, "" none.
    var join: String? = nil
}

/// What the circuit shows for a step's hooks (nil: no step, as in the panel).
struct Circuit3DState: Equatable {
    /// On the board, in order.
    var visible: [String]
    /// A visible component the step is about; the others dim.
    var highlight: String?
    /// Every visible component the step names ("R1,R2" names two).
    var highlighted: Set<String>
    /// Two or more resistors the step joins: drawn as one equivalent resistor of the value the app computes.
    var merge: CircuitMerge?
    /// Dots run: the whole circuit is there and the step is about all of it or the capacitor.
    var flowing: Bool
    /// The capacitor charges: on its own step, or over and over with no step.
    var charging: Bool
    var loopsCharging: Bool

    init(spec: CircuitSpec, hooks: Figure3DStepHooks?) {
        let count = min(max(hooks?.assembleUpTo ?? spec.components.count, 0), spec.components.count)
        let visible = spec.components.prefix(count).map(\.id)
        let named = CircuitMerge.ids(in: hooks?.highlight).filter(visible.contains)
        let highlight = named.first
        self.visible = visible
        self.highlight = highlight
        highlighted = Set(named)
        let joined = hooks?.join.map { CircuitMerge.ids(in: $0).filter(visible.contains) } ?? named
        merge = joined.count >= 2 ? CircuitMerge(spec: spec, ids: joined) : nil
        let isComplete = count == spec.components.count
        let onCapacitor = spec.components.contains { $0.id == highlight && $0.kind == .capacitor }
        // The current runs whenever the whole circuit is on the board: it is what is being explained.
        flowing = isComplete
        charging = isComplete && spec.chargeTau != nil && spec.hasCapacitor && (hooks == nil || onCapacitor)
        loopsCharging = charging && hooks == nil
    }
}

/// The SceneKit nodes of a circuit and their life: parts popping in, the highlight, the
/// dots, the lamp's glow and the capacitor's charge.
final class Circuit3DController {
    let root = SCNNode()
    private let spec: CircuitSpec
    private let layout: CircuitLayout
    private let middle: SIMD2<Double>
    /// Per component: the outer node pops in, the inner one dims and lifts.
    private var parts: [String: (outer: SCNNode, inner: SCNNode)] = [:]
    private var flows: [String: SCNNode] = [:]
    private var plates: [SCNMaterial] = []
    private var bulbs: [(id: String, material: SCNMaterial)] = []
    private var state: Circuit3DState?
    private var reduceMotion = false
    private var chargeStart: CFTimeInterval?
    private var ticker: Task<Void, Never>?

    private static let wireHeight: Float = 0.06
    private static let flowKey = "flow"
    private static let accent = NSColor.controlAccentColor.usingColorSpace(.deviceRGB) ?? .systemBlue

    init(spec: CircuitSpec) {
        self.spec = spec
        layout = CircuitLayout(spec)
        let bounds = layout.bounds
        middle = (bounds.min + bounds.max) / 2

        let content = SCNNode()
        holderNode = content
        let size = bounds.max - bounds.min + SIMD2(1.6, 1.6)
        let board = SCNNode(geometry: SCNBox(width: CGFloat(size.x), height: 0.06, length: CGFloat(size.y), chamferRadius: 0.08))
        board.geometry?.materials = [Self.glass(white: 1, transparency: 0.12)]
        board.simdPosition = SIMD3(0, -0.04, 0)
        content.addChildNode(board)
        for position in layout.nodes.values {
            let pad = SCNNode(geometry: SCNCylinder(radius: 0.09, height: 0.03))
            pad.geometry?.materials = [Self.lit(NSColor(white: 0.9, alpha: 1))]
            pad.simdPosition = point(position, height: 0.02)
            content.addChildNode(pad)
        }
        // The terminals the question looks in from: an open ring and the node's name.
        for name in spec.terminals ?? [] {
            guard let position = layout.nodes[name] else { continue }
            let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.16, pipeRadius: 0.03))
            ring.geometry?.materials = [Self.lit(.white)]
            ring.simdPosition = point(position, height: 0.05)
            content.addChildNode(ring)
            content.addChildNode(Self.text(name, at: point(position, height: 0.05) + SIMD3(-0.35, 0.35, 0), size: 0.34))
        }
        for part in spec.components {
            let built = build(part)
            content.addChildNode(built.outer)
            parts[part.id] = built
            if let dots = dots(part) {
                content.addChildNode(dots)
                flows[part.id] = dots
            }
        }
        // Lying on a table, tipped toward the viewer, the same size whatever the circuit.
        let holder = SCNNode()
        holder.simdEulerAngles = SIMD3(0.55, 0, 0)
        holder.simdScale = SIMD3(repeating: Float(4.6 / max(size.x, size.y, 1)))
        holder.addChildNode(content)
        root.addChildNode(holder)
        let half = size / 2
        frameCorners = [Float(-0.1), 1].flatMap { height in
            [SIMD2<Float>(-1, -1), SIMD2(-1, 1), SIMD2(1, -1), SIMD2(1, 1)].map { corner in
                holder.simdConvertPosition(SIMD3(corner.x * Float(half.x), height, corner.y * Float(half.y)), to: root)
            }
        }
    }

    /// The board's box, with room for the parts standing on it, in `root`'s space: what the
    /// camera fits while the circuit is explained.
    private(set) var frameCorners: [SIMD3<Float>] = []

    func apply(hooks: Figure3DStepHooks?, reduceMotion: Bool) {
        // The first time the board is explained, it is built in front of the student, part by part.
        if hooks != nil, hooks?.assembleUpTo == nil, !reduceMotion, !hasBeenExplained {
            hasBeenExplained = true
            // After this pass has set the parts out, so it does not show them again at once.
            if Self.assembled.insert(spec).inserted { DispatchQueue.main.async { [weak self] in self?.assembleInOrder() } }
        }
        let next = Circuit3DState(spec: spec, hooks: hooks)
        let previous = state
        guard next != previous || reduceMotion != self.reduceMotion else { return }
        state = next
        self.reduceMotion = reduceMotion

        for part in spec.components {
            guard let built = parts[part.id] else { continue }
            let (outer, inner) = built
            let shows = next.visible.contains(part.id)
            if shows, outer.isHidden || previous == nil {
                outer.isHidden = false
                if previous != nil { popIn(outer) }
            } else if !shows {
                outer.removeAllActions()
                outer.isHidden = true
            }
            let isLit = next.highlighted.isEmpty || next.highlighted.contains(part.id)
            let isMerged = next.merge?.ids.contains(part.id) == true
            if isMerged, let merge = next.merge, let place = placement(of: merge) {
                // Joined parts slide up into their equivalent, shrinking, and are gone when it appears.
                let into = place.middle - outer.simdPosition
                let slide = SCNAction.group([
                    .move(to: SCNVector3(into), duration: reduceMotion ? 0 : 0.45),
                    .scale(to: 0.3, duration: reduceMotion ? 0 : 0.45),
                    .fadeOpacity(to: 0, duration: reduceMotion ? 0 : 0.45),
                ])
                slide.timingMode = .easeIn
                inner.runAction(slide)
            } else {
                inner.runAction(.group([
                    .fadeOpacity(to: isLit ? 1 : 0.25, duration: reduceMotion ? 0 : 0.3),
                    .move(to: SCNVector3(0, isLit && !next.highlighted.isEmpty ? 0.14 : 0, 0), duration: reduceMotion ? 0 : 0.35),
                    .scale(to: 1, duration: reduceMotion ? 0 : 0.3),
                ]))
            }
            flows[part.id]?.runAction(.fadeOpacity(to: isLit ? 1 : 0.3, duration: reduceMotion ? 0 : 0.3))
        }
        showMerge(next.merge, previous: previous?.merge)

        if next.charging, previous?.charging != true || previous?.highlight != next.highlight {
            chargeStart = CACurrentMediaTime()
        } else if !next.charging {
            chargeStart = nil
        }
        show(chargeFraction: next.charging ? 0 : nil)
        ticker?.cancel()
        ticker = nil
        guard next.charging else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.tick()
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    private func tick() {
        guard let state, state.charging, let tau = spec.chargeTau, let start = chargeStart else { return }
        var time = CACurrentMediaTime() - start
        if state.loopsCharging, time > tau * 6 + 1.5 {
            chargeStart = CACurrentMediaTime()
            time = 0
        }
        show(chargeFraction: CircuitFlow.chargeFraction(time: time, tau: tau))
    }

    /// The dots' pace, the lamp's glow and the plates' charge for this much charge (nil: none).
    private func show(chargeFraction: Double?) {
        let flowing = state?.flowing ?? false
        for (id, dots) in flows {
            let full = spec.current(of: id)
            let current = spec.current(of: id, chargeFraction: chargeFraction)
            // Charged: the last trickle of dots goes.
            let isRunning = flowing && abs(current) > abs(full) * 0.02
            dots.isHidden = !isRunning
            // SCNNode has no speed on macOS: pace each dot's running action instead.
            let pace = isRunning && !reduceMotion ? CGFloat(CircuitFlow.speed(current: current)) : 0
            for dot in dots.childNodes { dot.action(forKey: Self.flowKey)?.speed = pace }
            dots.opacity = CGFloat(0.4 + 0.6 * min(abs(current) / max(abs(full), 1e-12), 1))
        }
        for bulb in bulbs {
            let glow = flowing ? CircuitFlow.level(current: spec.current(of: bulb.id, chargeFraction: chargeFraction)) : 0
            bulb.material.emission.contents = NSColor(white: CGFloat(0.15 + 0.85 * glow) * (flowing ? 1 : 0), alpha: 1)
        }
        let charge = CGFloat(chargeFraction ?? 0)
        for plate in plates {
            plate.emission.contents = Self.accent.blended(withFraction: 1 - charge, of: .black) ?? Self.accent
        }
    }

    /// Circuits already built once in front of the student in this run of the app.
    private static var assembled: Set<CircuitSpec> = []
    private var mergeNode: SCNNode?
    private var holderNode: SCNNode?
    private var hasBeenExplained = false

    /// Each part pops in after the one before it, the wires and dots following.
    private func assembleInOrder() {
        for (index, part) in spec.components.enumerated() {
            guard let outer = parts[part.id]?.outer, !outer.isHidden else { continue }
            appear(outer, after: 0.18 * Double(index))
        }
    }

    /// Where a join's equivalent resistor stands: over the parts it replaces, raised, between its two nodes.
    private func placement(of merge: CircuitMerge) -> (middle: SIMD3<Float>, a: SIMD3<Float>, b: SIMD3<Float>, direction: SIMD3<Float>, rise: Float)? {
        guard merge.ends.count == 2, let first = layout.nodes[merge.ends[0]], let second = layout.nodes[merge.ends[1]] else { return nil }
        let a = point(first, height: Self.wireHeight), b = point(second, height: Self.wireHeight)
        let rise: Float = 0.75
        let bodies = merge.ids.compactMap { parts[$0]?.outer.simdPosition }
        let over = bodies.isEmpty ? (a + b) / 2 : bodies.reduce(SIMD3<Float>(repeating: 0), +) / Float(bodies.count)
        var direction = SIMD3<Float>(b.x - a.x, 0, b.z - a.z)
        direction = simd_length(direction) > 1e-4 ? simd_normalize(direction) : SIMD3(1, 0, 0)
        return (SIMD3(over.x, rise, over.z), a, b, direction, rise)
    }

    /// The equivalent resistor over the parts a step joins, with the value the app computed.
    private func showMerge(_ merge: CircuitMerge?, previous: CircuitMerge?) {
        guard merge != previous else { return }
        mergeNode?.removeFromParentNode()
        mergeNode = nil
        guard let merge else { return }
        guard let (middle, a, b, direction, rise) = placement(of: merge) else { return }
        let node = SCNNode()
        let ceramic = Self.lit(Self.accent.blended(withFraction: 0.55, of: .white) ?? Self.accent)
        let lead = Self.lit(Self.accent)
        let body = SCNNode()
        body.simdPosition = middle
        body.simdEulerAngles = SIMD3(0, atan2(-direction.z, direction.x), 0)
        body.addChildNode(Self.along(SCNCylinder(radius: 0.16, height: 0.9), at: 0, height: 0, material: ceramic))
        for x: Float in [-0.45, 0.45] {
            let end = SCNNode(geometry: SCNSphere(radius: 0.19))
            end.geometry?.materials = [ceramic]
            end.simdPosition = SIMD3(x, 0, 0)
            body.addChildNode(end)
        }
        node.addChildNode(body)
        let leftEnd = middle - direction * 0.6, rightEnd = middle + direction * 0.6
        for (from, to) in [(a, a + SIMD3(0, rise, 0)), (a + SIMD3(0, rise, 0), leftEnd), (rightEnd, b + SIMD3(0, rise, 0)), (b + SIMD3(0, rise, 0), b)]
        where simd_distance(from, to) > 1e-4 {
            node.addChildNode(Self.rod(from: from, to: to, radius: 0.03, material: lead))
        }
        node.addChildNode(Self.text("Req = " + CircuitSpec.engineering(merge.ohms, unit: "Ω"), at: middle + SIMD3(0, 0.7, 0), size: 0.3))
        holderNode?.addChildNode(node)
        mergeNode = node
        appear(node, after: reduceMotion ? 0 : 0.4)
    }

    /// Pops `node` in after `delay` seconds, by actions alone (SceneKit runs none on a hidden node).
    private func appear(_ node: SCNNode, after delay: TimeInterval) {
        node.removeAllActions()
        node.opacity = 0
        node.simdScale = SIMD3(repeating: reduceMotion ? 1 : 0.01)
        let grow = SCNAction.scale(to: 1.08, duration: 0.22)
        grow.timingMode = .easeOut
        let settle = SCNAction.scale(to: 1, duration: 0.12)
        settle.timingMode = .easeInEaseOut
        let show: SCNAction = reduceMotion ? .fadeIn(duration: 0.2) : .group([.fadeIn(duration: 0.15), .sequence([grow, settle])])
        node.runAction(.sequence([.wait(duration: delay), show]))
    }

    private func popIn(_ node: SCNNode) {
        node.removeAllActions()
        if reduceMotion {
            node.opacity = 0
            node.runAction(.fadeIn(duration: 0.2))
        } else {
            node.simdScale = SIMD3(repeating: 0.01)
            let grow = SCNAction.scale(to: 1.08, duration: 0.22)
            grow.timingMode = .easeOut
            let settle = SCNAction.scale(to: 1, duration: 0.12)
            settle.timingMode = .easeInEaseOut
            node.runAction(.sequence([grow, settle]))
        }
    }

    // MARK: Building

    private func point(_ p: SIMD2<Double>, height: Float) -> SIMD3<Float> {
        SIMD3(Float(p.x - middle.x), height, Float(p.y - middle.y))
    }

    private func build(_ part: CircuitSpec.Component) -> (outer: SCNNode, inner: SCNNode) {
        let route = layout.routes[part.id] ?? []
        let body = layout.bodies[part.id]
        let anchor: SIMD2<Double> = body?.center ?? (route.isEmpty ? .zero : route.reduce(.zero, +) / Double(route.count))
        let origin = point(anchor, height: 0)
        let outer = SCNNode()
        outer.simdPosition = origin
        let inner = SCNNode()
        outer.addChildNode(inner)

        let wire = Self.lit(NSColor(white: 0.85, alpha: 1))
        for (start, end) in layout.wires(of: part.id) where simd_distance(start, end) > 1e-6 {
            inner.addChildNode(Self.rod(from: point(start, height: Self.wireHeight) - origin, to: point(end, height: Self.wireHeight) - origin, radius: 0.035, material: wire))
        }
        guard let body else { return (outer, inner) }
        let shape = SCNNode()
        shape.simdEulerAngles = SIMD3(0, Float(atan2(-body.direction.y, body.direction.x)), 0)
        inner.addChildNode(shape)
        let lead = { (x0: Float, x1: Float) in
            shape.addChildNode(Self.rod(from: SIMD3(x0, Self.wireHeight, 0), to: SIMD3(x1, Self.wireHeight, 0), radius: 0.035, material: wire))
        }

        switch part.kind {
        case .battery:
            shape.addChildNode(Self.along(SCNCylinder(radius: 0.2, height: 0.8), at: 0, height: 0.2, material: Self.lit(NSColor(white: 0.25, alpha: 1))))
            shape.addChildNode(Self.along(SCNCylinder(radius: 0.205, height: 0.14), at: 0.3, height: 0.2, material: Self.lit(NSColor(white: 0.92, alpha: 1))))
            shape.addChildNode(Self.along(SCNCylinder(radius: 0.08, height: 0.1), at: 0.45, height: 0.2, material: Self.lit(NSColor(white: 0.8, alpha: 1))))
            lead(-0.5, -0.4)
            lead(0.5, 0.5)
            shape.addChildNode(Self.text("+", at: SIMD3(0.5, 0.55, 0), size: 0.3))
            shape.addChildNode(Self.text("−", at: SIMD3(-0.5, 0.55, 0), size: 0.3))
        case .resistor:
            let ceramic = Self.lit(NSColor(white: 0.82, alpha: 1))
            shape.addChildNode(Self.along(SCNCylinder(radius: 0.12, height: 0.66), at: 0, height: 0.16, material: ceramic))
            for x: Float in [-0.32, 0.32] {
                let end = SCNNode(geometry: SCNSphere(radius: 0.15))
                end.geometry?.materials = [ceramic]
                end.simdPosition = SIMD3(x, 0.16, 0)
                shape.addChildNode(end)
            }
            let colours = part.bands?.compactMap(ResistorBand.init(name:)).nonEmpty ?? part.value.flatMap(ResistorBand.bands(ohms:)) ?? []
            for (index, band) in (colours + (colours.isEmpty ? [] : [ResistorBand.gold])).enumerated() {
                let x: Float = index == 3 ? 0.27 : -0.22 + Float(index) * 0.12
                shape.addChildNode(Self.along(SCNCylinder(radius: index == 3 ? 0.155 : 0.125, height: 0.05), at: x, height: 0.16, material: Self.lit(band.color)))
            }
            lead(-0.5, -0.4)
            lead(0.4, 0.5)
        case .capacitor:
            for x: Float in [-0.09, 0.09] {
                let plate = SCNNode(geometry: SCNBox(width: 0.05, height: 0.55, length: 0.5, chamferRadius: 0.01))
                let material = Self.lit(NSColor(white: 0.85, alpha: 1))
                material.emission.contents = NSColor.black
                plate.geometry?.materials = [material]
                plate.simdPosition = SIMD3(x, 0.28, 0)
                shape.addChildNode(plate)
                plates.append(material)
            }
            lead(-0.5, -0.09)
            lead(0.09, 0.5)
        case .lamp:
            let socket = SCNNode(geometry: SCNCylinder(radius: 0.15, height: 0.2))
            socket.geometry?.materials = [Self.lit(NSColor(white: 0.55, alpha: 1))]
            socket.simdPosition = SIMD3(0, 0.1, 0)
            shape.addChildNode(socket)
            let glass = Self.glass(white: 1, transparency: 0.6)
            glass.emission.contents = NSColor.black
            let bulb = SCNNode(geometry: SCNSphere(radius: 0.28))
            bulb.geometry?.materials = [glass]
            bulb.simdPosition = SIMD3(0, 0.46, 0)
            shape.addChildNode(bulb)
            bulbs.append((part.id, glass))
            lead(-0.5, -0.15)
            lead(0.15, 0.5)
        case .switch:
            let metal = Self.lit(NSColor(white: 0.88, alpha: 1))
            for x: Float in [-0.38, 0.38] {
                let post = SCNNode(geometry: SCNCylinder(radius: 0.07, height: 0.16))
                post.geometry?.materials = [metal]
                post.simdPosition = SIMD3(x, 0.08, 0)
                shape.addChildNode(post)
            }
            let hinge = SCNNode()
            hinge.simdPosition = SIMD3(-0.38, 0.16, 0)
            hinge.simdEulerAngles = SIMD3(0, 0, part.isClosed ? 0 : 0.6)
            let lever = SCNNode(geometry: SCNBox(width: 0.78, height: 0.05, length: 0.07, chamferRadius: 0.02))
            lever.geometry?.materials = [metal]
            lever.simdPosition = SIMD3(0.39, 0, 0)
            hinge.addChildNode(lever)
            shape.addChildNode(hinge)
            lead(-0.5, -0.38)
            lead(0.38, 0.5)
        case .inductor:
            let copper = Self.lit(NSColor(white: 0.85, alpha: 1))
            for index in 0..<5 {
                let turn = SCNNode(geometry: SCNTorus(ringRadius: 0.14, pipeRadius: 0.03))
                turn.geometry?.materials = [copper]
                turn.simdPosition = SIMD3(-0.28 + Float(index) * 0.14, 0.16, 0)
                turn.simdEulerAngles = SIMD3(0, 0, .pi / 2)
                shape.addChildNode(turn)
            }
            lead(-0.5, -0.3)
            lead(0.3, 0.5)
        case .currentSource:
            let ring = SCNNode(geometry: SCNCylinder(radius: 0.3, height: 0.12))
            ring.geometry?.materials = [Self.lit(NSColor(white: 0.3, alpha: 1))]
            ring.simdPosition = SIMD3(0, 0.08, 0)
            shape.addChildNode(ring)
            // The arrow along the source, from `from` to `to`.
            let white = Self.lit(NSColor(white: 0.95, alpha: 1))
            shape.addChildNode(Self.rod(from: SIMD3(-0.18, 0.16, 0), to: SIMD3(0.1, 0.16, 0), radius: 0.025, material: white))
            let head = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.07, height: 0.14))
            head.geometry?.materials = [white]
            head.simdPosition = SIMD3(0.16, 0.16, 0)
            head.simdEulerAngles = SIMD3(0, 0, -.pi / 2)
            shape.addChildNode(head)
            lead(-0.5, -0.3)
            lead(0.3, 0.5)
        case .wire:
            break
        }
        if let value = CircuitSpec.valueText(part) {
            inner.addChildNode(Self.text(value, at: SIMD3(0, 0.85, 0), size: 0.26))
        }
        return (outer, inner)
    }

    /// The moving dots of `part`, or nil with no current through it.
    private func dots(_ part: CircuitSpec.Component) -> SCNNode? {
        guard var route = layout.routes[part.id] else { return nil }
        let current = spec.current(of: part.id)
        let length = CircuitLayout.length(route)
        let count = CircuitFlow.dotCount(length: length, current: current)
        guard count > 0 else { return nil }
        if current < 0 { route.reverse() }
        let points = route.map { point($0, height: Self.wireHeight + 0.05) }
        let material = SCNMaterial()
        material.diffuse.contents = CircuitFlow.dotColor(current: current)
        material.lightingModel = .constant
        let group = SCNNode()
        group.isHidden = true
        let loop = SCNAction.repeatForever(.sequence([.move(to: SCNVector3(points[0]), duration: 0)] + Self.moves(along: points, from: 0)))
        for index in 0..<count {
            let start = Float(length) * Float(index) / Float(count)
            let dot = SCNNode(geometry: SCNSphere(radius: 0.065))
            dot.geometry?.materials = [material]
            dot.simdPosition = Self.position(along: points, at: start)
            dot.runAction(.sequence(Self.moves(along: points, from: start) + [loop]), forKey: Self.flowKey)
            group.addChildNode(dot)
        }
        return group
    }

    /// Moves at one unit a second from `start` along the path to its end (the running action's speed scales them).
    private static func moves(along points: [SIMD3<Float>], from start: Float) -> [SCNAction] {
        var actions: [SCNAction] = []
        var travelled: Float = 0
        for (a, b) in zip(points, points.dropFirst()) {
            let length = simd_distance(a, b)
            defer { travelled += length }
            guard length > 0, travelled + length > start else { continue }
            actions.append(.move(to: SCNVector3(b), duration: TimeInterval(length - max(start - travelled, 0))))
        }
        return actions
    }

    private static func position(along points: [SIMD3<Float>], at distance: Float) -> SIMD3<Float> {
        var travelled: Float = 0
        for (a, b) in zip(points, points.dropFirst()) {
            let length = simd_distance(a, b)
            if length > 0, travelled + length >= distance { return a + (b - a) * ((distance - travelled) / length) }
            travelled += length
        }
        return points.last ?? .zero
    }

    /// A cylinder lying along the body's own x, centred at `x`.
    private static func along(_ cylinder: SCNCylinder, at x: Float, height: Float, material: SCNMaterial) -> SCNNode {
        cylinder.materials = [material]
        let node = SCNNode(geometry: cylinder)
        node.simdPosition = SIMD3(x, height, 0)
        node.simdEulerAngles = SIMD3(0, 0, .pi / 2)
        return node
    }

    private static func rod(from start: SIMD3<Float>, to end: SIMD3<Float>, radius: CGFloat, material: SCNMaterial) -> SCNNode {
        let length = simd_length(end - start)
        let cylinder = SCNCylinder(radius: radius, height: CGFloat(length))
        cylinder.radialSegmentCount = 12
        cylinder.materials = [material]
        let node = SCNNode(geometry: cylinder)
        node.simdPosition = (start + end) / 2
        if length > 0 { node.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: (end - start) / length) }
        return node
    }

    private static func text(_ string: String, at position: SIMD3<Float>, size: Float) -> SCNNode {
        let geometry = SCNText(string: string, extrusionDepth: 0)
        geometry.font = NSFont.systemFont(ofSize: 1, weight: .medium)
        geometry.flatness = 0.05
        let material = SCNMaterial()
        material.diffuse.contents = NSColor(white: 1, alpha: 0.85)
        material.lightingModel = .constant
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        let (low, high) = node.boundingBox
        node.pivot = SCNMatrix4MakeTranslation((low.x + high.x) / 2, (low.y + high.y) / 2, 0)
        node.simdScale = SIMD3(repeating: size)
        node.simdPosition = position
        node.constraints = [SCNBillboardConstraint()]
        return node
    }

    private static func lit(_ color: NSColor) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.specular.contents = NSColor(white: 1, alpha: 0.35)
        return material
    }

    private static func glass(white: CGFloat, transparency: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = NSColor(white: white, alpha: 1)
        material.transparency = transparency
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        material.blendMode = .alpha
        return material
    }
}

private extension Array {
    var nonEmpty: Self? { isEmpty ? nil : self }
}

/// Where the nodes sit on the board: a small search over grid cells and the side each L-shaped
/// wire turns, for a drawing that reads like the exam's (no part on top of another, no wire
/// through a node it doesn't join, few crossings, the terminals on the left).
enum CircuitPlacement {
    struct Result {
        var cells: [String: SIMD2<Double>]
        /// Node pairs whose wire goes up or down first.
        var verticalFirst: Set<Set<String>>
    }

    /// Up to this many nodes are searched; more keep the ring.
    static let searchLimit = 6

    static func ring(_ nodes: [String]) -> [String: SIMD2<Double>] {
        let top = (nodes.count + 1) / 2
        var cells: [String: SIMD2<Double>] = [:]
        for (index, node) in nodes.enumerated() {
            cells[node] = index < top ? SIMD2(Double(index), 0) : SIMD2(Double(top - 1 - (index - top)), 1)
        }
        return cells
    }

    /// The board is laid out again for the panel, the stage and each snapshot: once is enough.
    private static var cache: [CircuitSpec: Result] = [:]
    private static let lock = NSLock()

    static func best(_ spec: CircuitSpec) -> Result {
        lock.lock()
        let saved = cache[spec]
        lock.unlock()
        if let saved { return saved }
        let result = search(spec)
        lock.lock()
        if cache.count > 32 { cache.removeAll() }
        cache[spec] = result
        lock.unlock()
        return result
    }

    private static func search(_ spec: CircuitSpec) -> Result {
        let nodes = spec.nodes
        var edges: [Set<String>] = []
        var parallel: [Set<String>: Int] = [:]
        for part in spec.components {
            let pair: Set<String> = [part.from, part.to]
            if pair.count == 2, !edges.contains(pair) { edges.append(pair) }
            parallel[pair, default: 0] += 1
        }
        let ringCells = ring(nodes)
        guard nodes.count >= 3, nodes.count <= searchLimit else { return Result(cells: ringCells, verticalFirst: []) }
        // One spare column for four nodes or fewer; beyond that the search would be too slow for a click.
        let columns = (nodes.count + 1) / 2 + (nodes.count <= 4 ? 1 : 0)
        let grid = (0..<2).flatMap { row in (0..<columns).map { SIMD2(Double($0), Double(row)) } }
        let terminals = Set(spec.terminals ?? [])
        var best = (score: Double.infinity, result: Result(cells: ringCells, verticalFirst: []))
        if let scored = score(ringCells, edges: edges, terminals: terminals, parallel: parallel) { best = (scored.0, Result(cells: ringCells, verticalFirst: scored.1)) }
        var used = [Bool](repeating: false, count: grid.count)
        var cells: [String: SIMD2<Double>] = [:]
        func place(_ index: Int) {
            if index == nodes.count {
                if let scored = score(cells, edges: edges, terminals: terminals, parallel: parallel), scored.0 < best.score - 1e-9 {
                    best = (scored.0, Result(cells: cells, verticalFirst: scored.1))
                }
                return
            }
            for (slot, cell) in grid.enumerated() where !used[slot] {
                // Mirror images score the same (with no terminals to keep on the left): the first node
                // only in the top row's left half.
                if index == 0, terminals.isEmpty, cell.y > 0 || cell.x > Double(columns - 1) / 2 { continue }
                used[slot] = true
                cells[nodes[index]] = cell
                place(index + 1)
                used[slot] = false
            }
        }
        place(0)
        return best.result
    }

    private struct Segment {
        var a: SIMD2<Double>
        var b: SIMD2<Double>
        var edge: Int
        var isHorizontal: Bool { abs(a.y - b.y) < 1e-9 }
    }

    /// Lower is better; also the L wires that turn vertically first. Nil when no routing works at all.
    /// `parallel`: how many parts join each pair; their branches step aside cleanly only between aligned nodes.
    static func score(_ cells: [String: SIMD2<Double>], edges: [Set<String>], terminals: Set<String>,
                      parallel: [Set<String>: Int] = [:]) -> (Double, Set<Set<String>>)? {
        let ends = edges.map { edge -> (SIMD2<Double>, SIMD2<Double>) in
            let pair = Array(edge).sorted()
            return (cells[pair[0]] ?? .zero, cells[pair[1]] ?? .zero)
        }
        let diagonal = ends.indices.filter { abs(ends[$0].0.x - ends[$0].1.x) > 1e-9 && abs(ends[$0].0.y - ends[$0].1.y) > 1e-9 }
        guard diagonal.count <= 4 else { return nil }
        // Each edge's routes (one, or two for an L), their own cost, and the cost of every pair of routes.
        let positions = Array(cells.values)
        let options: [[[Segment]]] = ends.enumerated().map { index, pair in
            let (a, b) = pair
            let corners = diagonal.contains(index) ? [SIMD2(b.x, a.y), SIMD2(a.x, b.y)] : [nil]
            return corners.map { corner in
                let points = [a] + (corner.map { [$0] } ?? []) + [b]
                return zip(points, points.dropFirst()).map { Segment(a: $0, b: $1, edge: index) }
            }
        }
        let own: [[Double]] = options.map { routes in
            routes.map { route in
                route.reduce(0) { cost, s in
                    // Through a node it does not join: it would look connected.
                    let through = positions.filter { simd_distance($0, s.a) > 1e-9 && simd_distance($0, s.b) > 1e-9 && on($0, s) }.count
                    return cost + simd_distance(s.a, s.b) * 0.2 + Double(through) * 100
                }
            }
        }
        func pairCost(_ r: [Segment], _ t: [Segment]) -> Double {
            var cost = 0.0
            for s in r { for u in t { cost += overlap(s, u) * 100 + (crosses(s, u) ? 4 : 0) } }
            return cost
        }
        let count = ends.count
        var table: [[[[Double]]]] = Array(repeating: Array(repeating: [], count: count), count: count)
        for i in 0..<count { for j in (i + 1)..<max(count, i + 1) where j < count {
            table[i][j] = options[i].map { r in options[j].map { t in pairCost(r, t) } }
        } }
        var bestScore = Double.infinity, bestBends: Set<Set<String>> = []
        for mask in 0..<(1 << diagonal.count) {
            let choice = (0..<count).map { index in diagonal.firstIndex(of: index).map { mask & (1 << $0) != 0 ? 1 : 0 } ?? 0 }
            var total = 0.0
            for i in 0..<count {
                total += own[i][choice[i]]
                for j in (i + 1)..<max(count, i + 1) where j < count { total += table[i][j][choice[i]][choice[j]] }
            }
            if total < bestScore {
                bestScore = total
                bestBends = Set(diagonal.filter { choice[$0] == 1 }.map { edges[$0] })
            }
        }
        for index in diagonal { bestScore += Double(max((parallel[edges[index]] ?? 1) - 1, 0)) * 50 }
        // The terminals on the left, a above b, as exams draw them.
        let sorted = terminals.sorted()
        for name in sorted { total(&bestScore, add: (cells[name]?.x ?? 0) * 1.5) }
        if sorted.count == 2, let first = cells[sorted[0]], let second = cells[sorted[1]], first.y > second.y { bestScore += 1 }
        return (bestScore, bestBends)
    }

    private static func total(_ score: inout Double, add: Double) { score += add }

    private static func on(_ p: SIMD2<Double>, _ s: Segment) -> Bool {
        let low = simd_min(s.a, s.b) - 1e-9, high = simd_max(s.a, s.b) + 1e-9
        guard p.x >= low.x, p.x <= high.x, p.y >= low.y, p.y <= high.y else { return false }
        return s.isHorizontal ? abs(p.y - s.a.y) < 1e-9 : abs(p.x - s.a.x) < 1e-9
    }

    private static func overlap(_ s: Segment, _ t: Segment) -> Double {
        guard s.isHorizontal == t.isHorizontal else { return 0 }
        if s.isHorizontal {
            guard abs(s.a.y - t.a.y) < 1e-9 else { return 0 }
            return max(0, min(max(s.a.x, s.b.x), max(t.a.x, t.b.x)) - max(min(s.a.x, s.b.x), min(t.a.x, t.b.x)))
        }
        guard abs(s.a.x - t.a.x) < 1e-9 else { return 0 }
        return max(0, min(max(s.a.y, s.b.y), max(t.a.y, t.b.y)) - max(min(s.a.y, s.b.y), min(t.a.y, t.b.y)))
    }

    private static func crosses(_ s: Segment, _ t: Segment) -> Bool {
        guard s.isHorizontal != t.isHorizontal else { return false }
        let (h, v) = s.isHorizontal ? (s, t) : (t, s)
        let x = v.a.x, y = h.a.y
        let inH = x > min(h.a.x, h.b.x) + 1e-9 && x < max(h.a.x, h.b.x) - 1e-9
        let inV = y > min(v.a.y, v.b.y) + 1e-9 && y < max(v.a.y, v.b.y) - 1e-9
        return inH && inV
    }
}

/// Resistors a step joins into one: the two nodes where the group meets the rest of the
/// circuit, and the resistance between them, worked out by the app on the group alone.
struct CircuitMerge: Equatable {
    var ids: [String]
    var ohms: Double
    /// The two nodes the equivalent resistor joins.
    var ends: [String] = []

    /// "R1,R2", "R1+R2", "R1 R2" → ["R1", "R2"].
    static func ids(in text: String?) -> [String] {
        guard let text else { return [] }
        var seen = Set<String>()
        return text.split(whereSeparator: { ",+ ;|&".contains($0) }).map(String.init).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Nil unless every part is a resistor with a value and the group meets the rest at exactly two nodes.
    init?(spec: CircuitSpec, ids: [String]) {
        let group = spec.components.filter { ids.contains($0.id) }
        guard group.count == ids.count, group.count >= 2,
              group.allSatisfy({ $0.kind == .resistor && ($0.value ?? 0) > 0 }) else { return nil }
        let nodes = Set(group.flatMap { [$0.from, $0.to] })
        // An open part (a current source turned off, a capacitor in DC, an open switch) joins nothing.
        let outside = spec.components.filter { part in
            !ids.contains(part.id) && part.kind != .currentSource && part.kind != .capacitor && !(part.kind == .switch && !part.isClosed)
        }
        let terminals = Set(spec.terminals ?? [])
        // Where the group meets the rest, a terminal, or a loose end of the whole circuit.
        func degree(_ node: String) -> Int { spec.components.reduce(0) { $0 + ($1.from == node ? 1 : 0) + ($1.to == node ? 1 : 0) } }
        let boundary = nodes.filter { node in
            terminals.contains(node) || outside.contains { $0.from == node || $0.to == node } || degree(node) == 1
        }.sorted()
        guard boundary.count == 2 else { return nil }
        let alone = CircuitSpec(nodes: Array(nodes), components: group)
        guard let ohms = CircuitSolver.equivalentResistance(alone, between: boundary[0], and: boundary[1]) else { return nil }
        self.ids = group.map(\.id)
        self.ohms = ohms
        ends = boundary
    }
}
