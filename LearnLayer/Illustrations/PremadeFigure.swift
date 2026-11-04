//
//  PremadeFigure.swift
//  LearnLayer
//

import Foundation

/// A verified figure the app draws from `{ "type", "params" }` alone. Unknown
/// types or invalid params return nil so free-form generation can run.
struct PremadeFigure: Codable, Equatable {
    var type: String
    var params: [String: PremadeValue]

    enum Kind: String {
        case functionGraph, inclinedPlane, simpleCircuit, box, triangle, motionGraph, vectors
        case sineCosine, integralArea, parabola, circle, unitCircle
        case projectile, wave, lens, orbitalDiagram, ruffini, equationSteps, statsChart
    }

    enum PremadeValue: Codable, Equatable {
        case string(String)
        case number(Double)
        case bool(Bool)
        case array([PremadeValue])
        case object([String: PremadeValue])

        init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            if let value = try? box.decode(String.self) { self = .string(value); return }
            if let value = try? box.decode(Double.self) { self = .number(value); return }
            if let value = try? box.decode(Bool.self) { self = .bool(value); return }
            if let value = try? box.decode([PremadeValue].self) { self = .array(value); return }
            if let value = try? box.decode([String: PremadeValue].self) { self = .object(value); return }
            throw DecodingError.dataCorruptedError(in: box, debugDescription: "unsupported premade value")
        }

        func encode(to encoder: Encoder) throws {
            var box = encoder.singleValueContainer()
            switch self {
            case .string(let value): try box.encode(value)
            case .number(let value): try box.encode(value)
            case .bool(let value): try box.encode(value)
            case .array(let value): try box.encode(value)
            case .object(let value): try box.encode(value)
            }
        }

        var string: String? {
            if case .string(let value) = self { return value }
            if case .number(let value) = self { return String(value) }
            return nil
        }

        var number: Double? {
            switch self {
            case .number(let value): return value
            case .string(let text): return Double(text.replacingOccurrences(of: ",", with: "."))
            default: return nil
            }
        }

        var bool: Bool? {
            switch self {
            case .bool(let value): return value
            default: return nil
            }
        }

        var asArray: [PremadeValue]? {
            switch self {
            case .array(let value): return value
            default: return nil
            }
        }

        var asObject: [String: PremadeValue]? {
            switch self {
            case .object(let value): return value
            default: return nil
            }
        }
    }

    func compile(title: String, language: String) -> Illustration? {
        // 3D figures carry a placeholder through the 2D pipeline; IllustrationView draws them in SceneKit.
        if let spec = Figure3DSpec(premade: self) { return spec.placeholderIllustration(title: title, premade: self) }
        if let kind = Kind(rawValue: type) {
            switch kind {
            case .functionGraph: return compileFunction(title: title, language: language)
            case .inclinedPlane: return compileInclinedPlane(title: title, language: language)
            case .simpleCircuit: return compileCircuit(title: title)
            case .box: return compileBox(title: title)
            case .triangle: return compileTriangle(title: title, language: language)
            case .motionGraph: return compileMotion(title: title, language: language)
            case .vectors: return compileVectors(title: title)
            default: return compileExtended(title: title, language: language)
            }
        }
        return compileExtended(title: title, language: language)
    }

    /// World coordinates stay inside the scene's box with a little margin.
    static func withinBounds(_ scene: Illustration, margin: Double = 1.0) -> Bool {
        guard !scene.elements.isEmpty, scene.width > 0, scene.height > 0 else { return false }
        for element in scene.elements {
            for pair in [(element.x, scene.width), (element.x2, scene.width), (element.y, scene.height), (element.y2, scene.height)] {
                guard let text = pair.0, let value = Double(text) else { continue }
                guard value >= -margin, value <= pair.1 + margin else { return false }
            }
        }
        return true
    }

    func tagged(_ scene: Illustration?) -> Illustration? {
        guard var scene else { return nil }
        scene.premade = self
        return scene
    }

    private func compileFunction(title: String, language: String) -> Illustration? {
        guard let f = params["f"]?.string else { return nil }
        let scale = numberParam("scale") ?? 1
        let expression = abs(scale - 1) < 1e-9 ? f : "\(scale)*(\(f))"
        var template = IllustrationTemplate(kind: .function, f: expression, xMin: params["xMin"]?.number, xMax: params["xMax"]?.number)
        if let marks = params["marks"]?.asArray {
            template.marks = marks.compactMap { entry in
                guard case .object(let object) = entry, let x = object["x"]?.string else { return nil }
                return IllustrationTemplate.Mark(x: x, text: object["text"]?.string)
            }
        }
        guard var scene = templateScene(template, title: title, language: language) else { return nil }
        scene.parameters = (scene.parameters ?? []) + [.init(name: "scale", label: "k", value: scale, min: 0.25, max: 3)]
        return scene
    }

    private func compileInclinedPlane(title: String, language: String) -> Illustration? {
        guard let angle = params["angle"]?.number else { return nil }
        var template = IllustrationTemplate(kind: .inclinedPlane, angle: angle, motion: params["motion"]?.string, components: params["components"]?.bool)
        if let forces = params["forces"]?.asArray {
            template.forces = forces.compactMap { entry in
                guard case .object(let object) = entry, let kind = object["kind"]?.string else { return nil }
                return IllustrationTemplate.Force(
                    kind: kind, text: object["text"]?.string, direction: object["direction"]?.string,
                    degrees: object["degrees"]?.number, asked: object["asked"]?.bool
                )
            }
        }
        return templateScene(template, title: title, language: language)
    }

    private func compileCircuit(title: String) -> Illustration? {
        guard let parts = params["components"]?.asArray, !parts.isEmpty else { return nil }
        var elements: [Illustration.Element] = []
        for entry in parts {
            guard case .object(let object) = entry,
                  let kind = object["kind"]?.string,
                  let x = object["x"]?.number, let y = object["y"]?.number,
                  let x2 = object["x2"]?.number, let y2 = object["y2"]?.number else { return nil }
            let element = Illustration.Element(
                kind: .component, x: String(x), y: String(y), x2: String(x2), y2: String(y2),
                text: object["text"]?.string, component: kind
            )
            elements.append(element)
        }
        guard !elements.isEmpty else { return nil }
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: fitToCanvas(elements))
    }

    private func compileBox(title: String) -> Illustration? {
        guard let vertices = params["vertices"]?.asArray else { return nil }
        let points: [SpaceFigure.Vertex] = vertices.compactMap { entry in
            guard case .object(let object) = entry,
                  let name = object["name"]?.string,
                  let x = object["x"]?.number, let y = object["y"]?.number, let z = object["z"]?.number else { return nil }
            return SpaceFigure.Vertex(name: name, x: x, y: y, z: z)
        }
        guard points.count >= 4 else { return nil }
        let edges = params["edges"]?.asArray?.compactMap { $0.string } ?? []
        let showOrigin = params["showOrigin"]?.bool ?? false
        let figure = SpaceFigure(points: points, edges: edges.isEmpty ? nil : edges, line: nil, plane: nil)
        let yaw = params["yaw"]?.number ?? 0.38
        let pitch = params["pitch"]?.number ?? 0.52
        return figure.projectedIllustration(title: title, labelOrigin: showOrigin, yaw: yaw, pitch: pitch)
    }

    private func compileTriangle(title: String, language: String) -> Illustration? {
        guard let vertices = params["vertices"]?.asArray, vertices.count == 3 else { return nil }
        var names: [String] = []
        var template = IllustrationTemplate(kind: .geometry, axes: params["axes"]?.bool ?? true)
        template.figurePoints = vertices.enumerated().compactMap { index, entry in
            guard case .object(let object) = entry else { return nil }
            let defaultName = String(Character(UnicodeScalar(65 + index)!))
            let name = object["name"]?.string ?? defaultName
            let x = object["x"]?.string ?? object["x"]?.number.map { String($0) }
            let y = object["y"]?.string ?? object["y"]?.number.map { String($0) }
            guard let x, let y else { return nil }
            names.append(name)
            return IllustrationTemplate.FigurePoint(name: name, x: x, y: y, answer: object["answer"]?.bool)
        }
        guard template.figurePoints?.count == 3 else { return nil }
        template.polygons = [IllustrationTemplate.Polygon(vertices: names, asked: params["asked"]?.bool)]
        return templateScene(template, title: title, language: language)
    }

    private func compileMotion(title: String, language: String) -> Illustration? {
        if let expression = params["v"]?.string ?? params["f"]?.string {
            let tMin = params["tMin"]?.number ?? 0
            let tMax = params["tMax"]?.number ?? 10
            guard tMax > tMin else { return nil }
            let asX = expression.replacingOccurrences(of: "t", with: "x")
            if let curve = try? Expression(asX), curve.variables.isSubset(of: ["x"]) {
                var template = IllustrationTemplate(kind: .function, f: asX, xMin: tMin, xMax: tMax)
                template.xName = params["tName"]?.string ?? "t"
                template.yName = params["vName"]?.string ?? "v"
                return templateScene(template, title: title, language: language)
            }
            guard let sampled = try? Expression(asX) else { return nil }
            var samples: [IllustrationTemplate.Point] = []
            for index in 0...24 {
                let t = tMin + (tMax - tMin) * Double(index) / 24
                let v = sampled.evaluate(["x": t])
                guard v.isFinite else { continue }
                samples.append(.init(x: t, y: v, text: nil, answer: false))
            }
            guard samples.count >= 2 else { return nil }
            var template = IllustrationTemplate(kind: .series)
            template.points = samples
            template.xName = params["tName"]?.string ?? "t"
            template.yName = params["vName"]?.string ?? "v"
            template.connect = true
            return templateScene(template, title: title, language: language)
        }
        guard let samples = params["points"]?.asArray, samples.count >= 2 else { return nil }
        var template = IllustrationTemplate(kind: .series)
        template.points = samples.compactMap { entry in
            guard case .object(let object) = entry, let x = object["t"]?.number ?? object["x"]?.number,
                  let y = object["v"]?.number ?? object["y"]?.number else { return nil }
            return IllustrationTemplate.Point(x: x, y: y, text: object["text"]?.string, answer: object["answer"]?.bool)
        }
        template.xName = params["tName"]?.string ?? "t"
        template.yName = params["vName"]?.string ?? "v"
        template.connect = true
        return templateScene(template, title: title, language: language)
    }

    private func compileVectors(title: String) -> Illustration? {
        guard let entries = params["vectors"]?.asArray, !entries.isEmpty else { return nil }
        struct Arrow { var x, y, x2, y2: Double; var text: String? }
        var arrows: [Arrow] = []
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        for entry in entries {
            guard case .object(let object) = entry,
                  let x = object["x"]?.number, let y = object["y"]?.number,
                  let x2 = object["x2"]?.number, let y2 = object["y2"]?.number else { return nil }
            minX = min(minX, x, x2); minY = min(minY, y, y2)
            maxX = max(maxX, x, x2); maxY = max(maxY, y, y2)
            arrows.append(.init(x: x, y: y, x2: x2, y2: y2, text: object["text"]?.string))
        }
        let margin = 0.9
        let spanX = max(maxX - minX, 0.5), spanY = max(maxY - minY, 0.5)
        let scale = min((10 - 2 * margin) / spanX, (6 - 2 * margin) / spanY)
        let padX = margin + (10 - 2 * margin - spanX * scale) / 2
        let padY = margin + (6 - 2 * margin - spanY * scale) / 2
        func mapX(_ v: Double) -> String { String(format: "%.4f", (v - minX) * scale + padX) }
        func mapY(_ v: Double) -> String { String(format: "%.4f", (v - minY) * scale + padY) }
        var elements: [Illustration.Element] = []
        for arrow in arrows {
            elements.append(.init(kind: .arrow, x: mapX(arrow.x), y: mapY(arrow.y), x2: mapX(arrow.x2), y2: mapY(arrow.y2)))
            if let text = arrow.text {
                let dx = arrow.x2 - arrow.x, dy = arrow.y2 - arrow.y
                let length = max(hypot(dx, dy), 1e-6)
                let labelX = arrow.x2 - dx / length * 0.35 + (-dy / length) * 0.35
                let labelY = arrow.y2 - dy / length * 0.35 + (dx / length) * 0.35
                elements.append(.init(kind: .label, x: mapX(labelX), y: mapY(labelY), text: text, anchor: "center"))
            }
        }
        let ox = mapX(minX), oy = mapY(minY)
        let axisX2 = mapX(maxX + spanX * 0.12)
        let axisY2 = mapY(maxY + spanY * 0.1)
        let yLabelY = mapY(maxY + spanY * 0.1 + 0.35 / scale)
        var framed: [Illustration.Element] = [
            .init(kind: .arrow, x: ox, y: oy, x2: axisX2, y2: oy, color: "muted"),
            .init(kind: .arrow, x: ox, y: oy, x2: ox, y2: axisY2, color: "muted"),
            .init(kind: .label, x: axisX2, y: oy, text: "x", color: "muted", anchor: "leading"),
            .init(kind: .label, x: ox, y: yLabelY, text: "y", color: "muted", anchor: "center"),
        ]
        framed += elements
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: framed)
    }

    /// Uniform scale and centre free-form elements in the 10 × 6 world.
    func fitToCanvas(_ elements: [Illustration.Element], margin: Double = 0.9) -> [Illustration.Element] {
        var xs: [Double] = [], ys: [Double] = []
        for element in elements {
            for pair in [(element.x, element.y), (element.x2, element.y2)] {
                if let x = Double(pair.0 ?? ""), let y = Double(pair.1 ?? "") { xs.append(x); ys.append(y) }
            }
        }
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return elements }
        let spanX = max(maxX - minX, 0.2), spanY = max(maxY - minY, 0.2)
        let scale = min((10 - 2 * margin) / spanX, (6 - 2 * margin) / spanY)
        let padX = margin + (10 - 2 * margin - spanX * scale) / 2
        let padY = margin + (6 - 2 * margin - spanY * scale) / 2
        func mapX(_ value: String?) -> String? {
            guard let text = value, let number = Double(text) else { return value }
            return String(format: "%.4f", (number - minX) * scale + padX)
        }
        func mapY(_ value: String?) -> String? {
            guard let text = value, let number = Double(text) else { return value }
            return String(format: "%.4f", (number - minY) * scale + padY)
        }
        return elements.map { element in
            var copy = element
            copy.x = mapX(element.x); copy.y = mapY(element.y)
            copy.x2 = mapX(element.x2); copy.y2 = mapY(element.y2)
            return copy
        }
    }

    func templateScene(_ template: IllustrationTemplate, title: String, language: String) -> Illustration? {
        let built = template.compile(language: language)
        guard !built.elements.isEmpty else { return nil }
        var scene = Illustration(title: title, width: 10, height: 6, parameters: built.parameters, elements: built.elements, template: template)
        scene.premade = self
        return scene
    }
}

extension Illustration {
    /// When the model names a premade figure, draw that; otherwise keep templates / elements.
    func applyingPremadeFigure(language: String) -> Illustration {
        guard let premade, let built = premade.compile(title: title, language: language) else { return self }
        var copy = built
        copy.disagreements = disagreements
        copy.premade = premade
        return copy
    }
}
