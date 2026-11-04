//
//  Figure3D.swift
//  LearnLayer
//

import AppKit
import SceneKit
import SwiftUI
import simd

/// A 3D figure the app builds from a template alone: a surface of revolution of
/// `radius(x)` over `[a, b]` about the x-axis, with the 2D curve and the axes.
struct Figure3DSpec: Equatable {
    static let solidOfRevolutionSqrt = "solid_of_revolution_sqrt"

    var id: String
    var a: Double
    var b: Double
    /// The curve as written beside it (a formula, not interface text).
    var label: String

    static let sqrtSolid = Figure3DSpec(id: solidOfRevolutionSqrt, a: 0, b: 4, label: "y = √x")

    init(id: String, a: Double, b: Double, label: String) {
        self.id = id
        self.a = a
        self.b = b
        self.label = label
    }

    /// The 3D figure a premade id names, or nil for every 2D premade.
    init?(premade: PremadeFigure?) {
        guard let premade, premade.type == Self.solidOfRevolutionSqrt else { return nil }
        var spec = Self.sqrtSolid
        if let a = premade.params["a"]?.number, let b = premade.params["b"]?.number, b > a, a >= 0 {
            spec.a = a
            spec.b = b
        }
        self = spec
    }

    func radius(_ x: Double) -> Double {
        sqrt(max(x, 0))
    }

    func mesh(rings: Int = 48, segments: Int = 64) -> RevolutionMesh {
        RevolutionMesh(a: a, b: b, rings: rings, segments: segments, radius: radius)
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

/// Vertices, outward normals and triangles of `radius(x)` turned about the x-axis.
/// The seam is duplicated, so there are `(rings + 1) × (segments + 1)` vertices.
struct RevolutionMesh {
    let rings: Int
    let segments: Int
    private(set) var positions: [SIMD3<Float>] = []
    private(set) var normals: [SIMD3<Float>] = []
    private(set) var indices: [Int32] = []

    init(a: Double, b: Double, rings: Int, segments: Int, radius: (Double) -> Double) {
        self.rings = max(rings, 1)
        self.segments = max(segments, 3)
        let h = max((b - a) * 1e-4, 1e-9)
        for i in 0...self.rings {
            let x = a + (b - a) * Double(i) / Double(self.rings)
            let r = radius(x)
            let x0 = max(a, x - h), x1 = min(b, x + h)
            let slope = x1 > x0 ? (radius(x1) - radius(x0)) / (x1 - x0) : 0
            for j in 0...self.segments {
                let theta = 2 * Double.pi * Double(j) / Double(self.segments)
                let c = cos(theta), s = sin(theta)
                positions.append(SIMD3(Float(x), Float(r * c), Float(r * s)))
                // (1, r'cosθ, r'sinθ) × (0, −sinθ, cosθ) points outward along (−r', cosθ, sinθ).
                var normal = simd_normalize(SIMD3<Double>(-slope, c, s))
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

/// The figure: drag to turn it. While the tutor explains it, it turns slowly by
/// itself, or to `targetYaw` (radians about the vertical) when one is asked for.
struct Figure3DView: View {
    let spec: Figure3DSpec
    var isExplaining = false
    var targetYaw: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Figure3DSceneView(spec: spec, isExplaining: isExplaining, targetYaw: targetYaw, reduceMotion: reduceMotion)
    }
}

/// The figure moving between its place in the panel and the middle of the screen,
/// about half its size, with everything else dimmed while it is explained.
struct Figure3DStage: View {
    let spec: Figure3DSpec
    var isExplaining: Bool
    var targetYaw: Double?
    /// The figure's place in the panel, in this view's coordinates.
    var panelFrame: CGRect

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * 0.5
            let height = min(proxy.size.height * 0.7, width * 0.8)
            let centred = CGRect(x: (proxy.size.width - width) / 2, y: (proxy.size.height - height) / 2, width: width, height: height)
            let frame = isExplaining ? centred : panelFrame
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(Color.black.opacity(isExplaining ? (reduceTransparency ? 1 : 0.72) : 0))
                    .allowsHitTesting(isExplaining)
                Figure3DView(spec: spec, isExplaining: isExplaining, targetYaw: targetYaw)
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
        return view
    }

    func updateNSView(_ view: DraggableSCNView, context: Context) {
        context.coordinator.apply(isExplaining: isExplaining, targetYaw: targetYaw, reduceMotion: reduceMotion)
    }

    final class Coordinator {
        let scene = SCNScene()
        let camera = SCNNode()
        /// Pitch (about x) holds the turntable; yaw (about its own y) turns the figure.
        private let tilt = SCNNode()
        private let spin = SCNNode()
        private var applied: (Bool, Double?, Bool)?
        private var isExplaining = false
        private var targetYaw: Double?
        private var reduceMotion = false
        private static let turnKey = "turn"

        init(spec: Figure3DSpec) {
            camera.camera = SCNCamera()
            camera.camera?.fieldOfView = 35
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
            let content = Figure3DScene.content(spec: spec)
            // Turn about the middle of the solid, not the origin.
            content.simdPosition = SIMD3(-Float(spec.a + spec.b) / 2, 0, 0)
            spin.addChildNode(content)
        }

        func apply(isExplaining: Bool, targetYaw: Double?, reduceMotion: Bool) {
            if let applied, applied.0 == isExplaining, applied.1 == targetYaw, applied.2 == reduceMotion { return }
            applied = (isExplaining, targetYaw, reduceMotion)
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
            if let targetYaw {
                let action = SCNAction.rotateTo(x: 0, y: CGFloat(targetYaw), z: 0, duration: reduceMotion ? 0 : 1.2, usesShortestUnitArc: true)
                action.timingMode = .easeInEaseOut
                spin.runAction(action, forKey: Self.turnKey)
            } else if isExplaining, !reduceMotion {
                spin.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 24)), forKey: Self.turnKey)
            }
        }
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

/// The nodes: the solid, the curve on it in the accent colour, the rim at `b`, and the axes.
enum Figure3DScene {
    static func content(spec: Figure3DSpec) -> SCNNode {
        let root = SCNNode()

        let surfaceMaterial = SCNMaterial()
        surfaceMaterial.diffuse.contents = NSColor.white
        surfaceMaterial.specular.contents = NSColor(white: 1, alpha: 0.4)
        surfaceMaterial.transparency = 0.45
        surfaceMaterial.isDoubleSided = true
        surfaceMaterial.writesToDepthBuffer = false
        surfaceMaterial.blendMode = .alpha
        let geometry = spec.mesh().geometry()
        geometry.materials = [surfaceMaterial]
        let surface = SCNNode(geometry: geometry)
        surface.renderingOrder = 1
        root.addChildNode(surface)

        let accent = flatMaterial(.controlAccentColor)
        let curve = SCNNode()
        let samples = 64
        var previous: SIMD3<Float>?
        for index in 0...samples {
            let x = spec.a + (spec.b - spec.a) * Double(index) / Double(samples)
            let point = SIMD3(Float(x), Float(spec.radius(x)), 0)
            if let previous { curve.addChildNode(segment(from: previous, to: point, radius: 0.035, material: accent)) }
            let joint = SCNNode(geometry: SCNSphere(radius: 0.035))
            joint.geometry?.materials = [accent]
            joint.simdPosition = point
            curve.addChildNode(joint)
            previous = point
        }
        curve.renderingOrder = 2
        root.addChildNode(curve)

        let muted = flatMaterial(NSColor(white: 1, alpha: 0.75))
        let rimRadius = spec.radius(spec.b)
        if rimRadius > 0 {
            let rim = SCNNode(geometry: SCNTorus(ringRadius: rimRadius, pipeRadius: 0.012))
            rim.geometry?.materials = [muted]
            rim.simdPosition = SIMD3(Float(spec.b), 0, 0)
            rim.simdEulerAngles = SIMD3(0, 0, .pi / 2)
            root.addChildNode(rim)
        }

        let reach = Float(max(rimRadius, 1) + 0.6)
        let axes: [(SIMD3<Float>, SIMD3<Float>, String)] = [
            (SIMD3(Float(min(spec.a, 0)) - 0.6, 0, 0), SIMD3(Float(spec.b) + 1, 0, 0), "x"),
            (SIMD3(0, -reach, 0), SIMD3(0, reach, 0), "y"),
            (SIMD3(0, 0, -reach), SIMD3(0, 0, reach), "z"),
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
        return root
    }

    private static func flatMaterial(_ color: NSColor) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = .constant
        return material
    }

    /// A thin cylinder from `start` to `end` (a cylinder stands along its own y).
    private static func segment(from start: SIMD3<Float>, to end: SIMD3<Float>, radius: CGFloat, material: SCNMaterial) -> SCNNode {
        let length = simd_length(end - start)
        let cylinder = SCNCylinder(radius: radius, height: CGFloat(length))
        cylinder.radialSegmentCount = 12
        cylinder.materials = [material]
        let node = SCNNode(geometry: cylinder)
        node.simdPosition = (start + end) / 2
        if length > 0 { node.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: (end - start) / length) }
        return node
    }

    private static func label(_ text: String, at position: SIMD3<Float>, material: SCNMaterial) -> SCNNode {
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
/// `-figure3DDemo` shows the figure in a mock solution panel; `-figure3DDemo explain`
/// shows it enlarged and turning, as while the tutor explains it. No API calls.
@MainActor
enum Figure3DDemo {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-figure3DDemo") }

    static var explains: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-figure3DDemo"), index + 1 < arguments.count else { return false }
        return arguments[index + 1] == "explain"
    }

    private static var window: NSWindow?

    static func run() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 760),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Figure3DDemoView(explains: explains))
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        self.window = window
    }
}

private struct Figure3DDemoView: View {
    let explains: Bool
    @State private var isExplaining = false

    var body: some View {
        GeometryReader { proxy in
            let panel = CGRect(x: proxy.size.width - 400, y: 70, width: 360, height: 270)
            ZStack(alignment: .topLeading) {
                Color(nsColor: .underPageBackgroundColor)
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.black.opacity(0.82))
                    .frame(width: panel.width + 24, height: panel.height + 60)
                    .offset(x: panel.minX - 12, y: panel.minY - 44)
                Text(verbatim: "y = √x, 0 ≤ x ≤ 4")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .offset(x: panel.minX, y: panel.minY - 30)
                Figure3DStage(spec: .sqrtSolid, isExplaining: isExplaining, targetYaw: nil, panelFrame: panel)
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
#endif
