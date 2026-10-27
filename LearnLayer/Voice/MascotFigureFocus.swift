//
//  MascotFigureFocus.swift
//  LearnLayer
//

import CoreGraphics
import Foundation

/// The tutor's one body going to the part of the figure the step it explains is about:
/// it stays the sphere and waits just above that part, glowing, while the figure
/// magnifies it a little, in place; it goes back to rest when the step has nothing in
/// the figure. It only goes once the student clicks it (`MascotGuide`).
nonisolated enum FigureFocusGeometry {
    /// How far the figure magnifies a detail, at most.
    static let maximumZoom = 2.0
    /// A detail is magnified until it fills about this share of the figure.
    static let targetShare = 0.3
    /// A detail at least this big is shown as it is.
    static let noZoomShare = 0.4
    /// The magnifying starts this long after the body sets off, so it grows as the body arrives.
    static let zoomDelay = 0.45
    /// The point it shows sits this far inside the top of the detail, at most.
    static let tipInset: CGFloat = 6
    /// Between the bottom of the sphere and the detail it shows.
    static let hoverGap: CGFloat = 4

    /// A magnification of the figure: by `scale`, about a point given as a share of its size.
    struct Zoom: Equatable, Sendable {
        var scale: Double
        var anchorX: Double
        var anchorY: Double

        static let identity = Zoom(scale: 1, anchorX: 0.5, anchorY: 0.5)

        var isIdentity: Bool { abs(scale - 1) < 1e-6 }
    }

    /// A box in the figure's own units (x right, y up, from (0, 0) to (width, height)) in the
    /// view (y down), with the picture fitted and centred as the renderer draws it.
    static func canvasRect(world: CGRect, canvas: CGSize, sceneWidth: Double, sceneHeight: Double) -> CGRect? {
        guard canvas.width > 1, canvas.height > 1, sceneWidth > 0, sceneHeight > 0,
              world.minX.isFinite, world.minY.isFinite, world.width.isFinite, world.height.isFinite else { return nil }
        let scale = min(Double(canvas.width) / sceneWidth, Double(canvas.height) / sceneHeight)
        let offsetX = (Double(canvas.width) - sceneWidth * scale) / 2
        let offsetY = (Double(canvas.height) - sceneHeight * scale) / 2
        let rect = CGRect(
            x: offsetX + Double(world.minX) * scale,
            y: Double(canvas.height) - offsetY - Double(world.maxY) * scale,
            width: Double(world.width) * scale,
            height: Double(world.height) * scale
        )
        let inside = rect.intersection(CGRect(origin: .zero, size: canvas))
        return inside.isNull ? nil : inside
    }

    /// How far to magnify `region` (view points) and about which point, so it grows toward
    /// `targetShare` of the figure and stays wholly inside it.
    static func zoom(on region: CGRect, in canvas: CGSize) -> Zoom {
        guard canvas.width > 1, canvas.height > 1, region.width > 0, region.height > 0 else { return .identity }
        let share = Double(region.width * region.height) / Double(canvas.width * canvas.height)
        guard share < noZoomShare else { return .identity }
        let wanted = (targetShare / max(share, 1e-6)).squareRoot()
        // Never so far that the detail would spill past the figure's edges.
        let fits = min(Double(canvas.width / region.width), Double(canvas.height / region.height))
        let scale = min(maximumZoom, wanted, fits)
        guard scale > 1.02 else { return .identity }
        return Zoom(
            scale: scale,
            anchorX: anchor(min: region.minX, max: region.maxX, length: canvas.width, scale: scale) / Double(canvas.width),
            anchorY: anchor(min: region.minY, max: region.maxY, length: canvas.height, scale: scale) / Double(canvas.height)
        )
    }

    /// The point to magnify about along one axis: the detail's centre when that keeps it in,
    /// else as near to it as keeps the magnified detail between 0 and `length`.
    private static func anchor(min low: CGFloat, max high: CGFloat, length: CGFloat, scale: Double) -> Double {
        let centre = Double(low + high) / 2
        // p' = a + s (p − a): the detail stays in when (s·high − length)/(s − 1) ≤ a ≤ s·low/(s − 1).
        let lowest = (scale * Double(high) - Double(length)) / (scale - 1)
        let highest = scale * Double(low) / (scale - 1)
        return Swift.min(Swift.max(centre, lowest), highest)
    }

    /// Where `rect` is drawn once the figure is magnified by `zoom`.
    static func zoomed(_ rect: CGRect, by zoom: Zoom, in canvas: CGSize) -> CGRect {
        let ax = zoom.anchorX * Double(canvas.width), ay = zoom.anchorY * Double(canvas.height)
        let s = zoom.scale
        return CGRect(
            x: ax + (Double(rect.minX) - ax) * s,
            y: ay + (Double(rect.minY) - ay) * s,
            width: Double(rect.width) * s,
            height: Double(rect.height) * s
        )
    }

    /// The point the sphere shows: the middle of the detail's top edge, just inside.
    static func pointerTip(at region: CGRect, in canvas: CGSize) -> CGPoint {
        let x = min(max(region.midX, 0), canvas.width)
        let y = min(max(region.minY + min(tipInset, region.height * 0.25), 0), canvas.height)
        return CGPoint(x: x, y: y)
    }

    /// Where the sphere's centre waits to show `tip`: straight above it, its bottom
    /// `hoverGap` clear of it, so it sits above the detail instead of over it. Never an arrow.
    static func hoverCenter(above tip: CGPoint, bodySize: Double) -> CGPoint {
        CGPoint(x: tip.x, y: tip.y - CGFloat(bodySize / 2) - hoverGap)
    }

    /// A point in the figure's view in window coordinates, where the view is `frame` (which
    /// may be drawn scaled) and its own size is `size`.
    static func window(_ point: CGPoint, frame: CGRect, size: CGSize) -> CGPoint {
        let sx = size.width > 0 ? frame.width / size.width : 1
        let sy = size.height > 0 ? frame.height / size.height : 1
        return CGPoint(x: frame.minX + point.x * sx, y: frame.minY + point.y * sy)
    }
}

/// The part of a figure that a solution step is about, in the figure's own units.
enum FigureFocusRegion {
    /// The smallest side a detail is given, as a share of the figure, so a dot is a spot.
    static let minimumShare = 0.06

    /// What step `step` (from 0) adds to the drawing: the parts that show from that step on
    /// and not before. When the figure ties nothing to steps, the labels holding a value the
    /// step writes (`stepText`). Nil when the step has nothing in the figure.
    /// With `wholeFigureFallback` (the plan points at figures), a step that adds nothing of
    /// its own points at the figure as a whole, which is shown as it is, not magnified.
    static func region(
        of compiled: CompiledIllustration, step: Int, stepText: String? = nil, wholeFigureFallback: Bool = false
    ) -> CGRect? {
        if let own = ownRegion(of: compiled, step: step, stepText: stepText) { return own }
        let scene = compiled.scene
        guard wholeFigureFallback, step >= 0, scene.width > 0, scene.height > 0 else { return nil }
        return CGRect(x: 0, y: 0, width: scene.width, height: scene.height)
    }

    private static func ownRegion(of compiled: CompiledIllustration, step: Int, stepText: String?) -> CGRect? {
        let scene = compiled.scene
        guard step >= 0, scene.width > 0, scene.height > 0 else { return nil }
        let now = values(scene, step: Double(step + 1))
        let before = values(scene, step: Double(step))
        var boxes = scene.elements.filter { element in
            guard let gate = element.visible else { return false }
            return isVisible(gate, compiled, now) && !isVisible(gate, compiled, before)
        }.compactMap { box(of: $0, in: compiled, values: now) }
        if boxes.isEmpty, let stepText {
            let written = numbers(in: stepText)
            boxes = scene.elements.filter { element in
                guard element.kind == .label, let text = element.text else { return false }
                // The value: what follows "=", else the whole label. A lone digit says too little.
                let value = numbers(in: text.components(separatedBy: "=").last ?? text)
                return value.contains { $0.count >= 2 && written.contains($0) }
            }.compactMap { box(of: $0, in: compiled, values: now) }
        }
        guard var union = boxes.first else { return nil }
        for box in boxes.dropFirst() { union = union.union(box) }
        return padded(union, width: scene.width, height: scene.height)
    }

    /// The numbers a text writes, as written: "12", "0,5", "9/2".
    static func numbers(in text: String) -> Set<String> {
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:[.,]\d+)?(?:/\d+)?"#) else { return [] }
        let ns = text as NSString
        return Set(regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) })
    }

    private static func values(_ scene: Illustration, step: Double) -> [String: Double] {
        var values = ["t": 0.0, "revealed": 0.0, "step": step]
        for parameter in scene.parameters ?? [] { values[parameter.name] = parameter.value }
        return values
    }

    /// Drawn while its gate is above 0; a gate that can't be read doesn't hide it.
    private static func isVisible(_ gate: String, _ compiled: CompiledIllustration, _ values: [String: Double]) -> Bool {
        guard let value = compiled.value(gate, values) else { return true }
        return value.isFinite && value > 0
    }

    /// The element's extent in the figure's units, roughly: enough to point at, not to draw.
    private static func box(of element: Illustration.Element, in compiled: CompiledIllustration, values: [String: Double]) -> CGRect? {
        let scene = compiled.scene
        let unit = max(scene.width, scene.height)
        func number(_ text: String?) -> Double? {
            guard let value = compiled.value(text, values), value.isFinite else { return nil }
            return value
        }
        func span(_ points: [(Double, Double)]) -> CGRect? {
            guard let first = points.first else { return nil }
            var minX = first.0, maxX = first.0, minY = first.1, maxY = first.1
            for (x, y) in points.dropFirst() {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        }
        switch element.kind {
        case .fieldLines:
            return nil
        case .curve:
            let from = number(element.from) ?? 0, to = number(element.to) ?? 1
            let samples = 24
            let points: [(Double, Double)] = (0...samples).compactMap { index in
                var at = values
                at["s"] = from + (to - from) * Double(index) / Double(samples)
                guard let x = compiled.value(element.curveX, at), let y = compiled.value(element.curveY, at),
                      x.isFinite, y.isFinite else { return nil }
                return (x, y)
            }
            return span(points)
        default:
            break
        }
        guard let x = number(element.x), let y = number(element.y) else { return nil }
        switch element.kind {
        case .line, .arrow, .spring, .component, .transition:
            guard let x2 = number(element.x2), let y2 = number(element.y2) else { return span([(x, y)]) }
            return span([(x, y), (x2, y2)])
        case .circle, .charge, .state:
            let r = abs(number(element.r) ?? unit * 0.03)
            return CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
        case .rect:
            let w = number(element.w) ?? 0, h = number(element.h) ?? 0
            return span([(x, y), (x + w, y + h)])
        case .shape:
            let w = number(element.w) ?? 1, h = number(element.h) ?? 1
            if let points = element.points, !points.isEmpty {
                return span(points.compactMap { $0.count >= 2 ? (x + $0[0] * w, y + $0[1] * h) : nil })
            }
            let r = abs(number(element.r) ?? unit * 0.03)
            return CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
        case .label:
            let height = scene.height * 0.06
            let width = Double(max(1, element.text?.count ?? 1)) * height * 0.5
            let left: Double
            switch element.anchor {
            case "trailing": left = x - width
            case "center": left = x - width / 2
            default: left = x
            }
            return CGRect(x: left, y: y - height / 2, width: width, height: height)
        default:
            return span([(x, y)])
        }
    }

    /// At least `minimumShare` of the figure on each side, and kept inside it.
    private static func padded(_ rect: CGRect, width: Double, height: Double) -> CGRect? {
        let minimumWidth = CGFloat(width * minimumShare), minimumHeight = CGFloat(height * minimumShare)
        var box = rect.standardized
        if box.width < minimumWidth { box = box.insetBy(dx: -(minimumWidth - box.width) / 2, dy: 0) }
        if box.height < minimumHeight { box = box.insetBy(dx: 0, dy: -(minimumHeight - box.height) / 2) }
        let inside = box.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        return inside.isNull || inside.isEmpty ? nil : inside
    }
}
