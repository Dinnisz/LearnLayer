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
    /// Animated scenes keep still while scrolled offscreen.
    var playsWhenVisible = true
    /// When set, the student can edit values and recompile without an API call.
    var language: String = "English"
    /// The figure beside the solution's steps: the tutor's body points at what the current
    /// step adds to it, and the figure magnifies that part.
    var followsFocus = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mascotController) private var mascotController
    @Environment(\.stageScale) private var stageScale
    /// Where the figure is drawn in the window, for a sphere that starts from the tutor's body.
    @State private var canvasFrame: CGRect = .zero
    /// The picture itself in the window, and its own size (unscaled), for turning a point on
    /// it into window coordinates.
    @State private var pictureFrame: CGRect = .zero
    @State private var canvasSize: CGSize = .zero
    /// The magnification on the detail the current step is about, and the step it is for.
    @State private var zoom = FigureFocusGeometry.Zoom.identity
    @State private var focusedStep: Int?
    /// Clipped to its frame while magnified, so the picture never spills over the steps.
    @State private var clipsZoom = false
    @State private var parameterValues: [String: Double] = [:]
    @State private var startDate = Date()
    @State private var isPlaying = true
    /// The time shown while paused.
    @State private var pausedTime: Double = 0
    @State private var activeCompiled: CompiledIllustration?
    @State private var activePremade: PremadeFigure?
    @State private var stepIndex = 0
    @State private var steppedManually = false
    @State private var valuesText = ""
    @State private var targetText = ""

    init(
        scene: CompiledIllustration, revealed: Bool = true, step: Int = .max, playsWhenVisible: Bool = true,
        language: String = "English", followsFocus: Bool = false
    ) {
        compiled = scene
        self.revealed = revealed
        self.step = step
        self.playsWhenVisible = playsWhenVisible
        self.language = language
        self.followsFocus = followsFocus
    }

    private var workingCompiled: CompiledIllustration { activeCompiled ?? compiled }
    private var scene: Illustration { workingCompiled.scene }
    private var isAnimated: Bool { (scene.duration ?? 0) > 0 }
    private var stepPlayback: IllustrationStepPlayback? { scene.stepPlayback }
    private var interactiveSteps: Bool { stepPlayback != nil && (stepPlayback?.stepCount ?? 0) > 1 }
    private var hasParameters: Bool { !(scene.parameters ?? []).isEmpty }
    private var usesLiveCanvas: Bool { isAnimated || hasParameters }

    var body: some View {
        if let spec = Figure3DSpec(premade: compiled.scene.premade) {
            Figure3DPanelSlot(spec: spec, title: compiled.scene.title, followsFocus: followsFocus)
        } else {
            flatBody
        }
    }

    private var flatBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: scene.title)
                .stageFont(size: 13, weight: .semibold)
                .foregroundStyle(Color.accentColor)
            Group {
                if isAnimated {
                    TimelineView(.animation(paused: !playing || !playsWhenVisible)) { timeline in
                        let time = currentTime(at: timeline.date)
                        Canvas { context, size in
                            IllustrationRenderer(compiled: workingCompiled, values: values(time: time), size: size, time: time, textScale: stageScale).draw(in: &context)
                            holdMascot(at: time)
                        }
                    }
                } else if usesLiveCanvas {
                    Canvas { context, size in
                        let time = manualTime
                        IllustrationRenderer(compiled: workingCompiled, values: values(time: time), size: size, time: time, textScale: stageScale).draw(in: &context)
                    }
                } else {
                    IllustrationRasterView(compiled: workingCompiled, revealed: revealed, step: step)
                }
            }
            .scaleEffect(zoom.scale, anchor: UnitPoint(x: zoom.anchorX, y: zoom.anchorY))
            .clipShape(FigureZoomClip(spill: clipsZoom ? 0 : 4000))
            .aspectRatio(scene.width / max(0.001, scene.height), contentMode: .fit)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { canvasSize = $0 }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { pictureFrame = $0 }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { canvasFrame = $0 }
            .shadow(color: .black.opacity(0.5), radius: 4)
            .onDisappear {
                mascotController?.figureHoldsBody = false
                if followsFocus { mascotController?.setFigureFocus(nil) }
            }
            .onChange(of: mascotController?.focusStep, initial: true) { updateFocus() }
            .onChange(of: pictureFrame) { updateFocus() }
            .onChange(of: canvasSize) { updateFocus() }
            .onChange(of: reduceMotion) { updateFocus() }
            if interactiveSteps, let playback = stepPlayback {
                IllustrationStepControls(
                    stepCount: playback.stepCount,
                    stepIndex: $stepIndex,
                    isPlaying: $isPlaying,
                    onStep: { snapToStep(playback) },
                    onPlayPause: { togglePlaying() }
                )
            } else if isAnimated {
                Button {
                    togglePlaying()
                } label: {
                    Label(playing ? String(localized: "Pause") : String(localized: "Play"),
                          systemImage: playing ? "pause.fill" : "play.fill")
                }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
            }
            if let premade = activePremade ?? scene.premade, premade.supportsCustomNumberList {
                PremadeValuesEditor(
                    title: String(localized: "Your numbers (3–12, comma-separated)"),
                    text: $valuesText,
                    showsTarget: premade.type == "binarySearch",
                    targetText: $targetText,
                    onApply: { applyCustomValues(premade: premade) }
                )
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
        .onAppear { seedEditors() }
        .onChange(of: compiled.scene.title) { seedEditors() }
    }

    /// Plays by itself unless Reduce Motion is on, or the student is stepping.
    private var playing: Bool {
        guard isPlaying else { return false }
        if steppedManually { return false }
        return !(reduceMotion && pausedTime == 0 && !userStarted)
    }
    @State private var userStarted = false

    private func togglePlaying() {
        if playing {
            pausedTime = currentTime(at: Date())
            isPlaying = false
        } else {
            userStarted = true
            steppedManually = false
            startDate = Date().addingTimeInterval(-pausedTime)
            isPlaying = true
        }
    }

    private func snapToStep(_ playback: IllustrationStepPlayback) {
        steppedManually = true
        isPlaying = false
        pausedTime = playback.time(atStep: stepIndex)
    }

    private var manualTime: Double {
        if steppedManually, let playback = stepPlayback { return playback.time(atStep: stepIndex) }
        return 0
    }

    private func seedEditors() {
        if let premade = scene.premade ?? compiled.scene.premade {
            activePremade = premade
            if let values = premade.params["values"]?.asArray?.compactMap(\.number) {
                valuesText = values.map { String(format: "%g", $0) }.joined(separator: ", ")
            }
            if let target = premade.params["target"]?.number {
                targetText = String(format: "%g", target)
            }
        }
        for parameter in scene.parameters ?? [] where parameterValues[parameter.name] == nil {
            parameterValues[parameter.name] = parameter.value
        }
        if let playback = scene.stepPlayback {
            stepIndex = min(stepIndex, max(0, playback.stepCount - 1))
        }
    }

    private func recompileFromParameters() {
        guard let premade = activePremade ?? scene.premade, premade.needsParameterRecompile else { return }
        let merged = premade.mergingParameters(parameterValues)
        guard let built = merged.recompiled(title: scene.title, language: language),
              CompiledIllustration(built).isDrawable else { return }
        activePremade = merged
        activeCompiled = CompiledIllustration(built)
        for parameter in built.parameters ?? [] {
            parameterValues[parameter.name] = parameter.value
        }
        if let playback = built.stepPlayback {
            stepIndex = min(stepIndex, max(0, playback.stepCount - 1))
        }
    }

    private func applyCustomValues(premade: PremadeFigure) {
        guard let values = PremadeFigure.parseNumberList(valuesText) else { return }
        var next = premade.withValues(values) ?? premade
        if premade.type == "binarySearch", let target = Double(targetText.replacingOccurrences(of: ",", with: ".")) {
            var params = next.params
            params["target"] = .number(target)
            next = PremadeFigure(type: next.type, params: params)
            guard zip(values, values.dropFirst()).allSatisfy({ $0 < $1 }) else { return }
        }
        guard let built = next.recompiled(title: scene.title, language: language),
              CompiledIllustration(built).isDrawable else { return }
        activePremade = next
        activeCompiled = CompiledIllustration(built)
        stepIndex = 0
        steppedManually = false
        isPlaying = true
        pausedTime = 0
        startDate = Date()
        userStarted = true
    }

    private func currentTime(at date: Date) -> Double {
        guard isAnimated, let duration = scene.duration else { return 0 }
        if steppedManually, let playback = stepPlayback {
            return playback.time(atStep: stepIndex)
        }
        guard playing else { return pausedTime }
        return date.timeIntervalSince(startDate).truncatingRemainder(dividingBy: duration)
    }

    /// Sends the tutor's body (the sphere, never an arrow) to just above what the step it
    /// explains adds to the figure, and magnifies that part a moment later, as it arrives.
    /// The step is set only once the student clicks the mascot. A step with
    /// nothing in the figure, or Reduce Motion, leaves the body at rest and the figure as it is.
    private func updateFocus() {
        guard followsFocus, let mascotController else { return }
        guard let step = mascotController.focusStep, !reduceMotion, canvasSize.width > 1,
              let world = FigureFocusRegion.region(
                  of: workingCompiled, step: step, stepText: mascotController.focusText,
                  wholeFigureFallback: mascotController.prefersFigure
              ),
              let region = FigureFocusGeometry.canvasRect(
                  world: world, canvas: canvasSize, sceneWidth: scene.width, sceneHeight: scene.height
              ) else {
            releaseFocus()
            return
        }
        let target = FigureFocusGeometry.zoom(on: region, in: canvasSize)
        let detail = FigureFocusGeometry.zoomed(region, by: target, in: canvasSize)
        let point = FigureFocusGeometry.window(
            FigureFocusGeometry.pointerTip(at: detail, in: canvasSize), frame: pictureFrame, size: canvasSize
        )
        let hover = FigureFocusGeometry.hoverCenter(above: point, bodySize: VoiceMascot.size)
        let spot = MascotPoint(x: Double(hover.x), y: Double(hover.y))
        let shown = MascotPoint(x: Double(point.x), y: Double(point.y))
        // A new step sets off a new trip; a scroll or a resize only moves the spot.
        let now = Date().timeIntervalSinceReferenceDate
        let startedAt = focusedStep == step ? (mascotController.figureFocus?.startedAt ?? now) : now
        mascotController.setFigureFocus(MascotTarget(shape: .orb, center: spot, path: [shown], startedAt: startedAt, duration: 0))
        guard focusedStep != step || zoom != target else { return }
        focusedStep = step
        if !target.isIdentity { clipsZoom = true }
        withAnimation(.spring(response: 0.6, dampingFraction: 0.86).delay(FigureFocusGeometry.zoomDelay)) {
            zoom = target
        } completion: {
            if zoom.isIdentity { clipsZoom = false }
        }
    }

    /// Nothing to point at: the body goes back to rest and the figure to its own size.
    private func releaseFocus() {
        focusedStep = nil
        if followsFocus { mascotController?.setFigureFocus(nil) }
        guard !zoom.isIdentity else {
            clipsZoom = false
            return
        }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.9)) {
            zoom = .identity
        } completion: {
            if zoom.isIdentity { clipsZoom = false }
        }
    }

    /// While the sphere is the tutor's body out on its trip, the stage keeps its own body hidden.
    private func holdMascot(at time: Double) {
        guard let until = scene.mascotHoldsUntil, let mascotController else { return }
        let holds = playsWhenVisible && time < until
        if mascotController.figureHoldsBody != holds { mascotController.figureHoldsBody = holds }
    }

    private func value(of parameter: Illustration.Parameter) -> Double {
        parameterValues[parameter.name] ?? parameter.value
    }

    private func binding(for parameter: Illustration.Parameter) -> Binding<Double> {
        Binding(
            get: { value(of: parameter) },
            set: {
                parameterValues[parameter.name] = $0
                recompileFromParameters()
            }
        )
    }

    private func values(time: Double) -> [String: Double] {
        var values = ["t": time, "revealed": revealed ? 1 : 0, "step": step == .max ? 1000 : Double(step)]
        if scene.mascotHoldsUntil != nil,
           let start = MascotStart.world(
               resting: mascotController?.restingCenter, canvas: canvasFrame, width: scene.width, height: scene.height
           ) {
            values["mascotX"] = start.x
            values["mascotY"] = start.y
        }
        for parameter in scene.parameters ?? [] { values[parameter.name] = value(of: parameter) }
        return values
    }
}

/// The figure's frame, or (with a large `spill`) nothing clipped at all, so its labels may
/// reach past its edges until it is magnified.
private struct FigureZoomClip: Shape {
    var spill: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: -spill, dy: -spill))
    }
}

/// A still illustration drawn once into a bitmap, then reused while scrolling.
private struct IllustrationRasterView: View {
    let compiled: CompiledIllustration
    let revealed: Bool
    let step: Int

    @State private var image: CGImage?
    @State private var rasterKey: Int?

    private var scene: Illustration { compiled.scene }

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFit()
                }
            }
            .background {
                RasterSizeReader { size in
                    guard size.width > 1, size.height > 1 else { return }
                    let key = IllustrationRasterCache.key(scene: scene, revealed: revealed, step: step, size: size)
                    guard key != rasterKey else { return }
                    rasterKey = key
                    if let cached = IllustrationRasterCache.image(for: key) {
                        image = cached
                        return
                    }
                    let values = ["t": 0.0, "revealed": revealed ? 1.0 : 0.0, "step": step == .max ? 1000.0 : Double(step)]
                    let view = Canvas { context, canvasSize in
                        IllustrationRenderer(compiled: compiled, values: values, size: canvasSize, time: 0).draw(in: &context)
                    }
                    .frame(width: size.width, height: size.height)
                    let renderer = ImageRenderer(content: view)
                    renderer.isOpaque = false
                    if let drawn = renderer.cgImage {
                        IllustrationRasterCache.store(drawn, for: key)
                        image = drawn
                    }
                }
            }
    }
}

/// Reports the laid-out size once; avoids relayout while the parent scrolls.
private struct RasterSizeReader: View {
    let onChange: (CGSize) -> Void

    var body: some View {
        GeometryReader { geometry in
            Color.clear
                .onAppear { onChange(geometry.size) }
                .onChange(of: geometry.size) { _, size in onChange(size) }
        }
    }
}

private enum IllustrationRasterCache {
    private static var images: [Int: CGImage] = [:]

    static func key(scene: Illustration, revealed: Bool, step: Int, size: CGSize) -> Int {
        var hasher = Hasher()
        hasher.combine(scene.title)
        hasher.combine(scene.width)
        hasher.combine(scene.height)
        hasher.combine(scene.elements.count)
        for element in scene.elements.prefix(24) {
            hasher.combine(element.kind.rawValue)
            hasher.combine(element.x)
            hasher.combine(element.y)
            hasher.combine(element.color)
        }
        hasher.combine(revealed)
        hasher.combine(step)
        hasher.combine(Int(size.width.rounded()))
        hasher.combine(Int(size.height.rounded()))
        return hasher.finalize()
    }

    static func image(for key: Int) -> CGImage? { images[key] }

    static func store(_ image: CGImage, for key: Int) { images[key] = image }
}

/// Turns a scene's elements into strokes on a canvas.
struct IllustrationRenderer {
    let compiled: CompiledIllustration
    let values: [String: Double]
    let size: CGSize
    let time: Double
    /// The stage's `StageScale` factor: on a big screen the labels may grow with the picture.
    var textScale: CGFloat = 1
    /// Where labels already are this frame, and the strokes and dots they keep clear of.
    let room = LabelRoom()

    final class LabelRoom {
        var placer = LabelPlacer(bounds: .init(minX: 0, minY: 0, maxX: 0, maxY: 0))
        /// Each element's own strokes and dots, which its own label may touch.
        var strokes: [Int: Range<Int>] = [:]
        var dots: [Int: Range<Int>] = [:]
        /// Axis tick numbers (pinned labels without a named dot), by element index.
        var tickBoxes: [Int: LabelPlacer.Rect] = [:]
        var hiddenTicks: Set<Int> = []
        /// The element being drawn.
        var current: Int?
        /// The picture drawn smaller and shifted so its anchored labels fit.
        var fit = LabelPlacer.Fit.identity
    }

    private var scene: Illustration { compiled.scene }
    /// View points per world unit when the picture fills the view.
    private var fullScale: CGFloat { min(size.width / scene.width, size.height / scene.height) }
    private var scale: CGFloat { fullScale * CGFloat(room.fit.scale) }
    private var lineWidth: CGFloat { 1.6 }
    /// Room labels keep inside: the view less a small margin.
    private var labelBounds: LabelPlacer.Rect {
        let inset = 4.0
        return .init(minX: inset, minY: inset, maxX: max(inset, Double(size.width) - inset), maxY: max(inset, Double(size.height) - inset))
    }

    /// World points that a mark label names (x2, y2 on a label element).
    private func namedMarkPoints() -> Set<String> {
        var keys = Set<String>()
        for element in scene.elements where element.kind == .label {
            guard let x = number(element.x2), let y = number(element.y2) else { continue }
            keys.insert(Self.worldKey(x, y))
        }
        return keys
    }

    private static func worldKey(_ x: Double, _ y: Double) -> String {
        String(format: "%.6g,%.6g", x, y)
    }

    /// World (y up) to view (y down), centred.
    func point(_ x: Double, _ y: Double) -> CGPoint {
        let offsetX = (size.width - scene.width * scale) / 2 + CGFloat(room.fit.dx)
        let offsetY = (size.height - scene.height * scale) / 2 - CGFloat(room.fit.dy)
        return CGPoint(x: offsetX + x * scale, y: size.height - offsetY - y * scale)
    }

    private func world(at view: CGPoint) -> (x: Double, y: Double) {
        let offsetX = (size.width - scene.width * scale) / 2 + CGFloat(room.fit.dx)
        let offsetY = (size.height - scene.height * scale) / 2 - CGFloat(room.fit.dy)
        return (
            x: Double((view.x - offsetX) / scale),
            y: Double((size.height - offsetY - view.y) / scale)
        )
    }

    private func color(_ name: String?) -> Color {
        switch name {
        case "accent": .accentColor
        case "second": Color(red: 1, green: 0.62, blue: 0.25)
        case "muted": .white.opacity(0.45)
        // Spectral colours, for figures whose content is colour (a prism, the visible band).
        case "red": Color(red: 1, green: 0.27, blue: 0.27)
        case "orange": Color(red: 1, green: 0.58, blue: 0.2)
        case "yellow": Color(red: 1, green: 0.9, blue: 0.25)
        case "green": Color(red: 0.3, green: 0.85, blue: 0.4)
        case "blue": Color(red: 0.3, green: 0.55, blue: 1)
        case "violet": Color(red: 0.65, green: 0.4, blue: 1)
        case "shadow": .black
        default: .white
        }
    }

    private func number(_ text: String?, _ fallback: Double? = nil) -> Double? {
        guard let value = compiled.value(text, values), value.isFinite else { return fallback }
        return value
    }

    func draw(in context: inout GraphicsContext) {
        let maxCurrent = scene.elements.compactMap { number($0.current) }.map(abs).max() ?? 0
        room.fit = anchoredLabelFit(in: context)
        prepareRoom()
        seedTickObstacles(in: context)
        for (index, element) in scene.elements.enumerated() {
            if let visible = element.visible, (number(visible) ?? 0) <= 0 { continue }
            room.current = index
            let stroke = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round, dash: element.dashed == true ? [5, 4] : [])
            let shading = GraphicsContext.Shading.color(color(element.color))
            switch element.kind {
            case .point:
                guard let p = start(of: element) else { continue }
                context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: shading)
                label(element.text, at: p, offset: .zero, in: &context, color: element.color, beside: 7)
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
                guard let c = start(of: element), let circle = drawnCircle(element) else { continue }
                let ring = Path(ellipseIn: CGRect(x: c.x - circle.radius, y: c.y - circle.radius, width: 2 * circle.radius, height: 2 * circle.radius))
                if circle.open {
                    // Hollow over whatever it lies on, the curve that ends in it too.
                    var hollow = context
                    hollow.blendMode = .clear
                    hollow.fill(ring, with: .color(.black))
                }
                if let fill = element.fill, !circle.open {
                    context.fill(ring, with: .color(color(element.color).opacity(fill)))
                    if let amount = number(element.shading), amount > 0.001 {
                        // Light from the upper left, a darker rim opposite: a sphere, not a flat disc.
                        var lit = context
                        lit.clip(to: ring)
                        let r = circle.radius
                        let light = CGPoint(x: c.x - r * 0.35, y: c.y - r * 0.4)
                        let square = Path(CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
                        lit.fill(square, with: .radialGradient(
                            Gradient(colors: [.white.opacity(0.6 * amount), .white.opacity(0)]), center: light, startRadius: 0, endRadius: r))
                        lit.fill(square, with: .radialGradient(
                            Gradient(colors: [.black.opacity(0), .black.opacity(0.45 * amount)]), center: light, startRadius: r * 0.45, endRadius: r * 1.55))
                    }
                }
                if element.stroke != false { context.stroke(ring, with: shading, style: stroke) }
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
                if room.hiddenTicks.contains(index) { continue }
                if isPlotTickNumber(element), let box = room.tickBoxes[index] {
                    let resolved = resolvedLabel(element.text ?? "", color: element.color, size: 14, in: context)
                    context.draw(resolved.text, in: CGRect(x: CGFloat(box.minX), y: CGFloat(box.minY), width: CGFloat(box.width), height: CGFloat(box.height)))
                } else {
                    let namesPoint = end(of: element) != nil
                    label(element.text, at: p, offset: .zero, in: &context, color: element.color, size: 14, anchor: Self.anchor(of: element),
                          pinned: element.anchor != nil && !namesPoint, naming: end(of: element))
                }
            case .curve:
                drawCurve(element, shading: shading, style: stroke, in: &context)
            case .shape:
                let outline = compiled.shapePoints(element, values).map { point($0.x, $0.y) }
                guard let first = outline.first else { continue }
                let path = Path { path in
                    path.move(to: first)
                    for p in outline.dropFirst() { path.addLine(to: p) }
                }
                if let fill = element.fill { context.fill(path, with: .color(color(element.color).opacity(fill))) }
                if element.stroke != false { context.stroke(path, with: shading, style: stroke) }
            case .spring:
                guard let a = start(of: element), let b = end(of: element) else { continue }
                context.stroke(spring(from: a, to: b), with: shading, style: StrokeStyle(lineWidth: lineWidth, lineJoin: .round))
            case .charge:
                guard let p = start(of: element), let q = number(element.q) else { continue }
                let fill: Color = q >= 0 ? Color(red: 1, green: 0.62, blue: 0.25) : .accentColor
                context.fill(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y - 9, width: 18, height: 18)), with: .color(fill))
                label(q >= 0 ? "+" : "−", at: p, offset: .zero, in: &context, color: "white", size: 14, pinned: true)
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
                label(element.text, at: c, offset: .zero, in: &context, color: "white", size: 13, pinned: true)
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

    /// A circle no wider than a dot is an open point, drawn with its outline
    /// as wide as a dot at least, so it reads as open however small the picture.
    private func drawnCircle(_ element: Illustration.Element) -> (radius: CGFloat, open: Bool)? {
        guard let r = number(element.r), r >= 0 else { return nil }
        let radius = r * scale
        return radius <= 6 ? (max(radius, 4 - lineWidth / 2), true) : (radius, false)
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

    /// A label starts at its point, as text is written, unless it names another anchor.
    private static func anchor(of element: Illustration.Element) -> UnitPoint {
        element.anchor == "trailing" ? .trailing : element.anchor == "center" ? .center : .leading
    }

    /// The fit that keeps every anchored label (a tick's number, an axis's
    /// name) beside its point and inside the view, at the size it is drawn.
    private func anchoredLabelFit(in context: GraphicsContext) -> LabelPlacer.Fit {
        room.fit = .identity
        var boxes: [(point: LabelPlacer.Point, box: LabelPlacer.Rect)] = []
        for element in scene.elements where element.kind == .label && element.anchor != nil && element.x2 == nil {
            if let visible = element.visible, (number(visible) ?? 0) <= 0 { continue }
            guard let text = element.text, !text.isEmpty, let p = start(of: element) else { continue }
            let measured = resolvedLabel(text, color: element.color, size: 14, in: context).size
            boxes.append((point: (x: Double(p.x), y: Double(p.y)), box: Self.box(measured, at: p, anchor: Self.anchor(of: element))))
        }
        guard !boxes.isEmpty else { return .identity }
        let topLeft = point(0, scene.height), bottomRight = point(scene.width, 0)
        return LabelPlacer.fit(
            boxes,
            picture: .init(minX: Double(topLeft.x), minY: Double(topLeft.y), maxX: Double(bottomRight.x), maxY: Double(bottomRight.y)),
            canvas: .init(minX: 0, minY: 0, maxX: Double(size.width), maxY: Double(size.height)),
            bounds: labelBounds
        )
    }

    /// What labels keep clear of this frame: every visible stroke and dot.
    private func prepareRoom() {
        var placer = LabelPlacer(bounds: labelBounds, padding: 2)
        func flat(_ p: CGPoint) -> LabelPlacer.Point { (x: Double(p.x), y: Double(p.y)) }
        func dot(_ p: CGPoint, _ radius: Double) -> LabelPlacer.Rect {
            LabelPlacer.Rect(centreX: Double(p.x), centreY: Double(p.y), width: 2 * radius, height: 2 * radius)
        }
        func ring(_ c: CGPoint, _ radius: Double) -> [LabelPlacer.Point] {
            (0...24).map { index in
                let angle = 2 * Double.pi * Double(index) / 24
                return (x: Double(c.x) + radius * cos(angle), y: Double(c.y) + radius * sin(angle))
            }
        }
        let namedDots = namedMarkPoints()
        for (index, element) in scene.elements.enumerated() {
            if let visible = element.visible, (number(visible) ?? 0) <= 0 { continue }
            let strokeStart = placer.strokes.count, dotStart = placer.dots.count
            switch element.kind {
            case .point:
                if let x = number(element.x), let y = number(element.y), let p = start(of: element) {
                    let named = namedDots.contains(Self.worldKey(x, y))
                    let labelled = !(element.text ?? "").isEmpty
                    if named || labelled { placer.dots.append(dot(p, 4)) }
                }
            case .charge:
                if let p = start(of: element) { placer.dots.append(dot(p, 9)) }
            case .line, .spring, .component:
                if let a = start(of: element), let b = end(of: element) {
                    let segment = (flat(a), flat(b))
                    if element.color == "muted" || element.dashed == true {
                        placer.faintStrokes.append(segment)
                    } else {
                        placer.strokes.append(segment)
                    }
                }
            case .arrow:
                if let a = start(of: element), let b = end(of: element) {
                    placer.strokes.append((flat(a), flat(b)))
                    if let head = arrowHead(from: a, to: b) { placer.addStroke([head.left, head.tip, head.right, head.left].map(flat)) }
                }
            case .curve:
                for piece in curvePieces(element) { placer.addStroke(piece.map(flat)) }
            case .shape:
                if element.stroke != false { placer.addStroke(compiled.shapePoints(element, values).map { flat(point($0.x, $0.y)) }) }
            case .rect:
                if let x = number(element.x), let y = number(element.y), let w = number(element.w), let h = number(element.h) {
                    let a = point(x, y + h), b = point(x + w, y)
                    // A band around a line of text (a highlighted table row) is that text's own frame, not something to keep clear of.
                    if Self.isTextBand(width: abs(b.x - a.x), height: abs(b.y - a.y), fontSize: fontSize(14)) { break }
                    placer.addStroke([a, CGPoint(x: b.x, y: a.y), b, CGPoint(x: a.x, y: b.y), a].map(flat))
                }
            case .circle:
                if let c = start(of: element), let circle = drawnCircle(element) {
                    placer.addStroke(ring(c, Double(circle.radius)))
                    // An open point marks a point as a dot does.
                    if circle.open { placer.dots.append(dot(c, max(4, Double(circle.radius + lineWidth / 2)))) }
                }
            case .state:
                let radius = (number(element.r) ?? 0.5) * Double(scale)
                if let c = start(of: element), radius > 0 { placer.addStroke(ring(c, radius)) }
            default:
                break
            }
            room.strokes[index] = strokeStart..<placer.strokes.count
            room.dots[index] = dotStart..<placer.dots.count
        }
        room.placer = placer
    }

    /// 14 pt when a world unit is about 46 px. A small stage keeps the same
    /// proportion, so a tick does not cover its neighbour, down to 9 pt.
    /// A rectangle wide and low enough that a line of text inside it cannot clear its outline: it frames the text.
    static func isTextBand(width: CGFloat, height: CGFloat, fontSize: CGFloat) -> Bool {
        height < fontSize * 1.9 && width > height * 2.5
    }

    private func fontSize(_ size: CGFloat) -> CGFloat { min(size * textScale, max(9, size * fullScale / 46)) }

    /// A label's text as drawn, and its size: wrapped rather than cut when
    /// it is wider than the picture.
    private func resolvedLabel(
        _ text: String, color name: String?, size: CGFloat, in context: GraphicsContext
    ) -> (text: GraphicsContext.ResolvedText, size: CGSize) {
        let resolved = context.resolve(Text(verbatim: text).font(.system(size: fontSize(size), weight: .medium)).foregroundStyle(color(name)))
        return (resolved, resolved.measure(in: CGSize(width: max(24, self.size.width - 8), height: 1000)))
    }

    private static func box(_ measured: CGSize, at target: CGPoint, anchor: UnitPoint) -> LabelPlacer.Rect {
        let width = Double(measured.width), height = Double(measured.height)
        let left = Double(target.x) - width * Double(anchor.x), top = Double(target.y) - height * Double(anchor.y)
        return LabelPlacer.Rect(minX: left, minY: top, maxX: left + width, maxY: top + height)
    }

    /// Plot tick numbers (not axis names like x or h/1,50).
    private func isPlotTickNumber(_ element: Illustration.Element) -> Bool {
        guard element.kind == .label, element.color == "muted", element.anchor != nil else { return false }
        guard end(of: element) == nil, let text = element.text, !text.isEmpty else { return false }
        if element.anchor == "center" { return true }
        guard element.anchor == "trailing" else { return false }
        let allowed = CharacterSet(charactersIn: "0123456789.,−-+ ")
        return text.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    /// Axis tick numbers sit in the placer before marks are placed.
    private func seedTickObstacles(in context: GraphicsContext) {
        room.tickBoxes.removeAll()
        room.hiddenTicks.removeAll()
        for (index, element) in scene.elements.enumerated() {
            guard isPlotTickNumber(element) else { continue }
            if let visible = element.visible, (number(visible) ?? 0) <= 0 { continue }
            guard let p = start(of: element), let text = element.text, !text.isEmpty else { continue }
            let resolved = resolvedLabel(text, color: element.color, size: 14, in: context)
            let box = Self.box(resolved.size, at: p, anchor: Self.anchor(of: element)).kept(inside: labelBounds)
            room.tickBoxes[index] = box
            room.placer.labels.append(box)
        }
    }

    private func hideTick(_ index: Int) {
        guard let box = room.tickBoxes[index], !room.hiddenTicks.contains(index) else { return }
        room.hiddenTicks.insert(index)
        if let spot = room.placer.labels.firstIndex(of: box) {
            room.placer.labels.remove(at: spot)
        }
    }

    private func hideTicks(conflictingWith box: LabelPlacer.Rect) {
        for index in room.tickBoxes.keys where !room.hiddenTicks.contains(index) {
            guard let tick = room.tickBoxes[index], tick.intersects(box.padded(2)) else { continue }
            hideTick(index)
        }
    }

    /// A mark naming its dot: beside it, off ink and tick numbers, within test reach.
    private func placeNamedMark(
        _ resolved: (text: GraphicsContext.ResolvedText, size: CGSize), owner: LabelPlacer.Point,
        anchor: UnitPoint, local: LabelPlacer, step: Double, reach: Double
    ) -> LabelPlacer.Rect {
        let width = Double(resolved.size.width), height = Double(resolved.size.height)
        let markReach = 20.0
        func candidates(_ reach: Double, towards: Double?) -> [LabelPlacer.Rect] {
            LabelPlacer.beside(
                owner, width: width, height: height, gap: 7, step: step, reach: reach,
                towards: towards, yUp: false
            ).map { $0.kept(inside: labelBounds) }
        }
        func nearClear(_ reach: Double, towards: Double?) -> [LabelPlacer.Rect] {
            candidates(reach, towards: towards).filter { box in
                box.distance(to: owner) <= markReach && !local.crossesStrokes(box, faint: true)
            }
        }
        var bearings: [Double] = []
        if anchor == .trailing { bearings.append(180) }
        if anchor == .leading { bearings.append(0) }
        if Self.markSitsOnHorizontalAxis(owner, in: local) { bearings += [-90, 90, 135, -135] }
        bearings += [45, -45, 135, -135, 180, 0, -90, 90]
        var span = reach
        var ordered: [LabelPlacer.Rect] = []
        var towards: Double?
        for bearing in bearings {
            ordered = nearClear(span, towards: bearing)
            if !ordered.isEmpty { towards = bearing; break }
        }
        while ordered.isEmpty, span < markReach * 2 {
            span += step
            ordered = nearClear(span, towards: towards)
        }
        if ordered.isEmpty {
            towards = nil
            span = reach
            ordered = nearClear(span, towards: towards)
            while ordered.isEmpty, span < markReach * 2 {
                span += step
                ordered = nearClear(span, towards: towards)
            }
        }
        let tries = ordered.isEmpty
            ? candidates(span, towards: towards).filter { $0.distance(to: owner) <= markReach }
            : ordered
        var working = local
        var best: LabelPlacer.Rect?
        var bestCost = Int.max
        for trial in tries {
            for _ in 0..<room.tickBoxes.count + 2 {
                working.labels = room.placer.labels
                hideTicks(conflictingWith: trial)
                working.labels = room.placer.labels
                let cost = working.cost(of: trial, owner: owner)
                if cost == 0, trial.distance(to: owner) <= markReach {
                    return trial
                }
                if cost < bestCost, trial.distance(to: owner) <= markReach {
                    best = trial
                    bestCost = cost
                }
                let blockers = room.tickBoxes.filter { !room.hiddenTicks.contains($0.key) && $0.value.intersects(trial.padded(2)) }
                guard !blockers.isEmpty else { break }
                for index in blockers.keys { hideTick(index) }
            }
        }
        let chosen = best ?? {
            working.labels = room.placer.labels
            return working.place(tries.isEmpty ? candidates(markReach, towards: towards) : tries, for: owner)
        }()
        hideTicks(conflictingWith: chosen)
        return chosen
    }

    /// A dot on the x-axis (or any long horizontal guide): place the mark below it.
    private static func markSitsOnHorizontalAxis(_ owner: LabelPlacer.Point, in placer: LabelPlacer) -> Bool {
        let band = 7.0
        func nearAxis(_ stroke: (LabelPlacer.Point, LabelPlacer.Point)) -> Bool {
            guard abs(stroke.0.y - stroke.1.y) < 2 else { return false }
            let span = abs(stroke.0.x - stroke.1.x)
            guard span > 40 else { return false }
            return abs(owner.y - stroke.0.y) < band
        }
        return placer.strokes.contains(where: nearAxis) || placer.faintStrokes.contains(where: nearAxis)
    }

    /// Text inside the picture, in the nearest spot clear of the labels
    /// already drawn, the dots and the strokes (its own element's aside).
    /// A pinned label (an axis's numbers and name) stays where it is
    /// written, or within a line of it when that spot touches something
    /// (a tick's number squeezed between its axis and a point's dot). One
    /// `beside` a point goes round it at that distance; one `naming` a
    /// point (a template's mark) may go round that point too.
    /// Either stays nearer its point than any other dot. A label with no
    /// clear spot on one line tries two.
    private func label(
        _ text: String?, at point: CGPoint, offset: CGSize, in context: inout GraphicsContext, color name: String?,
        size: CGFloat = 12, anchor: UnitPoint = .center, pinned: Bool = false, beside gap: CGFloat? = nil, naming named: CGPoint? = nil
    ) {
        guard let text, !text.isEmpty else { return }
        let fitted = fontSize(size)
        let target = CGPoint(x: point.x + offset.width, y: point.y + offset.height)
        var local = room.placer
        if let owner = room.current {
            if let own = room.strokes[owner] { local.strokes.removeSubrange(own) }
            if let own = room.dots[owner] { local.dots.removeSubrange(own) }
        }
        let step = max(3, Double(fitted) * 0.35), reach = Double(fitted) * 5
        let oneLine = resolvedLabel(text, color: name, size: size, in: context)
        let owner: LabelPlacer.Point? = pinned ? nil : (gap != nil ? point : named).map { (x: Double($0.x), y: Double($0.y)) }
        func placed(_ resolved: (text: GraphicsContext.ResolvedText, size: CGSize)) -> (text: GraphicsContext.ResolvedText, box: LabelPlacer.Rect, cost: Int) {
            let requested = Self.box(resolved.size, at: target, anchor: anchor)
            var trial = local
            let box: LabelPlacer.Rect
            if pinned {
                box = trial.nudge(requested, step: 1, reach: requested.height)
            } else if named != nil, let owner {
                box = placeNamedMark(resolved, owner: owner, anchor: anchor, local: trial, step: step, reach: reach)
            } else {
                var candidates = gap == nil ? LabelPlacer.around(requested, step: step, reach: reach) : []
                if let owner {
                    candidates += LabelPlacer.beside(
                        owner, width: requested.width, height: requested.height, gap: Double(gap ?? 7), step: step, reach: reach, yUp: false
                    )
                }
                box = trial.place(candidates, for: owner)
            }
            return (resolved.text, box, local.cost(of: box, owner: owner))
        }
        var chosen = placed(oneLine)
        // A mark naming its point wraps sooner: its coordinates go on a second line
        // when one line would cross an axis or a curve in a small picture.
        if !pinned, text.count > (named == nil ? 28 : 12), chosen.cost > 0, let lines = LabelPlacer.twoLines(text) {
            let wrapped = placed(resolvedLabel(lines.0 + "\n" + lines.1, color: name, size: size, in: context))
            if wrapped.cost < chosen.cost { chosen = wrapped }
        }
        if named != nil {
            hideTicks(conflictingWith: chosen.box)
            var check = room.placer
            while check.cost(of: chosen.box, owner: owner) > 0,
                  room.tickBoxes.contains(where: { !room.hiddenTicks.contains($0.key) && $0.value.intersects(chosen.box.padded(2)) }) {
                hideTicks(conflictingWith: chosen.box)
                check = room.placer
            }
        }
        room.placer.labels.append(chosen.box)
        let box = chosen.box
        context.draw(chosen.text, in: CGRect(x: CGFloat(box.minX), y: CGFloat(box.minY), width: CGFloat(box.width), height: CGFloat(box.height)))
    }

    /// An arrow's head: its tip and the corners of its base.
    private func arrowHead(from a: CGPoint, to b: CGPoint) -> (tip: CGPoint, left: CGPoint, right: CGPoint)? {
        let dx = b.x - a.x, dy = b.y - a.y, length = hypot(dx, dy)
        guard length > 0.5 else { return nil }
        let ux = dx / length, uy = dy / length, head = min(10, length * 0.4)
        return (
            b,
            CGPoint(x: b.x - ux * head - uy * head * 0.5, y: b.y - uy * head + ux * head * 0.5),
            CGPoint(x: b.x - ux * head + uy * head * 0.5, y: b.y - uy * head - ux * head * 0.5)
        )
    }

    private func arrow(from a: CGPoint, to b: CGPoint, shading: GraphicsContext.Shading, style: StrokeStyle, in context: inout GraphicsContext) {
        guard let head = arrowHead(from: a, to: b) else { return }
        context.stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: shading, style: style)
        context.fill(Path { path in
            path.move(to: head.tip)
            path.addLine(to: head.left)
            path.addLine(to: head.right)
            path.closeSubpath()
        }, with: shading)
    }

    private func drawCurve(_ element: Illustration.Element, shading: GraphicsContext.Shading, style: StrokeStyle, in context: inout GraphicsContext) {
        var path = Path()
        for piece in curvePieces(element) {
            guard let first = piece.first else { continue }
            path.move(to: first)
            for p in piece.dropFirst() { path.addLine(to: p) }
        }
        if let fill = element.fill { context.fill(path, with: .color(color(element.color).opacity(fill))) }
        if element.stroke != false { context.stroke(path, with: shading, style: style) }
    }

    /// A curve's points in view space, in pieces broken where it is undefined.
    private func curvePieces(_ element: Illustration.Element) -> [[CGPoint]] {
        guard let from = number(element.from), let to = number(element.to), to != from else { return [] }
        var pieces: [[CGPoint]] = [[]]
        for index in 0...160 {
            var local = values
            local["s"] = from + (to - from) * Double(index) / 160
            guard let x = compiled.value(element.curveX, local), let y = compiled.value(element.curveY, local),
                  x.isFinite, y.isFinite else {
                if !pieces[pieces.count - 1].isEmpty { pieces.append([]) }
                continue
            }
            pieces[pieces.count - 1].append(point(x, y))
        }
        return pieces.filter { !$0.isEmpty }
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
                if points.count > 12 {
                    let middle = points.count / 3
                    let tip = points[middle]
                    let world = world(at: tip)
                    var ex = 0.0, ey = 0.0
                    for charge in charges {
                        let rx = world.x - charge.x, ry = world.y - charge.y, r2 = rx * rx + ry * ry
                        let r3 = pow(max(r2, 1e-9), 1.5)
                        ex += charge.q * rx / r3
                        ey += charge.q * ry / r3
                    }
                    let magnitude = hypot(ex, ey)
                    guard magnitude > 0 else { continue }
                    let ux = ex / magnitude, uy = ey / magnitude
                    let head = point(world.x + ux * 0.08, world.y + uy * 0.08)
                    let tail = point(world.x - ux * 0.08, world.y - uy * 0.08)
                    let dx = head.x - tail.x, dy = head.y - tail.y, length = max(0.001, hypot(dx, dy))
                    let vx = dx / length, vy = dy / length
                    context.fill(Path { path in
                        path.move(to: head)
                        path.addLine(to: CGPoint(x: head.x - vx * 7 - vy * 3.5, y: head.y - vy * 7 + vx * 3.5))
                        path.addLine(to: CGPoint(x: head.x - vx * 7 + vy * 3.5, y: head.y - vy * 7 - vx * 3.5))
                        path.closeSubpath()
                    }, with: .color(.white.opacity(0.6)))
                }
            }
        }
    }
}
