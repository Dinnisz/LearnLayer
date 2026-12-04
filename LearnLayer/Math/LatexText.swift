//
//  LatexText.swift
//  LearnLayer
//

import Foundation

/// The LaTeX the solver writes, made ready for the renderer, told apart from
/// prose, and turned into readable Unicode when it can't be typeset.
enum LatexText {
    /// Shorthand the renderer doesn't read, in the form it does: \tfrac and
    /// \dfrac as \frac, \frac92 as \frac{9}{2}, "\ " as a space.
    static func normalized(_ latex: String) -> String {
        var text = commandsForSymbols(trimStrayTrailingBackslash(tightConnectives(latex)))
        text = spacedTokensClosed(casesFromArray(text))
        text = text.replacingOccurrences(of: #"\\(?:tfrac|dfrac|cfrac|nicefrac|sfrac|flatfrac)(?![A-Za-z])"#, with: #"\\frac"#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\(?:dbinom|tbinom)(?![A-Za-z])"#, with: #"\\binom"#, options: .regularExpression)
        // \frac92, \frac1{x}, \frac{x}2: a single digit or letter without braces.
        let token = #"(\{(?:[^{}]|\{[^{}]*\})*\}|\\[A-Za-z]+|[0-9A-Za-z])"#
        text = text.replacingOccurrences(of: #"\\frac\s*"# + token + #"\s*"# + token, with: #"\\frac{$1}{$2}"#, options: .regularExpression)
        // The braces now doubled around a group that had them: {{x}} → {x}.
        text = text.replacingOccurrences(of: #"\\frac\{\{((?:[^{}]|\{[^{}]*\})*)\}\}\{"#, with: #"\\frac{$1}{"#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"(\\frac\{(?:[^{}]|\{[^{}]*\})*\})\{\{((?:[^{}]|\{[^{}]*\})*)\}\}"#, with: "$1{$2}", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\frac\{\\([A-Za-z]+)\}"#, with: #"\\frac{\\$1}"#, options: .regularExpression)
        // "\ " spacing, and \! which only tightens. A row break is "\\ ",
        // and that second backslash must stay a break.
        text = text.replacingOccurrences(of: #"(?<!\\)\\ "#, with: #"\\; "#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\!"#, with: "", options: .regularExpression)
        // Commands the renderer lacks, as ones it has: upright names, arrows, symbols.
        // A function name written upright is still an operator: "g sen θ", not "gsenθ".
        text = text.replacingOccurrences(
            of: #"\\(?:operatorname\*?|mathrm)\{(sen|sin|cos|tg|tan|cotg|cot|sgn|arcsen|arcsin|arccos|arctg|arctan|ln|log|exp)\}"#,
            with: #"\\$1 "#, options: .regularExpression
        )
        text = text.replacingOccurrences(of: #"\\operatorname\*?\{"#, with: #"\\mathrm{"#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\bmod(?![A-Za-z])"#, with: #"\\;\\mathrm{mod}\\;"#, options: .regularExpression)
        // TeX reads a braced comma as an ordinary symbol: 20{,}09 has no space
        // after the comma. The renderer flattens braces, so it gets a number
        // comma that fuses with the digits around it.
        text = text.replacingOccurrences(of: #"([0-9])\s*\{,\}\s*(?=[0-9])"#, with: #"$1\\decimalcomma "#, options: .regularExpression)
        text = groupingIntervals(text)
        text = text.replacingOccurrences(of: #"\\[Bb]igg?[lr]?(?![A-Za-z])"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\xrightarrow\{((?:[^{}]|\{[^{}]*\})*)\}"#, with: #"\\longrightarrow^{$1}"#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\xleftarrow\{((?:[^{}]|\{[^{}]*\})*)\}"#, with: #"\\longleftarrow^{$1}"#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\xrightarrow(?![A-Za-z{])"#, with: #"\\longrightarrow"#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\xleftarrow(?![A-Za-z{])"#, with: #"\\longleftarrow"#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\overrightarrow(?![A-Za-z])"#, with: #"\\vec"#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\dots(?![A-Za-z])"#, with: #"\\ldots"#, options: .regularExpression)
        // The renderer drops "'"; TeX reads f' as f^{\prime}. An apostrophe
        // inside a word (\text{d'água}) or an accent (\'e) stays.
        for (marks, primes) in [("'''", #"\\prime\\prime\\prime"#), ("''", #"\\prime\\prime"#), ("'", #"\\prime"#)] {
            text = text.replacingOccurrences(of: #"(?<![\\'])"# + marks + #"(?![\p{L}'])"#, with: "^{" + primes + "}", options: .regularExpression)
        }
        for (command, symbol) in [("therefore", "∴"), ("rightleftharpoons", "⇌"), ("checkmark", "✓")] {
            text = text.replacingOccurrences(of: #"\\"# + command + #"(?![A-Za-z])"#, with: #"\\text{"# + symbol + "}", options: .regularExpression)
        }
        // Commands the renderer rejects, written as ones it accepts.
        // Before the spacing pass: a rewritten "\:" can sit in front of \times.
        return avoidingTypesetterAssertion(rewritingUnsupportedCommands(dropTrailingLoneBackslash(text)))
    }

    /// `\left\{ \begin{array}{ll} … \end{array} \right.`, how a formula reader (Pix2Text) writes a function by
    /// branches, as `\begin{cases} … \end{cases}`, which the renderer draws; the cells' own braces stay as groups.
    static func casesFromArray(_ latex: String) -> String {
        let cases = latex.replacingOccurrences(
            of: #"(?s)\\left\s*(?:\\\{|\\lbrace(?![A-Za-z]))\s*\\begin\s*\{array\}\s*\{[^{}]*\}((?:(?!\\end\s*\{array\}).)*)\\end\s*\{array\}\s*\\right\s*\."#,
            with: #"\\begin{cases}$1\\end{cases}"#, options: .regularExpression
        )
        // "= { \begin{cases} … \end{cases} }": the group around it is only the reader's.
        return cases.replacingOccurrences(
            of: #"(?s)(?<!\\)\{\s*(\\begin\{cases\}(?:(?!\\end\{cases\}).)*\\end\{cases\})\s*\}"#, with: "$1", options: .regularExpression
        )
    }

    /// A formula reader's spaced tokens, as the renderer reads them: "\mathrm { ~ s e ~ }" → "\mathrm{\; s e \; }",
    /// "e ^ { x }" → "e^{ x }". `\displaystyle` and `\textstyle` go (a formula block is in display already), and a
    /// tie `~` is a space command.
    static func spacedTokensClosed(_ latex: String) -> String {
        var text = latex.replacingOccurrences(of: #"\\(?:displaystyle|textstyle)(?![A-Za-z])\s*"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?<!\\)~"#, with: #"\\; "#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"(\\[A-Za-z]+)\s+\{"#, with: "$1{", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?<!\\)\s*([\^_])\s+"#, with: "$1", options: .regularExpression)
        return text
    }

    /// Solver lines sometimes end with a stray `\`; trim that without touching
    /// TeX row breaks (`\\ `) or trailing spaces the renderer needs.
    private static func trimStrayTrailingBackslash(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return dropTrailingLoneBackslash(trimmed)
    }

    private static func dropTrailingLoneBackslash(_ text: String) -> String {
        var trimmed = text
        while trimmed.hasSuffix("\\") {
            let dropOne = trimmed.dropLast()
            if dropOne.hasSuffix("\\") { break }
            trimmed = String(dropOne)
        }
        return trimmed
    }

    /// One brace group, with a single level of braces inside it.
    private static let braceGroup = #"(?:[^{}]|\{[^{}]*\})*"#

    /// Symbols as the commands that draw them. The renderer reads only ASCII
    /// outside its own commands and silently drops θ, ½, → or ³.
    static let symbolCommands: [Character: String] = [
        "α": #"\alpha"#, "β": #"\beta"#, "γ": #"\gamma"#, "δ": #"\delta"#, "ε": #"\varepsilon"#, "ϵ": #"\epsilon"#,
        "ζ": #"\zeta"#, "η": #"\eta"#, "θ": #"\theta"#, "ϑ": #"\vartheta"#, "ι": #"\iota"#, "κ": #"\kappa"#,
        "λ": #"\lambda"#, "μ": #"\mu"#, "ν": #"\nu"#, "ξ": #"\xi"#, "π": #"\pi"#, "ρ": #"\rho"#, "σ": #"\sigma"#,
        "ς": #"\varsigma"#, "τ": #"\tau"#, "υ": #"\upsilon"#, "φ": #"\varphi"#, "ϕ": #"\phi"#, "χ": #"\chi"#,
        "ψ": #"\psi"#, "ω": #"\omega"#, "Γ": #"\Gamma"#, "Δ": #"\Delta"#, "Θ": #"\Theta"#, "Λ": #"\Lambda"#,
        "Ξ": #"\Xi"#, "Π": #"\Pi"#, "Σ": #"\Sigma"#, "Υ": #"\Upsilon"#, "Φ": #"\Phi"#, "Ψ": #"\Psi"#, "Ω": #"\Omega"#,
        "∞": #"\infty"#, "≤": #"\leq"#, "≥": #"\geq"#, "≠": #"\neq"#, "≈": #"\approx"#, "≃": #"\simeq"#,
        "≡": #"\equiv"#, "→": #"\to"#, "←": #"\leftarrow"#, "↔": #"\leftrightarrow"#, "⇒": #"\Rightarrow"#,
        "⇔": #"\Leftrightarrow"#, "∈": #"\in"#, "∉": #"\notin"#, "⊂": #"\subset"#, "⊃": #"\supset"#,
        "⊆": #"\subseteq"#, "⊇": #"\supseteq"#, "∪": #"\cup"#, "∩": #"\cap"#, "∧": #"\wedge"#, "∨": #"\vee"#,
        "¬": #"\neg"#, "±": #"\pm"#, "∓": #"\mp"#, "×": #"\times"#, "÷": #"\div"#, "·": #"\cdot"#, "∘": #"\circ"#,
        "∀": #"\forall"#, "∃": #"\exists"#, "∅": #"\emptyset"#, "∂": #"\partial"#, "∇": #"\nabla"#,
        "∑": #"\sum"#, "∏": #"\prod"#, "∫": #"\int"#, "…": #"\ldots"#, "⋯": #"\cdots"#,
        "↘": #"\searrow"#, "↗": #"\nearrow"#, "ℝ": #"\mathbb{R}"#, "ℕ": #"\mathbb{N}"#, "ℤ": #"\mathbb{Z}"#,
        "ℚ": #"\mathbb{Q}"#, "ℂ": #"\mathbb{C}"#, "°": #"^{\circ}"#, "−": "-", "–": "-", "′": "'", "″": "''",
        "½": #"\frac{1}{2}"#, "⅓": #"\frac{1}{3}"#, "⅔": #"\frac{2}{3}"#, "¼": #"\frac{1}{4}"#, "¾": #"\frac{3}{4}"#,
        "⅕": #"\frac{1}{5}"#, "⅙": #"\frac{1}{6}"#, "⅛": #"\frac{1}{8}"#,
    ]

    /// Superscript and subscript characters, as what they raise or lower.
    static let raised: [Character: Character] = [
        "⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9",
        "⁺": "+", "⁻": "-", "⁼": "=", "⁽": "(", "⁾": ")", "ⁿ": "n", "ⁱ": "i", "ˣ": "x", "ʸ": "y", "ᶻ": "z",
        "ᵃ": "a", "ᵇ": "b", "ᶜ": "c", "ᵈ": "d", "ᵉ": "e", "ᶠ": "f", "ᵍ": "g", "ʰ": "h", "ʲ": "j", "ᵏ": "k",
        "ˡ": "l", "ᵐ": "m", "ᵒ": "o", "ᵖ": "p", "ʳ": "r", "ˢ": "s", "ᵗ": "t", "ᵘ": "u", "ᵛ": "v", "ʷ": "w",
    ]
    static let lowered: [Character: Character] = [
        "₀": "0", "₁": "1", "₂": "2", "₃": "3", "₄": "4", "₅": "5", "₆": "6", "₇": "7", "₈": "8", "₉": "9",
        "₊": "+", "₋": "-", "₌": "=", "₍": "(", "₎": ")", "ₐ": "a", "ₑ": "e", "ₒ": "o", "ₓ": "x", "ₕ": "h",
        "ₖ": "k", "ₗ": "l", "ₘ": "m", "ₙ": "n", "ₚ": "p", "ₛ": "s", "ₜ": "t", "ᵢ": "i", "ⱼ": "j",
    ]

    /// θ, →, ½ and the rest as commands; a run of ³⁻ˣ as ^{3-x}, of ₁₂ as _{12}.
    static func commandsForSymbols(_ latex: String) -> String {
        var output = ""
        var script: (mark: Character, text: String)?
        func flush() {
            if let script { output += "\(script.mark){\(script.text)}" }
            script = nil
        }
        for character in latex {
            for (mark, map) in [(Character("^"), raised), (Character("_"), lowered)] {
                guard let plain = map[character] else { continue }
                if script?.mark != mark { flush(); script = (mark, "") }
                script?.text.append(plain)
            }
            if raised[character] != nil || lowered[character] != nil { continue }
            flush()
            if let command = symbolCommands[character] {
                output += command
                // "\theta x", not "\thetax".
                if command.last?.isLetter == true { output += " " }
            } else {
                output.append(character)
            }
        }
        flush()
        return output
    }

    /// An interval that opens with "]" or closes with "[" ("]−1, 0[", "[0, 3[").
    /// The renderer takes "]" for a closing bracket and spaces the minus after
    /// it as a subtraction ("] − 1, 0["). \left and \right make the pair one
    /// group, as TeX does. Intervals are read left to right, so the "]" that
    /// closes "[0, 3]" is not taken for the opening of the next one.
    static func groupingIntervals(_ latex: String) -> String {
        let side = #"(?:[^\[\]{},;]|\{(?:[^{}]|\{[^{}]*\})*\})+"#
        let pattern = #"(?<!\\left)(?<!\\right)([\[\]])("# + side + #"[,;]"# + side + #")([\[\]])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return latex }
        let string = latex as NSString
        var result = ""
        var last = 0
        for match in regex.matches(in: latex, range: NSRange(location: 0, length: string.length)) {
            let open = string.substring(with: match.range(at: 1))
            let inner = string.substring(with: match.range(at: 2))
            let close = string.substring(with: match.range(at: 3))
            result += string.substring(with: NSRange(location: last, length: match.range.location - last))
            let sides = inner.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "," || $0 == ";" })
            let filled = sides.count == 2 && sides.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if filled, open == "]" || close == "[" {
                result += #"\left"# + open + inner + #"\right"# + close
            } else {
                result += string.substring(with: match.range)
            }
            last = NSMaxRange(match.range)
        }
        result += string.substring(from: last)
        return result
    }

    /// `\begin{array}`, `\implies`, `\geqslant`, `\pmod` and the rest of the
    /// commands SwiftMath 1.7.3 does not parse. The inner maths stays.
    private static func rewritingUnsupportedCommands(_ latex: String) -> String {
        var text = latex
        let inner = braceGroup
        func replace(_ pattern: String, _ replacement: String) {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        // Dropping the environment leaves "&" and "\\" , which build a table.
        replace(#"\\begin\{array\}\{"# + inner + #"\}"#, "")
        replace(#"\\end\{array\}"#, "")
        replace(#"\\hline(?![A-Za-z])"#, "")
        replace(#"\\begin\{align\*?\}"#, #"\\begin{aligned}"#)
        replace(#"\\end\{align\*?\}"#, #"\\end{aligned}"#)
        replace(#"\\begin\{equation\*?\}"#, "")
        replace(#"\\end\{equation\*?\}"#, "")
        replace(#"\\begin\{gather\*\}"#, #"\\begin{gather}"#)
        replace(#"\\end\{gather\*\}"#, #"\\end{gather}"#)
        replace(#"\\geqslant(?![A-Za-z])"#, #"\\geq"#)
        replace(#"\\geqq(?![A-Za-z])"#, #"\\geq"#)
        replace(#"\\leqslant(?![A-Za-z])"#, #"\\leq"#)
        replace(#"\\leqq(?![A-Za-z])"#, #"\\leq"#)
        replace(#"\\varnothing(?![A-Za-z])"#, #"\\emptyset"#)
        replace(#"\\implies(?![A-Za-z])"#, #"\\Rightarrow"#)
        replace(#"\\impliedby(?![A-Za-z])"#, #"\\Leftarrow"#)
        replace(#"\\[lr]Vert(?![A-Za-z])"#, #"\\|"#)
        replace(#"\\[lr]vert(?![A-Za-z])"#, "|")
        replace(#"\\(?:stackrel|overset)\{("# + inner + #")\}\{("# + inner + #")\}"#, "$2^{$1}")
        replace(#"\\underset\{("# + inner + #")\}\{("# + inner + #")\}"#, "$2_{$1}")
        replace(#"\\(?:underbrace|overbrace)\{("# + inner + #")\}"#, "$1")
        replace(#"\\(?:boxed|cancel|bcancel|xcancel|sout|phantom|hphantom|vphantom|smash|mathclap|mathllap|mathrlap)\{("# + inner + #")\}"#, "$1")
        replace(#"\\cancelto\{("# + inner + #")\}\{("# + inner + #")\}"#, "$2 ($1)")
        replace(#"\\pmod\{("# + inner + #")\}"#, #"(\\mathrm{mod}\\ $1)"#)
        replace(#"\\pod\{("# + inner + #")\}"#, "($1)")
        replace(#"\\mod(?![A-Za-z])"#, #"\\;\\mathrm{mod}"#)
        replace(#"\\(?:boldsymbol|pmb)\{"#, #"\\mathbf{"#)
        replace(#"\\bm\{"#, #"\\mathbf{"#)
        replace(#"\\(?:textrm|textup|textnormal|mbox)\{"#, #"\\text{"#)
        replace(#"\\(?:ce|pu)\{("# + inner + #")\}"#, #"\\mathrm{$1}"#)
        replace(#"\\(?:SI|qty)\{("# + inner + #")\}\{("# + inner + #")\}"#, #"$1\\,\\mathrm{$2}"#)
        replace(#"\\num\{("# + inner + #")\}"#, "$1")
        replace(#"\\prescript\{("# + inner + #")\}\{("# + inner + #")\}\{("# + inner + #")\}"#, "^{$1}_{$2}$3")
        replace(#"\\substack\{("# + inner + #")\}"#, #"\\begin{matrix}$1\\end{matrix}"#)
        replace(#"\\(?:tag|label)\{"# + inner + #"\}"#, "")
        replace(#"\\(?:nonumber|notag|allowbreak|nobreak|linebreak)(?![A-Za-z])"#, "")
        replace(#"\\newline(?![A-Za-z])"#, #"\\\\"#)
        replace(#"\\middle(?![A-Za-z])"#, "")
        replace(#"\\:"#, #"\\;"#)
        replace(#"\\not\\in(?![A-Za-z])"#, #"\\notin"#)
        replace(#"\\not\\eq(?![A-Za-z])"#, #"\\neq"#)
        replace(#"\\not="#, #"\\neq"#)
        replace(#"\\not(?![A-Za-z])"#, #"\\neg"#)
        replace(#"\\because(?![A-Za-z])"#, #"\\text{because}"#)
        replace(#"\\(?:hspace|vspace|kern|mkern|hskip|vskip)\*?(?:\s*\{[^{}]*\}|\s*[+-]?[0-9.]+\s*(?:pt|em|mu|mm|cm|ex|in|pc)?)"#, "")
        replace(#"\\DeclareMathOperator\*?\{"# + inner + #"\}\{"# + inner + #"\}"#, "")
        return text
    }

    /// "or" between two solutions (`x = -1 \quad \vee \quad x = 3`) with the operator's own
    /// spacing: the renderer drops a space written before it and keeps the one after, so a
    /// `\quad` around it left a wide gap on one side only.
    static func tightConnectives(_ latex: String) -> String {
        let space = #"(?:\s|~|(?<!\\)\\(?:q?quad(?![A-Za-z])|[,;:> ]))*"#
        return latex.replacingOccurrences(
            of: space + #"\\(?:vee|lor)(?![A-Za-z])"# + space, with: #" \\vee "#, options: .regularExpression
        )
    }

    /// Binary operators the renderer spaces against the atom before them.
    private static let binaryOperator = #"(?:[+\-*]|\\(?:times|cdot|div|pm|mp|ast|star|circ|bullet|wedge|vee|land|lor|cap|cup|oplus|ominus|otimes|odot|oslash|setminus|amalg|wr|uplus|sqcap|sqcup|dagger|ddagger)(?![A-Za-z]))"#
    /// `\,` `\:` `\>` `\;` `\!` `\ ` `\quad` `\qquad`. The renderer skips these
    /// and still pairs the atoms on either side.
    private static let spacingCommand = #"(?:\\(?:[,;:!>]| |qquad|quad)\s*)"#

    /// A spacing command hides the atom before a binary operator, so the
    /// operator is not reclassified and the typesetter asserts (SwiftMath
    /// 1.7.3, `MTTypesetter.swift:810`): punctuation, a relation, an open
    /// delimiter, a large operator or another binary operator, then `\times`
    /// and the rest. `4!\times` does not: `!` is a close delimiter, and that
    /// pair has a spacing. `4!,\,\times` does: the comma is punctuation and
    /// `\,` hides it. The operator keeps its own spacing instead.
    static func avoidingTypesetterAssertion(_ latex: String) -> String {
        latex.replacingOccurrences(of: spacingCommand + #"+(?="# + binaryOperator + #")"#, with: " ", options: .regularExpression)
    }

    /// True when typesetting `latex` as written would hit that assertion.
    /// A factorial glued to `\times` (`5\times 4!\times 4!`) does not; a
    /// comma, a relation (`\Rightarrow`, `\leq`, …) or another binary
    /// operator, then a spacing command, then `\times` or `-`, does.
    static func wouldTripTypesetter(_ latex: String) -> Bool {
        let left = #"(?:(?<!\\)[,;:=<>()\[\]]|\\(?:colon|cdotp|sum|int|prod|lim|Rightarrow|Leftarrow|Leftrightarrow|rightarrow|leftarrow|to|implies|iff|le|leq|ge|geq|neq|ne|approx|equiv|sim|simeq|cong|in|notin|subset|subseteq|supset|mapsto|propto|longrightarrow|Longrightarrow|Longleftrightarrow)(?![A-Za-z])|[+\-*]|"# + binaryOperator + #")"#
        let gap = #"(?:\s*"# + spacingCommand + #"\s*)+"#
        return latex.range(of: left + gap + binaryOperator, options: .regularExpression) != nil
    }

    /// The cells of a \begin{array}…\end{array} (a sign or variation table),
    /// row by row, or nil when the formula isn't one table.
    static func tableRows(_ latex: String) -> [[String]]? {
        let trimmed = latex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("\\begin{array}"), trimmed.hasSuffix("\\end{array}") else { return nil }
        var body = trimmed.replacingOccurrences(of: #"^\\begin\{array\}\{[^{}]*\}"#, with: "", options: .regularExpression)
        body = body.replacingOccurrences(of: #"\\end\{array\}$"#, with: "", options: .regularExpression)
        body = body.replacingOccurrences(of: #"\\hline"#, with: "", options: .regularExpression)
        let rows = body.components(separatedBy: "\\\\")
            .map { $0.components(separatedBy: "&").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }
            .filter { !$0.allSatisfy(\.isEmpty) }
        guard rows.count >= 2 else { return nil }
        let width = rows.map(\.count).max() ?? 0
        return rows.map { $0 + Array(repeating: "", count: width - $0.count) }
    }

    /// Mostly words: the \text{…} parts hold the content and little maths
    /// is left outside them. Shown as wrapped text, not typeset on one line.
    static func isProse(_ latex: String) -> Bool {
        let groups = matches(#"\\(?:text|textbf|mathrm|operatorname)\{([^{}]*)\}"#, in: latex)
        let words = groups.joined(separator: " ")
        let letters = words.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        guard letters >= 25 else { return false }
        var rest = latex.replacingOccurrences(of: #"\\(?:text|textbf|mathrm|operatorname)\{[^{}]*\}"#, with: "", options: .regularExpression)
        rest = rest.replacingOccurrences(of: #"\\(?:quad|qquad|;|,|:)|[\s.,;:!?()]"#, with: "", options: .regularExpression)
        if rest.count <= max(6, letters / 5) { return true }
        // A sentence whose maths is only names ("Só C está à distância |OP|
        // de O"): no relation, operator, script or command outside the words.
        let wordCount = matches(#"(\p{L}{2,})"#, in: words).count
        return wordCount >= 4 && rest.range(of: #"[=<>+\-^_\\{}/*]"#, options: .regularExpression) == nil
    }

    /// The formula cut into its top-level \text{…} pieces (words) and the
    /// maths between them, when some words carry accents: the renderer draws
    /// an accented letter as a slanted maths accent, so those words are set
    /// in a text font instead. Nil when there are none.
    static func accentedTextPieces(_ latex: String) -> [(isText: Bool, content: String)]? {
        var pieces: [(isText: Bool, content: String)] = []
        var math = ""
        var index = latex.startIndex
        let commands = ["\\textbf{", "\\text{", "\\mathrm{"]
        var depth = 0
        while index < latex.endIndex {
            if depth == 0, let command = commands.first(where: { latex[index...].hasPrefix($0) }) {
                // The group's end, minding nested braces.
                var end = latex.index(index, offsetBy: command.count)
                var level = 1
                var inner = ""
                while end < latex.endIndex {
                    let character = latex[end]
                    if character == "{" { level += 1 } else if character == "}" { level -= 1; if level == 0 { break } }
                    inner.append(character)
                    end = latex.index(after: end)
                }
                guard end < latex.endIndex else { return nil }
                if !math.isEmpty { pieces.append((false, math)); math = "" }
                pieces.append((true, MathView.withAccents(inner)))
                index = latex.index(after: end)
                continue
            }
            let character = latex[index]
            if character == "{" { depth += 1 } else if character == "}" { depth = max(0, depth - 1) }
            math.append(character)
            index = latex.index(after: index)
        }
        if !math.isEmpty { pieces.append((false, math)) }
        let accented = pieces.contains { piece in
            piece.isText && piece.content.unicodeScalars.contains { $0.value > 0x7F && CharacterSet.letters.contains($0) }
        }
        guard accented else { return nil }
        // Punctuation opening the words stays with the maths before them ("0]; crescente").
        for index in pieces.indices.dropFirst() where pieces[index].isText && !pieces[index - 1].isText {
            let text = pieces[index].content
            let lead = text.prefix { ";,.:".contains($0) }
            guard !lead.isEmpty else { continue }
            pieces[index - 1].content += String(lead)
            pieces[index].content = String(text.dropFirst(lead.count))
        }
        // Spacing alone between pieces is the gap the layout already leaves.
        return pieces.compactMap { piece in
            if piece.isText { return piece }
            let bare = piece.content.replacingOccurrences(of: #"\\(?:quad|qquad|;|,|:)|\s"#, with: "", options: .regularExpression)
            return bare.isEmpty ? nil : piece
        }
    }

    /// Plain text that is mostly words (an answer in Portuguese, an essay
    /// point), as opposed to a result to be shown like maths.
    static func isProsePlain(_ text: String) -> Bool {
        matches(#"(\p{L}{3,})"#, in: text).count >= 6
    }

    /// A command escaped twice (`\\text{…}`, `\\infty`) is the command, not a
    /// line break followed by the word "text". A real `\\` has a space or a
    /// command after it, never letters straight away.
    static func undoubledCommands(_ latex: String) -> String {
        latex.replacingOccurrences(of: #"(?<!\\)\\\\(?=[A-Za-z]{2,})"#, with: "\\\\", options: .regularExpression)
    }

    /// Letters that name a neighbourhood or a tolerance when written after a capital.
    private static let neighbourhoodGreek = "delta|varepsilon|epsilon"
    /// Greek names that are never a product of single-letter variables.
    private static let greekNames = "alpha|beta|gamma|delta|varepsilon|epsilon|theta|lambda|sigma|omega"

    /// A neighbourhood written without its underscore, V\delta(c), as V_{\delta}(c).
    static func gluedSubscripts(_ latex: String) -> String {
        latex.replacingOccurrences(of: #"(?<![A-Za-z\\])([A-Z])\\("# + neighbourhoodGreek + #")(?![A-Za-z])"#,
                                   with: #"$1_{\\$2}"#, options: .regularExpression)
    }

    /// Maths the solver marked as LaTeX (between "$"), with the slips that
    /// show up in it mended: a Greek name that lost its backslash ("delta",
    /// "Vdelta(c)") is the letter again, and a neighbourhood gets its subscript.
    static func mendedInline(_ latex: String) -> String {
        var text = latex.replacingOccurrences(of: #"(?<![A-Za-z\\])([A-Z])("# + neighbourhoodGreek + #")(?![A-Za-z])"#,
                                              with: #"$1_{\\$2}"#, options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?<![A-Za-z\\])("# + greekNames + #")(?![A-Za-z])"#,
                                         with: #"\\$1"#, options: .regularExpression)
        return gluedSubscripts(text)
    }

    /// Readable Unicode for LaTeX: −9/2, lim x→3⁻, √(x+1), x². Nothing is
    /// dropped: an unknown command keeps its name.
    static func unicode(_ latex: String) -> String {
        var text = MathView.withAccents(undoubledCommands(gluedSubscripts(latex)))
        let isTable = text.contains("\\begin{array}")
        text = text.replacingOccurrences(of: #"\\begin\{array\}\{[^{}]*\}"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\(?:begin|end)\{[a-z*]+\}|\\hline"#, with: "", options: .regularExpression)
        // Rows on their own lines; a table's cells apart, an alignment's joined.
        text = text.replacingOccurrences(of: #"\\\\"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "&", with: isTable ? "   " : "")
        text = text.replacingOccurrences(of: #"\\(?:color|textcolor)\{[^{}]*\}"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\(?:text|textbf|textit|mathrm|mathbf|mathit)\{([^{}]*)\}"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\operatorname\*?\{([^{}]*)\}"#, with: "$1 ", options: .regularExpression)
        // \overline{BC} → B¯C¯, \vec{v} → v→. A combining mark would fuse with
        // the digit under it, so the fallback would lose that digit.
        text = combining(#"\\overline\{([^{}]*)\}"#, mark: "\u{0305}", eachCharacter: true, in: text)
        text = combining(#"\\(?:overrightarrow|vec)\{([^{}]*)\}"#, mark: "\u{20D7}", eachCharacter: false, in: text)
        text = text.replacingOccurrences(of: #"\\(?:overrightarrow|vec)\s*([A-Za-z])"#, with: "$1\u{20D7}", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\xrightarrow\{([^{}]*)\}"#, with: " —$1→ ", options: .regularExpression)
        // \underbrace{5}_{\text{horizontais}} → 5 (horizontais)
        text = text.replacingOccurrences(of: #"\\underbrace\{([^{}]*)\}_\{([^{}]*)\}"#, with: "$1 ($2)", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\nexists(?![A-Za-z])"#, with: "∄", options: .regularExpression)
        // \lim_{x\to3^-} → lim x→3⁻
        text = text.replacingOccurrences(of: #"\\lim_\{([^{}]*)\}"#, with: "lim[$1] ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\[Bb]igg?[lr]?(?![A-Za-z])|\\left|\\right"#, with: "", options: .regularExpression)
        // Function names keep a space before what they apply to.
        text = text.replacingOccurrences(of: #"\\(sin|cos|tan|tg|sen|cotg|ln|log|exp|sgn|arcsin|arccos|arctan|arcsen|arctg|max|min|det)(?![A-Za-z])"#,
                                         with: "$1 ", options: .regularExpression)
        let symbols: [(String, String)] = [
            ("\\to", "→"), ("\\rightarrow", "→"), ("\\longrightarrow", "→"), ("\\Rightarrow", "⇒"), ("\\Leftrightarrow", "⇔"),
            ("\\leftarrow", "←"), ("\\searrow", "↘"), ("\\nearrow", "↗"), ("\\rightleftharpoons", "⇌"), ("\\therefore", "∴"),
            ("\\cdot", "·"), ("\\times", "×"), ("\\div", "÷"), ("\\neq", "≠"), ("\\ne", "≠"), ("\\leq", "≤"), ("\\le", "≤"),
            ("\\geq", "≥"), ("\\ge", "≥"), ("\\approx", "≈"), ("\\pm", "±"), ("\\infty", "∞"), ("\\in", "∈"), ("\\notin", "∉"),
            ("\\cup", "∪"), ("\\cap", "∩"), ("\\emptyset", "∅"), ("\\varnothing", "∅"), ("\\wedge", "∧"), ("\\vee", "∨"),
            ("\\neg", "¬"), ("\\checkmark", "✓"), ("\\dots", "…"), ("\\ldots", "…"), ("\\cdots", "⋯"), ("\\bmod", " mod "),
            ("\\int", "∫"), ("\\sum", "∑"), ("\\partial", "∂"), ("\\Delta", "Δ"), ("\\alpha", "α"), ("\\beta", "β"),
            ("\\gamma", "γ"), ("\\delta", "δ"), ("\\varepsilon", "ε"), ("\\epsilon", "ε"), ("\\theta", "θ"), ("\\lambda", "λ"),
            ("\\mu", "μ"), ("\\pi", "π"), ("\\rho", "ρ"), ("\\sigma", "σ"), ("\\tau", "τ"), ("\\varphi", "φ"), ("\\phi", "φ"),
            ("\\omega", "ω"), ("\\Omega", "Ω"), ("\\circ", "°"), ("\\degree", "°"), ("\\qquad", "  "), ("\\quad", " "),
            ("\\,", " "), ("\\;", " "), ("\\:", " "), ("\\!", ""), ("\\ ", " "), ("\\{", "{"), ("\\}", "}"), ("\\%", "%"),
            ("\\lvert", "|"), ("\\rvert", "|"), ("\\mid", "|"), ("\\mathbb{R}", "ℝ"), ("\\mathbb{N}", "ℕ"), ("\\mathbb{Z}", "ℤ"),
            ("\\mathbb{C}", "ℂ"), ("\\mathbb{Q}", "ℚ"), ("\\xi", "ξ"), ("\\zeta", "ζ"), ("\\eta", "η"), ("\\iota", "ι"),
            ("\\kappa", "κ"), ("\\nu", "ν"), ("\\upsilon", "υ"), ("\\chi", "χ"), ("\\psi", "ψ"), ("\\vartheta", "ϑ"),
            ("\\Gamma", "Γ"), ("\\Theta", "Θ"), ("\\Lambda", "Λ"), ("\\Xi", "Ξ"), ("\\Pi", "Π"), ("\\Sigma", "Σ"),
            ("\\Phi", "Φ"), ("\\Psi", "Ψ"), ("\\subset", "⊂"), ("\\supset", "⊃"), ("\\subseteq", "⊆"), ("\\supseteq", "⊇"),
            ("\\forall", "∀"), ("\\exists", "∃"), ("\\nabla", "∇"), ("\\prod", "∏"), ("\\Leftarrow", "⇐"),
            ("\\iff", "⇔"), ("\\implies", "⇒"), ("\\equiv", "≡"), ("\\sim", "∼"), ("\\simeq", "≃"), ("\\setminus", "∖"),
        ]
        text = text.replacingOccurrences(of: #"\\decimalcomma\s*|\{,\}"#, with: ",", options: .regularExpression)
        // Longest first, so \neq isn't read as \ne then "q".
        for (command, symbol) in symbols.sorted(by: { $0.0.count > $1.0.count }) {
            text = text.replacingOccurrences(of: NSRegularExpression.escapedPattern(for: command) + (command.last?.isLetter == true ? "(?![A-Za-z])" : ""),
                                             with: symbol, options: .regularExpression)
        }
        // Fractions and roots, innermost first: ⟦numerator⟧ and ⟪denominator⟫
        // get brackets only when they need them.
        let group = #"\{([^{}]*)\}"#
        for _ in 0..<8 {
            let before = text
            text = text.replacingOccurrences(of: #"\\[td]?frac\s*"# + group + #"\s*"# + group, with: "⟦$1⟧/⟪$2⟫", options: .regularExpression)
            text = text.replacingOccurrences(of: #"\\[td]?frac\s*([0-9A-Za-z])\s*([0-9A-Za-z])"#, with: "$1/$2", options: .regularExpression)
            text = text.replacingOccurrences(of: #"\\sqrt\s*"# + group, with: "√⟦$1⟧", options: .regularExpression)
            text = superscripts(in: text)
            text = bracketed(text)
            if text == before { break }
        }
        text = text.replacingOccurrences(of: #"lim\[([^\[\]]*)\]"#, with: "lim $1", options: .regularExpression)
        // Any other command keeps its name; leftover braces go.
        text = text.replacingOccurrences(of: #"\\([A-Za-z]+)"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "[{}$]", with: "", options: .regularExpression)
        // A minus, not a hyphen in a word ("debate-se").
        text = text.replacingOccurrences(of: #"(?<!\p{L})-"#, with: "−", options: .regularExpression)
        let lines = text.components(separatedBy: "\n")
            .map { $0.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        return withoutFusedMarks(lines)
    }

    /// Combining overline and vector arrows sit on the character before them,
    /// so "1" + overline is one grapheme and is no longer a digit. A spacing
    /// macron and a spacing arrow keep every character.
    private static func withoutFusedMarks(_ text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0305: result.append("\u{00AF}")
            case 0x20D7: result.append("\u{2192}")
            default: result.append(String(scalar))
            }
        }
        return result
    }

    /// ⟦…⟧ (a numerator or root) loses its marks when it is one term; ⟪…⟫ (a
    /// denominator) only when it is a single number or letter.
    private static func bracketed(_ text: String) -> String {
        var text = text
        while let range = text.range(of: #"⟦[^⟦⟧⟪⟫]*⟧|⟪[^⟦⟧⟪⟫]*⟫"#, options: .regularExpression) {
            let piece = String(text[range])
            let inner = String(piece.dropFirst().dropLast())
            let simple = piece.hasPrefix("⟦")
                ? inner.range(of: #"^[\p{L}\p{N}.,·⁰¹²³⁴⁵⁶⁷⁸⁹⁻ⁿˣ₀-₉]+$"#, options: .regularExpression) != nil
                : inner.range(of: #"^(?:\p{N}+(?:[.,]\p{N}+)?|\p{L})$"#, options: .regularExpression) != nil
            text.replaceSubrange(range, with: simple ? inner : "(\(inner))")
        }
        return text
    }

    /// `mark` (a combining character) after each character, or after the last, of what `pattern` captures.
    private static func combining(_ pattern: String, mark: String, eachCharacter: Bool, in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        var text = text
        while let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
              let range = Range(match.range, in: text), let inner = Range(match.range(at: 1), in: text) {
            let content = String(text[inner])
            text.replaceSubrange(range, with: eachCharacter ? content.map { "\($0)\(mark)" }.joined() : content + mark)
        }
        return text
    }

    private static let superscript: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
        "+": "⁺", "-": "⁻", "−": "⁻", "n": "ⁿ", "x": "ˣ", "i": "ⁱ", "(": "⁽", ")": "⁾",
    ]
    private static let subscriptMap: [Character: Character] = [
        "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
        "+": "₊", "-": "₋", "n": "ₙ", "x": "ₓ", "i": "ᵢ", "a": "ₐ", "e": "ₑ", "o": "ₒ", "h": "ₕ", "k": "ₖ", "l": "ₗ",
        "m": "ₘ", "p": "ₚ", "s": "ₛ", "t": "ₜ", "j": "ⱼ", "r": "ᵣ", "u": "ᵤ", "v": "ᵥ",
    ]

    /// ^{…} and ^x as superscript letters when they all have one, else ^(…); _ likewise.
    private static func superscripts(in text: String) -> String {
        var text = text
        for (mark, map) in [("^", superscript), ("_", subscriptMap)] {
            let escaped = NSRegularExpression.escapedPattern(for: mark)
            for pattern in [escaped + #"\{([^{}]*)\}"#, escaped + #"([0-9A-Za-z+\-])"#] {
                guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
                let string = text as NSString
                var result = ""
                var last = 0
                for match in regex.matches(in: text, range: NSRange(location: 0, length: string.length)) {
                    result += string.substring(with: NSRange(location: last, length: match.range.location - last))
                    let inner = string.substring(with: match.range(at: 1))
                    let mapped = inner.compactMap { map[$0] }
                    if mapped.count == inner.count, !inner.isEmpty {
                        result += String(mapped)
                    } else {
                        result += inner.count == 1 ? "\(mark)\(inner)" : "\(mark)(\(inner))"
                    }
                    last = NSMaxRange(match.range)
                }
                result += string.substring(from: last)
                text = result
            }
        }
        return text
    }

    private static func matches(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let string = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: string.length)).map { string.substring(with: $0.range(at: 1)) }
    }
}

extension LatexText {
    /// In Portugal the sine is "sen" and the tangent "tg": an answer in Portuguese shows
    /// \sen, \tg, \cotg, \arcsen, \arctg (registered with the renderer), never \sin or \tan.
    static func portugueseFunctionNames(_ latex: String) -> String {
        let names = [("arcsin", "arcsen"), ("arctan", "arctg"), ("sin", "sen"), ("tan", "tg"), ("cot", "cotg")]
        var text = latex
        for (english, portuguese) in names {
            for pattern in [#"\\operatorname\{"# + english + #"\}"#, #"\\mathrm\{"# + english + #"\}"#, #"\\"# + english + #"(?![A-Za-z])"#] {
                text = text.replacingOccurrences(of: pattern, with: #"\\"# + portuguese, options: .regularExpression)
            }
        }
        return text
    }

    /// The same in readable text (a prose answer): the words "sin" and "tan" as "sen" and "tg".
    static func portugueseFunctionWords(_ text: String) -> String {
        let names = [("arcsin", "arcsen"), ("arctan", "arctg"), ("sin", "sen"), ("tan", "tg"), ("cot", "cotg")]
        return names.reduce(text) { text, pair in
            text.replacingOccurrences(of: #"(?<![A-Za-z])"# + pair.0 + #"(?=\s*[\(\d\u03b1-\u03c9x])"#, with: pair.1, options: .regularExpression)
        }
    }
}
