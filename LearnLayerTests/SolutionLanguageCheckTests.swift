import Foundation
import Testing
@testable import LearnLayer

/// An answer in two languages (titles in Portuguese under English notes) is told apart from one
/// that only quotes the exam or names a mathematician.
@Suite
struct SolutionLanguageCheckTests {
    /// Titles a cheaper model wrote with the tutor in English (8 Nov 2026, washer questions).
    @Test func portugueseTitlesUnderAnEnglishTutorAreFlagged() {
        for title in ["Área da arruela", "Pontos de interseção", "Qual curva é a externa", "Interseção das curvas",
                      "Método das anilhas", "Cálculo da integral", "Definição da casca cilíndrica"] {
            #expect(SolutionLanguageCheck.isOtherLanguage(title, tutor: .en), "\(title)")
        }
    }

    @Test func englishTextIsNotFlaggedForAnEnglishTutor() {
        for text in [
            "Disk method formula", "Set up the integral", "Evaluate the integral", "Cross-sectional area",
            "The limits of integration are where the two curves meet, so solve x = x² to find them.",
            "By de Moivre's theorem the modulus is raised to the n-th power.",
            "Apply l'Hôpital's rule once more: the limit is 1/2.",
            "The exam calls it \"região limitada pelas curvas\", the region between them.",
            "The region is «limitada pelas curvas y = x e y = x²».",
            "V = 2π/15 ≈ 0.419 cubic units",
        ] {
            #expect(!SolutionLanguageCheck.isOtherLanguage(text, tutor: .en), "\(text)")
        }
    }

    @Test func englishUnderAPortugueseTutorIsFlaggedAndPortugueseIsNot() {
        #expect(SolutionLanguageCheck.isOtherLanguage("Find the points where the curves meet", tutor: .pt))
        #expect(SolutionLanguageCheck.isOtherLanguage("The outer radius is the line y = x", tutor: .pt))
        for text in ["Pontos de interseção", "Se x for positivo, o raio é x.", "Calcula-se o integral entre 0 e 1.", "Disk method"] {
            #expect(!SolutionLanguageCheck.isOtherLanguage(text, tutor: .pt), "\(text)")
        }
    }

    @Test func oneStrayTitleIsToleratedTwoAreNot() throws {
        func solution(_ titles: [String]) throws -> ProblemSolution {
            let cards = titles.map { #"{"title": "\#($0)", "latex": "x", "note": "The two curves meet at x = 0 and x = 1."}"# }
            let json = #"""
            {"subject": "Calculus", "parts": [{"label": "4", "asks": "Calcule o volume.", "hint": "Find where the curves meet.",
              "steps": ["Solve x = x²."], "answer": {"text": "V = 2π/15"}, "uses": [], "cards": [\#(cards.joined(separator: ","))]}]}
            """#
            return try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        }
        #expect(!SolutionLanguageCheck.mismatch(try solution(["Pontos de interseção", "Set up the integral"]), language: .en))
        #expect(SolutionLanguageCheck.mismatch(try solution(["Pontos de interseção", "Área da arruela"]), language: .en))
    }
}
