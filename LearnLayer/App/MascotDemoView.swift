//
//  MascotDemoView.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import SwiftUI

/// The exercise pass: the mascot rests in the corner, glides to a solution line,
/// becomes a pen, underlines the formula, circles one symbol, becomes an orb and
/// goes home. Launch with `-mascotDemo`.
///
/// Still frames, one PNG per beat, then the process exits:
/// `LearnLayer -mascotDemo -mascotDemoDir /tmp/mascot-frames`
/// prints `frames: /tmp/mascot-frames`.
struct MascotDemoView: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate
            let phase = elapsed.truncatingRemainder(dividingBy: MascotPreview.duration)
            ZStack {
                Color.black.ignoresSafeArea()
                MascotPreviewScene(time: phase < 0 ? phase + MascotPreview.duration : phase)
            }
        }
    }
}

/// One instant of the pass. `time` is seconds from the start, so a still renderer
/// can ask for any beat without waiting on the clock.
struct MascotPreviewScene: View {
    var time: Double

    var body: some View {
        let sample = MascotPreview.sample(at: time)
        ZStack(alignment: .topLeading) {
            Color.black
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .padding(28)
            Text(verbatim: MascotPreview.caption(for: sample.beat))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))
                .position(x: MascotPreview.stageWidth / 2, y: 36)
            formula(sample)
            if sample.highlight == .underlineFormula {
                stroke(MascotPreview.underlinePath, progress: sample.stroke)
            }
            if sample.highlight == .circleSymbol {
                HandDrawnCircle()
                    .trim(from: 0, to: sample.stroke)
                    .stroke(
                        Color.accentColor,
                        style: StrokeStyle(lineWidth: PenRing.lineWidth, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: MascotPreview.symbolRect.width, height: MascotPreview.symbolRect.height)
                    .position(x: MascotPreview.symbolRect.x + MascotPreview.symbolRect.width / 2,
                              y: MascotPreview.symbolRect.y + MascotPreview.symbolRect.height / 2)
            }
            trail(sample.trail)
            VoiceMascotView(frame: mascotFrame(sample), isVisible: true, blend: sample.morph)
                .position(x: sample.center.x, y: sample.center.y)
        }
        .frame(width: MascotPreview.stageWidth, height: MascotPreview.stageHeight)
    }

    private func formula(_ sample: MascotPreview.FrameSample) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(MascotPreview.glyphs.enumerated()), id: \.offset) { _, glyph in
                Text(verbatim: glyph.text)
                    .font(.system(size: 26, weight: .medium, design: .serif))
                    .foregroundStyle(glyph.circled && sample.symbolBlue ? Color.accentColor : Color.white)
                    .position(x: glyph.rect.x + glyph.rect.width / 2, y: glyph.rect.y + glyph.rect.height / 2)
            }
        }
        .frame(width: MascotPreview.stageWidth, height: MascotPreview.stageHeight)
    }

    private func stroke(_ points: [MascotPoint], progress: Double) -> some View {
        PreviewStroke(points: points)
            .trim(from: 0, to: progress)
            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: PenRing.lineWidth, lineCap: .round, lineJoin: .round))
            .frame(width: MascotPreview.stageWidth, height: MascotPreview.stageHeight)
    }

    private func trail(_ points: [MascotPoint]) -> some View {
        Canvas { context, _ in
            context.addFilter(.blur(radius: 5))
            for (index, point) in points.enumerated() {
                let life = Double(index + 1) / Double(max(points.count, 1))
                let radius = CGFloat(VoiceMascot.size / 2 * (0.3 + 0.45 * life))
                let rect = CGRect(
                    x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2
                )
                context.fill(Path(ellipseIn: rect), with: .color(Color.accentColor.opacity(0.18 * life * life)))
            }
        }
        .frame(width: MascotPreview.stageWidth, height: MascotPreview.stageHeight)
        .allowsHitTesting(false)
    }

    private func mascotFrame(_ sample: MascotPreview.FrameSample) -> MascotFrame {
        let resting = sample.shape == .orb && (sample.beat == .rest || sample.beat == .returnHome)
        return VoiceMascot.demoFrame(
            presence: resting ? .idle : .speaking,
            expression: resting ? .happy : .focused,
            transient: nil,
            aim: resting ? .rest : .mark(0),
            level: resting ? 0.25 : 0.45,
            writing: sample.beat == .underline || sample.beat == .circle,
            shape: sample.shape
        )
    }
}

private struct PreviewStroke: Shape {
    var points: [MascotPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (index, point) in points.enumerated() {
            let location = CGPoint(x: point.x, y: point.y)
            if index == 0 { path.move(to: location) } else { path.addLine(to: location) }
        }
        return path
    }
}

enum MascotDemo {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-mascotDemo") }

    /// The directory after `-mascotDemoDir`, where `MascotPreview.stills` are written.
    static var frameDirectory: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-mascotDemoDir"), index + 1 < arguments.count else { return nil }
        let path = arguments[index + 1]
        return path.isEmpty ? nil : path
    }

    /// Writes one PNG per beat. Returns false when a frame could not be encoded.
    @MainActor
    @discardableResult
    static func renderFrames(to directory: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            fputs("mascotDemo: \(error)\n", stderr)
            return false
        }
        var wrote = true
        for still in MascotPreview.stills {
            let url = directory.appendingPathComponent(still.name).appendingPathExtension("png")
            let scene = MascotPreviewScene(time: still.time)
                .frame(width: MascotPreview.stageWidth, height: MascotPreview.stageHeight)
            let renderer = ImageRenderer(content: scene)
            renderer.scale = 2
            guard let image = renderer.cgImage,
                  let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
                fputs("mascotDemo: no image \(url.lastPathComponent)\n", stderr)
                wrote = false
                continue
            }
            do {
                try data.write(to: url)
            } catch {
                fputs("mascotDemo: \(error)\n", stderr)
                wrote = false
            }
        }
        return wrote
    }
}
#endif
