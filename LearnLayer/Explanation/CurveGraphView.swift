//
//  CurveGraphView.swift
//  LearnLayer
//

import SwiftUI

/// Axes that draw themselves, then the curve traced from left to right. For
/// motion graphs a car below it moves to the same position. Dragging the
/// curve changes the draggable parameter; dragging near the x axis moves the
/// end of the shaded area. Letting go replays the car.
/// What the graph reads and changes: the explanation or the exam question it belongs to.
protocol GraphControlling: AnyObject {
    var parameterValue: Double { get }
    var areaEnd: Double? { get }
    var runID: Int { get }
    /// The 1-based step on screen. Marks from a later step stay hidden.
    var graphStep: Int { get }
    /// A point of the graph (its own x and y) the mascot's lesson rings now; nil for none.
    var graphRing: CGPoint? { get }
    func setParameterValue(_ value: Double)
    func setAreaEnd(_ value: Double)
    func replayCar()
}

extension GraphControlling {
    var graphStep: Int { .max }
    var graphRing: CGPoint? { nil }
}

struct CurveGraphView: View {
    let graph: ExplanationScript.Graph
    let session: any GraphControlling
    /// An x value lit on the curve, once the curve has reached it.
    var spotlight: Double?
    /// Parsed once; evaluating it is cheap enough for every frame.
    private let expression: Expression?
    private let yRange: ClosedRange<Double>

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate = Date()
    @State private var carStartDate = Date()
    @State private var isDragging = false

    private let axesDuration = 0.6
    private let curveDuration = 2.6

    init(graph: ExplanationScript.Graph, session: any GraphControlling, spotlight: Double? = nil) {
        self.graph = graph
        self.session = session
        self.spotlight = spotlight
        expression = graph.parsed
        yRange = graph.yRange
    }

    /// The plot inside the drawing area, with room above for the y label and to the right for the x label.
    /// Room is left at the left and the bottom for the ticks' numbers.
    static func plotRect(in size: CGSize) -> CGRect {
        CGRect(x: 30, y: 32, width: size.width - 68, height: size.height - 56)
    }

    /// Where the y axis stands: at x = 0 when the window holds it, else at the window's left edge.
    static func yAxisValue(_ graph: ExplanationScript.Graph) -> Double {
        graph.xMin <= 0 && graph.xMax >= 0 ? 0 : graph.xMin
    }

    /// A round step for about four ticks across `span`.
    static func tickStep(for span: Double) -> Double {
        guard span > 0, span.isFinite else { return 1 }
        let raw = span / 4
        let magnitude = pow(10, floor(log10(max(raw, 1e-12))))
        let fraction = raw / magnitude
        return (fraction < 1.5 ? 1 : fraction < 3.5 ? 2 : fraction < 7.5 ? 5 : 10) * magnitude
    }

    /// The ticks' values inside `low...high`, at round steps.
    static func ticks(from low: Double, to high: Double) -> [Double] {
        let step = tickStep(for: high - low)
        var values: [Double] = []
        var value = (low / step).rounded(.up) * step
        while value <= high + 1e-9, values.count < 40 {
            values.append(abs(value) < step * 1e-6 ? 0 : value)
            value += step
        }
        return values
    }

    /// A tick's number as the student writes it: "2", "0,5" in Portuguese. In the app's own
    /// language, not the Mac's region (a Portuguese app on an English Mac still writes "0,5").
    static func tickLabel(_ value: Double, language: String? = nil) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: language ?? Bundle.main.preferredLocalizations.first ?? "en")
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// The ring round a point of the graph (its own x and y) a lesson points at, in the drawing area
    /// the axes use: centred where the plot draws that point. Nil when the point lies off the plot.
    static func ringBox(graph: ExplanationScript.Graph, yRange: ClosedRange<Double>, at point: CGPoint, size: CGSize, diameter: CGFloat = 34) -> CGRect? {
        let x = Double(point.x), y = Double(point.y)
        let xSlack = (graph.xMax - graph.xMin) * 0.02, ySlack = (yRange.upperBound - yRange.lowerBound) * 0.02
        guard x.isFinite, y.isFinite, graph.xMax > graph.xMin, yRange.upperBound > yRange.lowerBound,
              x >= graph.xMin - xSlack, x <= graph.xMax + xSlack,
              y >= yRange.lowerBound - ySlack, y <= yRange.upperBound + ySlack else { return nil }
        let center = PlotMapping(graph: graph, yRange: yRange, plot: plotRect(in: size)).point(x: x, y: y)
        // The pen's loop wobbles and overruns its start, so it is not centred on its box: the box moves
        // by the difference, so the loop as drawn is centred on the point.
        let loop = PenRing.outerBounds(of: MarkRect(x: 0, y: 0, width: Double(diameter), height: Double(diameter)))
        let dx = CGFloat(loop.x + loop.width / 2) - diameter / 2, dy = CGFloat(loop.y + loop.height / 2) - diameter / 2
        return CGRect(x: center.x - diameter / 2 - dx, y: center.y - diameter / 2 - dy, width: diameter, height: diameter)
    }

    /// Everything the ring drawn in `box` (`ringBox`) covers, its stroke included.
    static func ringBounds(_ box: CGRect) -> CGRect {
        let loop = PenRing.outerBounds(of: MarkRect(x: box.minX, y: box.minY, width: box.width, height: box.height))
        return CGRect(x: loop.x, y: loop.y, width: loop.width, height: loop.height)
    }

    /// Where a mark's label stands beside a ring round its point (`ring`, what the loop covers): at
    /// `proposed` when clear of it, else moved straight up (or down, for a label under its point) to
    /// just past the ring, so the ring never runs through its words.
    static func labelCenter(_ proposed: CGPoint, size: CGSize, point: CGPoint, clearOf ring: CGRect?, gap: CGFloat = 3) -> CGPoint {
        guard let ring else { return proposed }
        let box = CGRect(x: proposed.x - size.width / 2, y: proposed.y - size.height / 2, width: size.width, height: size.height)
        guard box.intersects(ring) else { return proposed }
        let y = proposed.y <= point.y ? ring.minY - gap - size.height / 2 : ring.maxY + gap + size.height / 2
        return CGPoint(x: proposed.x, y: y)
    }

    /// Where a mark's label stands: at `proposed`, unless its box (`size`) runs into the y axis's
    /// title (`title`), then just right of the title on the same line, so the two never overlap.
    static func labelCenter(_ proposed: CGPoint, size: CGSize, clearOf title: CGRect, gap: CGFloat = 6) -> CGPoint {
        let box = CGRect(x: proposed.x - size.width / 2, y: proposed.y - size.height / 2, width: size.width, height: size.height)
        guard box.intersects(title.insetBy(dx: -gap / 2, dy: -gap / 2)) else { return proposed }
        return CGPoint(x: title.maxX + gap + size.width / 2, y: proposed.y)
    }

    /// The y axis's title, as it stands above the y axis (`axisX`, the plot's left edge by default;
    /// an estimate of its box: 20 pt serif).
    static func yTitleBox(_ label: String, plot: CGRect, axisX: CGFloat? = nil) -> CGRect {
        let width = CGFloat(max(1, label.count)) * 10 + 4, height: CGFloat = 26
        return CGRect(x: (axisX ?? plot.minX) - width / 2, y: plot.minY - 18 - height / 2, width: width, height: height)
    }

    /// The box of a mark's label (13 pt serif), an estimate from its length.
    static func markLabelSize(_ label: String) -> CGSize {
        CGSize(width: CGFloat(label.count) * 7 + 4, height: 17)
    }

    /// Where `x` sits on the curve, in the drawing area the axes use.
    static func spotlightPoint(graph: ExplanationScript.Graph, x: Double, parameter: Double, size: CGSize) -> CGPoint? {
        guard x.isFinite, x >= graph.xMin, x <= graph.xMax else { return nil }
        let y = graph.y(at: x, parameter: parameter, expression: graph.parsed)
        guard y.isFinite else { return nil }
        return PlotMapping(graph: graph, yRange: graph.yRange, plot: plotRect(in: size)).point(x: x, y: y)
    }

    private var parameterValue: Double { session.parameterValue }

    var body: some View {
        TimelineView(.animation(paused: isDragging)) { timeline in
            // A stage snapshot is taken before a 3 s draw finishes, so it would
            // show a stub and no marks. The check draws the finished curve.
            #if DEBUG
            let finished = StageCheck.isRunning
            #else
            let finished = false
            #endif
            let elapsed = (reduceMotion || finished) ? Double.infinity : timeline.date.timeIntervalSince(startDate)
            let axesProgress = min(1, max(0, elapsed / axesDuration))
            let curveProgress = min(1, max(0, (elapsed - axesDuration) / curveDuration))
            let carElapsed = reduceMotion ? .infinity : timeline.date.timeIntervalSince(carStartDate) - axesDuration
            let carProgress = isDragging ? 1 : min(1, max(0, carElapsed / curveDuration))

            VStack(spacing: 22) {
                plot(axesProgress: axesProgress, curveProgress: curveProgress)
                if graph.showsCar {
                    road(carFraction: fraction(ofY: y(atProgress: carProgress)), moving: carProgress > 0 && carProgress < 1)
                        .frame(height: 34)
                        .opacity(axesProgress)
                }
            }
        }
        .padding(24)
        .onAppear {
            startDate = Date()
            carStartDate = startDate
        }
        .onChange(of: session.runID) {
            carStartDate = Date().addingTimeInterval(-axesDuration)
        }
    }

    private func y(at x: Double) -> Double {
        graph.y(at: x, parameter: parameterValue, expression: expression)
    }

    private func y(atProgress progress: Double) -> Double {
        y(at: graph.xMin + (graph.xMax - graph.xMin) * progress)
    }

    private func fraction(ofY y: Double) -> Double {
        (y - yRange.lowerBound) / (yRange.upperBound - yRange.lowerBound)
    }

    private func road(carFraction: Double, moving: Bool) -> some View {
        GeometryReader { geometry in
            let carWidth: CGFloat = 40
            let travel = geometry.size.width - carWidth
            ZStack(alignment: .bottomLeading) {
                Rectangle()
                    .fill(Color.white.opacity(0.85))
                    .frame(height: 1.5)
                HStack(spacing: 4) {
                    // Speed lines behind the car while it moves.
                    VStack(alignment: .trailing, spacing: 3) {
                        Capsule().frame(width: 14, height: 1.5)
                        Capsule().frame(width: 20, height: 1.5)
                        Capsule().frame(width: 10, height: 1.5)
                    }
                    .foregroundStyle(.white.opacity(0.7))
                    .opacity(moving ? 1 : 0)
                    Image(systemName: "car.side")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(.white)
                        .scaleEffect(x: -1)
                        .frame(width: carWidth)
                }
                .offset(x: travel * min(1, max(0, carFraction)) - 24, y: -3)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    private func plot(axesProgress: Double, curveProgress: Double) -> some View {
        GeometryReader { geometry in
            let plot = Self.plotRect(in: geometry.size)
            let mapping = PlotMapping(graph: graph, yRange: yRange, plot: plot)
            let curve = Curve(graph: graph, expression: expression, parameterValue: parameterValue)
            ZStack(alignment: .topLeading) {
                if let area = graph.area {
                    AreaShape(curve: curve, mapping: mapping, from: area.from, to: session.areaEnd ?? area.to)
                        .fill(Color.accentColor.opacity(0.28))
                        .opacity(curveProgress >= 1 ? 1 : 0)
                }
                AxesShape(plot: plot, xAxisY: mapping.point(x: graph.xMin, y: 0).y, yAxisX: mapping.point(x: Self.yAxisValue(graph), y: 0).x)
                    .trim(from: 0, to: axesProgress)
                    .stroke(.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                tickMarks(mapping: mapping)
                    .stroke(.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                    .opacity(axesProgress)
                tickLabels(mapping: mapping)
                    .opacity(axesProgress)
                if showsCurve {
                    CurveShape(curve: curve, xMin: graph.xMin, xMax: graph.xMax, mapping: mapping, upTo: curveProgress)
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                let ring = curveProgress >= 1 ? session.graphRing.flatMap { Self.ringBox(graph: graph, yRange: yRange, at: $0, size: geometry.size) } : nil
                marks(mapping: mapping, drawn: curveProgress >= 1 || reduceMotion, ring: ring.map(Self.ringBounds))
                if let x = spotlight, curveProgress >= (x - graph.xMin) / (graph.xMax - graph.xMin),
                   let point = Self.spotlightPoint(graph: graph, x: x, parameter: parameterValue, size: geometry.size) {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 11, height: 11)
                        .position(point)
                        .transition(.opacity)
                }
                // The point the mascot's lesson talks about, ringed where the plot draws it, once the curve is drawn.
                if let point = session.graphRing, let ring {
                    HandDrawnMark(style: .circle, rect: ring, color: .accentColor, delay: 0.1)
                        .id("\(point.x),\(point.y)")
                }
                Text(verbatim: graph.yLabel)
                    .font(.system(size: 20, design: .serif).italic())
                    .foregroundStyle(.white)
                    .position(x: mapping.point(x: Self.yAxisValue(graph), y: 0).x, y: plot.minY - 18)
                    .opacity(axesProgress)
                Text(verbatim: graph.xLabel)
                    .font(.system(size: 20, design: .serif).italic())
                    .foregroundStyle(.white)
                    .position(x: plot.maxX + 22, y: mapping.point(x: graph.xMax, y: 0).y)
                    .opacity(axesProgress)
                readout
                    .position(x: plot.minX + 80, y: plot.minY + 8)
                    .opacity(curveProgress >= 1 ? 1 : 0)
            }
            .contentShape(Rectangle())
            .gesture(drag(with: mapping), including: canDrag(curveProgress) ? .all : .subviews)
            .onHover { inside in
                if inside, canDrag(curveProgress) { NSCursor.openHand.push() } else { NSCursor.pop() }
            }
        }
    }

    private func tickMarks(mapping: PlotMapping) -> Path {
        var path = Path()
        let axisY = mapping.point(x: graph.xMin, y: 0).y
        let axisX = mapping.point(x: Self.yAxisValue(graph), y: 0).x
        for x in Self.ticks(from: graph.xMin, to: graph.xMax) {
            let at = mapping.point(x: x, y: 0)
            path.move(to: CGPoint(x: at.x, y: axisY - 4))
            path.addLine(to: CGPoint(x: at.x, y: axisY + 4))
        }
        for y in Self.ticks(from: yRange.lowerBound, to: yRange.upperBound) {
            let at = mapping.point(x: graph.xMin, y: y)
            path.move(to: CGPoint(x: axisX - 4, y: at.y))
            path.addLine(to: CGPoint(x: axisX + 4, y: at.y))
        }
        return path
    }

    /// The ticks' numbers: under the x axis, and left of the y axis (its 0 is the x axis's).
    private func tickLabels(mapping: PlotMapping) -> some View {
        let axisY = mapping.point(x: graph.xMin, y: 0).y
        let axisX = mapping.point(x: Self.yAxisValue(graph), y: 0).x
        let xs = Self.ticks(from: graph.xMin, to: graph.xMax)
        let ys = Self.ticks(from: yRange.lowerBound, to: yRange.upperBound).filter { $0 != 0 }
        return ZStack(alignment: .topLeading) {
            ForEach(xs, id: \.self) { x in
                Text(verbatim: Self.tickLabel(x))
                    .position(x: mapping.point(x: x, y: 0).x + (x == 0 && axisX > 0 ? -7 : 0), y: axisY + 13)
            }
            ForEach(ys, id: \.self) { y in
                Text(verbatim: Self.tickLabel(y))
                    .frame(width: 26, alignment: .trailing)
                    .position(x: axisX - 19, y: mapping.point(x: graph.xMin, y: y).y)
            }
        }
        .font(.system(size: 11).monospacedDigit())
        .foregroundStyle(.white.opacity(0.6))
        .allowsHitTesting(false)
    }

    private var showsCurve: Bool {
        guard let step = graph.curveStep else { return true }
        return session.graphStep >= step
    }

    /// Endpoint values, the asked level, and the crossing inside the interval.
    @ViewBuilder
    private func marks(mapping: PlotMapping, drawn: Bool, ring: CGRect?) -> some View {
        let visible = graph.marks.filter { mark in
            guard let step = mark.step else { return true }
            return step <= session.graphStep
        }
        let crossing = visible.first { $0.role == "crossing" }
        let values = visible.filter { $0.role == "value" }
        ZStack(alignment: .topLeading) {
        if let crossing {
            if abs(crossing.y) > 1e-6 {
                Path { path in
                    path.move(to: mapping.point(x: graph.xMin, y: crossing.y))
                    path.addLine(to: mapping.point(x: graph.xMax, y: crossing.y))
                }
                .stroke(Color.accentColor.opacity(0.85), style: StrokeStyle(lineWidth: 1.4, dash: [5, 4]))
            }
            if let low = values.map(\.x).min(), let high = values.map(\.x).max(), high > low {
                let y = mapping.point(x: low, y: 0).y
                let start = mapping.point(x: low, y: 0)
                let end = mapping.point(x: high, y: 0)
                Path { path in
                    path.move(to: CGPoint(x: start.x, y: y))
                    path.addLine(to: CGPoint(x: end.x, y: y))
                }
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .opacity(0.9)
            }
        }
        let title = Self.yTitleBox(graph.yLabel, plot: mapping.plot, axisX: mapping.yAxisX)
        ForEach(Array(visible.enumerated()), id: \.offset) { _, mark in
            let point = mapping.point(x: mark.x, y: mark.y)
            // A ringed point's label stands past the ring; one at the top of the plot moves aside from the y axis's title.
            let size = Self.markLabelSize(mark.label)
            let label = Self.labelCenter(
                Self.labelCenter(CGPoint(x: point.x, y: point.y - (mark.role == "crossing" ? -18 : 16)), size: size, point: point, clearOf: ring),
                size: size, clearOf: title
            )
            ZStack {
                Circle()
                    .fill(mark.role == "crossing" ? Color.accentColor : Color.white)
                    .frame(width: mark.role == "crossing" ? 11 : 8, height: mark.role == "crossing" ? 11 : 8)
                    .position(point)
                Text(verbatim: mark.label)
                    .font(.system(size: 13, design: .serif))
                    .foregroundStyle(.white)
                    .fixedSize()
                    .position(label)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(drawn ? 1 : 0)
    }

    /// The draggable value and, with an area, the integral it encloses.
    private var readout: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let name = graph.draggable {
                Text(verbatim: name + " = " + format(parameterValue))
            }
            if let area = graph.area {
                let end = session.areaEnd ?? area.to
                Text(verbatim: "∫ = " + format(graph.integral(from: area.from, to: end, parameter: parameterValue)))
            }
        }
        .font(.system(size: 17, design: .serif).italic().monospacedDigit())
        .foregroundStyle(Color.accentColor)
        .fixedSize()
    }

    private func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(abs(value) < 10 ? 2 : 1)))
    }

    private func canDrag(_ curveProgress: Double) -> Bool {
        (graph.draggableParameter != nil || graph.area?.draggableBound == true) && curveProgress >= 1
    }

    /// Near the x axis a drag moves the end of the area; elsewhere it moves
    /// the curve so it passes under the pointer, which sets the parameter.
    private func drag(with mapping: PlotMapping) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                isDragging = true
                let point = mapping.value(at: value.location)
                let nearAxis = abs(value.startLocation.y - mapping.point(x: graph.xMin, y: 0).y) < 28
                if graph.area?.draggableBound == true, nearAxis || graph.draggableParameter == nil {
                    session.setAreaEnd(min(graph.xMax, max(graph.xMin, point.x)))
                    return
                }
                // Near the start many curves pass through the same point, so
                // read the drag a little way along the x axis.
                let x = max(point.x, graph.xMin + (graph.xMax - graph.xMin) * 0.35)
                if let newValue = graph.parameterValue(through: x, y: point.y) {
                    session.setParameterValue(newValue)
                }
            }
            .onEnded { _ in
                isDragging = false
                session.replayCar()
            }
    }
}

/// Converts between graph values and points in the plot.
struct PlotMapping {
    let graph: ExplanationScript.Graph
    let yRange: ClosedRange<Double>
    let plot: CGRect

    func point(x: Double, y: Double) -> CGPoint {
        let fx = (x - graph.xMin) / (graph.xMax - graph.xMin)
        let fy = (y - yRange.lowerBound) / (yRange.upperBound - yRange.lowerBound)
        return CGPoint(x: plot.minX + plot.width * fx, y: plot.maxY - plot.height * min(1, max(0, fy)))
    }

    /// Where the y axis stands: at x = 0 when 0 lies in the interval, else at the plot's left edge.
    var yAxisX: CGFloat {
        graph.xMin <= 0 && 0 <= graph.xMax && graph.xMax > graph.xMin ? point(x: 0, y: 0).x : plot.minX
    }

    func value(at point: CGPoint) -> (x: Double, y: Double) {
        let fx = Double((point.x - plot.minX) / plot.width)
        let fy = Double((plot.maxY - point.y) / plot.height)
        return (graph.xMin + (graph.xMax - graph.xMin) * fx, yRange.lowerBound + (yRange.upperBound - yRange.lowerBound) * fy)
    }
}

/// Both axes with arrowheads, as one path so `trim` draws them in order:
/// up the y axis, then along the x axis.
struct AxesShape: Shape {
    let plot: CGRect
    let xAxisY: CGFloat
    /// The y axis: at x = 0 when the window holds it (`CurveGraphView.yAxisValue`).
    var yAxisX: CGFloat? = nil

    func path(in rect: CGRect) -> Path {
        let head: CGFloat = 7
        let axisX = yAxisX ?? plot.minX
        var path = Path()
        path.move(to: CGPoint(x: axisX, y: plot.maxY))
        path.addLine(to: CGPoint(x: axisX, y: plot.minY - 6))
        path.move(to: CGPoint(x: axisX - head * 0.7, y: plot.minY - 6 + head))
        path.addLine(to: CGPoint(x: axisX, y: plot.minY - 6))
        path.addLine(to: CGPoint(x: axisX + head * 0.7, y: plot.minY - 6 + head))
        path.move(to: CGPoint(x: plot.minX, y: xAxisY))
        path.addLine(to: CGPoint(x: plot.maxX + 14, y: xAxisY))
        path.move(to: CGPoint(x: plot.maxX + 14 - head, y: xAxisY - head * 0.7))
        path.addLine(to: CGPoint(x: plot.maxX + 14, y: xAxisY))
        path.addLine(to: CGPoint(x: plot.maxX + 14 - head, y: xAxisY + head * 0.7))
        return path
    }
}

/// y as a function of x for the current parameter value.
struct Curve {
    let graph: ExplanationScript.Graph
    let expression: Expression?
    let parameterValue: Double

    func callAsFunction(_ x: Double) -> Double {
        graph.y(at: x, parameter: parameterValue, expression: expression)
    }
}

/// The curve from xMin up to `upTo` of the domain, skipping undefined points.
struct CurveShape: Shape {
    let curve: Curve
    let xMin: Double
    let xMax: Double
    let mapping: PlotMapping
    let upTo: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard upTo > 0 else { return path }
        let samples = 160
        var drawing = false
        for index in 0...samples {
            let x = xMin + (xMax - xMin) * upTo * Double(index) / Double(samples)
            let y = curve(x)
            guard y.isFinite else {
                drawing = false
                continue
            }
            let point = mapping.point(x: x, y: y)
            if drawing { path.addLine(to: point) } else { path.move(to: point) }
            drawing = true
        }
        return path
    }
}

/// The region between the curve and the x axis, from `from` to `to`.
struct AreaShape: Shape {
    let curve: Curve
    let mapping: PlotMapping
    let from: Double
    let to: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let low = min(from, to), high = max(from, to)
        guard high > low else { return path }
        let samples = 100
        path.move(to: mapping.point(x: low, y: 0))
        for index in 0...samples {
            let x = low + (high - low) * Double(index) / Double(samples)
            let y = curve(x)
            path.addLine(to: mapping.point(x: x, y: y.isFinite ? y : 0))
        }
        path.addLine(to: mapping.point(x: high, y: 0))
        path.closeSubpath()
        return path
    }
}
