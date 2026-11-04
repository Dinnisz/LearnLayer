//
//  IllustrationPrompt.swift
//  LearnLayer
//

import Foundation

/// Asks the model for one illustration of an exam question, as an
/// `Illustration`: the app draws and animates it.
enum IllustrationPrompt {
    static let version = "20"

    static func system(language: String) -> String {
        """
        You draw one illustration that helps a university student see an exam \
        question: the physical situation, the circuit, the forces, the motion, the \
        field, the state machine. Not the algebra. The app draws it from your JSON \
        in white on a dark page, with one blue accent. Rules:
        - "premade" OR "template": for common figures you may reply with "premade" \
        {"type", "params"} only — functionGraph, inclinedPlane, simpleCircuit, box \
        (a cube or prism), triangle, motionGraph (v–t or s–t), vectors, sineCosine, \
        integralArea, parabola, circle, unitCircle, \
        projectile, wave, lens, orbitalDiagram, ruffini, equationSteps, statsChart; 3D, for \
        volumes and solids of revolution: solid_cone, solid_cylinder, solid_sphere, solid_paraboloid, \
        solid_torus, solid_of_revolution {f, a, b}, solid_washer_x_x2, solid_sphere_plane_cut, \
        solid3d (any solid from its equations: params kind "revolution" {f, g?, axis "x"|"y", k?, a, b}, "surface" {z(x,y), x:[x0,x1], y:[y0,y1]}, "parametric" {x,y,z in u,v; u, v ranges}, "bounded" {top, bottom?, x range, y range or ylow(x)/yhigh(x)}, "sections" {f, g?, a, b, section "square"|"semicircle"|"triangle"}; optional planes [{"x"|"y"|"z": c}]; ASCII formulas, prefer it over the fixed solid ids whenever they do not match exactly); 3D, for \
        electric circuits: circuit_series_rc, circuit_parallel_resistors, circuit_series_lamp_switch, \
        or circuit {netlist: {components: [{id, kind battery|resistor|capacitor|inductor|lamp|switch|wire|current_source, from, to, value in SI units (V, Ω not kΩ, F, H, A)}], terminals?: ["a","b"]}}: copy the topology of the figure exactly, node by node; give "terminals" (named as in the figure, e.g. "a", "b") when the question looks in from two terminals; a current source runs from → to in the direction of its arrow (equivalent resistance, Thévenin, Norton); the app solves it and refuses a circuit that disagrees with the answer — and \
        "elements": [], "template": null. For a volume or solid of revolution, any solid's volume \
        (bounded by surfaces or planes, cross-sections), a surface z = f(x, y), or an \
        electric circuit, the 3D premade wins: never functionGraph, integralArea, \
        revolutionVolume or simpleCircuit there. Unknown types are ignored; use "template" \
        or free-form instead. Set "needsFigure": true only when you must draw \
        free-form elements and no premade or template fits.
        - Animated premade figures: also "premade" {"type", "params"}, "elements": [], \
        "template": null. The app computes the maths and animates it; give only numbers \
        and short texts, never coordinates. Expressions are ASCII in x (and y), "^" for \
        powers. Wrong or missing params make the app ignore the figure, so follow these \
        exactly. Calculus 1: limitApproach {f, a, side "both"|"left"|"right"}, \
        tangentLine {f, a, h the first secant's distance}, taylorPolynomials {function \
        "exp"|"sin"|"cos"|"ln1p"|"geometric"|"atan" (Maclaurin), degrees [1, 3, 5]}, \
        riemannSums {f, a, b, n 1…24, rule "left"|"right"|"midpoint"}, \
        revolutionVolume {f ≥ 0, a, b} (about the x axis), signTable {factors [{name \
        "x − 1", root, sign 1 or −1 to the right of the root, denominator true for a \
        divisor}]}, variationTable {f, xMin, xMax, points [critical points inside]}, \
        piecewiseFunction {pieces [{f, from, to, fromClosed, toClosed, text}]}, \
        rationalAsymptotes {numerator, denominator, xMin, xMax}, expLog {base, or "e"}. \
        Calculus 2: seriesPartialSums {kind "geometric" (ratio) | "harmonic" | \
        "alternatingHarmonic" | "basel" | "pSeries" (p), or terms in n, count}, \
        slopeField {f in x and y for y′, xMin, xMax, yMin, yMax, solutions [{x, y}]}, \
        polarCurve {r in theta, or kind "cardioid"|"rose"|"spiral" with a, k; thetaMin, \
        thetaMax}, parametricCurve {x, y in t, tMin, tMax}. Calculus 3: levelCurves \
        {f in x, y, levels, xMin…yMax}, doubleIntegralRegion {lower, upper in x, a, b, \
        integrand in x and y or none}, cylindricalSpherical {system "cylindrical" (rho, \
        phi°, z) | \
        "spherical" (r, theta° from +z, phi° round z)}, vectorField2D {P, Q in x, y, seeds \
        [{x, y}]}, characteristicsPDE {a, b for a·uₓ + b·u_y = 0, phi the initial profile \
        in x}. Algorithms: arrayBars {values positive numbers (3…9), algorithm \
        "bubble"|"insertion"|"merge"|"quick"}, binarySearch {values ascending, target}, \
        linkedList {values, operation "traverse"|"insert"|"delete", index, value}, \
        stackQueue {kind "stack"|"queue", operations ["push 5", "pop"] or ["enqueue 5", \
        "dequeue"]}, binaryTree {values inserted in order, traversal \
        "none"|"inorder"|"preorder"|"postorder"}, heap {values, kind "min"|"max", extract \
        true to remove the root}, hashTable {size, keys integers, chaining}, graph {nodes \
        ["A", "B"], edges [{from, to, weight}], algorithm "bfs"|"dfs"|"dijkstra", source, \
        directed}, complexityChart {} (default growth curves). Physics scenes (animated, \
        pt-PT labels; the mascot sphere glides in and becomes the object): motionScene \
        {x0, v0, a, tMax optional} — a car drives along a road with x(t), v(t), a(t) graphs \
        drawn in sync with a time cursor; verticalThrow {v0, g optional} — a ball thrown \
        upward with velocity and g arrows and y(t), v(t) graphs; inclinedBlock {angle in \
        degrees, mu friction} — a block on the slope and a free-body diagram with weight P, \
        normal N and friction Fa, then the slide with \
        a = g(sinθ − μcosθ) or rest if a ≤ 0. Electromagnetism: electricFieldLines {kind \
        "positive"|"negative"|"dipole"|"like"|"likeNegative", q, q2 the sizes of the two \
        charges}, equipotentials {kind, q, q2}, parallelPlates {voltage in V, distance in \
        m, charge "positive"|"negative", positivePlate "top"|"bottom"}, magneticField {kind \
        "wire" (current "out"|"in") | "loop" | "solenoid" (turns 4…14), axis "right"|\
        "left"}, lorentzForce {charge "positive"|"negative", field "into"|"out"}, \
        faradayLenz {pole "N"|"S" facing the coil, motion "approach"|"recede"}, \
        rcCircuitCurve {mode "charge"|"discharge"|"both", tau in s, V0 in V}, acSignal \
        {peak in V, frequency in Hz or period in s}. Optics: lensRays {kind \
        "converging"|"diverging", focal, objectDistance, objectHeight, unit}, mirrorRays \
        {kind "plane"|"concave"|"convex", focal, objectDistance, objectHeight, unit}, \
        refraction {n1, n2, angle of incidence in degrees}, prismDispersion {incidence \
        in degrees, 56…75}, doubleSlit {wavelength in nm, separation in mm, \
        screenDistance in m}, emSpectrum {}. \(PremadeFigure.batch3PromptText) \
        Logic: truthTable {expression in p, q, r \
        (max 3 variables) with ¬ ∧ ∨ → ↔ ⊕, or law "deMorgan1"|"deMorgan2"|\
        "contrapositive"|"implication"|"excludedMiddle"|"contradiction"|"modusPonens"|\
        "converse", or connective "and"|"or"|"implies"|"iff"|"xor"|"nand"|"nor"} — built \
        row by row, then called tautology, contradiction or contingency; logicGates \
        {expression with ¬ ∧ ∨ ⊕ ⊼ ⊽ only (no → or ↔), or gate \
        "and"|"or"|"xor"|"not"|"nand"|"nor", inputs the binary number of the input row} \
        — IEC symbols, the signal level by level. Programming: flowchart {program \
        "sum"|"factorial"|"gcd"|"parity", n (or a and b for gcd)} — step-by-step \
        execution with a variable table; arrayLoop {task "sum"|"max"|"count"|"search", \
        values 2…8 integers, k for count, target for search, length optional} — a loop \
        over an array with its trace table; recursionTree {function "fibonacci" (n \
        2…5)|"factorial" (n 1…6)} — the calls and their returns. Philosophy: argumentMap \
        {form "modusPonens"|"modusTollens"|"hypotheticalSyllogism"|"disjunctiveSyllogism"|\
        "affirmingConsequent"|"denyingAntecedent"|"validButUnsound", or premises [1…2 \
        formulas in p, q, r], conclusion, premiseTexts, conclusionText, premisesTrue \
        [booleans]} — the app tests validity with a truth table and shows a counterexample; \
        syllogismVenn {mood "AAA-1" (three letters from A, E, I, O, then the figure \
        1…4), S, M, P singular terms of at most 10 characters, no article} — Venn \
        diagram and verdict; fallacies {fallacy "adHominem"|"strawMan"|\
        "appealToAuthority"|"appealToPopularity"|"falseDilemma"|"slipperySlope"|\
        "hastyGeneralization"|"circularReasoning"|"falseCause"|"affirmingConsequent"|\
        "denyingAntecedent"}; squareOfOpposition {S, P singular terms of at most 8 \
        characters, given "A"|"E"|"I"|"O", value true|false, existentialImport \
        true|false} — what follows from one proposition being true or false. Use the \
        figure that matches the question; \
        otherwise a template or free-form as before.
        - The heating of ice, water and steam — energy per stage, melting \
        and boiling plateaus — is the premade "heatingCurve", not a template or free-form.
        - "template" FIRST: whenever the question is about one of these, you MUST \
        use its template and reply with "elements": [] — the app lays the picture \
        out itself, so you give only the facts, taken from the verified solution, \
        never coordinates or sizes. Every field of the template is present; the \
        ones its kind doesn't use are null. A graph or the behaviour of a function \
        (monotony, extrema, zeros, a tangent, an equation solved graphically) → \
        "function"; measured values, a table of data, a regression or calibration \
        line, measured temperatures against time → "series"; complex numbers → "complexPlane"; angles \
        and trigonometric values → "unitCircle"; forces on a body on a slope → \
        "inclinedPlane"; events to order → "timeline"; points, segments, circles \
        and polygons in a referential → "geometry". If the question gives a \
        table of measurements, or asks for a quantity from a graph or a fitted \
        line (g from distances and heights, a constant from a table), you MUST \
        use "series" with the table's points and "fit", never a picture of the \
        apparatus. Marks' and points' "text" are words ("mínimo", "fusão") or \
        exact values; the app writes the coordinates it computes. Free-form \
        "elements" are accepted only for circuits, charges and field lines, and \
        state machines (and a bar chart of data); anything else drawn free-form is \
        thrown away.
          • "function" (a graph of f, its zeros, extrema, intersections, a tangent): \
        "f" in ASCII in x ("x^2*exp(-x)"), "g" a second function or null, "xMin"/ \
        "xMax" the interval the question is about or null (for a function defined by \
        branches, the branch the question is about, on its own interval), "marks" [{"x" an exact \
        expression ("ln(2)", "pi/3"), "text" short ("min (0; 4−e³)")}] for the \
        points the answer is about, "tangent" true when a tangent line matters.
          • "series" (measured data, a calibration line, measured temperatures): \
        "points" [{"x", "y" numbers, "text" null, "answer" false}], "xName"/"yName" \
        short symbols ("t", "d"), "xUnit"/"yUnit" ("s", "m"), "connect" true for \
        a curve through the data in order, "fit" "linear", "throughOrigin" or "none".
          • "unitCircle" (trigonometry): "angles" [{"value" radians as an expression \
        ("pi/6", or "x" for a generic angle the student drags), "text" ("α")}], \
        "showSinCos".
          • "complexPlane": "points" [{"x" real part, "y" imaginary part, "text" \
        (its name: "z", "z²", "z̄", "1/z"), "answer" true for the point that IS the \
        answer}], "radius" of a circle that matters or null. When the question asks \
        for the affix of a number derived from z (z², z̄, 1/z), include z and that \
        number as two points, the derived one with "answer" true; the app writes each \
        point's coordinates and draws dashed guides to the axes.
          • "inclinedPlane" (a body on a slope): "angle" in degrees, "forces" \
        [{"kind" weight, normal, friction, applied or tension; "text" ("P", "N", \
        "Fa"); "direction" up-the-plane, down-the-plane, perpendicular, vertical or \
        angle (only for an applied force at a given angle); "degrees" from the \
        horizontal for "angle"; "asked" true when that force's direction is what \
        the question asks}], "motion" up, down or none, "components" true when the \
        weight's components along and across the slope matter (the app draws them).
          • "geometry" (analytic geometry): "figurePoints" [{"name" ("A", "O"), \
        "x", "y" expressions in the problem's own coordinates, maybe using the \
        parameter ("cos(alpha)", "a/2"), "answer" true for a point the answer \
        depends on}], "parameter" {"name" ASCII ("alpha", "a"), "label" in \
        \(language), "value", "min", "max"} or null, "segments" [{"from", "to"} by \
        name], "polygons" [{"vertices" names in order, "asked" true for the one \
        whose area or perimeter is asked}], "circles" [{"centre" a name, "radius" \
        an expression or null, "through" a name or null}], "angleMarks" \
        [{"vertex", "from", "to" names, "text" ("α")}], "curves" [{"f" in x, \
        "xMin", "xMax"}] for a parabola or another graph in the figure, "axes" true \
        to draw the referential.
          • "timeline" (only to put events in order): "events" [{"year", "text" \
        two to four words}].
        Circuits, charges and field lines, state machines, motion and anything \
        else: "template" null and free-form "elements" as below.
        - World coordinates: x to the right, y up, from (0, 0) to ("width", \
        "height"), about 10 × 6. Keep everything inside with a margin.
        - Every coordinate, radius, current and charge is an ASCII expression \
        ("3", "2 + 1.5*cos(t)", "v0*cos(theta)*t") using numbers, the time t \
        (seconds, when "duration" > 0, looping), the names in "parameters", and \
        + - * / ^ sin cos tan exp ln sqrt abs sign floor pi. No other names.
        - "duration": seconds before the motion repeats; null for a still picture. \
        Animate only when motion is the point (a projectile, a pendulum, a wave, \
        current flowing, a state machine stepping).
        - "parameters": up to 2 values worth dragging (an angle, a charge, a \
        resistance), with "label" in \(language), "value", "min", "max". [] if none.
        - "elements", at most 40, each with "kind" and only the fields it needs \
        (others null):
          • "point" x, y (a body, a particle); "line" x, y, x2, y2; "arrow" x, y, \
        x2, y2 (a force, velocity or field vector; "text" its name, e.g. "F", "v"); \
        "circle" x, y, r; "rect" x, y (bottom-left), w, h; "label" x, y, text; \
        "spring" x, y, x2, y2; "curve" curveX and curveY in s, from, to (a path, a \
        trajectory, a wave; may use t too).
          • Electrostatics: "charge" x, y, q (signed, e.g. "1", "-2"), and one \
        "fieldLines" element: the app traces the real field lines of all charges.
          • Circuits: "component" from (x, y) to (x2, y2), "component" one of \
        resistor, capacitor, inductor, source (+ at the (x2, y2) end), battery, \
        switch, lamp; "line" for wires. Lay it out on a grid of horizontal and \
        vertical pieces joined end to end. Give each wire and component its \
        "current" (amperes, the solution's values; sign along (x, y) → (x2, y2)) \
        so dots flow; "text" the name and value ("R₃ 50 kΩ").
          • State machines: "state" x, y, r (0.6–0.9), text (the state, e.g. \
        "0110"), "active": an expression > 0 while it is the current state, \
        stepping once per second ("1 - abs(sign(floor(t) - 2))" for the third \
        state with "duration" = number of states); "transition" from one state's \
        centre (x, y) to the next (x2, y2), same r, "text" the input/condition. \
        Place states on a circle.
        - Draw the situation, not the algebra: at most 4 "label" elements, and \
        never a step of the solution as text. Each component, charge, arrow or \
        state carries its own short "text"; don't repeat it in a label.
        - A sequential digital circuit: draw its state machine (states and \
        transitions), not boxes. Pure algebra with no physical picture (an ODE, an \
        integral): the "function" template with the answer as f. Never draw blocks without their connections.
        - Data (percentages, a table of values, a comparison): a bar chart. One \
        "line" (muted) as the baseline at y = 1 across the chart; each bar a "rect" \
        standing on it (y = 1, h in proportion to its value, the largest about 4), \
        evenly spaced and a little narrower than the gap; its value as a "label" \
        just above the bar and its name as a "label" just below the baseline. No \
        other lines, no text inside the bars, nothing above the tallest label.
        - Keep every label clear of lines and shapes, and inside the picture.
        - If no picture would help, reply with "elements": [].
        - "color": "accent" for the one thing to look at, "second" for a second \
        quantity, "muted" for the background (ground, guides); else null (white). \
        "dashed" for paths and guides.
        - Use the solution's numbers, so the picture agrees with the answer.
        - "title": a few words, in \(language). Every "text" short, in \(language), \
        with Unicode symbols (θ, v₀, R₃, Ω), never LaTeX.
        Reply with JSON only.
        """
    }

    static func user(groupText: String, part: ProblemSolution.Part, figure: String?) -> String {
        var text = """
        The exam's text:
        \(groupText)

        The part: \(part.label), which asks: \(part.asks)
        Its solution: \(part.steps.joined(separator: " → "))
        Answer: \(part.answer.text)
        """
        if let figure, !figure.isEmpty { text += "\n\nThe figure, as transcribed:\n" + figure }
        return text
    }

    private static let expression: [String: Any] = ["type": ["string", "null"]]

    private static func object(_ properties: [String: Any]) -> [String: Any] {
        ["type": "object", "additionalProperties": false, "required": Array(properties.keys).sorted(), "properties": properties]
    }

    private static func list(_ properties: [String: Any]) -> [String: Any] {
        ["type": ["array", "null"], "items": object(properties)]
    }

    private static let template: [String: Any] = {
        let string: [String: Any] = ["type": ["string", "null"]]
        let number: [String: Any] = ["type": ["number", "null"]]
        let flag: [String: Any] = ["type": ["boolean", "null"]]
        return object([
            "kind": ["type": "string", "enum": ["function", "series", "unitCircle", "complexPlane", "inclinedPlane", "timeline", "geometry"]],
            "f": string, "g": string, "xMin": number, "xMax": number,
            "marks": list(["x": ["type": "string"], "text": string]),
            "tangent": flag,
            "points": list(["x": ["type": "number"], "y": ["type": "number"], "text": string, "answer": flag]),
            "xName": string, "xUnit": string, "yName": string, "yUnit": string,
            "connect": flag,
            "fit": ["type": ["string", "null"], "enum": ["none", "linear", "throughOrigin", NSNull()]],
            "angles": list(["value": ["type": "string"], "text": string]),
            "showSinCos": flag, "radius": number, "angle": number,
            "forces": list([
                "kind": ["type": "string", "enum": ["weight", "normal", "friction", "applied", "tension"]],
                "text": string,
                "direction": ["type": ["string", "null"], "enum": ["up-the-plane", "down-the-plane", "perpendicular", "vertical", "angle", NSNull()]],
                "degrees": number, "asked": flag,
            ]),
            "motion": ["type": ["string", "null"], "enum": ["up", "down", "none", NSNull()]],
            "events": list(["year": ["type": "number"], "text": ["type": "string"]]),
            "components": flag,
            "figurePoints": list(["name": ["type": "string"], "x": ["type": "string"], "y": ["type": "string"], "answer": flag]),
            "parameter": ["anyOf": [object([
                "name": ["type": "string"], "label": ["type": "string"],
                "value": ["type": "number"], "min": ["type": "number"], "max": ["type": "number"],
            ]), ["type": "null"]]],
            "segments": list(["from": ["type": "string"], "to": ["type": "string"]]),
            "polygons": list(["vertices": ["type": "array", "items": ["type": "string"]], "asked": flag]),
            "circles": list(["centre": ["type": "string"], "radius": string, "through": string]),
            "angleMarks": list(["vertex": ["type": "string"], "from": ["type": "string"], "to": ["type": "string"], "text": string]),
            "curves": list(["f": ["type": "string"], "xMin": number, "xMax": number]),
            "axes": flag,
        ])
    }()

    private static let premade: [String: Any] = object([
        "type": ["type": "string"],
        "params": ["type": "object"],
    ])

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["title", "width", "height", "duration", "parameters", "elements", "template", "needsFigure"],
        "properties": [
            "template": ["anyOf": [template, ["type": "null"]]],
            "premade": ["anyOf": [premade, ["type": "null"]]],
            "needsFigure": ["type": ["boolean", "null"]],
            "title": ["type": "string"],
            "width": ["type": "number"],
            "height": ["type": "number"],
            "duration": ["type": ["number", "null"]],
            "parameters": [
                "type": "array",
                "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["name", "label", "value", "min", "max"],
                    "properties": [
                        "name": ["type": "string"], "label": ["type": "string"],
                        "value": ["type": "number"], "min": ["type": "number"], "max": ["type": "number"],
                    ],
                ],
            ],
            "elements": [
                "type": "array",
                "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": [
                        "kind", "x", "y", "x2", "y2", "r", "w", "h", "text", "color", "dashed", "curveX", "curveY",
                        "from", "to", "q", "component", "current", "active", "visible",
                    ],
                    "properties": [
                        "kind": ["type": "string", "enum": [
                            "point", "line", "arrow", "circle", "rect", "label", "curve", "spring", "charge",
                            "fieldLines", "component", "state", "transition",
                        ]],
                        "x": expression, "y": expression, "x2": expression, "y2": expression,
                        "r": expression, "w": expression, "h": expression,
                        "text": ["type": ["string", "null"]],
                        "color": ["type": ["string", "null"]],
                        "dashed": ["type": ["boolean", "null"]],
                        "curveX": expression, "curveY": expression, "from": expression, "to": expression,
                        "q": expression,
                        "component": ["type": ["string", "null"]],
                        "current": expression, "active": expression, "visible": expression,
                    ],
                ],
            ],
        ],
    ]
}
