//
//  BrainGraphView.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Cérebro: the concept map. A translucent canvas of glowing nodes (size = exercises done, brightness =
/// mastery, colour = subject) that drift slowly, with pan, zoom, hover focus and a side inspector.
struct BrainScreen: View {
    @Bindable var nav: BrainNavigator
    @State private var model = BrainGraphModel()
    @State private var hovered: Int?
    @State private var visible = Set(BrainSubject.inBrain)
    @State private var revision = 0
    @State private var dragStartPan: CGPoint?
    @State private var pinchStart: CGFloat?
    @State private var canvasSize = CGSize.zero
    @State private var cursorPushed = false
    @State private var firstSelectionHandled = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private static let inspectorWidth: CGFloat = 312

    private var selectedIndex: Int? { nav.selectedConcept.flatMap { model.indexByID[$0] } }
    private var rightInset: CGFloat { selectedIndex == nil ? 0 : Self.inspectorWidth + 24 }
    private var now: Double { Date().timeIntervalSinceReferenceDate }

    var body: some View {
        ZStack {
            backdrop
            GeometryReader { geo in
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
                    Canvas { context, size in
                        _ = revision
                        drawGraph(&context, size: size, time: reduceMotion ? 1000 : timeline.date.timeIntervalSinceReferenceDate)
                    }
                }
                .contentShape(Rectangle())
                .gesture(panGesture)
                .simultaneousGesture(magnifyGesture)
                .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { doubleTap(at: $0.location) })
                .simultaneousGesture(SpatialTapGesture().onEnded { tap(at: $0.location) })
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let point): updateHover(model.hit(point, size: geo.size, time: now, drift: !reduceMotion, visible: visible))
                    case .ended: updateHover(nil)
                    }
                }
                .background(ScrollZoomCatcher { dx, dy, location, zooming in
                    scroll(dx: dx, dy: dy, at: location, zooming: zooming)
                })
                .onChange(of: geo.size, initial: true) { _, size in
                    canvasSize = size
                    model.viewSize = size
                    if !model.didFit, size.width > 10 {
                        model.fit(in: size, rightInset: rightInset, animated: false)
                        model.didFit = true
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(Text("Concept map"))
            }
            overlays
        }
        .onChange(of: nav.selectedConcept, initial: true) { _, id in
            guard let id, let i = model.indexByID[id] else { return }
            visible.insert(model.nodes[i].concept.subject)
            if !firstSelectionHandled {
                firstSelectionHandled = true
                if canvasSize.width > 10 { model.fit(in: canvasSize, rightInset: Self.inspectorWidth + 24, animated: false); model.didFit = true }
            }
            focusCamera(on: i)
        }
        .onDisappear { updateHover(nil) }
        .animation(reduceMotion ? nil : BrainMetrics.spring, value: nav.selectedConcept)
    }

    // MARK: Backdrop

    private var backdrop: some View {
        ZStack {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else {
                BackdropMaterial(material: scheme == .dark ? .hudWindow : .underWindowBackground)
                Color.black.opacity(scheme == .dark ? 0.52 : 0)
                Color.white.opacity(scheme == .dark ? 0 : 0.38)
                // A soft pool of light in the middle, so the map sits on a surface rather than a flat grey.
                RadialGradient(
                    colors: [Color.accentColor.opacity(scheme == .dark ? 0.10 : 0.06), .clear],
                    center: .init(x: 0.55, y: 0.5), startRadius: 0, endRadius: 520
                )
            }
        }
        .ignoresSafeArea()
    }

    // MARK: Gestures

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                if dragStartPan == nil { dragStartPan = model.pan }
                guard let start = dragStartPan else { return }
                let p = CGPoint(x: start.x + value.translation.width, y: start.y + value.translation.height)
                model.pan = p; model.targetPan = p
                revision &+= 1
            }
            .onEnded { value in
                if !reduceMotion {
                    // A short glide from the release velocity.
                    model.targetPan = CGPoint(
                        x: model.pan.x + (value.predictedEndTranslation.width - value.translation.width) * 0.3,
                        y: model.pan.y + (value.predictedEndTranslation.height - value.translation.height) * 0.3
                    )
                }
                dragStartPan = nil
            }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if pinchStart == nil { pinchStart = model.zoom }
                guard let start = pinchStart else { return }
                let anchor = CGPoint(x: value.startAnchor.x * canvasSize.width, y: value.startAnchor.y * canvasSize.height)
                model.zoom(by: start * value.magnification / model.zoom, about: anchor, size: canvasSize, immediate: true)
                revision &+= 1
            }
            .onEnded { _ in pinchStart = nil }
    }

    private func scroll(dx: CGFloat, dy: CGFloat, at location: CGPoint, zooming: Bool) {
        if zooming {
            model.zoom(by: exp(dy * 0.012), about: location, size: canvasSize, immediate: true)
        } else {
            model.pan.x += dx; model.pan.y += dy
            model.targetPan = model.pan
        }
        revision &+= 1
    }

    private func tap(at point: CGPoint) {
        if let i = model.hit(point, size: canvasSize, time: now, drift: !reduceMotion, visible: visible) {
            nav.selectedConcept = model.nodes[i].concept.id
        } else if nav.selectedConcept != nil {
            nav.selectedConcept = nil
        }
    }

    private func doubleTap(at point: CGPoint) {
        guard let i = model.hit(point, size: canvasSize, time: now, drift: !reduceMotion, visible: visible) else { return }
        nav.selectedConcept = model.nodes[i].concept.id
        model.frame([i] + Array(model.neighbours[i]), in: canvasSize, rightInset: Self.inspectorWidth + 24)
        revision &+= 1
    }

    private func focusCamera(on i: Int) {
        guard canvasSize.width > 10 else { return }
        let target = CGPoint(x: (canvasSize.width - Self.inspectorWidth - 24) / 2, y: canvasSize.height / 2)
        model.focus(on: model.nodes[i].base, at: target, size: canvasSize, minZoom: 0.9)
        revision &+= 1
    }

    private func updateHover(_ index: Int?) {
        if hovered != index { hovered = index }
        if index != nil, !cursorPushed { NSCursor.pointingHand.push(); cursorPushed = true }
        if index == nil, cursorPushed { NSCursor.pop(); cursorPushed = false }
    }

    private func toggle(_ subject: BrainSubject) {
        let all = Set(BrainSubject.inBrain)
        withAnimation(BrainMetrics.quick) {
            if visible == all { visible = [subject] }
            else if visible.contains(subject) { visible.remove(subject); if visible.isEmpty { visible = all } }
            else { visible.insert(subject) }
        }
        if let id = nav.selectedConcept, let c = BrainSampleData.concept(id: id), !visible.contains(c.subject) { nav.selectedConcept = nil }
        revision &+= 1
    }

    // MARK: Drawing

    private func drawGraph(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        let dark = scheme == .dark
        let animate = !reduceMotion
        let focused = hovered ?? selectedIndex
        model.step(time: time, focus: .init(visibleSubjects: visible, focused: focused), animate: animate)
        let ink: Color = dark ? .white : .black

        // A faint dot grid that moves with the camera: depth without noise.
        let spacing = 34 * model.zoom
        if spacing > 12 {
            let ox = (size.width / 2 + model.pan.x).truncatingRemainder(dividingBy: spacing)
            let oy = (size.height / 2 + model.pan.y).truncatingRemainder(dividingBy: spacing)
            var dots = Path()
            var x = ox - spacing
            while x < size.width + spacing {
                var y = oy - spacing
                while y < size.height + spacing { dots.addEllipse(in: CGRect(x: x - 0.7, y: y - 0.7, width: 1.4, height: 1.4)); y += spacing }
                x += spacing
            }
            context.fill(dots, with: .color(ink.opacity(dark ? 0.07 : 0.10)))
        }

        let points = model.nodes.indices.map { model.screen(model.position($0, time: time, drift: animate), size: size) }

        // Edges, drawn from one end toward the other as the map first appears.
        for (e, edge) in model.edges.enumerated() {
            let progress = model.edgeEntrance(e, time: time, animate: animate)
            guard progress > 0 else { continue }
            let a = points[edge.a], b = points[edge.b]
            let end = CGPoint(x: a.x + (b.x - a.x) * progress, y: a.y + (b.y - a.y) * progress)
            var path = Path(); path.move(to: a); path.addLine(to: end)
            let alpha = model.edgeAlpha[e]
            let ca = model.nodes[edge.a].concept.subject.color, cb = model.nodes[edge.b].concept.subject.color
            let strong = focused != nil && (edge.a == focused || edge.b == focused)
            let base = (dark ? 0.30 : 0.38) * alpha
            let shading: GraphicsContext.Shading = ca == cb
                ? .color(ca.opacity(strong ? 0.9 * alpha : base))
                : .linearGradient(Gradient(colors: [ca.opacity(strong ? 0.9 * alpha : base), cb.opacity(strong ? 0.9 * alpha : base)]), startPoint: a, endPoint: b)
            context.stroke(path, with: shading, lineWidth: strong ? 1.6 : 1)
        }

        // Glows first, so every core sits on top of its neighbours' light.
        if dark {
            for i in model.nodes.indices {
                let node = model.nodes[i]
                let scale = model.entrance(i, time: time, animate: animate)
                let r = model.nodeRadius(i) * scale
                let a = model.nodeAlpha[i]
                guard node.concept.practice > 0, a > 0.02, r > 0 else { continue }
                let glow = r * 3.4
                let rect = CGRect(x: points[i].x - glow, y: points[i].y - glow, width: glow * 2, height: glow * 2)
                let strength = (0.16 + 0.42 * node.concept.mastery) * a * (focused == i ? 1.5 : 1)
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(
                        Gradient(colors: [node.concept.subject.color.opacity(strength), node.concept.subject.color.opacity(0)]),
                        center: points[i], startRadius: r * 0.6, endRadius: glow
                    )
                )
            }
        }

        for i in model.nodes.indices {
            let node = model.nodes[i]
            let scale = model.entrance(i, time: time, animate: animate)
            let r = model.nodeRadius(i) * max(scale, 0.01)
            let a = model.nodeAlpha[i]
            let c = node.concept
            let rect = CGRect(x: points[i].x - r, y: points[i].y - r, width: 2 * r, height: 2 * r)
            if c.practice == 0 {
                // Not started: an empty ring, waiting to light up.
                context.stroke(Path(ellipseIn: rect), with: .color(ink.opacity(0.42 * a)), style: StrokeStyle(lineWidth: 1.3, dash: [3, 2.5]))
            } else {
                let fill = c.subject.color.opacity((dark ? 0.42 : 0.5) + (dark ? 0.58 : 0.5) * c.mastery)
                context.opacity = a
                context.fill(Path(ellipseIn: rect), with: .color(fill))
                context.stroke(Path(ellipseIn: rect), with: .color((dark ? Color.white : Color.white).opacity(dark ? 0.18 + 0.3 * c.mastery : 0.8)), lineWidth: 1)
                context.opacity = 1
            }
            if i == selectedIndex || i == hovered {
                let ring = rect.insetBy(dx: -4.5, dy: -4.5)
                context.stroke(Path(ellipseIn: ring), with: .color(ink.opacity(i == selectedIndex ? 0.9 : 0.55)), lineWidth: i == selectedIndex ? 1.6 : 1.2)
            }
        }

        // Labels: the biggest topics always, everything when zoomed in, and the focused group.
        let focusSet = focused.map { model.neighbours[$0].union([$0]) }
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: (dark ? Color.black : Color.white).opacity(0.7), radius: 3, x: 0, y: 0))
            for i in model.nodes.indices {
                let c = model.nodes[i].concept
                let a = model.nodeAlpha[i]
                let isFocus = focusSet?.contains(i) ?? false
                let always = c.practice >= 20 || model.zoom > 1.35
                guard (always && a > 0.5) || (isFocus && a > 0.5) else { continue }
                let r = model.nodeRadius(i)
                let weight: Font.Weight = (i == focused) ? .semibold : .medium
                let text = Text(verbatim: c.title).font(.system(size: i == focused ? 12.5 : 11, weight: weight))
                    .foregroundStyle(ink.opacity(i == focused ? 1 : (dark ? 0.82 : 0.78) * a))
                layer.draw(layer.resolve(text), at: CGPoint(x: points[i].x, y: points[i].y + r + 7), anchor: .top)
            }
        }
    }

    // MARK: Overlays

    private var overlays: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Text("Brain")
                        .font(.system(size: 22, weight: .semibold))
                        .tracking(-0.3)
                        .accessibilityAddTraits(.isHeader)
                    DevelopmentBadge()
                }
                Text("\(BrainSampleData.concepts.count) topics · \(BrainSubject.inBrain.count) subjects")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.top, -10)
                filterChips
            }
            .padding(.leading, BrainMetrics.pagePadding)
            .padding(.top, 40)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            HStack(alignment: .bottom, spacing: 14) {
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 10) {
                    BrainLegend()
                    ZoomControls(
                        zoomIn: { model.zoom(by: 1.3, about: viewCentre, size: canvasSize, immediate: false); revision &+= 1 },
                        zoomOut: { model.zoom(by: 1 / 1.3, about: viewCentre, size: canvasSize, immediate: false); revision &+= 1 },
                        fit: { model.fit(in: canvasSize, rightInset: rightInset, animated: true); revision &+= 1 }
                    )
                }
                .padding(.trailing, rightInset > 0 ? rightInset + 14 : 24)
                .animation(reduceMotion ? nil : BrainMetrics.spring, value: rightInset)
            }
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)

            BrainCompanions()
                .padding(.leading, 24)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

            if let i = selectedIndex {
                BrainInspectorView(
                    concept: model.nodes[i].concept,
                    neighbours: model.neighbours[i].sorted().map { model.nodes[$0].concept },
                    onSelect: { nav.selectedConcept = $0.id },
                    onClose: { nav.selectedConcept = nil },
                    onOpenFolder: { subject in withAnimation(BrainMetrics.spring) { nav.open(folder: subject) } }
                )
                .id(model.nodes[i].concept.id)
                .frame(width: Self.inspectorWidth)
                .padding(.trailing, 24)
                .padding(.top, 40)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    private var viewCentre: CGPoint { CGPoint(x: (canvasSize.width - rightInset) / 2, y: canvasSize.height / 2) }

    private var filterChips: some View {
        HStack(spacing: 6) {
            ForEach(BrainSubject.inBrain) { subject in
                let count = BrainSampleData.concepts.filter { $0.subject == subject }.count
                SubjectChip(subject: subject, count: count, isOn: visible.contains(subject)) { toggle(subject) }
            }
        }
    }
}

// MARK: - Pieces

private struct SubjectChip: View {
    let subject: BrainSubject
    let count: Int
    let isOn: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle().fill(subject.color).frame(width: 8, height: 8).opacity(isOn ? 1 : 0.35)
                Text(verbatim: subject.shortName).font(.system(size: 12, weight: .medium))
                Text(count, format: .number).font(.system(size: 11).monospacedDigit()).foregroundStyle(.tertiary)
            }
            .foregroundStyle(isOn ? Color.primary : Color.secondary)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .glassPanel(cornerRadius: 13, fillBoost: hovering ? 0.05 : 0)
            .overlay {
                Capsule().strokeBorder(isOn ? subject.color.opacity(0.55) : Color.clear, lineWidth: 1)
            }
            .contentShape(Capsule())
            .opacity(isOn ? 1 : 0.75)
        }
        .buttonStyle(CardPressStyle(scale: 0.96))
        .onHover { hovering = $0 }
        .animation(BrainMetrics.quick, value: hovering)
        .accessibilityLabel(Text(verbatim: subject.name))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// What size and brightness mean, drawn with the real node look.
private struct BrainLegend: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            row(label: "Size · exercises done", dots: [(5, 0.8), (8, 0.8), (12, 0.8)])
            row(label: "Brightness · mastery", dots: [(7, 0.35), (7, 0.65), (7, 1)])
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .glassPanel(cornerRadius: 12)
        .accessibilityElement(children: .combine)
    }

    private func row(label: LocalizedStringKey, dots: [(CGFloat, Double)]) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                ForEach(Array(dots.enumerated()), id: \.offset) { _, dot in
                    Circle().fill(Color.accentColor.opacity(dot.1)).frame(width: dot.0 * 1.6, height: dot.0 * 1.6).frame(width: 20)
                }
            }
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
}

private struct ZoomControls: View {
    let zoomIn: () -> Void
    let zoomOut: () -> Void
    let fit: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            control("minus", "Zoom out", zoomOut)
            control("arrow.up.left.and.down.right.magnifyingglass", "Fit to window", fit)
            control("plus", "Zoom in", zoomIn)
        }
        .glassPanel(cornerRadius: 10)
    }

    private func control(_ symbol: String, _ label: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 34, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(CardPressStyle(scale: 0.92))
        .help(Text(label))
        .accessibilityLabel(Text(label))
    }
}

extension View {
    /// A floating control surface over the canvas: system material, hairline border, soft shadow.
    func glassPanel(cornerRadius: CGFloat, fillBoost: Double = 0) -> some View {
        modifier(GlassPanel(cornerRadius: cornerRadius, fillBoost: fillBoost))
    }
}

private struct GlassPanel: ViewModifier {
    let cornerRadius: CGFloat
    let fillBoost: Double
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let palette = BrainPalette(scheme: scheme)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                if reduceTransparency {
                    shape.fill(scheme == .dark ? Color(white: 0.16) : Color.white)
                } else {
                    shape.fill(.ultraThinMaterial)
                        .overlay { shape.fill(Color.black.opacity(scheme == .dark ? 0.18 + fillBoost : 0)) }
                }
            }
            .overlay { shape.strokeBorder(palette.cardBorder, lineWidth: 1) }
            .shadow(color: palette.shadow.opacity(0.5), radius: 10, y: 4)
    }
}

/// The window's translucent backdrop: lets the desktop through, blurred (honours Reduce Transparency).
struct BackdropMaterial: NSViewRepresentable {
    let material: NSVisualEffectView.Material

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.state = .active
        view.material = material
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) { view.material = material }
}

/// Two-finger scroll pans, ⌘/⌃ + scroll zooms about the pointer. A local monitor, so clicks and
/// hover still reach the Canvas underneath.
struct ScrollZoomCatcher: NSViewRepresentable {
    let handler: (_ dx: CGFloat, _ dy: CGFloat, _ location: CGPoint, _ zooming: Bool) -> Void

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.handler = handler
        return view
    }

    func updateNSView(_ view: MonitorView, context: Context) { view.handler = handler }

    final class MonitorView: NSView {
        var handler: ((CGFloat, CGFloat, CGPoint, Bool) -> Void)?
        private var monitor: Any?

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, event.window === self.window else { return event }
                let point = self.convert(event.locationInWindow, from: nil)
                guard self.bounds.contains(point) else { return event }
                let zooming = event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control)
                self.handler?(event.scrollingDeltaX, event.scrollingDeltaY, point, zooming)
                return nil
            }
        }

        deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}
