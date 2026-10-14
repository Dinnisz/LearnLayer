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
        guard let kind = Kind(rawValue: type) else { return nil }
        switch kind {
        case .functionGraph: return compileFunction(title: title, language: language)
        case .inclinedPlane: return compileInclinedPlane(title: title, language: language)
        case .simpleCircuit: return compileCircuit(title: title)
        case .box: return compileBox(title: title)
        case .triangle: return compileTriangle(title: title, language: language)
        case .motionGraph: return compileMotion(title: title, language: language)
        case .vectors: return compileVectors(title: title)
        }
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

    private func compileFunction(title: String, language: String) -> Illustration? {
        guard let f = params["f"]?.string else { return nil }
        var template = IllustrationTemplate(kind: .function, f: f, xMin: params["xMin"]?.number, xMax: params["xMax"]?.number)
        if let marks = params["marks"]?.asArray {
            template.marks = marks.compactMap { entry in
                guard case .object(let object) = entry, let x = object["x"]?.string else { return nil }
                return IllustrationTemplate.Mark(x: x, text: object["text"]?.string)
            }
        }
        return templateScene(template, title: title, language: language)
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
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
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
        let figure = SpaceFigure(points: points, edges: edges.isEmpty ? nil : edges, line: nil, plane: nil)
        return figure.projectedIllustration(title: title)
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
            var template = IllustrationTemplate(kind: .function, f: expression, xMin: params["tMin"]?.number ?? 0, xMax: params["tMax"]?.number ?? 10)
            template.xName = params["tName"]?.string ?? "t"
            template.yName = params["vName"]?.string ?? "v"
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
        guard let arrows = params["vectors"]?.asArray, !arrows.isEmpty else { return nil }
        var elements: [Illustration.Element] = []
        for entry in arrows {
            guard case .object(let object) = entry,
                  let x = object["x"]?.number, let y = object["y"]?.number,
                  let x2 = object["x2"]?.number, let y2 = object["y2"]?.number else { return nil }
            let label = object["text"]?.string
            elements.append(Illustration.Element(kind: .arrow, x: String(x), y: String(y), x2: String(x2), y2: String(y2), text: label))
        }
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
    }

    private func templateScene(_ template: IllustrationTemplate, title: String, language: String) -> Illustration? {
        let built = template.compile(language: language)
        guard !built.elements.isEmpty else { return nil }
        return Illustration(title: title, width: 10, height: 6, parameters: built.parameters, elements: built.elements, template: template)
    }
}

extension Illustration {
    /// When the model names a premade figure, draw that; otherwise keep templates / elements.
    func applyingPremadeFigure(language: String) -> Illustration {
        guard let premade, let built = premade.compile(title: title, language: language) else { return self }
        var copy = built
        copy.disagreements = disagreements
        return copy
    }
}
