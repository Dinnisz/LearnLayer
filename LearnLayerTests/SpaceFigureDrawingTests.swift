import Foundation
import Testing
@testable import LearnLayer

/// The 4.1 figure as the live reply sent it: D, H and G of the box
/// [ABCDEFGH], the line DH and the plane through G perpendicular to it.
@Suite @MainActor
struct SpaceFigureDrawingTests {
    private let figure = SpaceFigure(
        points: [
            .init(name: "D", x: 3, y: 0, z: 4),
            .init(name: "H", x: 6, y: 9, z: 4),
            .init(name: "G", x: 6, y: 9, z: 0),
        ],
        edges: nil,
        line: .init(name: nil, point: [2, -3, 4], direction: [1, 3, 0], through: ["D", "H"], step: nil),
        plane: .init(name: nil, normal: [1, 3, 0], point: [6, 9, 0], through: ["G"], step: nil)
    )

    /// The stage's full-size figure, its 480-point one, and smaller still.
    private static let frames: [SpaceFigure.Frame] = [
        .view(width: 420, height: 365), .view(width: 190, height: 165), .view(width: 175, height: 152),
    ]

    /// A name's size as SF Pro sets it, near enough: 0.62 em a letter, 1.2 em a line.
    private static func measure(_ frame: SpaceFigure.Frame) -> (String, SpaceFigure.Drawing.NameRole) -> (width: Double, height: Double) {
        { string, role in
            let size = frame.textSize * (role == .origin ? 0.86 : 1)
            return (Double(string.count) * 0.62 * size + 1, 1.2 * size)
        }
    }

    @Test func everyVertexIsNamedBesideItsDotOnce() throws {
        let checked = try #require(figure.validated())
        for frame in Self.frames {
            let drawing = checked.drawing(yaw: SpaceFigure.stillYaw, pitch: SpaceFigure.stillPitch, in: frame, measure: Self.measure(frame))
            #expect(drawing.dots.map(\.name).sorted() == ["A", "B", "C", "D", "E", "F", "G", "H"])
            for name in ["A", "B", "C", "D", "E", "F", "G", "H"] {
                let named = drawing.names.filter { $0.text == name }
                #expect(named.count == 1, "\(name) is named \(named.count) times")
                guard let box = named.first?.box, let dot = drawing.dot(name) else { continue }
                #expect(box.distance(to: dot) <= frame.textSize, "\(name) is \(box.distance(to: dot)) from its dot")
            }
            #expect(drawing.names.filter { $0.text == "O" }.count == 1)
            #expect(drawing.name("DH") != nil)
        }
    }

    /// As the stage opens it, no name covers another, a dot or any line.
    @Test func noNameCoversAnotherADotOrALine() throws {
        let checked = try #require(figure.validated())
        for frame in Self.frames {
            let drawing = checked.drawing(yaw: SpaceFigure.stillYaw, pitch: SpaceFigure.stillPitch, in: frame, measure: Self.measure(frame))
            Self.expectClear(drawing, frame: frame, turn: "the still turn")
        }
    }

    /// Wherever the student turns it, a name keeps by its dot and clear of
    /// the others, the dots, the edges and the line; it may cross an axis or
    /// the plane's outline rather than stray from its dot.
    @Test func everyNameStaysByItsDotAndClearAtAnyTurn() throws {
        let checked = try #require(figure.validated())
        for frame in Self.frames {
            for yaw in stride(from: 0.05, through: 0.95, by: 0.1) {
                for pitch in stride(from: 0.12, through: 0.75, by: 0.09) {
                    let drawing = checked.drawing(yaw: yaw, pitch: pitch, in: frame, measure: Self.measure(frame))
                    let turn = "yaw \(yaw), pitch \(pitch), width \(frame.width)"
                    Self.expectClear(drawing, frame: frame, turn: turn, crossing: [.axis, .plane, .frame])
                    for dot in drawing.dots {
                        guard let box = drawing.name(dot.name)?.box else { continue }
                        #expect(box.distance(to: dot.at) <= 2 * frame.textSize, "\(dot.name) strays from its dot at \(turn)")
                    }
                }
            }
        }
    }

    @Test func theOriginIsNamedBesideA() throws {
        let checked = try #require(figure.validated())
        for frame in Self.frames {
            let drawing = checked.drawing(yaw: SpaceFigure.stillYaw, pitch: SpaceFigure.stillPitch, in: frame, measure: Self.measure(frame))
            let origin = try #require(drawing.name("O"))
            let a = try #require(drawing.dot("A"))
            #expect(origin.box.distance(to: a) <= frame.textSize * 1.5)
            for dot in drawing.dots where dot.name != "A" {
                #expect(origin.box.distance(to: dot.at) > origin.box.distance(to: a), "O is nearer \(dot.name) than A")
            }
        }
    }

    /// The line runs a little past D and H, and stops before it would seem to
    /// pass through B, a corner it misses.
    @Test func theLineStopsShortOfACornerItMisses() throws {
        let checked = try #require(figure.validated())
        for frame in Self.frames {
            let drawing = checked.drawing(yaw: SpaceFigure.stillYaw, pitch: SpaceFigure.stillPitch, in: frame, measure: Self.measure(frame))
            let line = try #require(drawing.strokes.first { $0.role == .line })
            let d = try #require(drawing.dot("D")), h = try #require(drawing.dot("H"))
            #expect(Self.distance(from: d, to: line) < 0.5)
            #expect(Self.distance(from: h, to: line) < 0.5)
            for dot in drawing.dots where !["D", "H"].contains(dot.name) {
                #expect(Self.distance(from: dot.at, to: line) >= frame.textSize, "the line runs into \(dot.name)")
            }
            // Past both ends, so it reads as a line.
            let length = Self.length(line.from, line.to)
            #expect(length > Self.length(d, h) + 4)
        }
    }

    @Test func everyLabelledVertexLiesOnThreeEdges() throws {
        let checked = try #require(figure.validated())
        let frame = SpaceFigure.Frame(width: 10, height: 6, yUp: true, textSize: 14.0 / 46)
        let drawing = checked.drawing(yaw: SpaceFigure.stillYaw, pitch: SpaceFigure.stillPitch, in: frame, measure: Self.measure(frame))
        let edges = drawing.strokes.filter { $0.role == .edge || $0.role == .frame }
        for name in ["A", "B", "C", "D", "E", "F", "G", "H"] {
            let dot = try #require(drawing.dot(name))
            let incident = edges.filter { Self.distance(from: dot, to: $0) < 0.28 }.count
            #expect(incident >= 3, "\(name) lies on \(incident) edges, expected at least 3")
        }
    }

    @Test func cabinetCubeDashesThreeEdgesAtOneVertex() throws {
        let points: [SpaceFigure.Vertex] = [
            .init(name: "A", x: 0, y: 0, z: 0), .init(name: "B", x: 1, y: 0, z: 0),
            .init(name: "C", x: 1, y: 1, z: 0), .init(name: "D", x: 0, y: 1, z: 0),
            .init(name: "E", x: 0, y: 0, z: 1), .init(name: "F", x: 1, y: 0, z: 1),
            .init(name: "G", x: 1, y: 1, z: 1), .init(name: "H", x: 0, y: 1, z: 1),
        ]
        let figure = SpaceFigure(points: points, edges: nil, line: nil, plane: nil)
        let frame = SpaceFigure.Frame(width: 10, height: 6, yUp: true, textSize: 14.0 / 46)
        let drawing = figure.drawing(yaw: SpaceFigure.stillYaw, pitch: SpaceFigure.stillPitch, in: frame, measure: Self.measure(frame))
        let dashed = drawing.strokes.filter { $0.role == .frame && $0.dashed }
        #expect(dashed.count == 3)
        var hits: [String: Int] = [:]
        for stroke in dashed {
            for key in [Self.pointKey(stroke.from), Self.pointKey(stroke.to)] {
                hits[key, default: 0] += 1
            }
        }
        #expect(hits.values.contains(3))
    }

    private static func pointKey(_ point: SpaceFigure.Drawing.Point) -> String {
        String(format: "%.2f,%.2f", point.x, point.y)
    }

    @Test func theExam41ProjectionDashesThreeHiddenEdges() throws {
        let checked = try #require(figure.validated())
        let illustration = try #require(checked.projectedIllustration(title: "4.1"))
        let dashed = illustration.elements.filter { $0.kind == .line && $0.dashed == true }
        #expect(dashed.count == 3)
    }

    @Test func theStillPictureDrawsTheLayoutAsLaidOut() throws {
        let drawing = try #require(figure.stillDrawing())
        let illustration = try #require(figure.projectedIllustration(title: "4.1"))
        let labels = illustration.elements.filter { $0.kind == .label }
        #expect(labels.count == drawing.names.count)
        for name in drawing.names {
            let label = try #require(labels.first { $0.text == name.text })
            #expect(label.anchor == "center")
            #expect(abs((Double(label.x ?? "") ?? .nan) - name.box.midX) < 1e-3)
            #expect(abs((Double(label.y ?? "") ?? .nan) - name.box.midY) < 1e-3)
        }
        // The points carry no text of their own: their names are the labels.
        #expect(illustration.elements.filter { $0.kind == .point }.allSatisfy { $0.text == nil })
        #expect(illustration.elements.filter { $0.kind == .point }.count == 8)
        Self.expectClear(drawing, frame: .init(width: 10, height: 6, yUp: true, textSize: 14.0 / 46), turn: "still")
    }

    // MARK: Helpers

    /// Every name inside the picture, covering no other name, no dot and no
    /// stroke but those in `crossing`.
    private static func expectClear(
        _ drawing: SpaceFigure.Drawing, frame: SpaceFigure.Frame, turn: String, crossing: Set<SpaceFigure.Drawing.Role> = []
    ) {
        let dotSize = 0.5 * frame.textSize
        for (index, name) in drawing.names.enumerated() {
            #expect(name.box.minX >= 0 && name.box.maxX <= frame.width && name.box.minY >= 0 && name.box.maxY <= frame.height,
                    "\(name.text) is cut off at \(turn)")
            for other in drawing.names[(index + 1)...] {
                #expect(!name.box.intersects(other.box), "\(name.text) overlaps \(other.text) at \(turn)")
            }
            for dot in drawing.dots where dot.name != name.text {
                let square = LabelPlacer.Rect(centreX: dot.at.x, centreY: dot.at.y, width: dotSize, height: dotSize)
                #expect(!name.box.intersects(square), "\(name.text) covers \(dot.name) at \(turn)")
            }
            let struck = drawing.strokes.filter { !crossing.contains($0.role) && name.box.crosses($0.from, $0.to) }
            #expect(struck.isEmpty, "\(name.text) is struck by \(struck.map(\.role)) at \(turn)")
        }
    }

    private static func distance(from p: LabelPlacer.Point, to stroke: SpaceFigure.Drawing.Stroke) -> Double {
        let dx = stroke.to.x - stroke.from.x, dy = stroke.to.y - stroke.from.y
        let t = max(0, min(1, ((p.x - stroke.from.x) * dx + (p.y - stroke.from.y) * dy) / max(dx * dx + dy * dy, 1e-12)))
        return length(p, (x: stroke.from.x + dx * t, y: stroke.from.y + dy * t))
    }

    private static func length(_ a: LabelPlacer.Point, _ b: LabelPlacer.Point) -> Double {
        ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }
}
