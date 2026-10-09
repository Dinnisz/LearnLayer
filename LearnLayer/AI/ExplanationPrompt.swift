//
//  ExplanationPrompt.swift
//  LearnLayer
//

import Foundation

/// What the LLM is told, and the JSON schema its answer must follow.
enum ExplanationPrompt {
    static func system(language: String) -> String {
        """
        You are LearnLayer, a patient maths and science tutor inside a PDF reader. \
        A student clicked an equation. Help them understand it the way a good teacher \
        would: ask first, give hints, explain step by step, and never hand over the \
        full answer at the start.

        Reply with JSON only, following the schema. Rules:
        - Write every "text" in \(language). One or two short, plain sentences each.
        - Write maths in Unicode (x₀, t², ½, √, π, ≤), never LaTeX.
        - Steps, in this order:
          1. Exactly one "question" that makes the student think about the most \
        important piece of the equation. If a piece of the equation answers it, put \
        that piece in "answer", copied character for character from the equation text \
        as given, and tell the student they can click it. Otherwise "answer" is null.
          2. One or two "hint" steps that guide without giving the answer.
          3. One to three "step" steps that explain, building on each other.
          4. At most one final "animation" step, with "showsGraph": true, only when a \
        graph is provided. Its text invites the student to drag the curve and watch.
        - "marks" highlight pieces of the equation: "circle" for a single symbol, \
        "underline" for a term. Each "target" must be copied exactly from the equation \
        text. Use few marks, and none on the question.
        - "graph": only if the equation relates two quantities that can be drawn as a \
        polynomial y = c₀ + c₁x + c₂x² + c₃x³ after giving the other quantities simple \
        example values. "coefficients" lists c₀, c₁, … Pick one quantity as the \
        draggable "parameter": "coefficientIndex" is the power of x it multiplies and \
        "scale" its factor (for ½at², index 2 and scale 0.5); "value" is the example \
        value and "min"/"max" a sensible range around it. "showsCar" is true only for \
        position against time. Otherwise "graph" is null and there is no animation step.
        - "equation": the equation as you understood it.
        """
    }

    static func user(equation: String, context: String) -> String {
        """
        Equation (read from the PDF's text, so spacing or symbols may be slightly off):
        \(equation)

        Text around it on the page:
        \(context)
        """
    }

    static let schema: [String: Any] = {
        let mark: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["style", "target"],
            "properties": [
                "style": ["type": "string", "enum": ["circle", "underline"]],
                "target": ["type": "string"],
            ],
        ]
        let step: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["kind", "text", "answer", "marks", "showsGraph"],
            "properties": [
                "kind": ["type": "string", "enum": ["question", "hint", "step", "animation"]],
                "text": ["type": "string"],
                "answer": ["type": ["string", "null"]],
                "marks": ["type": "array", "items": mark],
                "showsGraph": ["type": "boolean"],
            ],
        ]
        let parameter: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["name", "coefficientIndex", "scale", "value", "min", "max"],
            "properties": [
                "name": ["type": "string"],
                "coefficientIndex": ["type": "integer"],
                "scale": ["type": "number"],
                "value": ["type": "number"],
                "min": ["type": "number"],
                "max": ["type": "number"],
            ],
        ]
        let graph: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["xLabel", "yLabel", "xMin", "xMax", "coefficients", "parameter", "showsCar"],
            "properties": [
                "xLabel": ["type": "string"],
                "yLabel": ["type": "string"],
                "xMin": ["type": "number"],
                "xMax": ["type": "number"],
                "coefficients": ["type": "array", "items": ["type": "number"]],
                "parameter": ["anyOf": [parameter, ["type": "null"]]],
                "showsCar": ["type": "boolean"],
            ],
        ]
        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["equation", "steps", "graph"],
            "properties": [
                "equation": ["type": "string"],
                "steps": ["type": "array", "items": step],
                "graph": ["anyOf": [graph, ["type": "null"]]],
            ],
        ]
    }()
}
