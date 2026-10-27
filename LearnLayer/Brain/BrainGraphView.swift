//
//  BrainGraphView.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Memory: the concept map. Node size is how many questions were asked. A soft accent marks the last
/// session. One blue, no scores. Pan, zoom, search, and a list of the same questions.
struct BrainScreen: View {
    enum Presentation: Hashable { case map, list }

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
    @State private var followsFit = true
    @State private var fitBeforeSelection = true
    @State private var query = ""
    @State private var presentation = Presentation.map
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private static let inspectorWidth: CGFloat = 312

    private var selectedIndex: Int? { nav.selectedConcept.flatMap { model.indexByID[$0] } }
    private var rightInset: CGFloat { selectedIndex == nil || presentation == .list ? 0 : Self.inspectorWidth + 24 }
    private var insets: BrainGraphModel.Insets {
        .init(top: 132, bottom: 84, left: 0, right: rightInset)
    }
    private var questionTotal: Int { BrainSampleData.concepts.reduce(0) { $0 + $1.questionCount } }
    private var now: Double { Date().timeIntervalSinceReferenceDate }

    var body: some View {
        ZStack {
            backdrop
            if presentation == .map {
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
                    if model.didFit, followsFit { model.fit(in: size, insets: insets, animated: false); revision &+= 1 }
                    if !model.didFit, size.width > 10 {
                        model.fit(in: size, insets: insets, animated: false)
                        model.didFit = true
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(Text("Concept map"))
            }
            } else {
                MemoryListView(query: query) { nav.selectedConcept = $0 }
                    .padding(.top, 132)
            }
            overlays
        }
        .onChange(of: nav.selectedConcept, initial: true) { _, id in
            guard let id, let i = model.indexByID[id] else { return }
            visible.insert(model.nodes[i].concept.subject)
            if !firstSelectionHandled {
                firstSelectionHandled = true
                if canvasSize.width > 10 { model.fit(in: canvasSize, insets: insets, animated: false); model.didFit = true }
            }
            fitBeforeSelection = followsFit
            followsFit = false
            focusCamera(on: i)
        }
        .onChange(of: selectedIndex == nil) { _, closed in
            // Closing the card returns to the centred overview if that is where the camera was.
            if closed, fitBeforeSelection { refit(animated: true) }
        }
        .onAppear { if !nav.memoryQuery.isEmpty { query = nav.memoryQuery } }
        .onChange(of: nav.memoryQuery) { _, value in query = value }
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
                if dragStartPan == nil { dragStartPan = model.pan; followsFit = false }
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
                if pinchStart == nil { pinchStart = model.zoom; followsFit = false }
                guard let start = pinchStart else { return }
                let anchor = CGPoint(x: value.startAnchor.x * canvasSize.width, y: value.startAnchor.y * canvasSize.height)
                model.zoom(by: start * value.magnification / model.zoom, about: anchor, size: canvasSize, immediate: true)
                revision &+= 1
            }
            .onEnded { _ in pinchStart = nil }
    }

    private func scroll(dx: CGFloat, dy: CGFloat, at location: CGPoint, zooming: Bool) {
        followsFit = false
        if zooming {
            model.zoom(by: exp(dy * 0.012), about: location, size: canvasSize, immediate: true)
        } else {
            model.pan.x += dx; model.pan.y += dy
            model.targetPan = model.pan
        }
        revision &+= 1
    }

    private func tap(at point: CGPoint) {
        if let i = model.hit(point, size: canvasSize, time: now, drift: !reduceMotion, visible: visible), matches(i) {
            nav.selectedConcept = model.nodes[i].concept.id
        } else if nav.selectedConcept != nil {
            nav.selectedConcept = nil
        }
    }

    private func matches(_ index: Int) -> Bool {
        query.isEmpty || model.nodes[index].concept.title.localizedStandardContains(query)
    }

    private func doubleTap(at point: CGPoint) {
        guard let i = model.hit(point, size: canvasSize, time: now, drift: !reduceMotion, visible: visible) else { return }
        nav.selectedConcept = model.nodes[i].concept.id
        model.frame([i] + Array(model.neighbours[i]), in: canvasSize, insets: insets)
        revision &+= 1
    }

    private func refit(animated: Bool) {
        guard canvasSize.width > 10 else { return }
        followsFit = true
        model.fit(in: canvasSize, insets: insets, animated: animated)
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
        if !query.isEmpty {
            for i in model.nodes.indices where !model.nodes[i].concept.title.localizedStandardContains(query) {
                model.nodeAlpha[i] = min(model.nodeAlpha[i], 0.08)
            }
        }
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
            let strong = focused != nil && (edge.a == focused || edge.b == focused)
            let base = (dark ? 0.28 : 0.34) * alpha
            context.stroke(path, with: .color(ink.opacity(strong ? 0.85 * alpha : base)), lineWidth: strong ? 1.6 : 1)
        }

        // A soft accent on the last session, never a score.
        do {
            for i in model.nodes.indices {
                let node = model.nodes[i]
                let scale = model.entrance(i, time: time, animate: animate)
                let r = model.nodeRadius(i) * scale
                let a = model.nodeAlpha[i]
                let recent = node.concept.touchedRecently || focused == i || selectedIndex == i
                guard recent, a > 0.02, r > 0 else { continue }
                let glow = r * 3.4
                let rect = CGRect(x: points[i].x - glow, y: points[i].y - glow, width: glow * 2, height: glow * 2)
                let strength = 0.42 * a * (focused == i ? 1.4 : 1)
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(
                        Gradient(colors: [Color.accentColor.opacity(strength), Color.accentColor.opacity(0)]),
                        center: points[i], startRadius: r * 0.6, endRadius: glow
                    )
                )
            }
        }

        for i in model.nodes.indices {
            let scale = model.entrance(i, time: time, animate: animate)
            let r = model.nodeRadius(i) * max(scale, 0.01)
            let a = model.nodeAlpha[i]
            let rect = CGRect(x: points[i].x - r, y: points[i].y - r, width: 2 * r, height: 2 * r)
            let fill = ink.opacity((dark ? 0.55 : 0.62) * Double(a))
            context.fill(Path(ellipseIn: rect), with: .color(fill))
            context.stroke(Path(ellipseIn: rect), with: .color(Color.white.opacity((dark ? 0.22 : 0.85) * Double(a))), lineWidth: 1)
            if i == selectedIndex || i == hovered {
                let ring = rect.insetBy(dx: -4.5, dy: -4.5)
                context.stroke(Path(ellipseIn: ring), with: .color(ink.opacity(i == selectedIndex ? 0.9 : 0.55)), lineWidth: i == selectedIndex ? 1.6 : 1.2)
            }
        }

        // Labels: every topic once the map is big enough to read, the focused group always; a label that
        // would touch another label or a node is skipped, most-practised topics first.
        let focusSet = focused.map { model.neighbours[$0].union([$0]) }
        let showAll = model.zoom >= 0.4
        let candidates = model.nodes.indices.filter { i in
            let c = model.nodes[i].concept
            let a = model.nodeAlpha[i]
            if focusSet?.contains(i) == true { return a > 0.5 }
            return a > 0.5 && (showAll || c.questionCount >= 20)
        }
        let order = candidates.sorted { l, r in
            if l == focused { return true }
            if r == focused { return false }
            return model.nodes[l].concept.questionCount > model.nodes[r].concept.questionCount
        }
        let rects = model.visibleLabels(points: points, priority: order, focused: focused)
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: (dark ? Color.black : Color.white).opacity(0.7), radius: 3, x: 0, y: 0))
            for (i, rect) in rects {
                let a = model.nodeAlpha[i]
                let weight: Font.Weight = (i == focused) ? .semibold : .medium
                let text = Text(verbatim: model.nodes[i].concept.title).font(.system(size: i == focused ? 12.5 : 11, weight: weight))
                    .foregroundStyle(ink.opacity(i == focused ? 1 : (dark ? 0.82 : 0.78) * a))
                layer.draw(layer.resolve(text), at: CGPoint(x: rect.midX, y: rect.minY), anchor: .top)
            }
        }
    }

    // MARK: Overlays

    private var overlays: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Text("Memory")
                        .font(.system(size: 22, weight: .semibold))
                        .tracking(-0.3)
                        .accessibilityAddTraits(.isHeader)
                    BrainSearchField(text: $query, prompt: "Search memory", width: 200)
                    BrainSegmented(
                        options: [(Presentation.map, "Map"), (.list, "List")],
                        selection: $presentation
                    )
                }
                Text("\(questionTotal) questions asked")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.top, -10)
                if questionTotal < 8 {
                    Text("Your memory starts with the first question.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                filterChips
            }
            .padding(.leading, BrainMetrics.pagePadding)
            .padding(.top, 40)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if presentation == .map { bottomBar }
            if let i = selectedIndex {
                BrainInspectorView(
                    concept: model.nodes[i].concept,
                    neighbours: model.neighbours[i].sorted().map { model.nodes[$0].concept },
                    onSelect: { nav.selectedConcept = $0.id },
                    onClose: { nav.selectedConcept = nil },
                    onOpenFolder: { subject in
                        withAnimation(BrainMetrics.spring) {
                            HomeNavigator.shared.select(.documents)
                            nav.open(folder: subject)
                        }
                    }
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

    /// Everything at the bottom in one row: the helpers dock on the left (its guide card opens above it),
    /// the legend and zoom in a single compact bar on the right. With the inspector open the legend steps
    /// aside so the two never meet.
    private var bottomBar: some View {
        HStack(alignment: .bottom, spacing: 14) {
            Spacer(minLength: 0)
            MapBar(
                showLegend: selectedIndex == nil,
                zoomIn: { followsFit = false; model.zoom(by: 1.3, about: viewCentre, size: canvasSize, immediate: false); revision &+= 1 },
                zoomOut: { followsFit = false; model.zoom(by: 1 / 1.3, about: viewCentre, size: canvasSize, immediate: false); revision &+= 1 },
                fit: { refit(animated: true) }
            )
            .padding(.trailing, rightInset > 0 ? rightInset : 0)
            .animation(reduceMotion ? nil : BrainMetrics.spring, value: rightInset)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private var filterChips: some View {
        let allOn = visible == Set(BrainSubject.inBrain)
        return HStack(spacing: 6) {
            FilterChip(label: Text("All"), isOn: allOn) {
                withAnimation(BrainMetrics.quick) { visible = Set(BrainSubject.inBrain) }
                revision &+= 1
            }
            ForEach(BrainSubject.inBrain) { subject in
                FilterChip(label: Text(verbatim: subject.shortName), isOn: !allOn && visible.contains(subject)) { toggle(subject) }
            }
        }
    }
}

// MARK: - Pieces

private struct FilterChip: View {
    let label: Text
    let isOn: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isOn ? Color.primary : Color.secondary)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .glassPanel(cornerRadius: 13, fillBoost: hovering ? 0.05 : 0)
                .overlay {
                    Capsule().strokeBorder(isOn ? Color.accentColor.opacity(0.7) : Color.clear, lineWidth: 1)
                }
                .contentShape(Capsule())
                .opacity(isOn ? 1 : 0.75)
        }
        .buttonStyle(CardPressStyle(scale: 0.96))
        .onHover { hovering = $0 }
        .animation(BrainMetrics.quick, value: hovering)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Legend and zoom in one compact bar. The legend draws the real node look; it hides while a node
/// card is open, leaving only the zoom.
private struct MapBar: View {
    let showLegend: Bool
    let zoomIn: () -> Void
    let zoomOut: () -> Void
    let fit: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = BrainPalette(scheme: scheme)
        HStack(spacing: 0) {
            if showLegend {
                VStack(alignment: .leading, spacing: 5) {
                    row(label: "Size · questions", dots: [(3.5, 0.8), (5, 0.8), (7, 0.8)])
                    row(label: "Highlight · last session", dots: [(5, 0.45), (5, 0.7), (5, 1)])
                }
                .padding(.horizontal, 12)
                .accessibilityElement(children: .combine)
                Rectangle().fill(palette.divider).frame(width: 1, height: 24)
            }
            control("minus", "Zoom out", zoomOut)
            control("arrow.up.left.and.down.right.magnifyingglass", "Fit to window", fit)
            control("plus", "Zoom in", zoomIn)
        }
        .frame(height: 44)
        .glassPanel(cornerRadius: 14)
    }

    private func row(label: LocalizedStringKey, dots: [(CGFloat, Double)]) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                ForEach(Array(dots.enumerated()), id: \.offset) { _, dot in
                    Circle().fill(Color.accentColor.opacity(dot.1)).frame(width: dot.0 * 1.6, height: dot.0 * 1.6).frame(width: 12)
                }
            }
            Text(label).font(.system(size: 10.5)).foregroundStyle(.secondary)
        }
    }

    private func control(_ symbol: String, _ label: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 34, height: 44)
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

/// The same questions as the map, newest first, in three quiet groups.
private struct MemoryListView: View {
    let query: String
    let onSelect: (String) -> Void

    private struct Row: Identifiable {
        let id: String
        let conceptID: String
        let title: String
        let source: String
        let daysAgo: Int
        let concept: String
    }

    private var rows: [Row] {
        BrainSampleData.concepts.flatMap { concept in
            concept.questions.map { question in
                Row(
                    id: concept.id + "|" + question.title,
                    conceptID: concept.id,
                    title: question.title,
                    source: question.source,
                    daysAgo: question.daysAgo,
                    concept: concept.title
                )
            }
        }
        .filter { row in
            query.isEmpty
                || row.title.localizedStandardContains(query)
                || row.concept.localizedStandardContains(query)
                || row.source.localizedStandardContains(query)
        }
        .sorted { $0.daysAgo < $1.daysAgo }
    }

    var body: some View {
        if rows.isEmpty {
            Group {
                if query.isEmpty {
                    Text("Your memory starts with the first question.")
                } else {
                    Text("No question matches “\(query)”")
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    group("Today", rows.filter { $0.daysAgo == 0 })
                    group("Yesterday", rows.filter { $0.daysAgo == 1 })
                    group("Earlier", rows.filter { $0.daysAgo > 1 })
                }
                .padding(.horizontal, BrainMetrics.pagePadding)
                .padding(.bottom, 36)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func group(_ title: LocalizedStringKey, _ rows: [Row]) -> some View {
        if !rows.isEmpty {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            ForEach(rows) { row in
                Button { onSelect(row.conceptID) } label: {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: row.title).font(.system(size: 13, weight: .medium))
                            Text(verbatim: row.source).font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 12)
                        Text(verbatim: row.concept).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
