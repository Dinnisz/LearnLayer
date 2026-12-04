//
//  VectorFigure.swift
//  LearnLayer
//

import AppKit
import PDFKit

/// A figure lifted from a PDF page as what it is made of: paths, fills and words, in the
/// page's own points (y up). The app redraws it in its own ink, so a circuit or a graph is
/// as crisp as the PDF and has no white plate. Nothing is sent anywhere.
nonisolated struct VectorFigure: @unchecked Sendable {
    struct Color: Equatable { var r: CGFloat, g: CGFloat, b: CGFloat }

    struct Shape {
        var path: CGPath
        var stroke: Color?
        var fill: Color?
        var lineWidth: CGFloat
        var cap: CGLineCap
        var join: CGLineJoin
        var dash: [CGFloat]
        var dashPhase: CGFloat
        var evenOdd: Bool
        /// Where the path is on the page, with its line's width.
        var bounds: CGRect
        var curved: Bool
        /// The text run a glyph belongs to (nil for a drawn path).
        var run: Int? = nil

        /// Paper-coloured paint draws nothing on the app's ground.
        var isInvisible: Bool {
            func light(_ c: Color?) -> Bool { c.map { 0.299 * $0.r + 0.587 * $0.g + 0.114 * $0.b > 0.93 && max($0.r, $0.g, $0.b) - min($0.r, $0.g, $0.b) < 0.15 } ?? true }
            return light(stroke) && light(fill)
        }
    }

    /// A shown string: its text and where it is on the page.
    struct Run {
        var text: String
        var rect: CGRect
        /// How many glyphs it has (its text may be empty when the font has no readable encoding).
        var glyphs: Int = 0
        /// Glyphs drawn whose character the text layer loses: the font maps them to Private Use codes
        /// (a Symbol-font µ is U+F06D), which PDFKit's text leaves out.
        var unmapped: Int = 0
    }

    enum Kind: String { case table, graph, diagram }

    /// Paths and glyph outlines, in painting order.
    var shapes: [Shape]
    /// The labels the figure carries (their glyphs are among `shapes`).
    var labels: [Run]
    /// Page area the figure was lifted from.
    var region: CGRect
    /// Share of the region covered by raster images (0 when it is all vector).
    var rasterShare: CGFloat
    /// Text the page shows that can't be redrawn (a font with no outlines to read).
    var unreadableWords: Int

    /// The ink's own box (shapes and words), which the figure is cropped to.
    var bounds: CGRect {
        var box = CGRect.null
        for shape in shapes { box = box.union(shape.bounds) }
        return box
    }

    /// Worth drawing natively: a drawing in the region, not a picture of one.
    var isDrawable: Bool {
        let marks = shapes.filter { $0.run == nil }.count
        guard marks >= 3, rasterShare < 0.15 else { return false }
        // Coloured strokes in numbers are a student's pen on the page, where the colour is the meaning: keep the picture.
        let pen = shapes.filter { $0.run == nil && ($0.stroke.map(Self.isAccent) ?? false) }.count
        if marks >= 20, pen * 4 >= marks { return false }
        let text = labels.count + unreadableWords
        if text > 0, Double(unreadableWords) / Double(text) > 0.3 { return false }
        let box = bounds
        return !box.isNull && box.width > 8 && box.height > 8
    }

    var kind: Kind {
        let segments = shapes.filter { $0.run == nil && ($0.stroke != nil || $0.fill != nil) }
        let horizontal = segments.filter { $0.bounds.height < 2.5 && $0.bounds.width > 20 }
        let vertical = segments.filter { $0.bounds.width < 2.5 && $0.bounds.height > 20 }
        if horizontal.count >= 2, vertical.count >= 2 { return .table }
        if horizontal.count >= 1, vertical.count >= 1, shapes.contains(where: \.curved) || shapes.count > 12 { return .graph }
        return .diagram
    }

    // MARK: Drawing

    struct Theme {
        var ink: NSColor = .white
        var accent: NSColor = .systemBlue
        var fontName = "STIXTwoText"
        /// The few hues a coloured mark can keep (red, orange, green, blue, purple): colour that means something
        /// on the page (a wire, a curve, a pen) stays distinguishable without leaving the system's palette.
        var red: NSColor = .systemRed
        var orange: NSColor = .systemOrange
        var green: NSColor = .systemGreen
        var purple: NSColor = .systemPurple

        /// The palette colour nearest in hue to a saturated PDF colour.
        func tint(for color: VectorFigure.Color) -> NSColor {
            let source = NSColor(srgbRed: color.r, green: color.g, blue: color.b, alpha: 1)
            var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
            source.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
            let degrees = hue * 360
            switch degrees {
            case ..<18, 335...: return red
            case ..<70: return orange
            case ..<170: return green
            case ..<255: return accent
            default: return purple
            }
        }
    }

    /// The size the figure has when drawn at `scale` points per page point.
    func size(scale: CGFloat) -> CGSize {
        let box = bounds
        return CGSize(width: box.width * scale, height: box.height * scale)
    }

    /// Draws into `rect` of a flipped (top-left origin) context, uniformly scaled to fit and
    /// centred. Colours are mapped onto the theme: dark ink becomes the ink, anything saturated the
    /// a hue of the small palette, light fills (paper) nothing.
    func draw(in rect: CGRect, context: CGContext, theme: Theme = Theme()) {
        let box = bounds
        guard !box.isNull, box.width > 0, box.height > 0 else { return }
        let scale = min(rect.width / box.width, rect.height / box.height)
        let originX = rect.minX + (rect.width - box.width * scale) / 2
        let originY = rect.minY + (rect.height - box.height * scale) / 2
        // Page points (y up) to flipped context points.
        let place = CGAffineTransform(a: scale, b: 0, c: 0, d: -scale, tx: originX - box.minX * scale, ty: originY + box.maxY * scale)
        let area = max(region.width * region.height, 1)

        context.saveGState()
        context.setLineCap(.round)
        for shape in shapes {
            if shape.run != nil {
                // A glyph: always ink, whatever the page printed it in (apart from light-on-dark, which is the paper's).
                guard let fill = shape.fill, Self.paint(fill, filled: false, share: 0, theme: theme) != nil else { continue }
                var transform = place
                guard let path = shape.path.copy(using: &transform) else { continue }
                context.addPath(path)
                context.setFillColor((Self.isAccent(fill) ? theme.tint(for: fill) : theme.ink).cgColor)
                context.fillPath()
                continue
            }
            var transform = place
            guard let path = shape.path.copy(using: &transform) else { continue }
            let shapeArea = shape.bounds.width * shape.bounds.height
            if let fill = shape.fill, let paint = Self.paint(fill, filled: true, share: shapeArea / area, theme: theme) {
                context.addPath(path)
                context.setFillColor(paint.cgColor)
                context.fillPath(using: shape.evenOdd ? .evenOdd : .winding)
            }
            if let stroke = shape.stroke, let paint = Self.paint(stroke, filled: false, share: 0, theme: theme) {
                context.addPath(path)
                context.setStrokeColor(paint.cgColor)
                context.setLineWidth(max(0.9, shape.lineWidth * scale))
                context.setLineCap(shape.cap)
                context.setLineJoin(shape.join)
                context.setLineDash(phase: shape.dashPhase * scale, lengths: shape.dash.map { $0 * scale })
                context.strokePath()
            }
        }
        context.restoreGState()
    }

    /// The theme's colour for a PDF colour, or nil where the paper's colour would have been
    /// (the app draws no background).
    static func paint(_ color: Color, filled: Bool, share: CGFloat, theme: Theme) -> NSColor? {
        let luminance = 0.299 * color.r + 0.587 * color.g + 0.114 * color.b
        let saturation = max(color.r, color.g, color.b) - min(color.r, color.g, color.b)
        if luminance > 0.93, saturation < 0.15 { return nil }
        if saturation > 0.35 { return theme.tint(for: color).withAlphaComponent(filled ? 0.28 : 1) }
        if filled {
            // Small solid marks (arrowheads, junction dots) are ink; big areas only a tint.
            if luminance < 0.35 { return theme.ink.withAlphaComponent(share < 0.04 ? 1 : 0.16) }
            return theme.ink.withAlphaComponent(0.12)
        }
        return theme.ink.withAlphaComponent(luminance < 0.4 ? 1 : 0.5)
    }

    static func isAccent(_ color: Color) -> Bool {
        max(color.r, color.g, color.b) - min(color.r, color.g, color.b) > 0.35
    }
}

// MARK: - Reading a page

/// Every path a page draws, read once from its content stream; the figure of any region of the
/// page is then a filter of these. Text is not read here (PDFKit knows its characters).
nonisolated final class VectorPage: @unchecked Sendable {
    fileprivate(set) var shapes: [VectorFigure.Shape] = []
    fileprivate(set) var images: [CGRect] = []
    /// Shadings and inline images: drawn by the page but not redrawable.
    fileprivate(set) var unsupported: [CGRect] = []
    fileprivate(set) var runs: [VectorFigure.Run] = []
    /// Where text was shown that no outline could be had for.
    fileprivate(set) var unrenderedText: [CGPoint] = []
    /// Where a simple font with no ToUnicode map showed a control code (0x00–0x1F): T1-encoded TeX fonts put the
    /// ligatures there (0x1C fi, 0x1D fl…), and the text layer drops them without a trace («superciais»).
    /// Recorded whether or not the glyph has an outline (a Type 3 glyph may have none).
    fileprivate(set) var lostGlyphs: [CGPoint] = []
    let isRotated: Bool
    private let page: PDFPage

    init?(page: PDFPage) {
        guard let reference = page.pageRef else { return nil }
        self.page = page
        isRotated = page.rotation != 0
        let reader = ContentReader(owner: self)
        reader.scan(page: reference)
    }

    private nonisolated(unsafe) static let cache = NSMapTable<PDFPage, VectorPage>(keyOptions: .weakMemory, valueOptions: .strongMemory)

    static func of(_ page: PDFPage) -> VectorPage? {
        if let cached = cache.object(forKey: page) { return cached }
        guard let made = VectorPage(page: page) else { return nil }
        cache.setObject(made, forKey: page)
        return made
    }

    /// The figure in `region` (page points, y up): what is drawn inside it, its text as glyphs, and how much
    /// of it is a picture instead. Nil when the page can't be read as vectors (rotated).
    func figure(in region: CGRect) -> VectorFigure? {
        guard !isRotated, !region.isNull, region.width > 4, region.height > 4 else { return nil }
        // The box the Mac found around a figure can fall short of it (a label, a part of the circuit past the
        // edge): paths that touch it belong to the figure, and the box grows to hold them. Rules and fills that
        // are much bigger than the box are the page's (a border, the paper), not the figure's.
        var grown = region
        var taken = Set<Int>()
        let limit = CGSize(width: max(region.width * 2, region.width + 120), height: max(region.height * 2, region.height + 100))
        func growToTouching() {
            for _ in 0..<4 {
                var changed = false
                let reach = grown.insetBy(dx: -4, dy: -4)
                for (index, shape) in shapes.enumerated() where shape.run == nil && !taken.contains(index) && !shape.isInvisible {
                    let box = shape.bounds
                    guard box.intersects(reach), box.width <= limit.width, box.height <= limit.height else { continue }
                    let union = grown.union(box)
                    guard union.width <= limit.width, union.height <= limit.height else { continue }
                    taken.insert(index)
                    if union != grown { grown = union; changed = true }
                }
                if !changed { break }
            }
        }
        growToTouching()
        let loose = grown.insetBy(dx: -4, dy: -4)
        // A run of words that reads as a sentence is the statement (shown as text), not a label.
        // Labels sit on or beside the drawing; a word further out is the statement's (the end of a line, say).
        var drawing = CGRect.null
        for index in taken { drawing = drawing.union(shapes[index].bounds) }
        // A group heading ("Secção II") printed just under a drawing is not one of its labels: taking it would grow
        // the figure across the heading into what follows it (the marks table of the next section).
        // Nor is anything on its far side: a cell of that table is not a name beside the drawing.
        func isHeading(_ index: Int) -> Bool {
            let rect = runs[index].rect
            return headingRects.contains { heading in
                if heading.insetBy(dx: -2, dy: -2).contains(CGPoint(x: rect.midX, y: rect.midY)) { return true }
                guard !drawing.isNull else { return false }
                return (heading.maxY <= drawing.minY + 1 && heading.minY >= rect.maxY - 1)
                    || (heading.minY >= drawing.maxY - 1 && heading.maxY <= rect.minY + 1)
            }
        }
        func isShortLabel(_ run: VectorFigure.Run) -> Bool {
            run.glyphs > 0 && run.glyphs <= 10 && run.text.split(separator: " ").count <= 2
        }
        // A short run that is only a piece of a longer line of text ("a)", "val]" at the start of a statement
        // line) is that line's, however close it sits to the drawing.
        func isPartOfTextRow(_ start: Int) -> Bool {
            var row: Set<Int> = [start]
            var glyphs = runs[start].glyphs
            var frontier = [start]
            while let current = frontier.popLast(), glyphs <= 14 {
                let a = runs[current].rect
                for other in runs.indices where !row.contains(other) {
                    let b = runs[other].rect
                    guard abs(a.midY - b.midY) < 0.5 * max(a.height, b.height), max(b.minX - a.maxX, a.minX - b.maxX) < 1.2 * max(a.height, b.height) else { continue }
                    row.insert(other); glyphs += runs[other].glyphs; frontier.append(other)
                }
            }
            return glyphs > 14
        }
        var inside = runs.indices.filter { index in
            let rect = runs[index].rect
            guard !isHeading(index), loose.contains(CGPoint(x: rect.midX, y: rect.midY)) else { return false }
            return drawing.isNull || rect.intersects(drawing.insetBy(dx: -(2.2 * rect.height + 4), dy: -(2.2 * rect.height + 4)))
        }
        // The Mac's box can stop short of a terminal name or a value at the edge ("a", "b", "2 kΩ", its Ω a run
        // of its own): a short label touching the drawing, or a label already kept, belongs to the figure.
        var legendRuns = Set<Int>()
        if !drawing.isNull {
            var have = Set(inside)
            // A word set glyph by glyph ("Estado") joins one letter at a time, from the drawing outwards.
            var grew = true
            while grew {
                grew = false
                for index in runs.indices where !have.contains(index) && isShortLabel(runs[index]) && !isHeading(index) {
                    let rect = runs[index].rect
                    // A name may sit a little further out when it is beside the drawing (a signal name left of its waveform);
                    // one above or below it, or of two words, is the statement's. Beside means level with the drawing:
                    // a part's label under it and to the left ("(a)", "(b)" below the figure) is not a name of it.
                    let level = rect.midY >= drawing.minY - rect.height && rect.midY <= drawing.maxY + rect.height
                    let beside = level && (rect.maxX <= drawing.minX || rect.minX >= drawing.maxX)
                    let name = beside && !runs[index].text.contains(" ")
                    let reachX = (name ? 2.5 : 1.2) * rect.height + 4, reachY = (name ? 4.5 : 1.2) * rect.height + 4
                    let nearDrawing = rect.intersects(drawing.insetBy(dx: -reachX, dy: -reachY))
                    let nearLabel = have.contains { other in
                        isShortLabel(runs[other]) && abs(runs[other].rect.midY - rect.midY) < 0.6 * rect.height
                            && rect.intersects(runs[other].rect.insetBy(dx: -0.5 * rect.height, dy: 0))
                    }
                    if (nearDrawing || nearLabel) && !isPartOfTextRow(index) { have.insert(index); grew = true }
                }
            }
            // A legend: a column of short lines (values of the parts) right of the drawing, level with it.
            let legend = runs.indices.filter { index in
                let rect = runs[index].rect
                guard !have.contains(index), !isHeading(index), runs[index].glyphs > 0, runs[index].glyphs <= 14, !isPartOfTextRow(index) else { return false }
                let beside = rect.minX >= drawing.maxX && rect.minX - drawing.maxX < 90
                return beside && rect.midY >= drawing.minY - rect.height && rect.midY <= drawing.maxY + rect.height
            }
            var columns: [[Int]] = []
            for index in legend.sorted(by: { runs[$0].rect.maxY > runs[$1].rect.maxY }) {
                if let at = columns.firstIndex(where: { abs(runs[$0.first!].rect.minX - runs[index].rect.minX) < 3 }) { columns[at].append(index) } else { columns.append([index]) }
            }
            for column in columns where column.count >= 3 {
                for start in column {
                    let row = runs[start].rect
                    // The rest of its line: "V", "1", "= 20 V".
                    for index in runs.indices where abs(runs[index].rect.midY - row.midY) < 0.6 * row.height
                        && runs[index].rect.minX >= row.minX - 1 && runs[index].rect.minX - row.minX < 90 { have.insert(index); legendRuns.insert(index) }
                }
            }
            inside = runs.indices.filter { have.contains($0) }
        }
        // A line of a printed program ("for i in range(5):") reads as words but is the figure's own.
        let prose = Self.proseRuns(inside.map { ($0, runs[$0]) }).filter { !CodeText.isStrongCode(runs[$0].text) }
        let keptRuns = Set(inside.filter { !prose.contains($0) || legendRuns.contains($0) })
        // What the labels reach (a rule under a signal name the Mac's box stopped short of) belongs too.
        for index in keptRuns { grown = grown.union(runs[index].rect) }
        growToTouching()
        let kept = shapes.enumerated().compactMap { index, shape -> VectorFigure.Shape? in
            if let run = shape.run { return keptRuns.contains(run) ? shape : nil }
            return taken.contains(index) ? shape : nil
        }
        var covered: CGFloat = 0
        for image in images {
            let part = image.intersection(region)
            if !part.isNull { covered += part.width * part.height }
        }
        let area = max(region.width * region.height, 1)
        let unsupportedCover = unsupported.contains { let part = $0.intersection(region); return !part.isNull && part.width * part.height > 0.05 * area }
        let share = min(1, covered / area) + (unsupportedCover ? 0.5 : 0)
        let missing = unrenderedText.filter { loose.contains($0) }.count
        let labels = keptRuns.sorted().map { runs[$0] }
        // The region holds every label it keeps, so nothing is clipped at its edge.
        for label in labels { grown = grown.union(label.rect) }
        return VectorFigure(shapes: kept, labels: labels, region: grown, rasterShare: share, unreadableWords: missing)
    }

    /// Where the page prints a group heading ("Grupo II", "Secção II").
    private lazy var headingRects: [CGRect] = QuestionDetector.headingBounds(on: page)

    /// The text lines of the page as boxes (runs on one row, joined), whatever their font encodes: where the glyphs
    /// are is known even when what they say is not.
    lazy var lineBoxes: [CGRect] = {
        var rows: [CGRect] = []
        for run in runs.map(\.rect).sorted(by: { ($0.midY, $0.minX) < ($1.midY, $1.minX) }) {
            if let last = rows.indices.last, abs(rows[last].midY - run.midY) < 0.5 * max(rows[last].height, run.height),
               run.minX - rows[last].maxX < 1.5 * max(rows[last].height, run.height) {
                rows[last] = rows[last].union(run)
            } else { rows.append(run) }
        }
        return rows.filter { $0.width > 8 }
    }()

    /// Runs that make a sentence: one with four words or more, or four in a row, a word apart at most.
    private static func proseRuns(_ list: [(Int, VectorFigure.Run)]) -> Set<Int> {
        var prose = Set<Int>()
        for (index, run) in list where run.text.split(separator: " ").count >= 4 || run.glyphs >= 28 { prose.insert(index) }
        let order = list.sorted { ($0.1.rect.midY, $0.1.rect.minX) < ($1.1.rect.midY, $1.1.rect.minX) }
        var chain: [Int] = []
        var last: CGRect?
        // Four runs in a row are a sentence only if they carry enough letters: a title set glyph by glyph
        // ("SRG 4", "DIV 16") is a label.
        let glyphsOf = Dictionary(uniqueKeysWithValues: list.map { ($0.0, $0.1.glyphs) })
        func close() { if chain.count >= 4, chain.reduce(0, { $0 + (glyphsOf[$1] ?? 0) }) >= 14 { prose.formUnion(chain) }; chain = []; last = nil }
        for (index, run) in order {
            if let previous = last {
                if abs(previous.midY - run.rect.midY) < 0.4 * previous.height, run.rect.minX - previous.maxX < 1.2 * previous.height, run.rect.minX >= previous.minX {
                    chain.append(index); last = run.rect; continue
                }
                close()
            }
            chain = [index]; last = run.rect
        }
        close()
        return prose
    }
}

// MARK: - The content stream

/// Interprets a page's drawing operators: the path, the colour, the transform; what a figure is made of.
private nonisolated final class ContentReader {
    struct State {
        var ctm = CGAffineTransform.identity
        var stroke = VectorFigure.Color(r: 0, g: 0, b: 0)
        var fill = VectorFigure.Color(r: 0, g: 0, b: 0)
        var lineWidth: CGFloat = 1
        var cap = CGLineCap.butt
        var join = CGLineJoin.miter
        var dash: [CGFloat] = []
        var dashPhase: CGFloat = 0
    }

    unowned let owner: VectorPage
    var state = State()
    var stack: [State] = []
    var path = CGMutablePath()
    var curved = false
    var current = CGPoint.zero
    var streams: [CGPDFContentStreamRef] = []
    var depth = 0
    // Text state.
    var tm = CGAffineTransform.identity
    var tlm = CGAffineTransform.identity
    var font: GlyphFont?
    var fontSize: CGFloat = 1
    var charSpace: CGFloat = 0
    var wordSpace: CGFloat = 0
    var horizontalScale: CGFloat = 1
    var leading: CGFloat = 0
    var rise: CGFloat = 0
    var renderMode = 0
    var fonts: [Int: GlyphFont] = [:]

    init(owner: VectorPage) { self.owner = owner }

    func scan(page: CGPDFPage) {
        let stream = CGPDFContentStreamCreateWithPage(page)
        run(stream)
    }

    private func run(_ stream: CGPDFContentStreamRef) {
        let table = Self.operators
        streams.append(stream)
        let scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(self).toOpaque())
        CGPDFScannerScan(scanner)
        CGPDFScannerRelease(scanner)
        streams.removeLast()
    }

    // MARK: Operators

    private static let operators: CGPDFOperatorTableRef = {
        let table = CGPDFOperatorTableCreate()!
        func add(_ name: String, _ body: @escaping @convention(c) (CGPDFScannerRef, UnsafeMutableRawPointer?) -> Void) {
            CGPDFOperatorTableSetCallback(table, name, body)
        }
        func reader(_ info: UnsafeMutableRawPointer?) -> ContentReader { Unmanaged<ContentReader>.fromOpaque(info!).takeUnretainedValue() }

        add("q") { _, info in let r = reader(info); r.stack.append(r.state) }
        add("Q") { _, info in let r = reader(info); if let last = r.stack.popLast() { r.state = last } }
        add("cm") { s, info in
            let n = numbers(s, 6); guard n.count == 6 else { return }
            let r = reader(info)
            r.state.ctm = CGAffineTransform(a: n[0], b: n[1], c: n[2], d: n[3], tx: n[4], ty: n[5]).concatenating(r.state.ctm)
        }
        add("w") { s, info in if let n = numbers(s, 1).first { reader(info).state.lineWidth = n } }
        add("J") { s, info in if let n = numbers(s, 1).first { reader(info).state.cap = CGLineCap(rawValue: Int32(n)) ?? .butt } }
        add("j") { s, info in if let n = numbers(s, 1).first { reader(info).state.join = CGLineJoin(rawValue: Int32(n)) ?? .miter } }
        add("d") { s, info in
            var phase: CGPDFReal = 0
            guard CGPDFScannerPopNumber(s, &phase) else { return }
            var array: CGPDFArrayRef?
            guard CGPDFScannerPopArray(s, &array), let array else { return }
            var lengths: [CGFloat] = []
            for index in 0..<CGPDFArrayGetCount(array) {
                var value: CGPDFReal = 0
                if CGPDFArrayGetNumber(array, index, &value) { lengths.append(value) }
            }
            let r = reader(info)
            r.state.dash = lengths.allSatisfy { $0 == 0 } ? [] : lengths
            r.state.dashPhase = phase
        }
        // Colours: by the number of components (1 grey, 3 RGB, 4 CMYK); a pattern leaves it as it was.
        add("g") { s, info in if let c = color(numbers(s, 1)) { reader(info).state.fill = c } }
        add("G") { s, info in if let c = color(numbers(s, 1)) { reader(info).state.stroke = c } }
        add("rg") { s, info in if let c = color(numbers(s, 3)) { reader(info).state.fill = c } }
        add("RG") { s, info in if let c = color(numbers(s, 3)) { reader(info).state.stroke = c } }
        add("k") { s, info in if let c = color(numbers(s, 4)) { reader(info).state.fill = c } }
        add("K") { s, info in if let c = color(numbers(s, 4)) { reader(info).state.stroke = c } }
        for name in ["sc", "scn"] { add(name) { s, info in if let c = color(allNumbers(s)) { reader(info).state.fill = c } } }
        for name in ["SC", "SCN"] { add(name) { s, info in if let c = color(allNumbers(s)) { reader(info).state.stroke = c } } }

        // Path construction, in page space (the transform at the time applies to the points).
        add("m") { s, info in
            let n = numbers(s, 2); guard n.count == 2 else { return }
            let r = reader(info); let p = CGPoint(x: n[0], y: n[1]).applying(r.state.ctm)
            r.path.move(to: p); r.current = p
        }
        add("l") { s, info in
            let n = numbers(s, 2); guard n.count == 2 else { return }
            let r = reader(info); let p = CGPoint(x: n[0], y: n[1]).applying(r.state.ctm)
            if r.path.isEmpty { r.path.move(to: p) } else { r.path.addLine(to: p) }
            r.current = p
        }
        add("c") { s, info in
            let n = numbers(s, 6); guard n.count == 6 else { return }
            let r = reader(info); let t = r.state.ctm
            let p1 = CGPoint(x: n[0], y: n[1]).applying(t), p2 = CGPoint(x: n[2], y: n[3]).applying(t), p3 = CGPoint(x: n[4], y: n[5]).applying(t)
            if r.path.isEmpty { r.path.move(to: p1) }
            r.path.addCurve(to: p3, control1: p1, control2: p2); r.current = p3; r.curved = true
        }
        add("v") { s, info in
            let n = numbers(s, 4); guard n.count == 4 else { return }
            let r = reader(info); let t = r.state.ctm
            let p2 = CGPoint(x: n[0], y: n[1]).applying(t), p3 = CGPoint(x: n[2], y: n[3]).applying(t)
            if r.path.isEmpty { r.path.move(to: p2) }
            r.path.addCurve(to: p3, control1: r.current, control2: p2); r.current = p3; r.curved = true
        }
        add("y") { s, info in
            let n = numbers(s, 4); guard n.count == 4 else { return }
            let r = reader(info); let t = r.state.ctm
            let p1 = CGPoint(x: n[0], y: n[1]).applying(t), p3 = CGPoint(x: n[2], y: n[3]).applying(t)
            if r.path.isEmpty { r.path.move(to: p1) }
            r.path.addCurve(to: p3, control1: p1, control2: p3); r.current = p3; r.curved = true
        }
        add("h") { _, info in reader(info).path.closeSubpath() }
        add("re") { s, info in
            let n = numbers(s, 4); guard n.count == 4 else { return }
            let r = reader(info); let t = r.state.ctm
            let a = CGPoint(x: n[0], y: n[1]).applying(t), b = CGPoint(x: n[0] + n[2], y: n[1]).applying(t)
            let c = CGPoint(x: n[0] + n[2], y: n[1] + n[3]).applying(t), d = CGPoint(x: n[0], y: n[1] + n[3]).applying(t)
            r.path.move(to: a); r.path.addLine(to: b); r.path.addLine(to: c); r.path.addLine(to: d); r.path.closeSubpath()
            r.current = a
        }

        // Painting.
        add("S") { _, info in reader(info).paint(stroke: true, fill: false, close: false, evenOdd: false) }
        add("s") { _, info in reader(info).paint(stroke: true, fill: false, close: true, evenOdd: false) }
        add("f") { _, info in reader(info).paint(stroke: false, fill: true, close: false, evenOdd: false) }
        add("F") { _, info in reader(info).paint(stroke: false, fill: true, close: false, evenOdd: false) }
        add("f*") { _, info in reader(info).paint(stroke: false, fill: true, close: false, evenOdd: true) }
        add("B") { _, info in reader(info).paint(stroke: true, fill: true, close: false, evenOdd: false) }
        add("B*") { _, info in reader(info).paint(stroke: true, fill: true, close: false, evenOdd: true) }
        add("b") { _, info in reader(info).paint(stroke: true, fill: true, close: true, evenOdd: false) }
        add("b*") { _, info in reader(info).paint(stroke: true, fill: true, close: true, evenOdd: true) }
        add("n") { _, info in reader(info).endPath() }

        add("Do") { s, info in
            var name: UnsafePointer<CChar>?
            guard CGPDFScannerPopName(s, &name), let name else { return }
            reader(info).drawObject(named: name)
        }
        add("sh") { _, info in
            let r = reader(info)
            r.owner.unsupported.append(CGRect(x: -1e5, y: -1e5, width: 2e5, height: 2e5))
        }

        // Text: shown as outlines of its glyphs, so it is drawn as printed wherever the PDF has no readable text.
        add("BT") { _, info in let r = reader(info); r.tm = .identity; r.tlm = .identity }
        add("Tc") { s, info in if let n = numbers(s, 1).first { reader(info).charSpace = n } }
        add("Tw") { s, info in if let n = numbers(s, 1).first { reader(info).wordSpace = n } }
        add("Tz") { s, info in if let n = numbers(s, 1).first { reader(info).horizontalScale = n / 100 } }
        add("TL") { s, info in if let n = numbers(s, 1).first { reader(info).leading = n } }
        add("Ts") { s, info in if let n = numbers(s, 1).first { reader(info).rise = n } }
        add("Tr") { s, info in if let n = numbers(s, 1).first { reader(info).renderMode = Int(n) } }
        add("Tf") { s, info in
            var size: CGPDFReal = 0
            guard CGPDFScannerPopNumber(s, &size) else { return }
            var name: UnsafePointer<CChar>?
            guard CGPDFScannerPopName(s, &name), let name else { return }
            let r = reader(info)
            r.fontSize = size
            r.font = r.loadFont(named: name)
        }
        add("Td") { s, info in
            let n = numbers(s, 2); guard n.count == 2 else { return }
            reader(info).moveText(n[0], n[1])
        }
        add("TD") { s, info in
            let n = numbers(s, 2); guard n.count == 2 else { return }
            let r = reader(info); r.leading = -n[1]; r.moveText(n[0], n[1])
        }
        add("Tm") { s, info in
            let n = numbers(s, 6); guard n.count == 6 else { return }
            let r = reader(info)
            r.tm = CGAffineTransform(a: n[0], b: n[1], c: n[2], d: n[3], tx: n[4], ty: n[5]); r.tlm = r.tm
        }
        add("T*") { _, info in let r = reader(info); r.moveText(0, -r.leading) }
        add("Tj") { s, info in
            var string: CGPDFStringRef?
            guard CGPDFScannerPopString(s, &string), let string else { return }
            reader(info).show([.text(bytes(string))])
        }
        add("'") { s, info in
            var string: CGPDFStringRef?
            guard CGPDFScannerPopString(s, &string), let string else { return }
            let r = reader(info); r.moveText(0, -r.leading); r.show([.text(bytes(string))])
        }
        add("\"") { s, info in
            var string: CGPDFStringRef?
            guard CGPDFScannerPopString(s, &string), let string else { return }
            let n = numbers(s, 2); guard n.count == 2 else { return }
            let r = reader(info); r.wordSpace = n[0]; r.charSpace = n[1]; r.moveText(0, -r.leading); r.show([.text(bytes(string))])
        }
        add("TJ") { s, info in
            var array: CGPDFArrayRef?
            guard CGPDFScannerPopArray(s, &array), let array else { return }
            var parts: [TextPart] = []
            for index in 0..<CGPDFArrayGetCount(array) {
                var string: CGPDFStringRef?
                var number: CGPDFReal = 0
                if CGPDFArrayGetString(array, index, &string), let string { parts.append(.text(bytes(string))) }
                else if CGPDFArrayGetNumber(array, index, &number) { parts.append(.adjust(number)) }
            }
            reader(info).show(parts)
        }
        return table
    }()

    private static func numbers(_ scanner: CGPDFScannerRef, _ count: Int) -> [CGFloat] {
        var values: [CGFloat] = []
        for _ in 0..<count {
            var value: CGPDFReal = 0
            guard CGPDFScannerPopNumber(scanner, &value) else { return [] }
            values.insert(value, at: 0)
        }
        return values
    }

    private static func allNumbers(_ scanner: CGPDFScannerRef) -> [CGFloat] {
        var values: [CGFloat] = []
        var value: CGPDFReal = 0
        while CGPDFScannerPopNumber(scanner, &value) { values.insert(value, at: 0) }
        return values
    }

    private static func color(_ n: [CGFloat]) -> VectorFigure.Color? {
        func clamp(_ v: CGFloat) -> CGFloat { min(max(v, 0), 1) }
        switch n.count {
        case 1: return .init(r: clamp(n[0]), g: clamp(n[0]), b: clamp(n[0]))
        case 3: return .init(r: clamp(n[0]), g: clamp(n[1]), b: clamp(n[2]))
        case 4:
            let k = clamp(n[3])
            return .init(r: (1 - clamp(n[0])) * (1 - k), g: (1 - clamp(n[1])) * (1 - k), b: (1 - clamp(n[2])) * (1 - k))
        default: return nil
        }
    }


    private static func bytes(_ string: CGPDFStringRef) -> [UInt8] {
        guard let pointer = CGPDFStringGetBytePtr(string) else { return [] }
        return Array(UnsafeBufferPointer(start: pointer, count: CGPDFStringGetLength(string)))
    }

    // MARK: Text

    enum TextPart {
        case text([UInt8])
        case adjust(CGFloat)
    }

    func loadFont(named name: UnsafePointer<CChar>) -> GlyphFont? {
        guard let stream = streams.last, let object = CGPDFContentStreamGetResource(stream, "Font", name) else { return nil }
        var dictionary: CGPDFDictionaryRef?
        guard CGPDFObjectGetValue(object, .dictionary, &dictionary), let dictionary else { return nil }
        let key = unsafeBitCast(dictionary, to: Int.self)
        if let known = fonts[key] { return known }
        let made = GlyphFont(dictionary)
        fonts[key] = made
        return made
    }

    func moveText(_ x: CGFloat, _ y: CGFloat) {
        tlm = CGAffineTransform(translationX: x, y: y).concatenating(tlm)
        tm = tlm
    }

    /// Shows the strings: each glyph's outline (STIX Two for text the PDF encodes plainly, the font's own for
    /// the rest) placed where the text matrix puts it.
    func show(_ parts: [TextPart]) {
        guard let font, renderMode < 3 else { return }
        let first = CGPoint(x: 0, y: rise).applying(tm.concatenating(state.ctm))
        var text = ""
        var rect = CGRect.null
        var shapes: [(CGPath, CGRect)] = []
        var unmapped = 0
        for part in parts {
            switch part {
            case let .adjust(amount):
                tm = CGAffineTransform(translationX: -amount / 1000 * fontSize * horizontalScale, y: 0).concatenating(tm)
            case let .text(codes):
                var index = 0
                while index < codes.count {
                    var code = Int(codes[index])
                    index += 1
                    if font.kind == .cid, index < codes.count { code = code << 8 | Int(codes[index]); index += 1 }
                    let glyph = font.glyph(for: code)
                    if font.kind != .cid, !font.hasToUnicode, code < 0x20 {
                        let unit = CGAffineTransform(scaleX: fontSize * horizontalScale, y: fontSize)
                        owner.lostGlyphs.append(CGPoint(x: 0.25, y: 0.3).applying(unit.concatenating(tm).concatenating(state.ctm)))
                    }
                    if code != 32, font.mapsToPrivateUse(code) || glyph?.character?.unicodeScalars.contains(where: Self.isPrivateUse) == true {
                        unmapped += 1
                    }
                    let advance = font.width(of: code) * fontSize + charSpace + (code == 32 && font.kind != .cid ? wordSpace : 0)
                    // Glyph space (1 em) → text space → page.
                    let unit = CGAffineTransform(scaleX: fontSize * horizontalScale, y: fontSize).translatedBy(x: 0, y: rise / max(fontSize, 0.001))
                    let place = unit.concatenating(tm).concatenating(state.ctm)
                    if let glyph {
                        var placement = place
                        if let path = glyph.path.copy(using: &placement) {
                            let box = path.boundingBoxOfPath
                            if !box.isNull, box.width.isFinite, box.height.isFinite {
                                shapes.append((path, box))
                                rect = rect.union(box)
                            }
                        }
                        if let character = glyph.character { text.append(character) }
                    } else if code != 32 {
                        owner.unrenderedText.append(first)
                    } else { text.append(" ") }
                    tm = CGAffineTransform(translationX: advance * horizontalScale, y: 0).concatenating(tm)
                }
            }
        }
        guard !shapes.isEmpty else { return }
        let run = owner.runs.count
        owner.runs.append(VectorFigure.Run(text: text.trimmingCharacters(in: .whitespaces), rect: rect, glyphs: shapes.count, unmapped: unmapped))
        for (path, box) in shapes {
            owner.shapes.append(VectorFigure.Shape(
                path: path, stroke: nil, fill: state.fill, lineWidth: 0, cap: .butt, join: .miter, dash: [], dashPhase: 0,
                evenOdd: false, bounds: box, curved: false, run: run
            ))
        }
    }

    static func isPrivateUse(_ scalar: Unicode.Scalar) -> Bool {
        (0xE000...0xF8FF).contains(scalar.value) || scalar.value >= 0xF0000
    }

    // MARK: Painting

    private func endPath() {
        path = CGMutablePath()
        curved = false
    }

    private func paint(stroke: Bool, fill: Bool, close: Bool, evenOdd: Bool) {
        defer { endPath() }
        guard !path.isEmpty else { return }
        if close { path.closeSubpath() }
        let scale = sqrt(abs(state.ctm.a * state.ctm.d - state.ctm.b * state.ctm.c))
        let width = stroke ? state.lineWidth * (scale > 0 ? scale : 1) : 0
        var box = path.boundingBoxOfPath
        guard !box.isNull, box.width.isFinite, box.height.isFinite else { return }
        box = box.insetBy(dx: -width / 2, dy: -width / 2)
        owner.shapes.append(VectorFigure.Shape(
            path: path.copy() ?? path, stroke: stroke ? state.stroke : nil, fill: fill ? state.fill : nil, lineWidth: width,
            cap: state.cap, join: state.join, dash: state.dash.map { $0 * scale }, dashPhase: state.dashPhase * scale,
            evenOdd: evenOdd, bounds: box, curved: curved
        ))
    }

    private func drawObject(named name: UnsafePointer<CChar>) {
        guard let stream = streams.last, let object = CGPDFContentStreamGetResource(stream, "XObject", name) else { return }
        var xobject: CGPDFStreamRef?
        guard CGPDFObjectGetValue(object, .stream, &xobject), let xobject, let dictionary = CGPDFStreamGetDictionary(xobject) else { return }
        var subtype: UnsafePointer<CChar>?
        CGPDFDictionaryGetName(dictionary, "Subtype", &subtype)
        let kind = subtype.map { String(cString: $0) }
        if kind == "Image" {
            // The unit square, as the transform places it.
            let box = CGRect(x: 0, y: 0, width: 1, height: 1).applying(state.ctm)
            owner.images.append(box)
        } else if kind == "Form", depth < 6 {
            var resources: CGPDFDictionaryRef?
            CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources)
            let inner = CGPDFContentStreamCreateWithStream(xobject, resources ?? dictionary, stream)
            stack.append(state)
            var matrix: CGPDFArrayRef?
            if CGPDFDictionaryGetArray(dictionary, "Matrix", &matrix), let matrix, CGPDFArrayGetCount(matrix) == 6 {
                var m = [CGFloat](repeating: 0, count: 6)
                for index in 0..<6 { var v: CGPDFReal = 0; CGPDFArrayGetNumber(matrix, index, &v); m[index] = v }
                state.ctm = CGAffineTransform(a: m[0], b: m[1], c: m[2], d: m[3], tx: m[4], ty: m[5]).concatenating(state.ctm)
            }
            let saved = (path, curved)
            endPath()
            depth += 1
            run(inner)
            depth -= 1
            (path, curved) = saved
            if let last = stack.popLast() { state = last }
        }
    }
}

// MARK: - Fonts

/// A PDF font as far as drawing its text needs: widths, and the outline of each glyph.
nonisolated final class GlyphFont: @unchecked Sendable {
    enum Kind { case cid, simple, type3 }

    struct Glyph {
        var path: CGPath
        var character: Character?
    }

    let kind: Kind
    /// The font dictionary has a ToUnicode stream.
    private(set) var hasToUnicode = false
    private var widths: [Int: CGFloat] = [:]
    private var defaultWidth: CGFloat = 0.5
    private var embedded: CTFont?
    private var isSymbolic = false
    private var isStandardSymbol = false
    /// The font's codes are Mac Roman's (what Core Graphics writes): 0xA1 is «°», not WinAnsi's «¡».
    private var isMacRoman = false
    private var cache: [Int: Glyph?] = [:]

    private nonisolated(unsafe) static let stix: CTFont = CTFontCreateWithName("STIXTwoText" as CFString, 1, nil)

    init(_ dictionary: CGPDFDictionaryRef) {
        var subtype: UnsafePointer<CChar>?
        CGPDFDictionaryGetName(dictionary, "Subtype", &subtype)
        let name = subtype.map { String(cString: $0) } ?? ""
        var base: UnsafePointer<CChar>?
        CGPDFDictionaryGetName(dictionary, "BaseFont", &base)
        let baseName = base.map { String(cString: $0) } ?? ""
        switch name {
        case "Type0": kind = .cid
        case "Type3": kind = .type3
        default: kind = .simple
        }
        var descriptorOwner = dictionary
        if kind == .cid {
            var descendants: CGPDFArrayRef?
            var descendant: CGPDFDictionaryRef?
            if CGPDFDictionaryGetArray(dictionary, "DescendantFonts", &descendants), let descendants,
               CGPDFArrayGetDictionary(descendants, 0, &descendant), let descendant {
                descriptorOwner = descendant
                readCIDWidths(descendant)
                readCIDToGIDMap(descendant)
            }
        } else if kind == .simple {
            readSimpleWidths(dictionary)
        }
        var descriptor: CGPDFDictionaryRef?
        if CGPDFDictionaryGetDictionary(descriptorOwner, "FontDescriptor", &descriptor), let descriptor {
            var flags: CGPDFInteger = 0
            if CGPDFDictionaryGetInteger(descriptor, "Flags", &flags) { isSymbolic = flags & 4 != 0 && flags & 32 == 0 }
            for key in ["FontFile2", "FontFile3", "FontFile"] {
                var file: CGPDFStreamRef?
                guard CGPDFDictionaryGetStream(descriptor, key, &file), let file else { continue }
                var format = CGPDFDataFormat.raw
                guard let data = CGPDFStreamCopyData(file, &format), let provider = CGDataProvider(data: data),
                      let font = CGFont(provider) else { continue }
                embedded = CTFontCreateWithGraphicsFont(font, 1, nil, nil)
                break
            }
        }
        isStandardSymbol = embedded == nil && baseName.contains("Symbol")
        var encodingName: UnsafePointer<CChar>?
        var encodingDictionary: CGPDFDictionaryRef?
        if CGPDFDictionaryGetName(dictionary, "Encoding", &encodingName), let encodingName {
            isMacRoman = String(cString: encodingName) == "MacRomanEncoding"
        } else if CGPDFDictionaryGetDictionary(dictionary, "Encoding", &encodingDictionary), let encodingDictionary,
                  CGPDFDictionaryGetName(encodingDictionary, "BaseEncoding", &encodingName), let encodingName {
            isMacRoman = String(cString: encodingName) == "MacRomanEncoding"
        }
        var toUnicode: CGPDFStreamRef?
        if CGPDFDictionaryGetStream(dictionary, "ToUnicode", &toUnicode), let toUnicode {
            hasToUnicode = true
            var format = CGPDFDataFormat.raw
            if let data = CGPDFStreamCopyData(toUnicode, &format), format == .raw {
                privateUseCodes = Self.privateUseCodes(inCMap: String(decoding: data as Data, as: UTF8.self))
            }
        }
    }

    /// Codes the font's ToUnicode map sends to the Private Use Area: their glyphs are drawn, but the page's
    /// text has no character for them.
    private var privateUseCodes: Set<Int> = []

    func mapsToPrivateUse(_ code: Int) -> Bool { privateUseCodes.contains(code) }

    /// The source codes of a ToUnicode CMap whose destination is a Private Use character (bfchar entries and
    /// bfrange entries, single or listed).
    static func privateUseCodes(inCMap cmap: String) -> Set<Int> {
        func isPrivate(_ hex: Substring) -> Bool {
            guard hex.count >= 4, let first = UInt32(hex.prefix(4), radix: 16) else { return false }
            return (0xE000...0xF8FF).contains(first)
        }
        var codes = Set<Int>()
        let hex = #"<([0-9A-Fa-f]+)>"#
        for section in cmap.components(separatedBy: "beginbf").dropFirst() {
            let body = section.components(separatedBy: "endbf").first ?? ""
            if body.hasPrefix("char") {
                guard let regex = try? NSRegularExpression(pattern: #"\#(hex)\s*\#(hex)"#) else { continue }
                for match in regex.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
                    guard let source = Range(match.range(at: 1), in: body), let target = Range(match.range(at: 2), in: body),
                          isPrivate(body[target]), let code = Int(body[source], radix: 16) else { continue }
                    codes.insert(code)
                }
            } else if body.hasPrefix("range") {
                guard let regex = try? NSRegularExpression(pattern: #"\#(hex)\s*\#(hex)\s*(\[[^\]]*\]|\#(hex))"#) else { continue }
                for match in regex.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
                    guard let lowRange = Range(match.range(at: 1), in: body), let highRange = Range(match.range(at: 2), in: body),
                          let targetRange = Range(match.range(at: 3), in: body),
                          let low = Int(body[lowRange], radix: 16), let high = Int(body[highRange], radix: 16),
                          high >= low, high - low < 65536 else { continue }
                    let target = body[targetRange]
                    if target.hasPrefix("[") {
                        let items = target.split(whereSeparator: { "<> []".contains($0) })
                        for (offset, item) in items.enumerated() where low + offset <= high && isPrivate(item) {
                            codes.insert(low + offset)
                        }
                    } else if let start = UInt32(target.dropFirst().prefix(4), radix: 16) {
                        // A range of destinations counts up from its first one.
                        for offset in 0...(high - low) where (0xE000...0xF8FF).contains(start + UInt32(offset)) {
                            codes.insert(low + offset)
                        }
                    }
                }
            }
        }
        return codes
    }

    private func readSimpleWidths(_ dictionary: CGPDFDictionaryRef) {
        var first: CGPDFInteger = 0
        var array: CGPDFArrayRef?
        CGPDFDictionaryGetInteger(dictionary, "FirstChar", &first)
        if CGPDFDictionaryGetArray(dictionary, "Widths", &array), let array {
            for index in 0..<CGPDFArrayGetCount(array) {
                var width: CGPDFReal = 0
                if CGPDFArrayGetNumber(array, index, &width) { widths[Int(first) + index] = width / 1000 }
            }
        }
        var descriptor: CGPDFDictionaryRef?
        var missing: CGPDFReal = 0
        if CGPDFDictionaryGetDictionary(dictionary, "FontDescriptor", &descriptor), let descriptor,
           CGPDFDictionaryGetNumber(descriptor, "MissingWidth", &missing), missing > 0 { defaultWidth = missing / 1000 }
    }

    private func readCIDWidths(_ descendant: CGPDFDictionaryRef) {
        var dw: CGPDFReal = 0
        defaultWidth = CGPDFDictionaryGetNumber(descendant, "DW", &dw) ? dw / 1000 : 1
        var array: CGPDFArrayRef?
        guard CGPDFDictionaryGetArray(descendant, "W", &array), let array else { return }
        let count = CGPDFArrayGetCount(array)
        var index = 0
        while index < count {
            var start: CGPDFReal = 0
            guard CGPDFArrayGetNumber(array, index, &start) else { break }
            var list: CGPDFArrayRef?
            if index + 1 < count, CGPDFArrayGetArray(array, index + 1, &list), let list {
                for offset in 0..<CGPDFArrayGetCount(list) {
                    var width: CGPDFReal = 0
                    if CGPDFArrayGetNumber(list, offset, &width) { widths[Int(start) + offset] = width / 1000 }
                }
                index += 2
            } else {
                var end: CGPDFReal = 0, width: CGPDFReal = 0
                guard index + 2 < count, CGPDFArrayGetNumber(array, index + 1, &end), CGPDFArrayGetNumber(array, index + 2, &width), end >= start, end - start < 70000 else { break }
                for code in Int(start)...Int(end) { widths[code] = width / 1000 }
                index += 3
            }
        }
    }

    /// The glyph of the embedded program each CID shows, when the font maps them with a stream (a Word subset of
    /// Wingdings keeps the full font's glyph numbers: CID 3 is glyph 99, «①»). Nil: the identity.
    private var cidToGID: [Int]?
    /// The font names a CIDToGIDMap that can't be read: no CID can be drawn (a wrong glyph is worse than none).
    private var cidMapUnreadable = false

    private func readCIDToGIDMap(_ descendant: CGPDFDictionaryRef) {
        var object: CGPDFObjectRef?
        guard CGPDFDictionaryGetObject(descendant, "CIDToGIDMap", &object), let object else { return }
        var stream: CGPDFStreamRef?
        if CGPDFObjectGetValue(object, .stream, &stream), let stream {
            var format = CGPDFDataFormat.raw
            guard let data = CGPDFStreamCopyData(stream, &format) as Data?, format == .raw, data.count >= 2 else {
                cidMapUnreadable = true
                return
            }
            cidToGID = Self.glyphIDs(inCIDToGIDMap: data)
            return
        }
        var name: UnsafePointer<CChar>?
        if CGPDFObjectGetValue(object, .name, &name), let name, String(cString: name) == "Identity" { return }
        cidMapUnreadable = true
    }

    /// A CIDToGIDMap stream's glyph numbers, two bytes each (big-endian), indexed by CID.
    static func glyphIDs(inCIDToGIDMap data: Data) -> [Int] {
        let bytes = [UInt8](data)
        return stride(from: 0, to: bytes.count - 1, by: 2).map { Int(bytes[$0]) << 8 | Int(bytes[$0 + 1]) }
    }

    /// The glyph of the embedded program a CID shows; nil when the font's map can't say.
    func glyphID(ofCID code: Int) -> Int? {
        if cidMapUnreadable { return nil }
        guard let cidToGID else { return code }
        guard code >= 0, code < cidToGID.count else { return nil }
        let glyph = cidToGID[code]
        // Glyph 0 is .notdef: the CID has no glyph.
        return glyph == 0 && code != 0 ? nil : glyph
    }

    func width(of code: Int) -> CGFloat { widths[code] ?? defaultWidth }

    /// The outline of the glyph a character code shows, in em units (y up); nil when none can be had.
    func glyph(for code: Int) -> Glyph? {
        if let known = cache[code] { return known }
        let made = makeGlyph(code)
        cache[code] = .some(made)
        return made
    }

    private func makeGlyph(_ code: Int) -> Glyph? {
        switch kind {
        case .type3: return nil
        case .cid:
            // A CID is a glyph of the embedded program only through the font's CIDToGIDMap (identity when it has none).
            guard let embedded, let glyph = glyphID(ofCID: code), glyph < CTFontGetGlyphCount(embedded) else { return nil }
            return outline(of: CGGlyph(glyph), in: embedded, character: nil)
        case .simple:
            if code == 32 || code == 160 { return Glyph(path: CGMutablePath(), character: " ") }
            if isSymbolic || embedded != nil && isSymbolic, let embedded {
                for candidate in [UniChar(0xF000 + code), UniChar(code)] {
                    var character = candidate, glyph = CGGlyph()
                    if CTFontGetGlyphsForCharacters(embedded, &character, &glyph, 1), glyph != 0 {
                        return outline(of: glyph, in: embedded, character: nil)
                    }
                }
                return nil
            }
            guard let scalar = Self.unicode(of: code, symbol: isStandardSymbol, macRoman: isMacRoman) else { return nil }
            var utf16 = Array(String(Character(scalar)).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: utf16.count)
            if CTFontGetGlyphsForCharacters(Self.stix, &utf16, &glyphs, utf16.count), glyphs[0] != 0 {
                return outline(of: glyphs[0], in: Self.stix, character: Character(scalar))
            }
            if let embedded, CTFontGetGlyphsForCharacters(embedded, &utf16, &glyphs, utf16.count), glyphs[0] != 0 {
                return outline(of: glyphs[0], in: embedded, character: Character(scalar))
            }
            return nil
        }
    }

    private func outline(of glyph: CGGlyph, in font: CTFont, character: Character?) -> Glyph {
        Glyph(path: CTFontCreatePathForGlyph(font, glyph, nil) ?? CGMutablePath(), character: character)
    }

    private static let winAnsi: [UInt32] = [
        0x20AC, 0x2022, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x2022, 0x017D, 0x2022,
        0x2022, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x2022, 0x017E, 0x0178,
    ]

    private static let greekLower = Array("αβχδεφγηιϕκλμνοπθρστυϖωξψζ")
    private static let greekUpper = Array("ΑΒΧΔΕΦΓΗΙϑΚΛΜΝΟΠΘΡΣΤΥςΩΞΨΖ")
    private static let symbolOthers: [Int: UInt32] = [
        0xB1: 0xB1, 0xB4: 0xD7, 0xA3: 0x2264, 0xB3: 0x2265, 0xB7: 0x2022, 0xAE: 0x2192, 0xAC: 0x2190, 0xAD: 0x2191, 0xAF: 0x2193,
        0xB0: 0xB0, 0xB5: 0x221D, 0xB9: 0x2260, 0xBB: 0x2248, 0xD6: 0x221A, 0xA5: 0x221E, 0xB6: 0x2202, 0xD1: 0x2207, 0xF2: 0x222B,
        0xE5: 0x2211, 0xD5: 0x220F, 0xA2: 0x2032, 0xB2: 0x2033, 0xB8: 0xF7, 0x2D: 0x2212,
    ]

    static func unicode(of code: Int, symbol: Bool, macRoman: Bool = false) -> UnicodeScalar? {
        if macRoman, !symbol, (0x80...0xFF).contains(code),
           let decoded = String(bytes: [UInt8(code)], encoding: .macOSRoman)?.unicodeScalars.first {
            return decoded
        }
        if symbol {
            if (0x61...0x7A).contains(code) { return greekLower[code - 0x61].unicodeScalars.first }
            if (0x41...0x5A).contains(code) { return greekUpper[code - 0x41].unicodeScalars.first }
            if let other = symbolOthers[code] { return UnicodeScalar(other) }
        }
        if (0x80...0x9F).contains(code) { return UnicodeScalar(winAnsi[code - 0x80]) }
        guard code >= 0x20 else { return nil }
        return UnicodeScalar(UInt32(code))
    }
}
