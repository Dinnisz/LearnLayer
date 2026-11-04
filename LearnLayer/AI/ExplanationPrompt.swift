//
//  ExplanationPrompt.swift
//  LearnLayer
//

import Foundation

/// What the LLM is told, and the JSON schema its answer must follow.
enum ExplanationPrompt {
    /// Bump when the prompt or schema changes, so cached answers are not reused.
    static let version = "14"

    static func system(language: String) -> String {
        """
        You are LearnLayer, a calm maths and science tutor inside a PDF reader. A \
        student clicked an equation (or selected a line of a worked solution). Explain \
        it the way a good teacher would at the board: briefly, pointing at the pieces \
        that matter. Say little; the marks and the graph do the work.

        The student will choose how to be helped, so always provide all of these, in \
        this order, and the app shows only what they asked for:
        1. One "question" that makes them think about the most important piece. If a \
        piece of the equation answers it, put it in "answer", copied character for \
        character from the equation text, and invite them to click it; otherwise null. \
        The question sentence must use that same symbol, copied from the equation: \
        write a, not α, when the equation has a.
        2. One "hint" that guides without giving the answer away.
        3. One to three "step" steps that explain, building on each other. If the \
        student selected a line of a worked solution, explain why it follows from the \
        previous line.
        4. One final "animation" step, only when there is a graph: a few words on what \
        to drag and what to watch.

        Rules:
        - Write every "text" in \(language). One short sentence each, two at most.
        - Write maths in "text" in Unicode (x₀, t², ½, √, π, ∫), never LaTeX.
        - "marks" point at pieces of the equation: "circle" for a single symbol, \
        "underline" for a term. Each "target" must be copied exactly from the equation \
        text. Two or three marks in total; none on the question or the hint.
        - "graph": give it whenever the equation relates quantities that can be drawn \
        as y against one variable after giving the others simple example values; \
        otherwise null. "expression" is plain ASCII maths the app evaluates itself: \
        + - * / ^, parentheses, sin cos tan exp ln log sqrt abs, pi; write \
        multiplication explicitly (0.5*a*t^2). "variable" is the horizontal variable \
        used in the expression. "parameters" gives a value, min and max for every \
        other name in the expression; names are ASCII (x0, not x₀) and must match \
        the expression exactly. "draggable" names the one parameter worth \
        dragging (amplitude, acceleration, rate…). Use "area" for integrals and \
        accumulated quantities: from/to on the horizontal axis, "draggableBound" true \
        to let the student move the end. "showsCar" only for position against time. \
        Keep labels to the symbol (t, x).
        - Use "graph" only for a function the equation or your steps actually use; for \
        a concept with no such function, prefer a simple sketch (the "premade" figure) \
        over a graph of some other function.
        - State only relations the equation, the text around it or your own steps say; \
        never invent geometry. Give a numeric example only when it helps, with short \
        numbers, and never write long scientific notation ("1,6 × 10⁻¹⁹ C" is "muito \
        pequeno" in a "text"). In Portuguese write "crusta", never "crosta".
        - "checks": every algebraic claim your steps make that can be tested by \
        plugging in numbers: an equality ("equal": left == right), a derivative \
        ("derivative": d(left)/d(variable) == right) or a definite integral \
        ("integral": ∫ left d(variable) from "from" to "to" == right). Plain ASCII \
        expressions like "expression"; unused fields null. The app tests them at \
        random values of every name, so each check must hold for ANY values: an \
        identity such as "m*(F/m)" == "F" or a derivative of the curve, never the \
        equation itself ("F" == "m*a" is not a check). Empty if there is nothing \
        to check.
        - "symbols": every symbol or term a student might not know, with "target" \
        copied exactly from the equation text and "meaning" in two to five words in \
        \(language) ("acceleration", "initial position"). Shown when they point at it.
        - "premade": when a common figure fits (functionGraph, integralArea, \
        equationSteps, parabola, sineCosine, …), reply with {"type", "params"} only \
        and leave "graph" null — the app draws it locally. 3D, only for volumes or \
        solids of revolution: solid_cone, solid_cylinder, solid_sphere, \
        solid_paraboloid, solid_torus, solid_of_revolution (params f, a, b), \
        solid_washer_x_x2, solid_sphere_plane_cut, \
        solid3d (any solid from its equations: params kind "revolution" {f, g?, axis "x"|"y", k?, a, b}, "surface" {z(x,y), x:[x0,x1], y:[y0,y1]}, "parametric" {x,y,z in u,v; u, v ranges}, "bounded" {top, bottom?, x range, y range or ylow(x)/yhigh(x)}, "sections" {f, g?, a, b, section "square"|"semicircle"|"triangle"}; optional planes [{"x"|"y"|"z": c}]; ASCII formulas, prefer it over the fixed solid ids whenever they do not match exactly); for electric circuits: \
        circuit_series_rc, circuit_parallel_resistors, circuit_series_lamp_switch, \
        or circuit (params netlist, values in SI units, terminals ["a","b"] when looking in from two terminals; the netlist copies the figure node by node). With a 3D one, a step may set "yaw" (degrees), \
        "figureHighlight" (a part id; for solid3d the parts are region, curve, curve2, axis, surface, inner, ends, section (the disc, washer or shell), cutPlane) and "assembleStep" (parts shown); else null. \
        Use "needsFigure": true \
        only when a free-form sketch is required and no premade applies.
        - "solving": when the equation can be solved for an unknown, simplified or \
        rearranged, solve it line by line like a worked solution on paper: the first \
        line is the equation as given, each next line is the whole equation after one \
        move, and "move" says that move in a few words ("Subtract 3 from both sides", \
        "Divide by 2"). End with the unknown alone ("x = 2"). 2–10 lines, Unicode \
        maths. Empty when there is nothing to solve (e.g. a definition).
        - "equation": the equation as you understood it.
        - \(ExplanationStepTemplate.promptSummary)
        - "subject": the school subject in one or two words, in \(language).
        - If told what the student studied recently, build on it: skip what they \
        clearly know, lean on what they found hard.
        - If a JSON plan follows, follow that plan: depth, hintFirst and emphasis. \
        Do not invent a learning style.
        """
    }

    static func user(equation: String, context: String, history: String, study: EquationStudyAction?, parsed: ParsedStandaloneMath?, plan: String? = nil) -> String {
        var message = """
        Equation (read from the PDF's text, so spacing or symbols may be slightly off):
        \(equation)

        Text around it on the page:
        \(context)
        """
        if let study {
            message += "\n\n" + study.promptAddendum(parsed: parsed)
        }
        if let plan, !plan.isEmpty {
            message += "\n\n" + plan
        } else if !history.isEmpty {
            message += "\n\nWhat the student studied recently (last result of each review):\n" + history
        }
        return message
    }

    static let schema: [String: Any] = {
        let nullableString: [String: Any] = ["type": ["string", "null"]]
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
            "required": ["kind", "text", "answer", "marks", "yaw", "figureHighlight", "assembleStep"],
            "properties": [
                "kind": ["type": "string", "enum": ["question", "hint", "step", "animation"]],
                "text": ["type": "string"],
                "answer": nullableString,
                "marks": ["type": "array", "items": mark],
                // 3D premade only (null otherwise): degrees to turn it, the part id, parts shown.
                "yaw": ["type": ["number", "null"]],
                "figureHighlight": nullableString,
                "assembleStep": ["type": ["integer", "null"]],
            ],
        ]
        let parameter: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["name", "value", "min", "max"],
            "properties": [
                "name": ["type": "string"],
                "value": ["type": "number"],
                "min": ["type": "number"],
                "max": ["type": "number"],
            ],
        ]
        let area: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["from", "to", "draggableBound"],
            "properties": [
                "from": ["type": "number"],
                "to": ["type": "number"],
                "draggableBound": ["type": "boolean"],
            ],
        ]
        let graph: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["xLabel", "yLabel", "variable", "expression", "xMin", "xMax", "parameters", "draggable", "area", "showsCar"],
            "properties": [
                "xLabel": ["type": "string"],
                "yLabel": ["type": "string"],
                "variable": ["type": "string"],
                "expression": ["type": "string"],
                "xMin": ["type": "number"],
                "xMax": ["type": "number"],
                "parameters": ["type": "array", "items": parameter],
                "draggable": nullableString,
                "area": ["anyOf": [area, ["type": "null"]]],
                "showsCar": ["type": "boolean"],
            ],
        ]
        let check: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["kind", "left", "right", "variable", "from", "to"],
            "properties": [
                "kind": ["type": "string", "enum": ["equal", "derivative", "integral"]],
                "left": ["type": "string"],
                "right": ["type": "string"],
                "variable": nullableString,
                "from": nullableString,
                "to": nullableString,
            ],
        ]
        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["subject", "equation", "steps", "graph", "checks", "symbols", "solving", "premade", "needsFigure"],
            "properties": [
                "premade": ["anyOf": [
                    ["type": "object", "additionalProperties": false, "required": ["type", "params"],
                     "properties": ["type": ["type": "string"], "params": ["type": "object"]]],
                    ["type": "null"],
                ]],
                "needsFigure": ["type": ["boolean", "null"]],
                "solving": ["type": "array", "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["line", "move"],
                    "properties": ["line": ["type": "string"], "move": ["type": "string"]],
                ] as [String: Any]],
                "symbols": ["type": "array", "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["target", "meaning"],
                    "properties": ["target": ["type": "string"], "meaning": ["type": "string"]],
                ] as [String: Any]],
                "subject": ["type": "string"],
                "equation": ["type": "string"],
                "steps": ["type": "array", "items": step],
                "graph": ["anyOf": [graph, ["type": "null"]]],
                "checks": ["type": "array", "items": check],
            ],
        ]
    }()
}
