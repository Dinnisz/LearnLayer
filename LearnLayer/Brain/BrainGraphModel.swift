//
//  BrainGraphModel.swift
//  LearnLayer
//

import SwiftUI

/// The concept map's geometry and motion: a settled force layout (computed once, seeded, so the map
/// always looks the same), a slow drift on top, a camera that eases to its target, and per-node fades
/// for the focus / filter dimming. Reference type on purpose: the Canvas steps it every frame.
final class BrainGraphModel {
    struct Node {
        let concept: BrainConcept
        let base: CGPoint
        let radius: CGFloat
        let phase: (CGFloat, CGFloat)
        let speed: (CGFloat, CGFloat)
    }

    let nodes: [Node]
    let indexByID: [String: Int]
    let edges: [(a: Int, b: Int)]
    let neighbours: [Set<Int>]
    let bounds: CGRect

    // Camera: screen = viewCentre + pan + world * zoom.
    var zoom: CGFloat = 1
    var pan: CGPoint = .zero
    var targetZoom: CGFloat = 1
    var targetPan: CGPoint = .zero
    var viewSize: CGSize = .zero
    var didFit = false

    var nodeAlpha: [CGFloat]
    var edgeAlpha: [CGFloat]
    private var lastTime: Double?
    private(set) var startTime: Double?

    init() {
        let concepts = BrainSampleData.concepts
        var index: [String: Int] = [:]
        for (i, c) in concepts.enumerated() { index[c.id] = i }
        indexByID = index
        let edgeList = BrainSampleData.links.compactMap { link -> (Int, Int)? in
            guard let a = index[link.from], let b = index[link.to] else { return nil }
            return (a, b)
        }
        edges = edgeList.map { (a: $0.0, b: $0.1) }
        var adjacency = [Set<Int>](repeating: [], count: concepts.count)
        for e in edgeList { adjacency[e.0].insert(e.1); adjacency[e.1].insert(e.0) }
        neighbours = adjacency

        let points = Self.settle(concepts: concepts, edges: edgeList)
        var rng = SeededGenerator(seed: 77)
        nodes = concepts.enumerated().map { i, c in
            let r = 4 + CGFloat(c.practice).squareRoot() * 2.3
            func unit() -> CGFloat { CGFloat.random(in: 0...1, using: &rng) }
            return Node(
                concept: c, base: points[i], radius: r,
                phase: (unit() * 6.28, unit() * 6.28),
                speed: (0.18 + unit() * 0.22, 0.16 + unit() * 0.22)
            )
        }
        var minX = CGFloat.infinity, minY = CGFloat.infinity, maxX = -CGFloat.infinity, maxY = -CGFloat.infinity
        for p in points { minX = min(minX, p.x); maxX = max(maxX, p.x); minY = min(minY, p.y); maxY = max(maxY, p.y) }
        bounds = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        nodeAlpha = [CGFloat](repeating: 1, count: concepts.count)
        edgeAlpha = [CGFloat](repeating: 1, count: edgeList.count)
    }

    // MARK: Layout

    private static func settle(concepts: [BrainConcept], edges: [(Int, Int)]) -> [CGPoint] {
        var rng = SeededGenerator(seed: 2026)
        let subjects = BrainSubject.inBrain
        var centres: [BrainSubject: CGPoint] = [:]
        for (i, s) in subjects.enumerated() {
            let angle = (Double(i) / Double(subjects.count)) * 2 * .pi - .pi / 2 + 0.35
            centres[s] = CGPoint(x: cos(angle) * 300, y: sin(angle) * 235)
        }
        var pos = concepts.map { c -> CGPoint in
            let centre = centres[c.subject] ?? .zero
            return CGPoint(
                x: centre.x + CGFloat.random(in: -70...70, using: &rng),
                y: centre.y + CGFloat.random(in: -70...70, using: &rng)
            )
        }
        var vel = [CGPoint](repeating: .zero, count: concepts.count)
        let n = concepts.count
        for step in 0..<420 {
            let cooling = 1 - CGFloat(step) / 520
            var force = [CGPoint](repeating: .zero, count: n)
            for i in 0..<n {
                for j in (i + 1)..<n {
                    var dx = pos[i].x - pos[j].x, dy = pos[i].y - pos[j].y
                    var d2 = dx * dx + dy * dy
                    if d2 < 1 { dx = 1; dy = 0.5; d2 = 1.25 }
                    let d = d2.squareRoot()
                    let push = min(7200 / d2, 6)
                    force[i].x += dx / d * push; force[i].y += dy / d * push
                    force[j].x -= dx / d * push; force[j].y -= dy / d * push
                }
            }
            for e in edges {
                let dx = pos[e.1].x - pos[e.0].x, dy = pos[e.1].y - pos[e.0].y
                let d = max((dx * dx + dy * dy).squareRoot(), 1)
                let cross = concepts[e.0].subject != concepts[e.1].subject
                let pull = (d - (cross ? 210 : 88)) * (cross ? 0.004 : 0.03)
                force[e.0].x += dx / d * pull; force[e.0].y += dy / d * pull
                force[e.1].x -= dx / d * pull; force[e.1].y -= dy / d * pull
            }
            for i in 0..<n {
                let centre = centres[concepts[i].subject] ?? .zero
                force[i].x += (centre.x - pos[i].x) * 0.012 - pos[i].x * 0.002
                force[i].y += (centre.y - pos[i].y) * 0.012 - pos[i].y * 0.002
                vel[i].x = (vel[i].x + force[i].x) * 0.82 * cooling
                vel[i].y = (vel[i].y + force[i].y) * 0.82 * cooling
                pos[i].x += vel[i].x; pos[i].y += vel[i].y
            }
        }
        return pos
    }

    // MARK: Camera

    func fit(in size: CGSize, rightInset: CGFloat = 0, animated: Bool) {
        guard size.width > 10, size.height > 10 else { return }
        // Keep clear of the title and filter chips above (about 140 pt) and the dock below.
        let w = bounds.width + 150, h = bounds.height + 90
        let z = min((size.width - rightInset) / w, (size.height - 215) / h)
        targetZoom = min(max(z, 0.4), 2.2)
        targetPan = CGPoint(x: -bounds.midX * targetZoom - rightInset / 2 + 24, y: -bounds.midY * targetZoom + 42)
        if !animated { zoom = targetZoom; pan = targetPan }
    }

    func screen(_ world: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2 + pan.x + world.x * zoom, y: size.height / 2 + pan.y + world.y * zoom)
    }

    func world(_ screen: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: (screen.x - size.width / 2 - pan.x) / zoom, y: (screen.y - size.height / 2 - pan.y) / zoom)
    }

    /// Zoom about a screen point, keeping the world point under it fixed.
    func zoom(by factor: CGFloat, about point: CGPoint, size: CGSize, immediate: Bool) {
        let newZoom = min(max((immediate ? zoom : targetZoom) * factor, 0.35), 4)
        let base = immediate ? pan : targetPan
        let baseZoom = immediate ? zoom : targetZoom
        let wx = (point.x - size.width / 2 - base.x) / baseZoom
        let wy = (point.y - size.height / 2 - base.y) / baseZoom
        let newPan = CGPoint(x: point.x - size.width / 2 - wx * newZoom, y: point.y - size.height / 2 - wy * newZoom)
        targetZoom = newZoom; targetPan = newPan
        if immediate { zoom = newZoom; pan = newPan }
    }

    /// Centre a world point at a screen point, optionally zooming to at least `minZoom`.
    func focus(on worldPoint: CGPoint, at screenPoint: CGPoint, size: CGSize, minZoom: CGFloat) {
        let z = max(targetZoom, minZoom)
        targetZoom = z
        targetPan = CGPoint(x: screenPoint.x - size.width / 2 - worldPoint.x * z, y: screenPoint.y - size.height / 2 - worldPoint.y * z)
    }

    func position(_ i: Int, time: Double, drift: Bool) -> CGPoint {
        let n = nodes[i]
        guard drift else { return n.base }
        let t = CGFloat(time)
        return CGPoint(
            x: n.base.x + sin(t * n.speed.0 + n.phase.0) * 4.5,
            y: n.base.y + cos(t * n.speed.1 + n.phase.1) * 4.5
        )
    }

    // MARK: Stepping

    struct Focus {
        var visibleSubjects: Set<BrainSubject>
        var focused: Int?
    }

    func step(time: Double, focus: Focus, animate: Bool) {
        if startTime == nil { startTime = time }
        let dt = min(max(time - (lastTime ?? time), 0), 0.1)
        lastTime = time
        let k: CGFloat = animate ? CGFloat(1 - exp(-dt * 16)) : 1
        let kc: CGFloat = animate ? CGFloat(1 - exp(-dt * 9)) : 1
        let focusSet: Set<Int>? = focus.focused.map { neighbours[$0].union([$0]) }
        for i in nodes.indices {
            var target: CGFloat = 1
            if !focus.visibleSubjects.contains(nodes[i].concept.subject) { target = 0.07 }
            else if let set = focusSet, !set.contains(i) { target = 0.15 }
            nodeAlpha[i] += (target - nodeAlpha[i]) * k
        }
        for (e, edge) in edges.enumerated() {
            var target: CGFloat = 0.55
            let visible = focus.visibleSubjects.contains(nodes[edge.a].concept.subject) && focus.visibleSubjects.contains(nodes[edge.b].concept.subject)
            if !visible { target = 0.04 }
            else if let f = focus.focused { target = (edge.a == f || edge.b == f) ? 1 : 0.06 }
            edgeAlpha[e] += (target - edgeAlpha[e]) * k
        }
        zoom += (targetZoom - zoom) * kc
        pan.x += (targetPan.x - pan.x) * kc
        pan.y += (targetPan.y - pan.y) * kc
        if !animate { zoom = targetZoom; pan = targetPan }
    }

    /// The node under a screen point (smallest distance wins), if any is visible enough to click.
    func hit(_ point: CGPoint, size: CGSize, time: Double, drift: Bool, visible: Set<BrainSubject>) -> Int? {
        var best: (Int, CGFloat)?
        for i in nodes.indices where visible.contains(nodes[i].concept.subject) {
            let p = screen(position(i, time: time, drift: drift), size: size)
            let r = nodeRadius(i) + 7
            let d = hypot(p.x - point.x, p.y - point.y)
            if d <= r, d < (best?.1 ?? .infinity) { best = (i, d) }
        }
        return best?.0
    }

    func nodeRadius(_ i: Int) -> CGFloat { nodes[i].radius * pow(zoom, 0.75) }

    /// Entrance: 0 → 1 per node, rippling out in index order. 1 once the intro is done.
    func entrance(_ i: Int, time: Double, animate: Bool) -> CGFloat {
        guard animate, let start = startTime else { return 1 }
        let p = min(max(CGFloat((time - start) / 0.7) - CGFloat(i) * 0.035, 0), 1)
        // ease-out with a touch of overshoot
        let c1: CGFloat = 1.4, c3 = c1 + 1
        return 1 + c3 * pow(p - 1, 3) + c1 * pow(p - 1, 2)
    }

    func edgeEntrance(_ e: Int, time: Double, animate: Bool) -> CGFloat {
        guard animate, let start = startTime else { return 1 }
        return min(max(CGFloat((time - start - 0.45) / 0.7) - CGFloat(e) * 0.02, 0), 1)
    }
}

extension BrainGraphModel {
    /// Frame a set of nodes in the free part of the view (everything left of `rightInset`).
    func frame(_ indices: [Int], in size: CGSize, rightInset: CGFloat) {
        guard !indices.isEmpty else { return }
        let pts = indices.map { nodes[$0].base }
        let minX = pts.map(\.x).min()!, maxX = pts.map(\.x).max()!, minY = pts.map(\.y).min()!, maxY = pts.map(\.y).max()!
        let bw = max(maxX - minX, 60) + 180, bh = max(maxY - minY, 60) + 170
        let z = min(max(min((size.width - rightInset) / bw, (size.height - 200) / bh), 0.7), 2.4)
        targetZoom = z
        targetPan = CGPoint(x: -(minX + maxX) / 2 * z - rightInset / 2, y: -(minY + maxY) / 2 * z + 55)
    }
}
