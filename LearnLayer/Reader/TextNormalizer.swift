//
//  TextNormalizer.swift
//  LearnLayer
//

import Foundation

/// Repairs text read from LaTeX PDFs, whose text layer often stores accents
/// as separate characters before the letter ("Dura¸c˜ao", "el´ectrica",
/// "´\nE"), so the model and the student see "Duração", "eléctrica", "É".
enum TextNormalizer {
    /// Spacing accents and the combining marks they stand for.
    private static let accents: [Character: Character] = [
        "´": "\u{0301}", "`": "\u{0300}", "˜": "\u{0303}", "ˆ": "\u{0302}",
        "¸": "\u{0327}", "¨": "\u{0308}", "˚": "\u{030A}", "ˇ": "\u{030C}",
    ]

    /// Accented letters that occur in Portuguese (and common European
    /// languages). A dangling accent that would make anything else (Ś, Ć, P̃)
    /// belongs to another letter we can't locate, so it is dropped instead.
    private static let validAccented = Set("áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ")

    /// Word and Equation-editor PDFs use "mathematical italic" letters
    /// (𝑅𝑎𝑏, 𝑓(𝐴, 𝐵)); read them as plain letters. Only that Unicode block is
    /// changed, so x², ½ and subscripts stay as they are.
    static func mathLettersToPlain(_ text: String) -> String {
        var output = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if (0x1D400...0x1D7FF).contains(scalar.value),
               let plain = String(scalar).precomposedStringWithCompatibilityMapping.unicodeScalars.first {
                output.append(plain)
            } else {
                output.append(scalar)
            }
        }
        return String(output)
    }

    /// pdfTeX papers set in T1-encoded Type 3 fonts with no ToUnicode map store a ligature as its font code,
    /// a control character: «Justi\u{1C}que» is «Justifique», «um \u{1C}o» is «um fio». Those codes (and the
    /// Unicode ligatures ﬁ, ﬂ…) are spelled out; the dashes of the same fonts become dashes.
    static func withLigaturesSpelled(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { ligatures[$0] != nil }) else { return text }
        var output = ""
        output.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            if let spelled = ligatures[scalar] { output += spelled } else { output.unicodeScalars.append(scalar) }
        }
        return output
    }

    /// T1 (Cork) codes 0x15–0x17 and 0x1B–0x1F, and the Unicode ligature block.
    private static let ligatures: [Unicode.Scalar: String] = [
        "\u{15}": "–", "\u{16}": "—", "\u{17}": "",
        "\u{1B}": "ff", "\u{1C}": "fi", "\u{1D}": "fl", "\u{1E}": "ffi", "\u{1F}": "ffl",
        "\u{FB00}": "ff", "\u{FB01}": "fi", "\u{FB02}": "fl", "\u{FB03}": "ffi", "\u{FB04}": "ffl",
    ]

    /// Circuit figures set in the Symbol font write Ω with the "W" key, so PDFKit reads
    /// "1 kΩ" as "1 kW". In a statement about resistances (and not about power), a value
    /// followed by W, kW or MW is read back as ohms.
    static func symbolFontOhms(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
        let aboutResistance = folded.contains("resist") || folded.contains("Ω") || folded.contains("ohm")
            || folded.contains("terminais") || folded.contains("terminals") || folded.contains("thevenin") || folded.contains("norton")
        let aboutPower = ["potencia", "power", "watt", "energia", "energy", "consumo", "lampada de", "kwh", "dissip", "aquec", "heat", "calor", "rendimento", "efficien"].contains { folded.contains($0) }
        guard aboutResistance, !aboutPower else { return text }
        return text.replacingOccurrences(of: #"(\d)(\s*)([kKmM]?)W\b"#, with: "$1$2$3Ω", options: .regularExpression)
    }

    /// The signs a long solidus (U+0338) is set over to negate them: ≠ ≮ ≯ ≰ ≱ ∉ ∌ ⊄ ⊅ ⊈ ⊉ ≢ ∄ ≁ ≄ ≇ ≉ ∤ ∦ …
    private static let negatable: Set<Unicode.Scalar> = [
        "=", "<", ">", "\u{2264}", "\u{2265}", "\u{2208}", "\u{220B}", "\u{2282}", "\u{2283}", "\u{2286}", "\u{2287}",
        "\u{2261}", "\u{2203}", "\u{223C}", "\u{2243}", "\u{2245}", "\u{2248}", "\u{2223}", "\u{2225}", "\u{227A}", "\u{227B}",
        "\u{2272}", "\u{2273}", "\u{2276}", "\u{2277}", "\u{2291}", "\u{2292}", "\u{22A2}", "\u{22B2}", "\u{22B3}", "\u{22B4}", "\u{22B5}",
    ]

    /// LaTeX PDFs set ≠, ∉, ⊄ … as a long solidus over the sign, and the text layer keeps the two apart, the slash
    /// often before the sign («(t̸= 0)» for «(t ≠ 0)»): read as the one symbol, so the model sees «≠» and a check that
    /// counts relations does not take it for a second «=».
    static func negatedRelations(_ text: String) -> String {
        let solidus: Unicode.Scalar = "\u{0338}"
        guard text.unicodeScalars.contains(solidus) else { return text }
        func composed(_ base: Unicode.Scalar) -> Unicode.Scalar? {
            let scalars = (String(base) + String(solidus)).precomposedStringWithCanonicalMapping.unicodeScalars
            return scalars.count == 1 ? scalars.first : nil
        }
        let scalars = Array(text.unicodeScalars)
        var out = String.UnicodeScalarView()
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            // The slash before its sign, perhaps a space apart: «̸=», «̸ =».
            if scalar == solidus {
                var next = index + 1
                while next < scalars.count, scalars[next] == " " { next += 1 }
                if next < scalars.count, negatable.contains(scalars[next]), let sign = composed(scalars[next]) {
                    out.append(sign)
                    index = next + 1
                    continue
                }
            }
            // The sign, then its slash: «≠».
            if negatable.contains(scalar), index + 1 < scalars.count, scalars[index + 1] == solidus, let sign = composed(scalar) {
                out.append(sign)
                index += 2
                continue
            }
            out.append(scalar)
            index += 1
        }
        return String(out)
    }

    /// Word papers that set Greek letters and signs in the Symbol font store them as its Private Use codes
    /// (U+F06D is µ, U+F02C a comma): each is spelled as what the Symbol font shows there. Soft hyphens,
    /// zero-width spaces and byte-order marks carry nothing and go.
    static func withSymbolCodesSpelled(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { (0xF020...0xF0FF).contains($0.value) || invisible.contains($0.value) }) else { return text }
        var output = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if invisible.contains(scalar.value) { continue }
            if (0xF020...0xF0FF).contains(scalar.value) {
                if let symbol = symbolCodes[scalar.value].flatMap(Unicode.Scalar.init) {
                    output.append(symbol)
                    continue
                }
                if scalar.value <= 0xF07E, let ascii = Unicode.Scalar(scalar.value - 0xF000) {
                    output.append(ascii)
                    continue
                }
            }
            output.append(scalar)
        }
        return String(output)
    }

    /// Zero-width spaces and joiners, Word's invisible maths operators (function application, invisible times),
    /// the byte-order mark. The soft hyphen goes after broken lines are joined.
    private static let invisible: Set<UInt32> = [0x200B, 0x200C, 0x200D, 0x2060, 0x2061, 0x2062, 0x2063, 0x2064, 0xFEFF]

    /// The Symbol font's codes, at U+F000 + code, and what they show.
    private static let symbolCodes: [UInt32: UInt32] = [
        0xF061: 0x3B1, 0xF062: 0x3B2, 0xF067: 0x3B3, 0xF064: 0x3B4, 0xF065: 0x3B5, 0xF06C: 0x3BB, 0xF06D: 0x3BC,
        0xF070: 0x3C0, 0xF071: 0x3B8, 0xF072: 0x3C1, 0xF073: 0x3C3, 0xF074: 0x3C4, 0xF066: 0x3C6, 0xF077: 0x3C9,
        0xF057: 0x3A9, 0xF044: 0x394, 0xF046: 0x3A6, 0xF053: 0x3A3,
        0xF0B0: 0xB0, 0xF0B1: 0xB1, 0xF0B4: 0xD7, 0xF0A3: 0x2264, 0xF0B3: 0x2265, 0xF0B9: 0x2260, 0xF0BB: 0x2248,
        0xF0A5: 0x221E, 0xF0D6: 0x221A, 0xF0B6: 0x2202, 0xF0AE: 0x2192, 0xF02D: 0x2212,
    ]

    /// Characters a text can't stand for on its own (checked on normalized text): control codes other than line
    /// breaks and tabs, Private Use and unassigned codes, invisible format characters, the replacement character,
    /// and combining marks. Portuguese accents are precomposed by `normalize`, so a mark left over (an overline
    /// U+0305, a vector arrow U+20D7, a hat U+0302 on a maths letter) is maths that plain text can't carry.
    static func unsafeCharacters(in text: String) -> [Unicode.Scalar] {
        text.unicodeScalars.filter { scalar in
            if scalar.value == 0xFFFD { return true }
            switch scalar.properties.generalCategory {
            case .control: return !["\n", "\r", "\t"].contains(scalar)
            case .privateUse, .format, .surrogate, .unassigned, .nonspacingMark, .spacingMark, .enclosingMark: return true
            default: return false
            }
        }
    }

    static func normalize(_ text: String) -> String {
        let characters = Array(mathLettersToPlain(withLigaturesSpelled(withSymbolCodesSpelled(negatedRelations(text)))))
        var result = ""
        result.reserveCapacity(characters.count)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if let mark = accents[character] {
                // The accented letter is next, sometimes after a line break.
                var next = index + 1
                while next < characters.count, characters[next].isWhitespace, next - index <= 2 { next += 1 }
                if next < characters.count, characters[next].isLetter {
                    var letter = characters[next]
                    if letter == "ı" { letter = "i" } // dotless i under an accent
                    let combined = String([letter, mark]).precomposedStringWithCanonicalMapping
                    guard combined.count == 1, let accented = combined.first, validAccented.contains(accented) else {
                        // Not a real accented letter here: drop the stray accent.
                        index += 1
                        continue
                    }
                    // Drop a line break that only separated the accent from its letter.
                    if next > index + 1, result.last?.isWhitespace == false, !result.isEmpty {
                        result.append("\n")
                    }
                    result.append(accented)
                    index = next + 1
                    continue
                }
            }
            // An accent left over with no letter to sit on carries nothing: drop it.
            if accents[character] == nil {
                result.append(character == "ı" ? "i" : character)
            }
            index += 1
        }
        return symbolFontOhms(joiningBrokenLines(result))
            .replacingOccurrences(of: "ϵ", with: "ε")
            .replacingOccurrences(of: "\u{FFFD}", with: "")
            .replacingOccurrences(of: "\u{00AD}", with: "")
            .precomposedStringWithCanonicalMapping
    }

    /// Lines that a typesetter broke inside a word or before a full stop: "automó-\nvel" is
    /// "automóvel", and the "." that a superscript pushed onto a line of its own ("m/s2\n.")
    /// goes back to the line it ends. A hyphen is only taken out between two lowercase
    /// words' letters (two on each side), so "x -\ny" and a list dash stay.
    static func joiningBrokenLines(_ text: String) -> String {
        guard text.contains("\n") else { return text }
        var value = text
        for (pattern, template) in [
            (#"(?<=\p{Ll}{2})[-\x{00AD}\x{2010}\x{2011}][ \t]*\r?\n[ \t]*(?=\p{Ll}{2})"#, ""),
            (#"[ \t]*\r?\n[ \t]*(?=[.,;:!?]+(?:[ \t]|\r?\n|$))"#, ""),
        ] {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            value = regex.stringByReplacingMatches(
                in: value, range: NSRange(location: 0, length: (value as NSString).length), withTemplate: template
            )
        }
        return value
    }
}
