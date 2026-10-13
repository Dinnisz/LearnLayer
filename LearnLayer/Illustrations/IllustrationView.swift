//
//  IllustrationView.swift
//  LearnLayer
//

import SwiftUI

/// Draws a scene in white on the dimmed page, plays its motion, and offers a
/// slider for each parameter. With Reduce Motion it stays still until the
/// student presses Play.
struct IllustrationView: View {
    let compiled: CompiledIllustration
    /// The student has seen the solution: parts that give the answer away show.
    var revealed = true
    /// The solution step the student has reached; parts tied to a step show from it on.
    var step = Int.max

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var parameterValues: [String: Double] = [:]
    @State private var startDate = Date()
    @State private var isPlaying = true
    /// The time shown while paused.
    @State private var pausedTime: Double = 0

    init(scene: CompiledIllustration, revealed: Bool = true, step: Int = .max) {
        compiled = scene
        self.revealed = revealed
        self.step = step
    }

    private var scene: Illustration { compiled.scene }
    private var isAnimated: Bool { (scene.duration ?? 0) > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: scene.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            TimelineView(.animation(paused: !isAnimated || !playing)) { timeline in
                let time = currentTime(at: timeline.date)
                Canvas { context, size in
                    IllustrationRenderer(compiled: compiled, values: values(time: time), size: size, time: time).draw(in: &context)
                }
            }
            .aspectRatio(scene.width / max(0.001, scene.height), contentMode: .fit)
            .frame(maxWidth: .infinity)
            .shadow(color: .black.opacity(0.5), radius: 4)
            if isAnimated {
                Button {
                    togglePlaying()
                } label: {
                    Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill")
                }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
            }
            ForEach(scene.parameters ?? [], id: \.name) { parameter in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(verbatim: parameter.label ?? parameter.name)
                        Spacer()
                        Text(verbatim: String(format: "%.3g", value(of: parameter)))
                            .monospacedDigit()
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.7))
                    Slider(value: binding(for: parameter), in: parameter.min...max(parameter.min + 0.0001, parameter.max))
                        .controlSize(.small)
                }
            }
        }
        .foregroundStyle(.white)
    }

    /// Plays by itself unless Reduce Motion is on.
    private var playing: Bool { isPlaying && !(reduceMotion && pausedTime == 0 && !userStarted) }
    @State private var userStarted = false

    private func togglePlaying() {
        if playing {
            pausedTime = currentTime(at: Date())
            isPlaying = false
        } else {
            userStarted = true
            startDate = Date().addingTimeInterval(-pausedTime)
            isPlaying = true
        }
    }

    private func currentTime(at date: Date) -> Double {
        guard isAnimated, let duration = scene.duration else { return 0 }
        guard playing else { return pausedTime }
        return date.timeIntervalSince(startDate).truncatingRemainder(dividingBy: duration)
    }

    private func value(of parameter: Illustration.Parameter) -> Double {
        parameterValues[parameter.name] ?? parameter.value
    }

    private func binding(for parameter: Illustration.Parameter) -> Binding<Double> {
        Binding(get: { value(of: parameter) }, set: { parameterValues[parameter.name] = $0 })
    }

    private func values(time: Double) -> [String: Double] {
        var values = ["t": time, "revealed": revealed ? 1 : 0, "step": step == .max ? 1000 : Double(step)]
        for parameter in scene.parameters ?? [] { values[parameter.name] = value(of: parameter) }
        return values
    }
}

/// Turns a scene's elements into strokes on a canvas.
struct IllustrationRenderer {
    let compiled: CompiledIllustration
    let values: [String: Double]
    let size: CGSize
    let time: Double
    /// Where labels already are this frame.
    let placed = PlacedLabels()

    final class PlacedLabels {
        var rects: [CGRect] = []
    }

    private var scene: Illustration { compiled.scene }
    private var scale: CGFloat { min(size.width / scene.width, size.height / scene.height) }
    private var lineWidth: CGFloat { 1.6 }

    /// World (y up) to view (y down), centred.
    func point(_ x: Double, _ y: Double) -> CGPoint {
        let offsetX = (size.width - scene.width * scale) / 2
        let offsetY = (size.height - scene.height * scale) / 2
        return CGPoint(x: offsetX + x * scale, y: size.height - offsetY - y * scale)
    }

    private func color(_ name: String?) -> Color {
        switch name {
        case "accent": .accentColor
        case "second": Color(red: 1, green: 0.62, blue: 0.25)
        case "muted": .white.opacity(0.45)
        default: .white
        }
    }

    private func number(_ text: String?, _ fallback: Double? = nil) -> Double? {
        guard let value = compiled.value(text, values), value.isFinite else { return fallback }
        return value
    }

    func draw(in context: inout GraphicsContext) {
        let maxCurrent = scene.elements.compactMap { number($0.current) }.map(abs).max() ?? 0
        for element in scene.elements {
            if let visible = element.visible, (number(visible) ?? 0) <= 0 { continue }
            let stroke = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round, dash: element.dashed == true ? [5, 4] : [])
            let shading = GraphicsContext.Shading.color(color(element.color))
            switch element.kind {
            case .point:
                guard let p = start(of: element) else { continue }
                context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: shading)
                label(element.text, at: p, offset: CGSize(width: 10, height: -10), in: &context, color: element.color)
            case .line:
                guard let a = start(of: element), let b = end(of: element) else { continue }
                context.stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: shading, style: stroke)
                currentDots(element, from: a, to: b, maxCurrent: maxCurrent, in: &context)
                label(element.text, at: mid(a, b), offset: CGSize(width: 0, height: -12), in: &context, color: element.color)
            case .arrow:
                guard let a = start(of: element), let b = end(of: element) else { continue }
                arrow(from: a, to: b, shading: shading, style: stroke, in: &context)
                label(element.text, at: b, offset: offsetBeyond(a, b), in: &context, color: element.color)
            case .circle:
                guard let c = start(of: element), let r = number(element.r) else { continue }
                let radius = r * scale
                context.stroke(Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: 2 * radius, height: 2 * radius)), with: shading, style: stroke)
                label(element.text, at: c, offset: .zero, in: &context, color: element.color)
            case .rect:
                guard let x = number(element.x), let y = number(element.y), let w = number(element.w), let h = number(element.h) else { continue }
                let a = point(x, y + h), b = point(x + w, y)
                let box = Path(CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y))
                // A light fill reads as a solid bar or block; the outline keeps its edge.
                context.fill(box, with: .color(color(element.color).opacity(0.22)))
                context.stroke(box, with: shading, style: stroke)
                label(element.text, at: mid(a, b), offset: .zero, in: &context, color: element.color)
            case .label:
                guard let p = start(of: element) else { continue }
                // A label starts at its point, as text is written.
                label(element.text, at: p, offset: .zero, in: &context, color: element.color, size: 14, anchor: .leading)
            case .curve:
                drawCurve(element, shading: shading, style: stroke, in: &context)
            case .spring:
                guard let a = start(of: element), let b = end(of: element) else { continue }
                context.stroke(spring(from: a, to: b), with: shading, style: StrokeStyle(lineWidth: lineWidth, lineJoin: .round))
            case .charge:
                guard let p = start(of: element), let q = number(element.q) else { continue }
                let fill: Color = q >= 0 ? Color(red: 1, green: 0.62, blue: 0.25) : .accentColor
                context.fill(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y - 9, width: 18, height: 18)), with: .color(fill))
                label(q >= 0 ? "+" : "−", at: p, offset: .zero, in: &context, color: "white", size: 14)
                label(element.text, at: p, offset: CGSize(width: 0, height: -20), in: &context, color: element.color)
            case .fieldLines:
                drawFieldLines(in: &context)
            case .component:
                guard let a = start(of: element), let b = end(of: element) else { continue }
                drawComponent(element.component ?? "", from: a, to: b, shading: shading, in: &context)
                currentDots(element, from: a, to: b, maxCurrent: maxCurrent, skippingBody: true, in: &context)
                // Beside the symbol: to its left when upright, above it when lying.
                let upright = abs(b.y - a.y) > abs(b.x - a.x)
                label(element.text, at: mid(a, b), offset: upright ? CGSize(width: -18, height: 0) : CGSize(width: 0, height: -20),
                      in: &context, color: element.color, anchor: upright ? .trailing : .center)
            case .state:
                guard let c = start(of: element) else { continue }
                let radius = (number(element.r) ?? 0.5) * scale
                let isActive = (number(element.active) ?? 0) > 0
                let circle = Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: 2 * radius, height: 2 * radius))
                if isActive { context.fill(circle, with: .color(.accentColor)) }
                context.stroke(circle, with: .color(isActive ? .accentColor : .white), style: StrokeStyle(lineWidth: lineWidth))
                label(element.text, at: c, offset: .zero, in: &context, color: "white", size: 13)
            case .transition:
                drawTransition(element, shading: shading, in: &context)
            }
        }
    }

    // MARK: Pieces

    private func start(of element: Illustration.Element) -> CGPoint? {
        guard let x = number(element.x), let y = number(element.y) else { return nil }
        return point(x, y)
    }

    private func end(of element: Illustration.Element) -> CGPoint? {
        guard let x = number(element.x2), let y = number(element.y2) else { return nil }
        return point(x, y)
    }

    private func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }

    private func normalOffset(_ a: CGPoint, _ b: CGPoint, distance: CGFloat) -> CGSize {
        let dx = b.x - a.x, dy = b.y - a.y, length = max(1, hypot(dx, dy))
        // Above a horizontal piece, left of a vertical one.
        var normal = CGSize(width: dy / length * distance, height: -dx / length * distance)
        if normal.height > 0 || (normal.height == 0 && normal.width > 0) { normal = CGSize(width: -normal.width, height: -normal.height) }
        return normal
    }

    private func offsetBeyond(_ a: CGPoint, _ b: CGPoint) -> CGSize {
        let dx = b.x - a.x, dy = b.y - a.y, length = max(1, hypot(dx, dy))
        return CGSize(width: dx / length * 14, height: dy / length * 14)
    }

    /// Text kept inside the picture and clear of the labels already drawn:
    /// it moves down (or up) a line at a time until it fits.
    private func label(
        _ text: String?, at point: CGPoint, offset: CGSize, in context: inout GraphicsContext, color name: String?,
        size: CGFloat = 12, anchor: UnitPoint = .center
    ) {
        guard let text, !text.isEmpty else { return }
        // 14 pt when a world unit is about 46 px. A small stage keeps the same
        // proportion, so a tick does not cover its neighbour.
        let fitted = min(size, max(9, size * scale / 46))
        let resolved = context.resolve(Text(verbatim: text).font(.system(size: fitted, weight: .medium)).foregroundStyle(color(name)))
        let measured = resolved.measure(in: CGSize(width: size * 40, height: size * 4))
        let target = CGPoint(x: point.x + offset.width, y: point.y + offset.height)
        var frame = CGRect(
            x: target.x - measured.width * anchor.x, y: target.y - measured.height * anchor.y,
            width: measured.width, height: measured.height
        )
        let inset: CGFloat = 4
        frame.origin.x = min(max(inset, frame.minX), max(inset, self.size.width - frame.width - inset))
        frame.origin.y = min(max(inset, frame.minY), max(inset, self.size.height - frame.height - inset))
        let start = frame.origin.y
        for attempt in 1...8 where placed.rects.contains(where: { $0.insetBy(dx: -2, dy: -1).intersects(frame) }) {
            let step = (frame.height + 2) * CGFloat((attempt + 1) / 2)
            frame.origin.y = start + (attempt.isMultiple(of: 2) ? -step : step)
        }
        placed.rects.append(frame)
        context.draw(resolved, in: frame)
    }

    private func arrow(from a: CGPoint, to b: CGPoint, shading: GraphicsContext.Shading, style: StrokeStyle, in context: inout GraphicsContext) {
        let dx = b.x - a.x, dy = b.y - a.y, length = hypot(dx, dy)
        guard length > 0.5 else { return }
        let ux = dx / length, uy = dy / length, head = min(10, length * 0.4)
        context.stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: shading, style: style)
        context.fill(Path { path in
            path.move(to: b)
            path.addLine(to: CGPoint(x: b.x - ux * head - uy * head * 0.5, y: b.y - uy * head + ux * head * 0.5))
            path.addLine(to: CGPoint(x: b.x - ux * head + uy * head * 0.5, y: b.y - uy * head - ux * head * 0.5))
            path.closeSubpath()
        }, with: shading)
    }

    private func drawCurve(_ element: Illustration.Element, shading: GraphicsContext.Shading, style: StrokeStyle, in context: inout GraphicsContext) {
        guard let from = number(element.from), let to = number(element.to), to != from else { return }
        var path = Path(), started = false
        for index in 0...160 {
            var local = values
            local["s"] = from + (to - from) * Double(index) / 160
            guard let x = compiled.value(element.curveX, local), let y = compiled.value(element.curveY, local),
                  x.isFinite, y.isFinite else { started = false; continue }
            let p = point(x, y)
            if started { path.addLine(to: p) } else { path.move(to: p); started = true }
        }
        context.stroke(path, with: shading, style: style)
    }

    private func spring(from a: CGPoint, to b: CGPoint) -> Path {
        let dx = b.x - a.x, dy = b.y - a.y, length = max(1, hypot(dx, dy))
        let ux = dx / length, uy = dy / length, coils = 10, amplitude: CGFloat = 7
        return Path { path in
            path.move(to: a)
            let lead = length * 0.1
            path.addLine(to: CGPoint(x: a.x + ux * lead, y: a.y + uy * lead))
            for index in 0..<(coils * 2) {
                let along = lead + (length - 2 * lead) * (CGFloat(index) + 0.5) / CGFloat(coils * 2)
                let side: CGFloat = index.isMultiple(of: 2) ? amplitude : -amplitude
                path.addLine(to: CGPoint(x: a.x + ux * along - uy * side, y: a.y + uy * along + ux * side))
            }
            path.addLine(to: CGPoint(x: b.x - ux * lead, y: b.y - uy * lead))
            path.addLine(to: b)
        }
    }

    /// Dots moving along a wire or component, faster for a bigger current.
    private func currentDots(
        _ element: Illustration.Element, from a: CGPoint, to b: CGPoint, maxCurrent: Double, skippingBody: Bool = false,
        in context: inout GraphicsContext
    ) {
        guard let current = number(element.current), maxCurrent > 0, abs(current) > maxCurrent * 1e-3 else { return }
        let length = hypot(b.x - a.x, b.y - a.y), spacing: CGFloat = 18
        guard length > spacing else { return }
        let speed = 40 * CGFloat(abs(current) / maxCurrent)
        let shift = CGFloat(time.isFinite ? time : 0) * speed
        var along = shift.truncatingRemainder(dividingBy: spacing)
        // A component's symbol stays clear; the dots run on its leads.
        let body = skippingBody ? min(44, length * 0.6) : 0
        let bodyStart = (length - body) / 2 - 4, bodyEnd = (length + body) / 2 + 4
        while along < length {
            if skippingBody, along > bodyStart, along < bodyEnd {
                along += spacing
                continue
            }
            let fraction = current >= 0 ? along / length : 1 - along / length
            let p = CGPoint(x: a.x + (b.x - a.x) * fraction, y: a.y + (b.y - a.y) * fraction)
            context.fill(Path(ellipseIn: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)), with: .color(.accentColor))
            along += spacing
        }
    }

    private func drawComponent(_ name: String, from a: CGPoint, to b: CGPoint, shading: GraphicsContext.Shading, in context: inout GraphicsContext) {
        let dx = b.x - a.x, dy = b.y - a.y, length = max(1, hypot(dx, dy))
        let ux = dx / length, uy = dy / length
        func at(_ along: CGFloat, _ side: CGFloat) -> CGPoint {
            CGPoint(x: a.x + ux * along - uy * side, y: a.y + uy * along + ux * side)
        }
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        let body: CGFloat = min(44, length * 0.6)
        let start = (length - body) / 2, finish = start + body
        // Leads on both sides of the symbol.
        if name != "ground" {
            context.stroke(Path { $0.move(to: a); $0.addLine(to: at(start, 0)); $0.move(to: at(finish, 0)); $0.addLine(to: b) }, with: shading, style: style)
        }
        switch name {
        case "resistor":
            context.stroke(Path { path in
                path.move(to: at(start, 0))
                for index in 0..<6 {
                    path.addLine(to: at(start + body * (CGFloat(index) + 0.5) / 6, index.isMultiple(of: 2) ? 7 : -7))
                }
                path.addLine(to: at(finish, 0))
            }, with: shading, style: style)
        case "capacitor":
            let gap: CGFloat = 5
            context.stroke(Path {
                $0.move(to: at(start, 0)); $0.addLine(to: at(length / 2 - gap, 0))
                $0.move(to: at(length / 2 + gap, 0)); $0.addLine(to: at(finish, 0))
                $0.move(to: at(length / 2 - gap, -11)); $0.addLine(to: at(length / 2 - gap, 11))
                $0.move(to: at(length / 2 + gap, -11)); $0.addLine(to: at(length / 2 + gap, 11))
            }, with: shading, style: style)
        case "inductor":
            context.stroke(Path { path in
                path.move(to: at(start, 0))
                let loops = 4
                for loop in 0..<loops {
                    let from = start + body * CGFloat(loop) / CGFloat(loops), to = from + body / CGFloat(loops)
                    path.addCurve(to: at(to, 0), control1: at(from, 9), control2: at(to, 9))
                }
            }, with: shading, style: style)
        case "source", "lamp":
            let r: CGFloat = min(13, body / 2)
            let c = at(length / 2, 0)
            context.stroke(Path { $0.move(to: at(start, 0)); $0.addLine(to: at(length / 2 - r, 0)); $0.move(to: at(length / 2 + r, 0)); $0.addLine(to: at(finish, 0)) }, with: shading, style: style)
            context.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: shading, style: style)
            if name == "lamp" {
                let d = r * 0.7
                context.stroke(Path { $0.move(to: CGPoint(x: c.x - d, y: c.y - d)); $0.addLine(to: CGPoint(x: c.x + d, y: c.y + d)); $0.move(to: CGPoint(x: c.x - d, y: c.y + d)); $0.addLine(to: CGPoint(x: c.x + d, y: c.y - d)) }, with: shading, style: style)
            } else {
                // + towards the end (x2, y2), − towards the start.
                context.draw(Text(verbatim: "+").font(.system(size: 11, weight: .bold)).foregroundStyle(.white), at: at(length / 2 + r * 0.45, 0))
                context.draw(Text(verbatim: "−").font(.system(size: 11, weight: .bold)).foregroundStyle(.white), at: at(length / 2 - r * 0.45, 0))
            }
        case "battery":
            let gap: CGFloat = 4
            context.stroke(Path {
                $0.move(to: at(start, 0)); $0.addLine(to: at(length / 2 - gap, 0))
                $0.move(to: at(length / 2 + gap, 0)); $0.addLine(to: at(finish, 0))
                $0.move(to: at(length / 2 - gap, -6)); $0.addLine(to: at(length / 2 - gap, 6))
                $0.move(to: at(length / 2 + gap, -13)); $0.addLine(to: at(length / 2 + gap, 13))
            }, with: shading, style: style)
        case "switch":
            context.stroke(Path { $0.move(to: at(start, 0)); $0.addLine(to: at(finish - 4, 12)) }, with: shading, style: style)
            context.fill(Path(ellipseIn: CGRect(x: at(finish, 0).x - 2.5, y: at(finish, 0).y - 2.5, width: 5, height: 5)), with: shading)
        case "ground":
            context.stroke(Path { path in
                path.move(to: a); path.addLine(to: b)
                for (index, half) in [12.0, 8.0, 4.0].enumerated() {
                    let base = CGPoint(x: b.x + ux * CGFloat(index) * 5, y: b.y + uy * CGFloat(index) * 5)
                    path.move(to: CGPoint(x: base.x - uy * half, y: base.y + ux * half))
                    path.addLine(to: CGPoint(x: base.x + uy * half, y: base.y - ux * half))
                }
            }, with: shading, style: style)
        default:
            context.stroke(Path { $0.move(to: at(start, 0)); $0.addLine(to: at(finish, 0)) }, with: shading, style: style)
        }
    }

    private func drawTransition(_ element: Illustration.Element, shading: GraphicsContext.Shading, in context: inout GraphicsContext) {
        guard let a = start(of: element), let b = end(of: element) else { return }
        let radius = (number(element.r) ?? 0.5) * scale
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round)
        if hypot(b.x - a.x, b.y - a.y) < 1 {
            // A loop on the state, above it.
            let top = CGPoint(x: a.x, y: a.y - radius)
            let loop = Path { path in
                path.move(to: CGPoint(x: top.x - radius * 0.5, y: top.y + 3))
                path.addCurve(to: CGPoint(x: top.x + radius * 0.5, y: top.y + 3),
                              control1: CGPoint(x: top.x - radius * 1.3, y: top.y - radius * 1.6),
                              control2: CGPoint(x: top.x + radius * 1.3, y: top.y - radius * 1.6))
            }
            context.stroke(loop, with: shading, style: style)
            label(element.text, at: top, offset: CGSize(width: 0, height: -radius * 1.4), in: &context, color: element.color)
            return
        }
        // A gentle arc, so A→B and B→A don't overlap; it stops at the circles.
        let dx = b.x - a.x, dy = b.y - a.y, length = hypot(dx, dy)
        let ux = dx / length, uy = dy / length
        let from = CGPoint(x: a.x + ux * radius, y: a.y + uy * radius)
        let to = CGPoint(x: b.x - ux * (radius + 2), y: b.y - uy * (radius + 2))
        let bend = length * 0.15
        let control = CGPoint(x: (from.x + to.x) / 2 + uy * bend, y: (from.y + to.y) / 2 - ux * bend)
        context.stroke(Path { $0.move(to: from); $0.addQuadCurve(to: to, control: control) }, with: shading, style: style)
        // Head along the curve's last direction.
        let hx = to.x - control.x, hy = to.y - control.y, hl = max(1, hypot(hx, hy))
        arrow(from: CGPoint(x: to.x - hx / hl * 10, y: to.y - hy / hl * 10), to: to, shading: shading, style: style, in: &context)
        label(element.text, at: control, offset: CGSize(width: uy * 10, height: -ux * 10), in: &context, color: element.color)
    }

    /// Lines traced along the field of every charge, from the positive ones
    /// (or into the negative ones when there are none), stopping at a
    /// charge or the edge.
    private func drawFieldLines(in context: inout GraphicsContext) {
        let charges: [(x: Double, y: Double, q: Double)] = scene.elements.compactMap { element in
            guard element.kind == .charge, let x = number(element.x), let y = number(element.y), let q = number(element.q), q != 0 else { return nil }
            return (x, y, q)
        }
        guard !charges.isEmpty else { return }
        let sources = charges.contains { $0.q > 0 } ? charges.filter { $0.q > 0 } : charges
        let direction: Double = charges.contains { $0.q > 0 } ? 1 : -1
        let maxQ = sources.map { abs($0.q) }.max() ?? 1
        let step = min(scene.width, scene.height) / 160
        let start = min(scene.width, scene.height) / 40
        let style = StrokeStyle(lineWidth: 1, lineCap: .round)
        for source in sources {
            let count = max(6, Int((12 * abs(source.q) / maxQ).rounded()))
            for index in 0..<count {
                let angle = 2 * Double.pi * (Double(index) + 0.5) / Double(count)
                var x = source.x + start * cos(angle), y = source.y + start * sin(angle)
                var path = Path()
                path.move(to: point(x, y))
                var points: [CGPoint] = []
                for _ in 0..<600 {
                    var ex = 0.0, ey = 0.0
                    for charge in charges {
                        let rx = x - charge.x, ry = y - charge.y, r2 = rx * rx + ry * ry
                        let r3 = pow(max(r2, 1e-9), 1.5)
                        ex += charge.q * rx / r3
                        ey += charge.q * ry / r3
                    }
                    let magnitude = hypot(ex, ey)
                    guard magnitude > 0 else { break }
                    x += direction * step * ex / magnitude
                    y += direction * step * ey / magnitude
                    let p = point(x, y)
                    path.addLine(to: p)
                    points.append(p)
                    if x < -scene.width * 0.1 || x > scene.width * 1.1 || y < -scene.height * 0.1 || y > scene.height * 1.1 { break }
                    if charges.contains(where: { hypot(x - $0.x, y - $0.y) < start * 0.8 && ($0.q * direction < 0) }) { break }
                }
                context.stroke(path, with: .color(.white.opacity(0.5)), style: style)
                // An arrowhead halfway, pointing along the field.
                if points.count > 12 {
                    let middle = points.count / 3
                    let a = points[middle - 1], b = points[middle]
                    let towards = direction > 0 ? b : a, away = direction > 0 ? a : b
                    let dx = towards.x - away.x, dy = towards.y - away.y, length = max(0.001, hypot(dx, dy))
                    let ux = dx / length, uy = dy / length
                    context.fill(Path { head in
                        head.move(to: towards)
                        head.addLine(to: CGPoint(x: towards.x - ux * 7 - uy * 3.5, y: towards.y - uy * 7 + ux * 3.5))
                        head.addLine(to: CGPoint(x: towards.x - ux * 7 + uy * 3.5, y: towards.y - uy * 7 - ux * 3.5))
                        head.closeSubpath()
                    }, with: .color(.white.opacity(0.6)))
                }
            }
        }
    }
}
