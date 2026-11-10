//
//  Figure3D.swift
//  LearnLayer
//

import AppKit
import SceneKit
import SwiftUI
import simd

/// A 3D figure the app builds from a template alone: the Calculus solids, each one or
/// more profiles (x along the axis, r away from it) turned about the x-axis, with the
/// profile curves in the accent colour and the axes.
struct Figure3DSpec: Equatable {
    enum Shape: Equatable {
        case cone(radius: Double, height: Double)
        case cylinder(radius: Double, height: Double)
        case sphere(radius: Double)
        /// Upright: z = (height / radius²)(x² + y²) up to `height`.
        case paraboloid(radius: Double, height: Double)
        /// Upright, lying flat: a tube of radius `minor` round a circle of radius `major`.
        case torus(major: Double, minor: Double)
        /// y = f(x) on [a, b] turned about the x-axis.
        case revolution(f: String, a: Double, b: Double)
        /// The region between y = f(x) and y = g(x) (f ≥ g ≥ 0) on [a, b] turned about the x-axis.
        case washer(f: String, g: String, a: Double, b: Double)
        /// A sphere cut by the plane x = `plane`: the cap beyond it and the circle it cuts.
        case sphereCut(radius: Double, plane: Double)
        /// A circuit on a board (Circuit3D.swift), not a solid: no parts, its own nodes.
        case circuit(CircuitSpec)
        /// Any solid, surface or region from its equations (Figure3DGeneric.swift): its own nodes.
        case generic(GenericSolid)
        /// Points, edges, a line and a plane in Oxyz (Space3D.swift): its own nodes.
        case space(SpaceFigure)
    }

    static let spaceType = "space3d"

    static let solidOfRevolutionSqrt = "solid_of_revolution_sqrt"
    static let solidOfRevolution = "solid_of_revolution"

    var id: String
    var shape: Shape

    static let sqrtSolid = Figure3DSpec(id: solidOfRevolutionSqrt, shape: .revolution(f: "sqrt(x)", a: 0, b: 4))

    /// Every template, by premade id.
    static let templates: [String: Shape] = [
        "solid_cone": .cone(radius: 1.5, height: 3),
        "solid_cylinder": .cylinder(radius: 1.2, height: 3),
        "solid_sphere": .sphere(radius: 2),
        "solid_paraboloid": .paraboloid(radius: 2, height: 3),
        "solid_torus": .torus(major: 2, minor: 0.7),
        solidOfRevolution: .revolution(f: "sqrt(x)", a: 0, b: 4),
        solidOfRevolutionSqrt: .revolution(f: "sqrt(x)", a: 0, b: 4),
        "solid_washer_x_x2": .washer(f: "x", g: "x^2", a: 0, b: 1),
        "solid_sphere_plane_cut": .sphereCut(radius: 2, plane: 1),
    ]
    static var ids: [String] { templates.keys.sorted() }

    init(id: String, shape: Shape) {
        self.id = id
        self.shape = shape
    }

    /// The 3D figure a premade id names, with the sizes its params give, or nil for every 2D premade.
    init?(premade: PremadeFigure?) {
        guard let premade else { return nil }
        if premade.type == Self.spaceType {
            // The solver's own space figure, carried as params (for -render3D and tests).
            guard let data = try? JSONEncoder().encode(premade.params),
                  let figure = try? JSONDecoder().decode(SpaceFigure.self, from: data), Space3DScene(figure) != nil else { return nil }
            self.init(id: premade.type, shape: .space(figure))
            return
        }
        if premade.type == GenericSolid.premadeType {
            guard let solid = GenericSolid(params: premade.params) else { return nil }
            self.init(id: premade.type, shape: .generic(solid))
            return
        }
        // A revolution by fixed id with its own curve goes through the generic figure,
        // so its axis line and second curve are honoured and its volume can be checked.
        // The √x template too: asked for another curve, it draws that curve, never √x under another label.
        if [Self.solidOfRevolution, Self.solidOfRevolutionSqrt, "solid_washer_x_x2"].contains(premade.type),
           premade.params["f"] != nil {
            var params = premade.params
            params["kind"] = .string("revolution")
            if premade.type == "solid_washer_x_x2" {
                params["g"] = params["g"] ?? .string("x^2")
            }
            params["a"] = params["a"] ?? .number(0)
            params["b"] = params["b"] ?? .number(premade.type == "solid_washer_x_x2" ? 1 : 4)
            guard let solid = GenericSolid(params: params) else { return nil }
            self.init(id: premade.type, shape: .generic(solid))
            return
        }
        if let circuit = CircuitSpec(premade: premade) {
            self.init(id: premade.type, shape: .circuit(circuit))
            return
        }
        guard let template = Self.templates[premade.type] else { return nil }
        let p = premade.params
        func positive(_ key: String, _ fallback: Double) -> Double {
            guard let value = p[key]?.number, value.isFinite, value > 0 else { return fallback }
            return value
        }
        func function(_ key: String, _ fallback: String) -> String {
            guard premade.type != Self.solidOfRevolutionSqrt, let text = p[key]?.string, PlottedFunction(text) != nil else { return fallback }
            return text
        }
        func interval(_ a: Double, _ b: Double) -> (Double, Double) {
            guard let low = p["a"]?.number, let high = p["b"]?.number, low.isFinite, high.isFinite, high > low else { return (a, b) }
            return (low, high)
        }
        let shape: Shape
        switch template {
        case .cone(let r, let h): shape = .cone(radius: positive("r", r), height: positive("h", h))
        case .cylinder(let r, let h): shape = .cylinder(radius: positive("r", r), height: positive("h", h))
        case .sphere(let r): shape = .sphere(radius: positive("r", r))
        case .paraboloid(let r, let h): shape = .paraboloid(radius: positive("r", r), height: positive("h", h))
        case .torus(let major, let minor):
            let big = positive("R", major), small = positive("r", minor)
            shape = .torus(major: big, minor: small < big ? small : minor * big / major)
        case .revolution(let f, let a, let b):
            let (low, high) = interval(a, b)
            shape = .revolution(f: function("f", f), a: premade.type == Self.solidOfRevolutionSqrt ? max(low, 0) : low, b: high)
        case .washer(let f, let g, let a, let b):
            let (low, high) = interval(a, b)
            shape = .washer(f: function("f", f), g: function("g", g), a: low, b: high)
        case .sphereCut(let r, let h):
            let radius = positive("r", r)
            let plane = p["h"]?.number.flatMap { abs($0) < radius ? $0 : nil } ?? min(h, radius * 0.5)
            shape = .sphereCut(radius: radius, plane: plane)
        case .circuit(let circuit):
            shape = .circuit(circuit)
        case .generic(let solid):
            shape = .generic(solid)
        case .space(let figure):
            shape = .space(figure)
        }
        self.init(id: premade.type, shape: shape)
    }

    /// The volumes an answer may give for this solid (a cut sphere: the cap beyond the plane, or the rest);
    /// empty for a figure checked elsewhere (generic solids, circuits, space figures).
    var volumes: [Double] {
        switch shape {
        case .cone(let r, let h): return [Double.pi * r * r * h / 3]
        case .cylinder(let r, let h): return [Double.pi * r * r * h]
        case .sphere(let r): return [4 * Double.pi * r * r * r / 3]
        case .paraboloid(let r, let h): return [Double.pi * r * r * h / 2]
        case .torus(let major, let minor): return [2 * Double.pi * Double.pi * major * minor * minor]
        case .sphereCut(let r, let h):
            let cap = Double.pi * (r - h) * (r - h) * (2 * r + h) / 3
            return [cap, 4 * Double.pi * r * r * r / 3 - cap]
        case .revolution(let f, let a, let b), .washer(let f, _, let a, let b):
            var g: SafeFormula?
            if case .washer(_, let inner, _, _) = shape { g = SafeFormula(inner, variables: ["x"]) }
            guard let outer = SafeFormula(f, variables: ["x"]) else { return [] }
            let solid = GenericSolid(kind: .revolution(f: outer, g: g, axis: .horizontal(0), a: a, b: b))
            return SolidCheck.volume(solid).map { [$0] } ?? []
        case .circuit, .generic, .space:
            return []
        }
    }

    /// Lies with its axis up (a bowl, a ring on a table) rather than along x.
    var isUpright: Bool {
        switch shape {
        case .paraboloid, .torus: true
        default: false
        }
    }

    /// The figure as written beside it (a formula, not interface text).
    var label: String {
        func n(_ value: Double) -> String { String(format: "%g", value) }
        switch shape {
        case .cone(let r, let h): return "r = \(n(r)), h = \(n(h))"
        case .cylinder(let r, let h): return "r = \(n(r)), h = \(n(h))"
        case .sphere(let r): return "x² + y² + z² = \(n(r * r))"
        case .paraboloid(let r, let h): return "z = \(n(h / (r * r)))(x² + y²)"
        case .torus(let major, let minor): return "R = \(n(major)), r = \(n(minor))"
        case .revolution(let f, let a, let b): return "y = \(f.replacingOccurrences(of: "sqrt(x)", with: "√x")), \(n(a)) ≤ x ≤ \(n(b))"
        case .washer(let f, let g, let a, let b): return "y = \(f), y = \(g), \(n(a)) ≤ x ≤ \(n(b))"
        case .sphereCut(let r, let h): return "x² + y² + z² = \(n(r * r)), x = \(n(h))"
        case .circuit(let circuit): return circuit.label
        case .generic(let solid): return solid.label
        case .space: return ""
        }
    }

    /// The surfaces, the first the solid's own outside.
    var parts: [Figure3DPart] {
        func line(_ from: SIMD2<Double>, _ to: SIMD2<Double>) -> (Double) -> SIMD2<Double> { { from + (to - from) * $0 } }
        func graph(_ text: String, _ a: Double, _ b: Double) -> (Double) -> SIMD2<Double> {
            let f = PlottedFunction(text)
            return { t in
                let x = a + (b - a) * t
                let r = abs(f?.value(x) ?? 0)
                return SIMD2(x, r.isFinite ? r : 0)
            }
        }
        /// The sphere's outline from angle φ0 to φ1 (0 at x = −r, π at x = r).
        func arc(_ r: Double, _ phi0: Double, _ phi1: Double) -> (Double) -> SIMD2<Double> {
            { t in let phi = phi0 + (phi1 - phi0) * t; return SIMD2(-r * cos(phi), r * sin(phi)) }
        }
        switch shape {
        case .cone(let r, let h):
            return [.init(.surface, traced: true, line([0, 0], [h, r])), .init(.end, line([h, 0], [h, r]))]
        case .cylinder(let r, let h):
            return [.init(.surface, traced: true, line([0, r], [h, r])), .init(.end, line([0, 0], [0, r])), .init(.end, line([h, 0], [h, r]))]
        case .sphere(let r):
            return [.init(.surface, traced: true, arc(r, 0, .pi))]
        case .paraboloid(let r, let h):
            return [.init(.surface, traced: true) { t in SIMD2(h * t * t, r * t) }, .init(.end, line([h, 0], [h, r]))]
        case .torus(let major, let minor):
            return [.init(.surface, traced: true) { t in SIMD2(minor * sin(2 * .pi * t), major + minor * cos(2 * .pi * t)) }]
        case .revolution(let f, let a, let b):
            return [.init(.surface, traced: true, graph(f, a, b))]
        case .washer(let f, let g, let a, let b):
            let outer = graph(f, a, b), inner = graph(g, a, b)
            let middle = 0.5
            // Flat ends only where the curves don't meet.
            let ends = [0.0, 1.0].filter { abs(outer($0).y - inner($0).y) > 1e-6 }.map { Figure3DPart(.end, line(inner($0), outer($0))) }
            return [
                .init(.surface, traced: true, outer),
                .init(.inner, traced: true, inner),
                // One washer, halfway: the hole the inner curve leaves.
                .init(.section, line(inner(middle), SIMD2(inner(middle).x, outer(middle).y))),
            ] + ends
        case .sphereCut(let r, let h):
            let cut = acos(min(max(-h / r, -1), 1))
            let rim = sqrt(max(r * r - h * h, 0))
            return [.init(.surface, traced: true, arc(r, 0, cut)), .init(.cap, traced: true, arc(r, cut, .pi)), .init(.section, line([h, 0], [h, rim]))]
        case .circuit, .generic, .space:
            return []
        }
    }

    /// The solid's own outside.
    func mesh(rings: Int = 48, segments: Int = 64) -> RevolutionMesh {
        parts[0].mesh(rings: rings, segments: segments)
    }

    /// Along the axis from `low` to `high`, and the widest radius.
    var extent: (low: Double, high: Double, radius: Double) {
        var low = Double.infinity, high = -Double.infinity, radius = 0.0
        for part in parts {
            for index in 0...32 {
                let p = part.profile(Double(index) / 32)
                low = min(low, p.x)
                high = max(high, p.x)
                radius = max(radius, p.y)
            }
        }
        return (low, high, radius)
    }

    /// What the 2D pipeline carries for it: drawable, tagged, and routed to `Figure3DView`.
    func placeholderIllustration(title: String, premade: PremadeFigure) -> Illustration {
        var scene = Illustration(
            title: title, width: 10, height: 6, parameters: [],
            elements: [.init(kind: .label, x: "5", y: "3", text: label, anchor: "center")]
        )
        scene.premade = premade
        return scene
    }
}

/// One surface of a solid: a profile `t ∈ [0, 1] → (x, r)` turned about the x-axis.
struct Figure3DPart {
    enum Role: Equatable {
        /// The solid's outside.
        case surface
        /// A washer's hole.
        case inner
        /// A flat end.
        case end
        /// The part of a sphere beyond a cutting plane.
        case cap
        /// A cross-section: a disc, or a washer with its hole.
        case section

        /// Translucent surfaces don't write depth, so they are drawn from the inside out.
        var drawOrder: Int {
            switch self {
            case .inner: 1
            case .section: 2
            case .end: 3
            case .surface: 4
            case .cap: 5
            }
        }

        var opacity: CGFloat {
            switch self {
            case .surface: 0.45
            case .inner: 0.35
            case .end: 0.2
            case .cap: 0.4
            case .section: 0.6
            }
        }
    }

    let role: Role
    /// The profile is drawn in the accent colour on the solid.
    let traced: Bool
    let profile: (Double) -> SIMD2<Double>

    init(_ role: Role, traced: Bool = false, _ profile: @escaping (Double) -> SIMD2<Double>) {
        self.role = role
        self.traced = traced
        self.profile = profile
    }

    func mesh(rings: Int = 48, segments: Int = 64) -> RevolutionMesh {
        RevolutionMesh(rings: rings, segments: segments, profile: profile)
    }
}

/// Vertices, normals and triangles of a profile turned about the x-axis.
/// The seam is duplicated, so there are `(rings + 1) × (segments + 1)` vertices.
struct RevolutionMesh {
    let rings: Int
    let segments: Int
    private(set) var positions: [SIMD3<Float>] = []
    private(set) var normals: [SIMD3<Float>] = []
    private(set) var indices: [Int32] = []

    init(rings: Int, segments: Int, profile: (Double) -> SIMD2<Double>) {
        self.rings = max(rings, 1)
        self.segments = max(segments, 3)
        let h = 1e-4
        for i in 0...self.rings {
            let t = Double(i) / Double(self.rings)
            let p = profile(t)
            let tangent = profile(min(1, t + h)) - profile(max(0, t - h))
            for j in 0...self.segments {
                let theta = 2 * Double.pi * Double(j) / Double(self.segments)
                let c = cos(theta), s = sin(theta)
                positions.append(SIMD3(Float(p.x), Float(p.y * c), Float(p.y * s)))
                // The profile's tangent (dx, dr) turned a quarter: (−dr, dx), then about the axis.
                var normal = simd_normalize(SIMD3<Double>(-tangent.y, tangent.x * c, tangent.x * s))
                if !normal.x.isFinite || !normal.y.isFinite || !normal.z.isFinite { normal = SIMD3(-1, 0, 0) }
                normals.append(SIMD3<Float>(normal))
            }
        }
        let row = Int32(self.segments + 1)
        for i in 0..<Int32(self.rings) {
            for j in 0..<Int32(self.segments) {
                let v0 = i * row + j, v1 = v0 + 1, v2 = v0 + row, v3 = v2 + 1
                indices += [v0, v1, v2, v1, v3, v2]
            }
        }
    }

    func geometry() -> SCNGeometry {
        let vertices = SCNGeometrySource(vertices: positions.map { SCNVector3($0) })
        let normalSource = SCNGeometrySource(normals: normals.map { SCNVector3($0) })
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [vertices, normalSource], elements: [element])
    }
}

/// What the mascot's step asks of a 3D figure beside the steps: while a step is explained
/// it is enlarged, and turns to the step's yaw (radians about the vertical) or spins slowly.
struct Figure3DFocus: Equatable {
    var isExplaining: Bool
    var targetYaw: Double?
    /// For a figure built in parts (a circuit): the step's highlight and assembly; nil with no step.
    var hooks: Figure3DStepHooks?

    init(step: Int?, yawDegrees: Double?, highlight: String? = nil, assembleStep: Int? = nil, join: String? = nil) {
        // Raised only for a step that does something to it (turns it, lights or joins parts, builds it).
        isExplaining = step != nil && (yawDegrees != nil || highlight != nil || assembleStep != nil)
        targetYaw = step == nil ? nil : yawDegrees.flatMap { $0.isFinite ? $0 * .pi / 180 : nil }
        hooks = step == nil ? nil : Figure3DStepHooks(highlight: highlight, assembleUpTo: assembleStep, join: join)
    }
}

/// The 3D figure the stage draws in place of its slot in the panel (in window coordinates).
struct Figure3DStageRequest: Equatable {
    var spec: Figure3DSpec
    var panelFrame: CGRect
    var isExplaining: Bool
}

/// The figure: drag to turn it. While the tutor explains it, it turns slowly by
/// itself, or to `targetYaw` (radians about the vertical) when one is asked for.
struct Figure3DView: View {
    let spec: Figure3DSpec
    var isExplaining = false
    var targetYaw: Double?
    var hooks: Figure3DStepHooks?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Figure3DSceneView(spec: spec, isExplaining: isExplaining, targetYaw: targetYaw, hooks: hooks, reduceMotion: reduceMotion)
    }
}

/// The 3D figure in the solution panel. While the mascot explains a step, the stage
/// (`Figure3DStageHost`) draws it enlarged instead, and this slot stays empty.
struct Figure3DPanelSlot: View {
    let spec: Figure3DSpec
    let title: String
    var followsFocus = false

    @Environment(\.mascotController) private var mascotController
    @Environment(\.figure3DHeight) private var fixedHeight
    @State private var frame: CGRect = .zero
    @State private var lowering: Task<Void, Never>?

    /// Width over height of the 3D view.
    static let aspect: CGFloat = 1.1

    private var isExplaining: Bool { followsFocus && (mascotController?.figure3DFocus.isExplaining ?? false) }
    private var isStaged: Bool { followsFocus && mascotController?.stagedFigure3D?.spec == spec }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !title.isEmpty {
                Text(verbatim: title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }
            Group {
                if isStaged { Color.clear } else { Figure3DView(spec: spec) }
            }
            // A fixed height (the figure box's), else its own from the column's width: never
            // stretched to the steps beside it, so it keeps one size while they stream in.
            .modifier(Figure3DSlotSize(fixedHeight: fixedHeight, aspect: Self.aspect))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                frame = $0
                stage()
            }
        }
        .onChange(of: isExplaining, initial: true) { stage() }
        .onDisappear {
            lowering?.cancel()
            if isStaged { mascotController?.stagedFigure3D = nil }
        }
    }

    /// Hands the figure to the stage for the step, and takes it back once it is home.
    private func stage() {
        guard followsFocus, let mascotController, frame.width > 1 else { return }
        if isExplaining {
            lowering?.cancel()
            let request = Figure3DStageRequest(spec: spec, panelFrame: frame, isExplaining: true)
            if mascotController.stagedFigure3D != request { mascotController.stagedFigure3D = request }
        } else if var request = mascotController.stagedFigure3D, request.spec == spec {
            let wasExplaining = request.isExplaining
            request.panelFrame = frame
            request.isExplaining = false
            if mascotController.stagedFigure3D != request { mascotController.stagedFigure3D = request }
            guard wasExplaining else { return }
            lowering?.cancel()
            lowering = Task {
                try? await Task.sleep(for: Figure3DStage.returnDuration)
                guard !Task.isCancelled, mascotController.stagedFigure3D?.isExplaining == false else { return }
                mascotController.stagedFigure3D = nil
            }
        }
    }
}

extension EnvironmentValues {
    /// The height a 3D figure's view takes (the figure box sets it); nil: from its width.
    @Entry var figure3DHeight: CGFloat? = nil
}

private struct Figure3DSlotSize: ViewModifier {
    let fixedHeight: CGFloat?
    let aspect: CGFloat

    func body(content: Content) -> some View {
        if let fixedHeight {
            content.frame(maxWidth: .infinity).frame(height: max(120, fixedHeight))
        } else {
            content.frame(maxWidth: .infinity).aspectRatio(aspect, contentMode: .fit).frame(minHeight: 240)
        }
    }
}

/// Over the explanation (under the tutor): the staged 3D figure rising from its slot to the
/// middle of the screen while a step explains it, and going back when the step ends.
struct Figure3DStageHost: View {
    /// This view's top-left in window coordinates.
    let origin: CGPoint

    @Environment(\.mascotController) private var mascotController
    @State private var raised = false

    var body: some View {
        if let mascotController, let request = mascotController.stagedFigure3D {
            Figure3DStage(
                spec: request.spec, isExplaining: raised,
                targetYaw: raised ? mascotController.figure3DFocus.targetYaw : nil,
                hooks: raised ? mascotController.figure3DFocus.hooks : nil,
                panelFrame: request.panelFrame.offsetBy(dx: -origin.x, dy: -origin.y)
            )
            .task(id: request.isExplaining) {
                // A frame in the slot first, so it rises from there.
                if request.isExplaining { try? await Task.sleep(for: .milliseconds(30)) }
                guard !Task.isCancelled else { return }
                raised = request.isExplaining
            }
            .onDisappear { raised = false }
        }
    }
}

/// The figure moving between its place in the panel and the middle of the screen,
/// about half its size, with everything else dimmed while it is explained.
struct Figure3DStage: View {
    /// How long the way back to the panel takes, after which the panel draws it again.
    static let returnDuration = Duration.milliseconds(700)
    /// The enlarged frame is never narrower than this (width / height), so the camera can fit to it.
    static let minExplainAspect: CGFloat = 1.25

    let spec: Figure3DSpec
    var isExplaining: Bool
    var targetYaw: Double?
    var hooks: Figure3DStepHooks? = nil
    /// The figure's place in the panel, in this view's coordinates.
    var panelFrame: CGRect

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * 0.5
            let height = min(proxy.size.height * 0.7, width / Self.minExplainAspect)
            let centred = CGRect(x: (proxy.size.width - width) / 2, y: (proxy.size.height - height) / 2, width: width, height: height)
            let frame = isExplaining ? centred : panelFrame
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(Color.black.opacity(isExplaining ? (reduceTransparency ? 1 : 0.72) : 0))
                    .allowsHitTesting(isExplaining)
                Figure3DView(spec: spec, isExplaining: isExplaining, targetYaw: targetYaw, hooks: hooks)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.6, bounce: 0.15), value: isExplaining)
        }
    }
}

private struct Figure3DSceneView: NSViewRepresentable {
    let spec: Figure3DSpec
    let isExplaining: Bool
    let targetYaw: Double?
    let hooks: Figure3DStepHooks?
    let reduceMotion: Bool

    func makeCoordinator() -> Coordinator { Coordinator(spec: spec) }

    func makeNSView(context: Context) -> DraggableSCNView {
        let view = DraggableSCNView()
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.camera
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.autoenablesDefaultLighting = true
        view.allowsCameraControl = false
        let coordinator = context.coordinator
        view.onDrag = { dx, dy in coordinator.drag(dx: dx, dy: dy) }
        view.onDragEnd = { coordinator.resume() }
        // Hidden until its shaders are built and a frame is drawn: before that the Metal layer could
        // show a frame of garbage (a pink flash) as the stage made a new view.
        view.alphaValue = 0
        view.prepare([coordinator.scene]) { [weak view] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                guard let view else { return }
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.15
                    view.animator().alphaValue = 1
                }
            }
        }
        return view
    }

    func updateNSView(_ view: DraggableSCNView, context: Context) {
        context.coordinator.apply(isExplaining: isExplaining, targetYaw: targetYaw, hooks: hooks, reduceMotion: reduceMotion)
    }

    final class Coordinator {
        let scene = SCNScene()
        let camera = SCNNode()
        /// Pitch (about x) holds the turntable; yaw (about its own y) turns the figure.
        private let tilt = SCNNode()
        private let spin = SCNNode()
        private var applied: (Bool, Double?, Figure3DStepHooks?, Bool)?
        /// A circuit's own life (parts, dots, charge); nil for a solid.
        private var circuit: Circuit3DController?
        private var generic: GenericFigure3DController?
        private var space: Space3DController?
        private var isExplaining = false
        private var targetYaw: Double?
        private var reduceMotion = false
        private static let turnKey = "turn"
        /// Vertical, in degrees (SceneKit's default projection direction).
        private static let fieldOfView: CGFloat = 35

        init(spec: Figure3DSpec) {
            camera.camera = SCNCamera()
            camera.camera?.fieldOfView = Self.fieldOfView
            camera.simdPosition = SIMD3(0, 0, 10)
            scene.rootNode.addChildNode(camera)
            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.intensity = 350
            scene.rootNode.addChildNode(ambient)

            tilt.simdEulerAngles = SIMD3(0.32, 0, 0)
            spin.simdEulerAngles = SIMD3(0, -0.55, 0)
            scene.rootNode.addChildNode(tilt)
            tilt.addChildNode(spin)
            if case .circuit(let netlist) = spec.shape {
                let circuit = Circuit3DController(spec: netlist)
                self.circuit = circuit
                spin.addChildNode(circuit.root)
            } else if case .generic(let solid) = spec.shape {
                let generic = GenericFigure3DController(solid: solid)
                self.generic = generic
                spin.addChildNode(generic.root)
            } else if case .space(let figure) = spec.shape, let model = Space3DScene(figure) {
                let space = Space3DController(model: model)
                self.space = space
                spin.addChildNode(space.root)
            } else {
                spin.addChildNode(Figure3DScene.content(spec: spec))
            }
            if circuit == nil { contentCorners = Figure3DFraming.corners(of: spin) }
        }

        /// The corners of every drawn thing's box, in the turntable's space (axes and their names too).
        private var contentCorners: [SIMD3<Float>] = []

        func apply(isExplaining: Bool, targetYaw: Double?, hooks: Figure3DStepHooks?, reduceMotion: Bool) {
            if let applied, applied.0 == isExplaining, applied.1 == targetYaw, applied.2 == hooks, applied.3 == reduceMotion { return }
            applied = (isExplaining, targetYaw, hooks, reduceMotion)
            circuit?.apply(hooks: hooks, reduceMotion: reduceMotion)
            generic?.apply(hooks: hooks, reduceMotion: reduceMotion)
            space?.apply(hooks: hooks, reduceMotion: reduceMotion)
            self.isExplaining = isExplaining
            self.targetYaw = targetYaw
            self.reduceMotion = reduceMotion
            turn()
        }

        func drag(dx: CGFloat, dy: CGFloat) {
            spin.removeAction(forKey: Self.turnKey)
            spin.simdEulerAngles.y += Float(dx) * 0.01
            tilt.simdEulerAngles.x = min(max(tilt.simdEulerAngles.x + Float(dy) * 0.01, -1.3), 1.3)
        }

        func resume() { turn() }

        private func turn() {
            spin.removeAction(forKey: Self.turnKey)
            frameCamera()
            if circuit != nil, isExplaining {
                // A board reads best held still: to the step's yaw, or square on.
                let action = SCNAction.rotateTo(x: 0, y: CGFloat(targetYaw ?? 0), z: 0, duration: reduceMotion ? 0 : 1.2, usesShortestUnitArc: true)
                action.timingMode = .easeInEaseOut
                spin.runAction(action, forKey: Self.turnKey)
            } else if let targetYaw {
                let action = SCNAction.rotateTo(x: 0, y: CGFloat(targetYaw), z: 0, duration: reduceMotion ? 0 : 1.2, usesShortestUnitArc: true)
                action.timingMode = .easeInEaseOut
                spin.runAction(action, forKey: Self.turnKey)
            } else if isExplaining, !reduceMotion {
                spin.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 24)), forKey: Self.turnKey)
            }
        }

        /// The panel keeps the camera at 10; an explained circuit brings it in until the
        /// board, at the yaw it turns to, fills the enlarged stage.
        private func frameCamera() {
            var distance: Float = 10
            // A solid or space figure: back off only as far as needed for all of it (its axes' names
            // included) to stay in frame at any turn the student or the spin gives it.
            if circuit == nil {
                distance = Figure3DFraming.distance(for: contentCorners, pitch: tilt.simdEulerAngles.x, aspect: Float(Figure3DStage.minExplainAspect))
            }
            if let circuit, isExplaining {
                let yaw = simd_quatf(angle: Float(targetYaw ?? 0), axis: SIMD3(0, 1, 0))
                let tanV = tan(Float(Self.fieldOfView) * .pi / 360) * 0.9
                let tanH = tanV * Float(Figure3DStage.minExplainAspect)
                distance = circuit.frameCorners.reduce(0) { needed, corner in
                    let p = tilt.simdTransform * SIMD4(yaw.act(corner), 1)
                    return max(needed, p.z + abs(p.x) / tanH, p.z + abs(p.y) / tanV)
                }
            }
            camera.removeAllActions()
            let action = SCNAction.move(to: SCNVector3(0, 0, CGFloat(distance)), duration: reduceMotion ? 0 : 0.6)
            action.timingMode = .easeInEaseOut
            camera.runAction(action)
        }
    }
}

/// How far the camera stands from a solid or space figure: 10, or further when part of it
/// (an axis's name, a wide end) would leave the frame at some turn.
enum Figure3DFraming {
    static let baseDistance: Float = 10

    /// The corners of every drawn thing's box, in `holder`'s space.
    static func corners(of holder: SCNNode) -> [SIMD3<Float>] {
        var result: [SIMD3<Float>] = []
        func visit(_ node: SCNNode) {
            if node.geometry is SCNText {
                // A name faces the camera whatever the turn: its centre and half a letter each way.
                let centre = SIMD3<Float>(holder.convertPosition(node.position, from: node.parent))
                let half = 0.25 * max(node.simdScale.x, 0.32) / 0.32
                for i in 0..<8 {
                    result.append(centre + SIMD3(i & 1 == 0 ? -half : half, i & 2 == 0 ? -half : half, i & 4 == 0 ? -half : half))
                }
            } else if node.geometry != nil {
                let (low, high) = node.boundingBox
                for i in 0..<8 {
                    let corner = SCNVector3(i & 1 == 0 ? low.x : high.x, i & 2 == 0 ? low.y : high.y, i & 4 == 0 ? low.z : high.z)
                    let p = SIMD3<Float>(node.convertPosition(corner, to: holder))
                    if p.x.isFinite, p.y.isFinite, p.z.isFinite { result.append(p) }
                }
            }
            node.childNodes.forEach(visit)
        }
        holder.childNodes.forEach(visit)
        return result
    }

    /// Every corner, turned to any yaw and tilted by `pitch`, inside a 35° view of this width / height.
    static func distance(for corners: [SIMD3<Float>], pitch: Float, aspect: Float, fieldOfView: Float = 35) -> Float {
        let tanV = tan(fieldOfView * .pi / 360) * 0.92
        let tanH = tanV * aspect
        let tilt = simd_quatf(angle: pitch, axis: SIMD3(1, 0, 0))
        var distance = baseDistance
        for step in 0..<24 {
            let yaw = simd_quatf(angle: Float(step) * .pi / 12, axis: SIMD3(0, 1, 0))
            for corner in corners {
                let p = tilt.act(yaw.act(corner))
                distance = max(distance, p.z + abs(p.x) / tanH, p.z + abs(p.y) / tanV)
            }
        }
        return distance
    }
}

final class DraggableSCNView: SCNView {
    var onDrag: ((CGFloat, CGFloat) -> Void)?
    var onDragEnd: (() -> Void)?

    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) { onDrag?(event.deltaX, event.deltaY) }
    override func mouseUp(with event: NSEvent) { onDragEnd?() }
}

/// The nodes: the surfaces, the profiles on them in the accent colour, their rims, and the
/// axes, centred and scaled to the same size whatever the solid.
enum Figure3DScene {
    static func content(spec: Figure3DSpec) -> SCNNode {
        let accent = flatMaterial(.controlAccentColor)
        let muted = flatMaterial(NSColor(white: 1, alpha: 0.75))

        // Built along x; an upright solid is turned so its axis points up.
        let solid = SCNNode()
        var rims: Set<SIMD2<Float>> = []
        for part in spec.parts {
            let geometry = part.mesh().geometry()
            geometry.materials = [surfaceMaterial(part.role)]
            let surface = SCNNode(geometry: geometry)
            surface.renderingOrder = part.role.drawOrder
            solid.addChildNode(surface)
            guard part.traced else { continue }
            let points = (0...64).map { index -> SIMD3<Float> in
                let p = part.profile(Double(index) / 64)
                return SIMD3(Float(p.x), Float(p.y), 0)
            }
            let curve = SCNNode()
            for (start, end) in zip(points, points.dropFirst()) where simd_distance(start, end) > 1e-5 {
                curve.addChildNode(segment(from: start, to: end, radius: 0.035, material: accent))
            }
            for point in points {
                let joint = SCNNode(geometry: SCNSphere(radius: 0.035))
                joint.geometry?.materials = [accent]
                joint.simdPosition = point
                curve.addChildNode(joint)
            }
            curve.renderingOrder = 6
            solid.addChildNode(curve)
            for end in [points[0], points[points.count - 1]] where end.y > 0.02 {
                rims.insert(SIMD2((end.x * 1000).rounded() / 1000, (end.y * 1000).rounded() / 1000))
            }
        }
        for rim in rims {
            let ring = SCNNode(geometry: SCNTorus(ringRadius: CGFloat(rim.y), pipeRadius: 0.012))
            ring.geometry?.materials = [muted]
            ring.simdPosition = SIMD3(rim.x, 0, 0)
            ring.simdEulerAngles = SIMD3(0, 0, .pi / 2)
            solid.addChildNode(ring)
        }

        let extent = spec.extent
        let up: Float = spec.isUpright ? 1 : 0
        let axis = SIMD3<Float>(1 - up, up, 0)
        if spec.isUpright { solid.simdEulerAngles = SIMD3(0, 0, .pi / 2) }
        let root = SCNNode()
        root.addChildNode(solid)

        let reach = Float(max(extent.radius, 1) + 0.6)
        let across = SIMD3<Float>(up, 1 - up, 0)
        // Upright (axis up): y to the right and x toward the viewer, so x, y, z stay right-handed.
        let names = spec.isUpright ? ("z", "y", "x") : ("x", "y", "z")
        let axes: [(SIMD3<Float>, SIMD3<Float>, String)] = [
            (axis * (Float(min(extent.low, 0)) - 0.6), axis * (Float(extent.high) + 1), names.0),
            (-across * reach, across * reach, names.1),
            (SIMD3(0, 0, -reach), SIMD3(0, 0, reach), names.2),
        ]
        for (start, end, name) in axes {
            root.addChildNode(segment(from: start, to: end, radius: 0.012, material: muted))
            let head = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.06, height: 0.2))
            head.geometry?.materials = [muted]
            head.simdPosition = end
            head.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: simd_normalize(end - start))
            root.addChildNode(head)
            root.addChildNode(label(name, at: end + simd_normalize(end - start) * 0.35, material: muted))
        }

        // Turn about the middle of the solid, at the size of the first one (y = √x on [0, 4]).
        let size = max((extent.high - extent.low) / 2, extent.radius, 0.5)
        root.simdPosition = -axis * Float(extent.low + extent.high) / 2
        let holder = SCNNode()
        holder.simdScale = SIMD3(repeating: Float(2 / size))
        holder.addChildNode(root)
        return holder
    }

    /// Translucent white, or the accent for what a step is about (the cap, a cross-section).
    private static func surfaceMaterial(_ role: Figure3DPart.Role) -> SCNMaterial {
        let material = SCNMaterial()
        let isAccent = role == .cap || role == .section
        material.diffuse.contents = isAccent ? NSColor.controlAccentColor : NSColor.white
        material.specular.contents = NSColor(white: 1, alpha: 0.4)
        material.transparency = role.opacity
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        material.blendMode = .alpha
        return material
    }

    static func flatMaterial(_ color: NSColor) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = .constant
        return material
    }

    /// A thin cylinder from `start` to `end` (a cylinder stands along its own y).
    static func segment(from start: SIMD3<Float>, to end: SIMD3<Float>, radius: CGFloat, material: SCNMaterial) -> SCNNode {
        let length = simd_length(end - start)
        let cylinder = SCNCylinder(radius: radius, height: CGFloat(length))
        cylinder.radialSegmentCount = 12
        cylinder.materials = [material]
        let node = SCNNode(geometry: cylinder)
        node.simdPosition = (start + end) / 2
        if length > 0 { node.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: (end - start) / length) }
        return node
    }

    static func label(_ text: String, at position: SIMD3<Float>, material: SCNMaterial) -> SCNNode {
        let geometry = SCNText(string: text, extrusionDepth: 0)
        geometry.font = NSFont.systemFont(ofSize: 1, weight: .medium)
        geometry.flatness = 0.05
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        let (low, high) = node.boundingBox
        node.pivot = SCNMatrix4MakeTranslation((low.x + high.x) / 2, (low.y + high.y) / 2, 0)
        node.simdScale = SIMD3(repeating: 0.32)
        node.simdPosition = position
        node.constraints = [SCNBillboardConstraint()]
        return node
    }
}

#if DEBUG
/// `-figure3DDemo [explain|mascot] [id]`, no API calls:
/// - no mode: the figure in a mock solution panel;
/// - `explain`: it rises to the middle, enlarged and turning, as while the tutor explains it;
/// - `mascot`: a scripted explanation through the real focus path (`MascotController.focus`
///   → `Figure3DPanelSlot` → `Figure3DStageHost`): a step that turns it to a yaw, one where
///   it spins by itself, then back to the panel.
/// `id` is any of `Figure3DSpec.ids` or a named circuit (`circuit circuit_series_rc` for its
/// panel; default `solid_of_revolution_sqrt`).
@MainActor
enum Figure3DDemo {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-figure3DDemo") }

    private static var options: [String] {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-figure3DDemo") else { return [] }
        return Array(arguments[(index + 1)...].prefix { !$0.hasPrefix("-") })
    }

    static var spec: Figure3DSpec {
        // `circuit <id>` names the panel mode only: the generic `circuit` needs a netlist.
        let ids = options.compactMap { Figure3DSpec(premade: PremadeFigure(type: $0, params: [:])) }
        return ids.first ?? .sqrtSolid
    }

    private static var window: NSWindow?

    static func run() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 760),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = options.contains("mascot")
            ? NSHostingView(rootView: AnyView(Figure3DMascotDemoView(spec: spec)))
            : NSHostingView(rootView: AnyView(Figure3DDemoView(spec: spec, explains: options.contains("explain"))))
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        self.window = window
    }

    fileprivate static func panel(in size: CGSize) -> CGRect {
        CGRect(x: size.width - 400, y: 70, width: 360, height: 270)
    }
}

/// The mock panel box behind the figure, gone while the figure is away from it.
private struct Figure3DDemoPanelBox: View {
    let panel: CGRect
    let isEmpty: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(Color.black.opacity(0.82))
            .frame(width: panel.width + 24, height: panel.height + 60)
            .offset(x: panel.minX - 12, y: panel.minY - 44)
            .opacity(isEmpty ? 0 : 1)
            .animation(.easeInOut(duration: 0.25), value: isEmpty)
    }
}

private struct Figure3DDemoView: View {
    let spec: Figure3DSpec
    let explains: Bool
    @State private var isExplaining = false

    var body: some View {
        GeometryReader { proxy in
            let panel = Figure3DDemo.panel(in: proxy.size)
            ZStack(alignment: .topLeading) {
                Color(nsColor: .underPageBackgroundColor)
                Figure3DDemoPanelBox(panel: panel, isEmpty: isExplaining)
                Text(verbatim: spec.label)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .offset(x: panel.minX, y: panel.minY - 30)
                    .opacity(isExplaining ? 0 : 1)
                Figure3DStage(spec: spec, isExplaining: isExplaining, targetYaw: nil, panelFrame: panel)
            }
        }
        .task {
            guard explains else { return }
            try? await Task.sleep(for: .milliseconds(400))
            isExplaining = true
        }
        .onExitCommand { isExplaining = false }
    }
}

private struct Figure3DMascotDemoView: View {
    let spec: Figure3DSpec
    @State private var controller = MascotController()
    @State private var caption = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private typealias Beat = (step: Int?, yaw: Double?, highlight: String?, assemble: Int?, caption: String, seconds: Double)

    /// The beats: no step, a step turned end-on (90°), a step that spins, then none.
    /// A circuit: built part by part, its resistor, the current, the capacitor charging, then none.
    private var script: [Beat] {
        guard case .circuit(let circuit) = spec.shape else {
            return [
                (nil, nil, nil, nil, "Here is \(spec.label).", 2.5),
                (0, 90, nil, nil, "Look down the axis: every slice is a disc.", 4.5),
                (1, nil, nil, nil, "Turned all the way round, the slices fill the solid.", 6),
                (nil, nil, nil, nil, "Back beside the steps.", 3),
            ]
        }
        let parts = circuit.components
        var beats: [Beat] = [(nil, nil, nil, nil, "Here is \(spec.label).", 2.5)]
        for (index, part) in parts.enumerated() {
            beats.append((index, 0, nil, index + 1, "Place the \(part.kind.rawValue) \(part.id).", 1.6))
        }
        var step = parts.count
        if let resistor = parts.first(where: { $0.kind == .resistor }) {
            beats.append((step, 30, resistor.id, nil, "\(resistor.id) sets the current: \(CircuitSpec.valueText(resistor) ?? "").", 4))
            step += 1
        }
        beats.append((step, 0, nil, nil, "The current flows round the loop.", 5))
        step += 1
        if let capacitor = parts.first(where: { $0.kind == .capacitor }) {
            beats.append((step, -20, capacitor.id, nil, "\(capacitor.id) charges: the current dies away.", 4 * (circuit.chargeTau ?? 2.5)))
        }
        beats.append((nil, nil, nil, nil, "Back beside the steps.", 3))
        return beats
    }

    var body: some View {
        GeometryReader { proxy in
            let panel = Figure3DDemo.panel(in: proxy.size)
            let scene = CompiledIllustration(spec.placeholderIllustration(
                title: spec.label, premade: PremadeFigure(type: spec.id, params: [:])
            ))
            ZStack(alignment: .topLeading) {
                Color(nsColor: .underPageBackgroundColor)
                Figure3DDemoPanelBox(panel: panel, isEmpty: controller.stagedFigure3D != nil)
                IllustrationView(scene: scene, followsFocus: true)
                    .frame(width: panel.width, height: panel.height + 30)
                    .offset(x: panel.minX, y: panel.minY - 30)
                Figure3DStageHost(origin: proxy.frame(in: .global).origin)
                HStack(spacing: 12) {
                    VoiceMascotView(frame: VoiceMascot.frame(
                        phase: .presenting, speaking: true, level: 0.4, focus: nil, drawingCount: 0, reduceMotion: reduceMotion
                    ))
                    Text(verbatim: caption)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                        .animation(.easeInOut(duration: 0.2), value: caption)
                }
                .offset(x: 40, y: proxy.size.height - 120)
            }
        }
        .environment(\.mascotController, controller)
        .task {
            for beat in script {
                caption = beat.caption
                controller.focus(step: beat.step, text: beat.caption, yaw: beat.yaw, highlight: beat.highlight, assembleStep: beat.assemble)
                try? await Task.sleep(for: .seconds(beat.seconds))
            }
        }
        .onExitCommand { controller.focus(step: nil) }
    }
}
#endif

extension Figure3DSpec {
    /// What the mascot's lesson is told about the figure: what it is and the parts it can name.
    var lessonDescription: String {
        switch shape {
        case .circuit(let circuit):
            let parts = circuit.components.filter { $0.kind != .wire }.map { part in
                "\(part.id): \(part.kind.rawValue)\(CircuitSpec.valueText(part).map { " " + $0 } ?? ""), \(part.from) → \(part.to)"
            }
            let terminals = circuit.terminals.map { " Terminals: \($0.joined(separator: ", "))." } ?? ""
            return "an electric circuit on a board. Parts in order (id: kind value, from node → to node): "
                + parts.joined(separator: "; ") + "." + terminals
        case .generic(let solid):
            let order = GenericSolidBuilder.build(solid)?.order ?? []
            let meaning = ["region": "the flat region", "curve": "the curve f", "curve2": "the curve g", "axis": "the axis of rotation",
                           "surface": "the solid's surface", "inner": "the inner surface (the hole, or the bottom)", "ends": "the flat ends or walls",
                           "section": "one cross-section halfway (a disc, a washer or a shell)", "cutPlane": "a cutting plane"]
            return "the solid \(label). Parts in order: " + order.map { "\($0) (\(meaning[$0] ?? $0))" }.joined(separator: "; ") + "."
        case .space(let figure):
            guard let model = Space3DScene(figure) else { return "" }
            return "a 3D figure in Oxyz (x toward the student, y right, z up). Parts: " + model.parts.joined(separator: ", ")
                + " (\"normal\" is the plane's normal vector and \"intersection\" the point where the line meets the plane, both shown only when named)."
        default:
            return "the solid \(label), drawn whole (no parts to name: use \"label\": null and \"assemble\": null; \"yaw\" turns it)."
        }
    }
}
