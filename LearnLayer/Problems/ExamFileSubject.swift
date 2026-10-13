//
//  ExamFileSubject.swift
//  LearnLayer
//

import Foundation

/// The subject of a paper in the evaluation. `items.json` wins when it names
/// one. Otherwise the PDF file name does (`HistA623.pdf`, `Fil714.pdf`).
/// The app's saved study list is not used here: a batch must not inherit
/// whichever paper was open.
enum ExamFileSubject {
    static func resolve(explicit: String?, pdfName: String) -> String? {
        let trimmed = explicit?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty { return trimmed }
        return inferred(fromFileName: pdfName)
    }

    /// "HistA623.pdf" → History A, "Fil714" → Philosophy, "MatA635" → Mathematics A.
    static func inferred(fromFileName name: String) -> String? {
        let stem = URL(fileURLWithPath: name).deletingPathExtension().lastPathComponent
        let folded = stem.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        let codes: [(String, String)] = [
            ("hista", "History A"),
            ("historia", "History A"),
            ("hist", "History A"),
            ("filo", "Philosophy"),
            ("fil", "Philosophy"),
            ("mata", "Mathematics A"),
            ("matb", "Mathematics B"),
            ("matem", "Mathematics A"),
            ("macs", "MACS"),
            ("fqa", "Physics and Chemistry A"),
            ("fq", "Physics and Chemistry A"),
            ("biogeo", "Biology and Geology"),
            ("bg", "Biology and Geology"),
            ("port", "Portuguese"),
            ("por", "Portuguese"),
            ("ingl", "English"),
            ("ing", "English"),
            ("fran", "French"),
            ("fra", "French"),
            ("geoa", "Geography A"),
            ("geog", "Geography A"),
            ("geom", "Descriptive Geometry A"),
            ("desgeom", "Descriptive Geometry A"),
            ("eco", "Economics A"),
        ]
        for (code, subject) in codes where containsCode(folded, code) {
            return subject
        }
        return nil
    }

    /// `hista` in "hista623", not `fil` in "profile".
    private static func containsCode(_ name: String, _ code: String) -> Bool {
        var rest = Substring(name)
        while let range = rest.range(of: code) {
            let beforeOK = range.lowerBound == name.startIndex || !name[name.index(before: range.lowerBound)].isLetter
            let afterOK = range.upperBound == name.endIndex || !name[range.upperBound].isLetter
            if beforeOK && afterOK { return true }
            rest = name[range.upperBound...]
        }
        return false
    }
}
