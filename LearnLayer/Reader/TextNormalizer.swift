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

    static func normalize(_ text: String) -> String {
        let characters = Array(mathLettersToPlain(negatedRelations(text)))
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
