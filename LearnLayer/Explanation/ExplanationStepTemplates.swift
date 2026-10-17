//
//  ExplanationStepTemplates.swift
//  LearnLayer
//

import Foundation

/// Structured step schemas for common explanation flows. The model fills
/// `values` only; the app renders cards and checks from the template id.
enum ExplanationStepTemplate: String, Codable, CaseIterable {
    case solveEquation, ruffini, limit, derivativeMonotonicity, integral, forcesNewton, electronConfig

    /// JSON-schema style description for the explanation prompt.
    static var promptSummary: String {
        """
        "explanationTemplate": optional structured steps instead of free-form cards. \
        {"id": one of \(allCases.map(\.rawValue).joined(separator: ", ")), "values": {…}}. \
        solveEquation: equation, unknown, steps[{line, operation}]. \
        ruffini: coefficients[], root, quotient[], remainder. \
        limit: expression, variable, point, side(left|right|both), steps[]. \
        derivativeMonotonicity: function, interval, criticalPoints[], signIntervals[]. \
        integral: integrand, variable, from, to, technique, steps[]. \
        forcesNewton: body, forces[{name, magnitude, direction}], equation, unknown. \
        electronConfig: element, config string, orbitalBoxes[].
        """
    }

    struct Payload: Codable, Equatable {
        var id: ExplanationStepTemplate
        var values: [String: ExplanationValue]

        enum ExplanationValue: Codable, Equatable {
            case string(String)
            case number(Double)
            case bool(Bool)
            case array([ExplanationValue])
            case object([String: ExplanationValue])

            init(from decoder: Decoder) throws {
                let box = try decoder.singleValueContainer()
                if let value = try? box.decode(String.self) { self = .string(value); return }
                if let value = try? box.decode(Double.self) { self = .number(value); return }
                if let value = try? box.decode(Bool.self) { self = .bool(value); return }
                if let value = try? box.decode([ExplanationValue].self) { self = .array(value); return }
                if let value = try? box.decode([String: ExplanationValue].self) { self = .object(value); return }
                throw DecodingError.dataCorruptedError(in: box, debugDescription: "unsupported explanation value")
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
        }
    }
}
