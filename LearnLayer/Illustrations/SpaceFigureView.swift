//
//  SpaceFigureView.swift
//  LearnLayer
//

import SwiftUI

/// The figure drawn in perspective-free 3D (orthographic, as textbooks draw
/// Oxyz: x towards the reader, y right, z up). Dragging turns it within
/// limits; the line and plane come with the step that brings them in.
struct SpaceFigureView: View {
    let figure: SpaceFigure
    /// The step reached; Int.max shows everything.
    var step = Int.max

    /// Turn about z and tilt, in radians. Open enough that a face isn't drawn edge-on.
    @State private var yaw = SpaceFigure.stillYaw
    @State private var pitch = SpaceFigure.stillPitch
    @State private var dragStart: (yaw: Double, pitch: Double)?

    private static let yawRange = 0.05...0.95
    private static let pitchRange = 0.12...0.75

    var body: some View {
        Canvas { context, size in
            draw(in: &context, size: size)
        }
        .aspectRatio(1.15, contentMode: .fit)
        .frame(maxWidth: 520)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { drag in
                    let start = dragStart ?? (yaw, pitch)
                    dragStart = start
                    yaw = min(Self.yawRange.upperBound, max(Self.yawRange.lowerBound, start.yaw - drag.translation.width / 250))
                    pitch = min(Self.pitchRange.upperBound, max(Self.pitchRange.lowerBound, start.pitch + drag.translation.height / 250))
                }
                .onEnded { _ in dragStart = nil }
        )
        .help(Text("Drag to turn the figure"))
    }

    /// A name's font size: 14 pt in a full-size figure, smaller in a small
    /// one so the names keep their proportion to the box.
    static func textSize(width: Double) -> Double { min(14, max(10, width * 0.034)) }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let textSize = Self.textSize(width: Double(size.width))
        let muted = Color.white.opacity(0.4), soft = Color.white.opacity(0.75)
        func resolved(_ string: String, _ role: SpaceFigure.Drawing.NameRole) -> GraphicsContext.ResolvedText {
            let style: (font: Font, color: Color) = switch role {
            case .axis: (.system(size: textSize), muted)
            case .vertex: (.system(size: textSize, weight: .medium), .white)
            case .line, .plane: (.system(size: textSize * 0.93, weight: .semibold), .accentColor)
            case .origin: (.system(size: textSize * 0.86), muted)
            }
            return context.resolve(Text(verbatim: string).font(style.font).foregroundColor(style.color))
        }
        let frame = SpaceFigure.Frame(width: Double(size.width), height: Double(size.height), yUp: false, textSize: textSize)
        let drawing = figure.drawing(yaw: yaw, pitch: pitch, in: frame, step: step) { string, role in
            let measured = resolved(string, role).measure(in: CGSize(width: 400, height: 100))
            return (Double(measured.width), Double(measured.height))
        }
        func point(_ p: LabelPlacer.Point) -> CGPoint { CGPoint(x: p.x, y: p.y) }

        if drawing.section.count >= 3 {
            var path = Path()
            path.addLines(drawing.section.map(point))
            path.closeSubpath()
            context.fill(path, with: .color(Color.accentColor.opacity(0.16)))
        }
        for stroke in drawing.strokes {
            var path = Path()
            path.move(to: point(stroke.from))
            path.addLine(to: point(stroke.to))
            switch stroke.role {
            case .axis:
                context.stroke(path, with: .color(muted), lineWidth: 1.2)
                arrowhead(from: point(stroke.from), to: point(stroke.to), color: muted, in: &context)
            case .frame: context.stroke(path, with: .color(muted), lineWidth: 1)
            case .plane: context.stroke(path, with: .color(Color.accentColor.opacity(0.5)), lineWidth: 1)
            case .edge: context.stroke(path, with: .color(soft), lineWidth: 1.3)
            case .line: context.stroke(path, with: .color(.accentColor), lineWidth: 2)
            }
        }
        for dot in drawing.dots {
            context.fill(Path(ellipseIn: CGRect(x: dot.at.x - 3, y: dot.at.y - 3, width: 6, height: 6)), with: .color(.white))
        }
        for name in drawing.names {
            let box = CGRect(x: name.box.minX, y: name.box.minY, width: name.box.width, height: name.box.height)
            context.draw(resolved(name.text, name.role), in: box)
        }
    }

    private func arrowhead(from a: CGPoint, to b: CGPoint, color: Color, in context: inout GraphicsContext) {
        let angle = atan2(b.y - a.y, b.x - a.x)
        var head = Path()
        head.move(to: b)
        head.addLine(to: CGPoint(x: b.x - 8 * cos(angle - 0.4), y: b.y - 8 * sin(angle - 0.4)))
        head.move(to: b)
        head.addLine(to: CGPoint(x: b.x - 8 * cos(angle + 0.4), y: b.y - 8 * sin(angle + 0.4)))
        context.stroke(head, with: .color(color), lineWidth: 1.2)
    }
}
