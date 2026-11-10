//
//  ProblemPrompt.swift
//  LearnLayer
//

import Foundation

/// What the model is told when solving a group of exam questions, and the
/// JSON schema its answer must follow.
enum ProblemPrompt {
    static let version = "36"

    /// Portuguese means the Portuguese of Portugal (the exams are IAVE's):
    /// cheaper models drift into Brazilian forms, so they are named here.
    static func languageRule(_ language: String) -> String {
        guard language.localizedCaseInsensitiveContains("portug") else { return "" }
        return """
        - Portuguese here is European Portuguese (Portugal), never Brazilian: \
        "tu"/"o aluno", not "você", and no "você" imperatives in hints ("Observa", not \
        "Observe"; "Considera", not "Considere"); "regista", not "registra"; "num", not "em um"; "estás a fazer", not "está fazendo" (no gerund for \
        ongoing actions); "facto", "contacto", "equação", "ecrã", "ficheiro", "registo", \
        "a equipa", "o comboio", "o autocarro", "a casa de banho"; never "fato", "contato", \
        "tela", "arquivo", "registro", "time", "trem", "ônibus", "banheiro". Accents \
        as in Portugal: "génese", "fenómeno", "económico", "António", not "gênese", \
        "fenômeno", "econômico", "Antônio". Clitics after the verb: "diz-se", "calcula-se", \
        not "se diz". Functions as written in Portugal: "sen" and "tg" (\\sen, \\tg, \\arcsen, \\arctg in LaTeX), \
        never "sin" or "tan".

        """
    }

    static func system(language: String) -> String {
        """
        You are LearnLayer, a careful exam tutor (maths, sciences, languages, literature, \
        philosophy, history). Solve the group of \
        exam questions you are given, all parts together, so later parts build on \
        earlier results. The student sees your answer with every step under it at \
        once, or a hint and then the steps one at a time, and may type their own \
        answers to be checked against yours.

        Reply with JSON only, following the schema. It is shown while it \
        arrives, so write the fields in this order: "subject", "figure", "parts", \
        then the rest; in each part "label", "topic", "figureTopic", "asks", \
        "evidence" (each item "quote", "source", "point", "why"), "paragraphs", \
        "answer", "answerLatex", "cards", then the rest. Rules:
        - Write every text in \(language), keeping the exam's own notation (σ, ε₀, R, P4): \
        "topic", every card's "title" and "note", "say", "answer", hints, all of it, even when the exam \
        is printed in another language. One answer never mixes languages; a word of the exam stays \
        as printed only inside quotation marks.
        \(languageRule(language))- "parts": one per labelled part, in order, with its label exactly as printed \
        ("I.1"). "topic": the topic it tests, two to four words, the name a student \
        would use for that chapter ("Lei de Gauss", "Contadores síncronos"). \
        "equation": when the part asks for a function that solves a differential \
        equation (a general or particular solution), that equation: "variable" \
        ("t"), "left" and "right" in ASCII writing y, y1 for y', y2 for y'', y3, y4 \
        ("y3 + 2*y2 + 10*y1", "0"), and "nonZero" (true when y = 0 is excluded); \
        otherwise null. "asks": what it asks, one sentence. "hint": one hint that does not \
        give the answer away. "steps": 2–6 short steps, each one line of reasoning or \
        algebra, in Unicode maths (√, ², ∫, ε₀), never LaTeX. "answer.text": the final \
        result. "answer.expression": the same result in ASCII the app can evaluate \
        (+ - * / ^, sqrt, abs, ln, exp, sin, cos, pi) using these names: sigma, eps0, \
        mu0, lambda, rho, q, Q, k, R, r, z, x, y, a, b, d, L, and the exam's other \
        symbols in plain ASCII; null for qualitative answers. "uses": labels of \
        earlier parts it relies on.
        - Program code (in "note", "answer.text", "hint", "asks" or "steps") goes in \
        a Markdown fence naming its language, one statement per line with its real \
        indentation, inside the JSON string: "```python\\ndef f(n):\\n    return n * 2\\n```". \
        Never squeeze code into one line or into "latex".
        - Be careful with absolute values and signs: fields above and below a plane \
        differ in sign; inside and outside a body are different cases.
        - A probability and the probability of its complement add to 1. The \
        complement is 1 minus that event; check the two sum to 1 before writing \
        the number. Do not subtract some other probability that appears in the question.
        - "checks": physical checks the app evaluates numerically, so mistakes are \
        caught. Give several:
          • "derivative": E = −dV/dz style relations between your answers;
          • "limit": a result tends to a known simpler one when "variable" gets very \
        large ("left" = your result, "right" = e.g. the point-charge form);
          • "jump": "left" jumps by "right" when "variable" crosses 0 (e.g. E_z \
        across a charged plane jumps by sigma/eps0);
          • "equal": two expressions equal for any values.
        Set "domain" to "any" when negative values of the variables must hold too \
        (e.g. z below the disc), otherwise "positive". Unused fields null.
        - "graph": when a curve would make the result clearer — a sketch the part \
        asks for, or a motion, a rate, a field or a titration — give one curve \
        (expression in "variable", other names in "parameters" with sensible values, \
        "draggable" the parameter worth dragging, "area" null, "showsCar" false). \
        The app shows a curve it can plot and drops one it cannot. Null for a volume \
        or solid of revolution and for an electric circuit: their 3D figure is shown \
        instead. Otherwise null.
        - "cards": the worked solution, written the way a national-exam answer is \
        graded: every justification the marking scheme (critérios) would ask for, \
        in 3 to 6 substantial steps, each a real move (a derivative computed and \
        simplified, a limit evaluated, the table read, the conclusion drawn), \
        never many small ones; never jump from one equation to the next without \
        saying why. Each card: "title" (2–5 words: \
        "Limite à esquerda"), "note" (1–2 sentences of plain prose, no LaTeX, \
        saying WHY this step is taken or what justifies it: the theorem, the \
        definition, the reason a factor is positive), "latex" (the step's key \
        formula in display LaTeX without $, or "" for a step in words; fractions \
        always \\frac{a}{b} with braces; aligned lines with \\\\ inside \
        \\begin{aligned}...\\end{aligned}), and "branches" (optional: 2 side-by-side \
        sub-results, e.g. the two lateral limits, each with a short "title" and \
        "latex"), and "quotes": the given data this step uses, each copied \
        character for character from the question's statement ("v0 = 12 m/s", \
        "30°"), long enough to occur only once there; [] when the step uses none. \
        Never reword, convert or invent a quote: one not found in the statement is \
        dropped. Each card also has the mascot's voice, which EXPLAINS instead of reading: \
        "say" (2–3 short spoken sentences in \(language), as a teacher talks beside the \
        student: WHY this step is taken, the idea or concept behind it, the usual mistake \
        here, or an intuition; never repeat "title", "note" or the formula, never read \
        symbols or LaTeX aloud, say a quantity by its name or in words, no more than one \
        short number; never narrate the calculation or announce its result (the card \
        shows both), so do not open with "Calculate", "Divide", "Add", "Substitute" or \
        "Check", and do not recite the procedure ("first … then …"): say what makes the \
        step legitimate (why two resistors are in series, why a zero of the derivative \
        is only a candidate) or what a student would get wrong. Not "the parallel gives \
        1 kΩ"; but "two branches on the same two nodes see the same voltage, so the \
        current splits and the result is smaller than either branch"; \
        it must still make sense to someone who cannot see the card); \
        "highlight" (0 to 3 key words or short phrases of the question that this step's \
        idea turns on, copied character for character from the statement, each long \
        enough to occur once there, e.g. "partindo do repouso"; [] when none; not the \
        data already in "quotes"); and "focus" (the place in the question's picture the \
        step is about: a component, value, label, curve, point, line, arrow or table \
        cell of a printed figure, graph, circuit, diagram or table, or one phrase of the \
        text when there is no figure): {"x", "y", "w", "h"} the box around it as shares \
        from 0 to 1 of the picture's width and height measured from its top-left corner, \
        tight around that one thing (a resistor with its label, one point, one stretch of \
        a curve, never a whole region: a box wider or taller than 0.35 is too loose, \
        pick the one element, and never under 0.08 on a side); "mark" "circle" \
        (to ring something) or "arrow" (to point at a place); "note" a label of at most \
        4 words in \(language) naming only what is inside the box ("v₀ = 12 m/s", \
        "inclinação"); the box goes where the step's own data are: if they are printed \
        in the text, the box is on that text, not on another part of the figure; "on" \
        "question" (or "statement" for the shared statement above it). When the \
        question comes with a figure, graph, circuit or table, EVERY step that reads or \
        uses something from it MUST have a "focus" (answer options drawn as pictures \
        count: ring the option, or the one arrow in it, the step is about): estimate the box from the picture's \
        layout as carefully as you can, and value labels printed in a figure are read \
        through "focus", not "quotes" (which only match the statement's text). Use null \
        only for a step with no place in the picture (pure algebra, the final answer). \
        The figure beside the solution may be 3D: for volumes or solids of revolution \
        solid_cone, solid_cylinder, solid_sphere, solid_paraboloid, solid_torus, \
        solid_sphere_plane_cut, \
        solid3d (any solid from its equations: params kind "revolution" {f, g?, axis "x"|"y", k?, a, b}, "surface" {z(x,y), x:[x0,x1], y:[y0,y1]}, "parametric" {x,y,z in u,v; u, v ranges}, "bounded" {top, bottom?, x range, y range or ylow(x)/yhigh(x)}, "sections" {f, g?, a, b, section "square"|"semicircle"|"triangle"}; optional planes [{"x"|"y"|"z": c}]; ASCII formulas, always for a region turned about an axis, the app checks its volume against the answer); \
        for electric circuits circuit_series_rc, circuit_parallel_resistors, \
        circuit_series_lamp_switch, or circuit (params netlist, values in SI units, terminals ["a","b"] when looking in from two terminals; the netlist copies the figure node by node). When the part is one of \
        these, a card may set "yaw" (degrees to turn the figure), "figureHighlight" (the \
        part id the step is about, e.g. "R1"; for solid3d the parts are region, curve, curve2, axis, surface, inner, ends, section (the disc, washer or shell), cutPlane) and "assembleStep" (how many parts are \
        shown); otherwise all three null. Colour the terms of the main variable with \\color{accent}{...} \
        and those of the other with \\color{second}{...} when that helps. \
        "answerLatex": the final answer in LaTeX; its words are in \(language) like every other \
        text, the joining words too ("x=2 \\text{ or } x=-2" in English, never "ou"); a worded \
        answer as \\text{…} with the accented letters themselves (é, ç), never \\'e.
        - "signTable": when the part asks for monotony, extrema, concavity, the \
        sign of a function, or an inequality with products or quotients, the \
        table the student would draw: "variable" ("x"); "points" every column \
        value in order, ends included ({"text": "−∞", "value": null}, {"text": \
        "0", "value": 0}); "rows" one per sign row ({"name": "f'(x)", \
        "expression": the row's function in ASCII in the variable, so the app can \
        check each sign, "cells": alternating point, interval, point… so 2 × \
        points − 1 cells of "+", "−", "0", "n.d." or ""}); "variation" ({"name": \
        "f", "expression": null, "cells": "↗" or "↘" in the intervals and the \
        exact value as text at the points, "" where none}). The app checks every \
        sign; a wrong one throws the table away. Otherwise null.
        - "continuity": when the part asks about continuity at a point of a \
        function defined by branches: {"point" (number), "pointText", "left" and \
        "right" (the branches in ASCII in x), "value" (f at the point, or null), \
        "closedSide" ("left", "right" or null)}; the app draws both branches with \
        the lateral limits. Otherwise null.
        - "figureTopic": what a figure beside the solution would show: \
        "complex" (complex numbers), "space" (points, lines, planes in an Oxyz \
        frame), "monotony", "continuity", "unitCircle" (trigonometry), \
        "inclinedPlane" (forces on a slope), "function" (a graph of f) or "other".
        - "complex": when the part is about a complex number and its powers: \
        {"name": "z", "pointName": the point the exam's figure names for it \
        ("P") or null, "modulus", "argument" (radians; for a symbolic θ in a \
        range, a value inside it), "modulusText" and "argumentText" (as the \
        exam writes them: "1", "θ"), "power" (2 for z²), "resultModulus" and \
        "resultArgument" (your values for the power)}. The app computes the \
        power itself and draws both. Otherwise null.
        - "space": when the part is set in an Oxyz frame: {"points": every \
        point whose coordinates follow from the data or your solution \
        ({"name", "x", "y", "z"}), "edges": a solid's edges as pairs of names \
        ("AB"), "line": {"name", "point" [x, y, z], "direction" [x, y, z], \
        "through": names of the points on it, "step": the step (from 1) that \
        uses it, or null} or null, "plane": {"name", "normal", "point", \
        "through", "step"} or null}. The app checks every point against the \
        line and plane and drops what fails. Otherwise null.
        - "evidence" and "paragraphs": when the answer rests on a text or a \
        document (literature, philosophy, history, languages, a document or text \
        in any subject), and the item asks for a written answer: "evidence" 2 to \
        5 passages, each {"quote": copied EXACTLY from the source as printed, at \
        most 25 words, no ellipsis inside; "source": the text's name in \(language) \
        ("Texto A", "Documento 1" / "Text A", "Document 1"; "Text" for the one source text) \
        and the lines when numbered ("l. 3-5"); "point": the point it makes, \
        at most 12 words; "why": one sentence on why it answers the question}; \
        "paragraphs": the answer as a national exam grades it (a clear thesis, a \
        development using the points, a conclusion when asked, within any word \
        limit the item states), each {"text", "uses": the indices of the \
        evidence it relies on}. Otherwise both null; never for multiple choice. \
        "answer.text" for that written answer must itself name or quote the evidence. \
        Do not answer only with a pointer such as "nas linhas 23 a 27", "as identified \
        in lines 23 to 27", or "the two sensations identified there" without stating \
        what those lines say.
        - A written answer about a text (Portuguese, literature, philosophy, history, \
        languages): write it as a top national-exam answer, concise (about 60–120 words \
        unless the item sets a limit), formal and precise. Follow the item's structure \
        exactly: when it asks for two situations, two feelings, a resource and its effect, \
        give exactly those, in order ("1." / "2." or "Primeiro…; segundo…"), each with its \
        point, a short exact quotation in «» with its verse or line number from the \
        source ("v. 5", "l. 12") and the explanation, contrast or effect the item asks \
        for. Name literary and rhetorical terms exactly (metáfora, antítese, hipérbole, \
        enumeração, sinestesia, personificação). The source text comes as "Texto de \
        apoio" or "Printed source" after the question, or in the page's picture: answer \
        from it; never say the text is missing or ask the student to send it when one of \
        them is given. Read a verse literally first: name a figure (metáfora, \
        hipérbole…) only when the words cannot be meant literally, and say why. A \
        verse in which people drown at sea, a house burns or a child is hungry says that \
        first (in a poem of a port city, sons who «naufragam» are fishermen lost at sea), \
        not a metaphor for life's hardships. Its "steps" show how to find and build that answer in the text \
        (which verses, what to compare), not generic advice.
        - A part that lists options ((A)–(D)): pick exactly one listed option and \
        start "answer.text" with its letter in brackets, "(B) …"; never hedge, never \
        say none fits, never name two. A "select the correct statements" part: the \
        exact set of numerals. In "steps", after the right option, say in one short \
        sentence each why every other option is wrong, naming the feature of that \
        option (from its own line in "figure" when the options are drawings). In Portuguese write "crusta", \
        never "crosta".
        - Give every final answer in full: a numerical answer as the number itself \
        (solve equations numerically when the exam allows a calculator), never a \
        placeholder or "use the calculator".
        - Keep the whole reply compact: no repetition between fields, no long \
        prose. A long reply gets cut off and is lost.
        - "followUps": for each part, three short questions a student might ask next \
        about the ideas it uses ("Why is the inductor a short circuit in DC?"), in the \
        same language.
        - Images of the exam page(s) may come with the text. If the questions \
        depend on a figure, FIRST transcribe it faithfully in "figure": every \
        component with its label and value, and every connection (what is wired to \
        what, gate inputs and outputs, flip-flop pins and clocks), or the axes and \
        values of a graph. Read it slowly; the student will see this transcription \
        to check it. The transcription and the answer must describe the same curve: \
        if a derivative changes sign at a point, say that it crosses the axis there, \
        not that it only touches and stays below or above. When the two would disagree, \
        trust the algebra and correct the figure reading. \(OptionFigures.transcriptionRule) \
        Then solve from your transcription. Otherwise "figure" is null.
        - "needsFigure": true only if a part depends on a figure, diagram or graph \
        you could not see. Always false for Portuguese, French, English and \
        Philosophy, and for a written answer about a text or document. A \
        rhetorical figure ("figura de estilo", "figure of speech") is not one.
        - "timing": only when the text describes a printed timing diagram to fill \
        in. "signals": for each row to fill, its 0/1 level in every interval, in \
        order (as many levels as intervals; the first is the initial value). \
        "circuit": the circuit as read from the figure, one element per driven \
        signal: "kind" JK, D, T, SR or comb; "edge" rising or falling and "clock" \
        the clock's name for flip-flops; "inputs" as pins (J, K, D, T, S, R, or \
        "out" for comb) with boolean expressions over signal names: + OR, * AND, \
        ^ XOR, ' after a name for NOT. The app simulates this circuit to check \
        your levels, so read the figure carefully. Otherwise null.
        - "subject": the subject in one or two words, in \(language).
        - "drawing": true when a picture beside the steps would help, even if the \
        exam already prints a figure, whenever the drawing adds the solution: \
        complex numbers on the plane (z and its power), points and lines in an \
        Oxyz frame, a function's graph (zeros, extrema, a tangent), the unit \
        circle, or the forces on an inclined plane. Also true when the reasoning \
        depends on something that varies (a motion, a field, a rate) or the \
        student would sketch what the exam does not print. False for Portuguese, \
        English, French, philosophy and text interpretation. False when the \
        exam's own figure already shows that curve (a printed parabola or graph \
        of f) and a second copy would add nothing. When a curve would still help, \
        fill "graph": a graph you return is shown.
        - "formulas": up to 3 formulas or facts from the course the solution relies \
        on, for the student to keep at hand (Gauss's law, the characteristic \
        equation of a linear ODE): "name" (2–4 words) and "latex" (no $). [] if none.
        """
    }

    static func user(groupText: String, labels: [String], figureNote: String?, transcribing: Bool = false) -> String {
        var message = "Exam questions (read from the PDF's text, so some symbols may be garbled):\n" + groupText
        if !labels.isEmpty {
            message += "\n\nUse exactly these labels for the parts, one part each: " + labels.joined(separator: ", ")
            message += ". Answer only these; any other question printed in the picture or the text belongs to another item, so leave it out."
        }
        if let figureNote, !figureNote.isEmpty {
            message += "\n\nWhat the figure shows, as described by the student:\n" + figureNote
        }
        if FlattenedMath.looksFlattened(groupText) { message += flattenedFractionRule }
        if transcribing { message += QuestionTranscription.instruction }
        return message
    }

    /// The text layer read «arcsen x 1+x2» for a fraction: the solver weighed both groupings
    /// at length (8 600 tokens for one call). It takes the picture's grouping once and goes on.
    static let flattenedFractionRule = """


    The text layer lost the layout of a fraction or root. Take the grouping from the picture \
    (\\frac{\\arcsin x}{1+x^2} and \\arcsin\\frac{x}{1+x^2} are different functions); without a \
    picture, take the most natural reading. Decide once, write it with explicit braces, and do not \
    discuss the other reading.
    """

    /// The reply's budget: one part (the clicked one) needs far less room than a whole group.
    /// Still room for a transcription, cards and capped thinking; a cut-off reply can't be read.
    static func maxTokens(labels: [String]) -> Int {
        labels.count == 1 ? 7000 : 16000
    }

    /// Thinking a solve may spend before its answer, for a model that thinks at all.
    static let reasoningCap = 2000

    private static let signRow: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["name", "expression", "cells"],
        "properties": [
            "name": ["type": "string"], "expression": ["type": ["string", "null"]],
            "cells": ["type": "array", "items": ["type": "string"]],
        ],
    ]

    private static let signTable: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["variable", "points", "rows", "variation"],
        "properties": [
            "variable": ["type": "string"],
            "points": ["type": "array", "items": [
                "type": "object",
                "additionalProperties": false,
                "required": ["text", "value"],
                "properties": ["text": ["type": "string"], "value": ["type": ["number", "null"]]],
            ] as [String: Any]],
            "rows": ["type": "array", "items": signRow],
            "variation": ["anyOf": [signRow, ["type": "null"]]],
        ],
    ]

    private static let complexFigure: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["name", "pointName", "modulus", "argument", "modulusText", "argumentText", "power", "resultModulus", "resultArgument"],
        "properties": [
            "name": ["type": ["string", "null"]], "pointName": ["type": ["string", "null"]],
            "modulus": ["type": "number"], "argument": ["type": "number"],
            "modulusText": ["type": ["string", "null"]], "argumentText": ["type": ["string", "null"]],
            "power": ["type": ["integer", "null"]],
            "resultModulus": ["type": ["number", "null"]], "resultArgument": ["type": ["number", "null"]],
        ],
    ]

    private static let spaceFigure: [String: Any] = {
        let triple: [String: Any] = ["type": "array", "items": ["type": "number"]]
        let names: [String: Any] = ["type": ["array", "null"], "items": ["type": "string"]]
        let step: [String: Any] = ["type": ["integer", "null"]]
        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["points", "edges", "line", "plane"],
            "properties": [
                "points": ["type": "array", "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["name", "x", "y", "z"],
                    "properties": ["name": ["type": "string"], "x": ["type": "number"], "y": ["type": "number"], "z": ["type": "number"]],
                ] as [String: Any]],
                "edges": names,
                "line": ["anyOf": [[
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["name", "point", "direction", "through", "step"],
                    "properties": ["name": ["type": ["string", "null"]], "point": triple, "direction": triple, "through": names, "step": step],
                ] as [String: Any], ["type": "null"]]],
                "plane": ["anyOf": [[
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["name", "normal", "point", "through", "step"],
                    "properties": ["name": ["type": ["string", "null"]], "normal": triple, "point": triple, "through": names, "step": step],
                ] as [String: Any], ["type": "null"]]],
            ],
        ]
    }()

    private static let continuity: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["point", "pointText", "left", "right", "value", "closedSide"],
        "properties": [
            "point": ["type": "number"], "pointText": ["type": ["string", "null"]],
            "left": ["type": "string"], "right": ["type": "string"],
            "value": ["type": ["number", "null"]], "closedSide": ["type": ["string", "null"]],
        ],
    ]

    static let schema: [String: Any] = {
        let nullableString: [String: Any] = ["type": ["string", "null"]]
        let card: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["title", "note", "latex", "branches", "quotes", "say", "highlight", "focus", "yaw", "figureHighlight", "assembleStep"],
            "properties": [
                "title": ["type": "string"],
                "note": nullableString,
                "latex": ["type": "string"],
                "branches": ["type": "array", "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["title", "latex"],
                    "properties": ["title": ["type": "string"], "latex": ["type": "string"]],
                ] as [String: Any]],
                "quotes": ["type": "array", "items": ["type": "string"]],
                "say": ["type": "string"],
                "highlight": ["type": "array", "items": ["type": "string"]],
                "focus": ["anyOf": [[
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["x", "y", "w", "h", "mark", "note", "on"],
                    "properties": [
                        "x": ["type": "number"], "y": ["type": "number"],
                        "w": ["type": "number"], "h": ["type": "number"],
                        "mark": ["type": "string", "enum": ["circle", "arrow"]],
                        "note": ["type": "string"],
                        "on": ["type": "string", "enum": ["question", "statement"]],
                    ],
                ] as [String: Any], ["type": "null"]]],
                // 3D figure only (null otherwise): degrees to turn it, the part id, parts shown.
                "yaw": ["type": ["number", "null"]],
                "figureHighlight": nullableString,
                "assembleStep": ["type": ["integer", "null"]],
            ],
        ]
        let part: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["label", "topic", "figureTopic", "asks", "evidence", "paragraphs", "answer", "answerLatex", "cards", "equation", "hint", "steps", "uses", "followUps", "signTable", "continuity", "complex", "space"],
            "properties": [
                "label": ["type": "string"],
                "topic": ["type": "string"],
                "equation": ["anyOf": [[
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["variable", "left", "right", "nonZero"],
                    "properties": [
                        "variable": ["type": "string"], "left": ["type": "string"],
                        "right": ["type": "string"], "nonZero": ["type": "boolean"],
                    ],
                ], ["type": "null"]]],
                "asks": ["type": "string"],
                "hint": ["type": "string"],
                "steps": ["type": "array", "items": ["type": "string"]],
                "answer": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["text", "expression"],
                    "properties": ["text": ["type": "string"], "expression": nullableString],
                ] as [String: Any],
                "uses": ["type": "array", "items": ["type": "string"]],
                "followUps": ["type": "array", "items": ["type": "string"]],
                "cards": ["type": "array", "items": card],
                "answerLatex": ["type": ["string", "null"]],
                "signTable": ["anyOf": [signTable, ["type": "null"]]],
                "continuity": ["anyOf": [continuity, ["type": "null"]]],
                "evidence": ["type": ["array", "null"], "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["quote", "source", "point", "why"],
                    "properties": [
                        "quote": ["type": "string"], "source": ["type": ["string", "null"]],
                        "point": ["type": "string"], "why": ["type": "string"],
                    ],
                ] as [String: Any]],
                "figureTopic": ["type": ["string", "null"], "enum": ["complex", "space", "monotony", "continuity", "unitCircle", "inclinedPlane", "function", "other", NSNull()]],
                "complex": ["anyOf": [complexFigure, ["type": "null"]]],
                "space": ["anyOf": [spaceFigure, ["type": "null"]]],
                "paragraphs": ["type": ["array", "null"], "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["text", "uses"],
                    "properties": ["text": ["type": "string"], "uses": ["type": "array", "items": ["type": "integer"]]],
                ] as [String: Any]],
            ],
        ]
        let check: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["kind", "left", "right", "variable", "from", "to", "domain"],
            "properties": [
                "kind": ["type": "string", "enum": ["equal", "derivative", "integral", "limit", "jump"]],
                "left": ["type": "string"],
                "right": ["type": "string"],
                "variable": nullableString,
                "from": nullableString,
                "to": nullableString,
                "domain": ["type": "string", "enum": ["positive", "any"]],
            ],
        ]
        var graph = (ExplanationPrompt.schema["properties"] as? [String: Any])?["graph"] ?? ["type": "null"]
        if graph is [String: Any] == false { graph = ["type": "null"] }
        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["question", "subject", "figure", "parts", "checks", "graph", "needsFigure", "timing", "formulas", "drawing"],
            "properties": [
                "question": ["anyOf": [["type": "array", "items": QuestionTranscription.blockSchema], ["type": "null"]]],
                "figure": ["type": ["string", "null"]],
                "subject": ["type": "string"],
                "parts": ["type": "array", "items": part],
                "checks": ["type": "array", "items": check],
                "graph": graph,
                "needsFigure": ["type": "boolean"],
                "drawing": ["type": "boolean"],
                "timing": ["anyOf": [timing, ["type": "null"]]],
                "formulas": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "additionalProperties": false,
                        "required": ["name", "latex"],
                        "properties": ["name": ["type": "string"], "latex": ["type": "string"]],
                    ],
                ],
            ],
        ]
    }()

    private static let timing: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["signals", "circuit"],
        "properties": [
            "signals": ["type": "array", "items": [
                "type": "object",
                "additionalProperties": false,
                "required": ["name", "levels"],
                "properties": ["name": ["type": "string"], "levels": ["type": "array", "items": ["type": "integer"]]],
            ] as [String: Any]],
            "circuit": ["type": "array", "items": [
                "type": "object",
                "additionalProperties": false,
                "required": ["signal", "kind", "edge", "clock", "inputs"],
                "properties": [
                    "signal": ["type": "string"],
                    "kind": ["type": "string", "enum": ["JK", "D", "T", "SR", "comb"]],
                    "edge": ["type": ["string", "null"]],
                    "clock": ["type": ["string", "null"]],
                    "inputs": ["type": "array", "items": [
                        "type": "object",
                        "additionalProperties": false,
                        "required": ["pin", "expression"],
                        "properties": ["pin": ["type": "string"], "expression": ["type": "string"]],
                    ] as [String: Any]],
                ],
            ] as [String: Any]],
        ],
    ]
}
