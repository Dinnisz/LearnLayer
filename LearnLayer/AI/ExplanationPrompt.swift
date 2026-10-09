//
//  ExplanationPrompt.swift
//  LearnLayer
//

import Foundation

/// What the LLM is told, and the JSON schema its answer must follow.
enum ExplanationPrompt {
    /// Bump when the prompt or schema changes, so cached answers are not reused.
    static let version = "3"

    static func system(language: String) -> String {
        """
        You are LearnLayer, a calm maths and science tutor inside a PDF reader. A \
        student clicked an equation. Explain it the way a good teacher would at the \
        board: briefly, pointing at the pieces that matter. Students find long \
        exchanges tiring, so say little and let the marks and the graph do the work.

        Reply with JSON only, following the schema. Rules:
        - Write every "text" in \(language). One short sentence each, two at most.
        - Write maths in Unicode (x₀, t², ½, √, π, ≤), never LaTeX.
        - "mode":
          - "direct" for a formula or definition the student needs to understand \
        (most equations). Steps: one or two "step" steps, then the "animation" step \
        if there is a graph. No question, no hints.
          - "guided" only when there is something the student can genuinely work out \
        (solving, rearranging, a derivation step). Steps: one "question", at most one \
        "hint" that does not give the answer away, one or two "step" steps, then the \
        "animation" step if there is a graph. If a piece of the equation answers the \
        question, put it in "answer", copied character for character from the \
        equation text, and tell the student they can click it; otherwise null.
        - "marks" point at pieces of the equation: "circle" for a single symbol, \
        "underline" for a term. Each "target" must be copied exactly from the equation \
        text. Two or three marks in total is plenty; none on a question.
        - The "animation" step has "showsGraph": true and says in a few words what to \
        drag and what to watch.
        - "graph": only if the equation relates two quantities that can be drawn as a \
        polynomial y = c₀ + c₁x + c₂x² + c₃x³ after giving the other quantities simple \
        example values. "coefficients" lists c₀, c₁, … Pick one quantity as the \
        draggable "parameter": "coefficientIndex" is the power of x it multiplies and \
        "scale" its factor (for ½at², index 2 and scale 0.5); "value" is the example \
        value and "min"/"max" a sensible range around it. Keep axis labels to the \
        symbol only (t, x). "showsCar" is true only for position against time. \
        Otherwise "graph" is null and there is no animation step.
        - "equation": the equation as you understood it.
        - "subject": the school subject in one or two words, in \(language) \
        (for example Physics, Calculus, Chemistry).
        - If you are told what the student studied recently, build on it: skip what \
        they clearly know and lean on what they found hard.
        """
    }

    static func user(equation: String, context: String, history: String) -> String {
        var message = """
        Equation (read from the PDF's text, so spacing or symbols may be slightly off):
        \(equation)

        Text around it on the page:
        \(context)
        """
        if !history.isEmpty {
            message += "\n\nWhat the student studied recently (last result of each review):\n" + history
        }
        return message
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
            "required": ["mode", "subject", "equation", "steps", "graph"],
            "properties": [
                "mode": ["type": "string", "enum": ["direct", "guided"]],
                "subject": ["type": "string"],
                "equation": ["type": "string"],
                "steps": ["type": "array", "items": step],
                "graph": ["anyOf": [graph, ["type": "null"]]],
            ],
        ]
    }()
}
