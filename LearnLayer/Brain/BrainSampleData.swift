//
//  BrainSampleData.swift
//  LearnLayer
//

import SwiftUI

// Prototype data for "Disciplinas" and "Cérebro". Everything here is made up so the screens can be
// judged before any real model, store or sync exists. Names are the official Portuguese curriculum
// names, so they are data, not interface text.

/// The school subjects a folder belongs to. One colour each, used only as data colour.
enum BrainSubject: String, CaseIterable, Identifiable, Sendable {
    case maths, physicsChemistry, biologyGeology, portuguese, philosophy, english

    var id: String { rawValue }

    /// Official curriculum names (verbatim data).
    var name: String {
        switch self {
        case .maths: "Matemática A"
        case .physicsChemistry: "Física e Química A"
        case .biologyGeology: "Biologia e Geologia"
        case .portuguese: "Português"
        case .philosophy: "Filosofia"
        case .english: "Inglês"
        }
    }

    var shortName: String {
        switch self {
        case .maths: "Matemática"
        case .physicsChemistry: "Fís-Quím"
        case .biologyGeology: "Bio-Geo"
        case .portuguese: "Português"
        case .philosophy: "Filosofia"
        case .english: "Inglês"
        }
    }

    var symbol: String {
        switch self {
        case .maths: "function"
        case .physicsChemistry: "atom"
        case .biologyGeology: "leaf"
        case .portuguese: "text.book.closed"
        case .philosophy: "bubble.left.and.text.bubble.right"
        case .english: "character.bubble"
        }
    }

    /// Soft, muted hues that sit well on both a dark canvas and a white page.
    var color: Color {
        switch self {
        case .maths: Color(red: 0.31, green: 0.56, blue: 1.00)
        case .physicsChemistry: Color(red: 0.96, green: 0.67, blue: 0.27)
        case .biologyGeology: Color(red: 0.30, green: 0.78, blue: 0.54)
        case .portuguese: Color(red: 0.94, green: 0.44, blue: 0.48)
        case .philosophy: Color(red: 0.66, green: 0.55, blue: 0.96)
        case .english: Color(red: 0.36, green: 0.76, blue: 0.82)
        }
    }

    /// The subjects that have concepts in the brain. English is a folder only (it stays empty).
    static var inBrain: [BrainSubject] { allCases.filter { $0 != .english } }
}

enum BrainDocumentKind: String, CaseIterable, Sendable {
    case exam, worksheet, notes

    var title: LocalizedStringKey {
        switch self {
        case .exam: "Exam"
        case .worksheet: "Worksheet"
        case .notes: "Notes"
        }
    }
}

struct BrainDocument: Identifiable, Hashable, Sendable {
    let id: String
    let subject: BrainSubject
    let title: String
    let detail: String
    let kind: BrainDocumentKind
    let pages: Int
    let exercises: Int
    let cardsDue: Int
    /// 0…1, how much of the document's exercises are solved well.
    let mastery: Double
    let addedDaysAgo: Int
}

enum BrainMasteryState: Sendable {
    case new, seen, consolidating, mastered

    init(_ mastery: Double, practice: Int) {
        if practice == 0 { self = .new }
        else if mastery < 0.34 { self = .seen }
        else if mastery < 0.75 { self = .consolidating }
        else { self = .mastered }
    }

    var title: LocalizedStringKey {
        switch self {
        case .new: "Not started"
        case .seen: "Seen"
        case .consolidating: "Consolidating"
        case .mastered: "Mastered"
        }
    }
}

struct BrainExercise: Hashable, Sendable {
    let title: String
    /// Where it comes from, e.g. "Exame 2023 · 1.ª fase".
    let source: String
    let solved: Bool
}

struct BrainConcept: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subject: BrainSubject
    /// Exercises done on this topic; drives the size of the node.
    let practice: Int
    let mastery: Double
    let exercises: [BrainExercise]

    var state: BrainMasteryState { BrainMasteryState(mastery, practice: practice) }

    /// Six weekly mastery readings ending at today's value. Made up, but the same every launch.
    var history: [Double] {
        guard practice > 0 else { return [] }
        var rng = SeededGenerator(seed: UInt64(truncatingIfNeeded: id.stableSeed))
        var values: [Double] = []
        for week in 0..<5 {
            let t = Double(week) / 5
            let wobble = Double.random(in: -0.07...0.07, using: &rng)
            values.append(max(0.04, min(0.98, mastery * (0.2 + 0.8 * t) + wobble)))
        }
        values.append(mastery)
        return values
    }
}

struct BrainLink: Hashable, Sendable {
    let from: String
    let to: String
}

enum BrainSampleData {
    // MARK: Documents

    private static func doc(
        _ id: String, _ subject: BrainSubject, _ title: String, _ detail: String, _ kind: BrainDocumentKind,
        pages: Int, exercises: Int, due: Int, mastery: Double, days: Int
    ) -> BrainDocument {
        BrainDocument(
            id: id, subject: subject, title: title, detail: detail, kind: kind, pages: pages,
            exercises: exercises, cardsDue: due, mastery: mastery, addedDaysAgo: days
        )
    }

    static let documents: [BrainDocument] = [
        doc("mat-ex23-1", .maths, "Exame Nacional 2023", "1.ª fase · 635", .exam, pages: 12, exercises: 14, due: 4, mastery: 0.62, days: 2),
        doc("mat-ex22-2", .maths, "Exame Nacional 2022", "2.ª fase · 635", .exam, pages: 12, exercises: 13, due: 2, mastery: 0.48, days: 9),
        doc("mat-ex21-1", .maths, "Exame Nacional 2021", "1.ª fase · 635", .exam, pages: 12, exercises: 14, due: 0, mastery: 0.81, days: 31),
        doc("mat-derivadas", .maths, "Ficha — Derivadas e extremos", "Professora Ana Sousa", .worksheet, pages: 4, exercises: 11, due: 3, mastery: 0.55, days: 4),
        doc("mat-exp", .maths, "Ficha — Exponenciais e logaritmos", "11.º ano", .worksheet, pages: 3, exercises: 9, due: 1, mastery: 0.71, days: 14),
        doc("mat-comp", .maths, "Números complexos", "Apontamentos da aula", .notes, pages: 6, exercises: 5, due: 0, mastery: 0.28, days: 40),
        doc("mat-prob", .maths, "Probabilidades — resumo", "Apontamentos", .notes, pages: 2, exercises: 4, due: 0, mastery: 0.66, days: 52),
        doc("fq-ex23-1", .physicsChemistry, "Exame Nacional 2023", "1.ª fase · 715", .exam, pages: 16, exercises: 16, due: 3, mastery: 0.44, days: 6),
        doc("fq-ex22-1", .physicsChemistry, "Exame Nacional 2022", "1.ª fase · 715", .exam, pages: 16, exercises: 16, due: 1, mastery: 0.57, days: 20),
        doc("fq-cinematica", .physicsChemistry, "Ficha — Cinemática", "Movimentos retilíneos", .worksheet, pages: 4, exercises: 10, due: 2, mastery: 0.69, days: 11),
        doc("fq-equilibrio", .physicsChemistry, "Ficha — Equilíbrio químico", "12.º ano", .worksheet, pages: 5, exercises: 8, due: 1, mastery: 0.36, days: 3),
        doc("fq-ondas", .physicsChemistry, "Ondas e luz", "Apontamentos", .notes, pages: 7, exercises: 6, due: 0, mastery: 0.52, days: 45),
        doc("bg-ex23-1", .biologyGeology, "Exame Nacional 2023", "1.ª fase · 702", .exam, pages: 14, exercises: 12, due: 2, mastery: 0.58, days: 8),
        doc("bg-ex22-2", .biologyGeology, "Exame Nacional 2022", "2.ª fase · 702", .exam, pages: 14, exercises: 12, due: 0, mastery: 0.73, days: 26),
        doc("bg-proteinas", .biologyGeology, "Síntese proteica", "Ficha formativa", .worksheet, pages: 3, exercises: 7, due: 2, mastery: 0.41, days: 5),
        doc("bg-tectonica", .biologyGeology, "Tectónica de placas", "Apontamentos", .notes, pages: 5, exercises: 3, due: 0, mastery: 0.8, days: 60),
        doc("pt-ex23-1", .portuguese, "Exame Nacional 2023", "1.ª fase · 639", .exam, pages: 10, exercises: 9, due: 1, mastery: 0.5, days: 12),
        doc("pt-lusiadas", .portuguese, "Os Lusíadas — canto IX", "Análise e questionário", .worksheet, pages: 4, exercises: 6, due: 1, mastery: 0.6, days: 17),
        doc("pt-mensagem", .portuguese, "Mensagem, de Fernando Pessoa", "Apontamentos", .notes, pages: 8, exercises: 5, due: 0, mastery: 0.45, days: 33),
        doc("fi-ex22-1", .philosophy, "Exame Nacional 2022", "1.ª fase · 714", .exam, pages: 8, exercises: 8, due: 1, mastery: 0.39, days: 19),
        doc("fi-argumentacao", .philosophy, "Ficha — Argumentação", "Falácias e validade", .worksheet, pages: 3, exercises: 6, due: 0, mastery: 0.64, days: 24),
    ]

    static func documents(in subject: BrainSubject) -> [BrainDocument] { documents.filter { $0.subject == subject } }

    struct FolderSummary: Sendable {
        let exams: Int
        let exercises: Int
        let cardsDue: Int
        let mastery: Double
        let documents: Int
        /// Smaller is more recent.
        let lastOpenedDaysAgo: Int
    }

    static func summary(of subject: BrainSubject) -> FolderSummary {
        let docs = documents(in: subject)
        let exercises = docs.reduce(0) { $0 + $1.exercises }
        let weighted = docs.reduce(0.0) { $0 + $1.mastery * Double($1.exercises) }
        return FolderSummary(
            exams: docs.filter { $0.kind == .exam }.count,
            exercises: exercises,
            cardsDue: docs.reduce(0) { $0 + $1.cardsDue },
            mastery: exercises == 0 ? 0 : weighted / Double(exercises),
            documents: docs.count,
            lastOpenedDaysAgo: docs.map(\.addedDaysAgo).min() ?? 999
        )
    }

    // MARK: Concepts

    private static func concept(
        _ id: String, _ title: String, _ subject: BrainSubject, practice: Int, mastery: Double,
        _ exercises: [(String, String, Bool)] = []
    ) -> BrainConcept {
        BrainConcept(
            id: id, title: title, subject: subject, practice: practice, mastery: mastery,
            exercises: exercises.map { BrainExercise(title: $0.0, source: $0.1, solved: $0.2) }
        )
    }

    static let concepts: [BrainConcept] = [
        // Matemática A
        concept("m-funcoes", "Funções", .maths, practice: 34, mastery: 0.86, [("Zeros e sinal de f", "Exame 2021 · 1.ª fase", true), ("Função composta", "Ficha — Funções", true)]),
        concept("m-limites", "Limites", .maths, practice: 22, mastery: 0.7, [("Limite com indeterminação ∞ − ∞", "Exame 2022 · 2.ª fase", true), ("Assíntotas do gráfico", "Exame 2023 · 1.ª fase", false)]),
        concept("m-continuidade", "Continuidade", .maths, practice: 12, mastery: 0.52, [("Continuidade em x = 2", "Exame 2023 · 1.ª fase", false)]),
        concept("m-derivadas", "Derivadas", .maths, practice: 31, mastery: 0.64, [("Derivada do quociente", "Ficha — Derivadas", true), ("Reta tangente em x = 1", "Exame 2022 · 2.ª fase", true), ("Taxa de variação média", "Exame 2023 · 1.ª fase", false)]),
        concept("m-extremos", "Extremos e monotonia", .maths, practice: 18, mastery: 0.58, [("Estudo da monotonia de f", "Ficha — Derivadas", false), ("Máximo da função", "Exame 2021 · 1.ª fase", true)]),
        concept("m-exponenciais", "Funções exponenciais", .maths, practice: 20, mastery: 0.74, [("Equação exponencial", "Ficha — Exponenciais", true)]),
        concept("m-logaritmos", "Logaritmos", .maths, practice: 16, mastery: 0.46, [("Propriedades dos logaritmos", "Ficha — Exponenciais", false), ("Inequação logarítmica", "Exame 2022 · 2.ª fase", false)]),
        concept("m-sucessoes", "Sucessões", .maths, practice: 14, mastery: 0.8, [("Progressão aritmética", "Exame 2021 · 1.ª fase", true)]),
        concept("m-trigonometria", "Trigonometria", .maths, practice: 15, mastery: 0.61, [("Equação trigonométrica", "Exame 2023 · 1.ª fase", true)]),
        concept("m-complexos", "Números complexos", .maths, practice: 7, mastery: 0.28, [("Forma trigonométrica", "Números complexos", false)]),
        concept("m-estatistica", "Probabilidades", .maths, practice: 9, mastery: 0.66, [("Probabilidade condicionada", "Resumo — Probabilidades", true)]),
        // Física e Química A
        concept("f-cinematica", "Cinemática", .physicsChemistry, practice: 26, mastery: 0.72, [("Movimento uniformemente acelerado", "Ficha — Cinemática", true), ("Gráfico v(t)", "Exame 2022 · 1.ª fase", true)]),
        concept("f-newton", "Leis de Newton", .physicsChemistry, practice: 19, mastery: 0.6, [("Plano inclinado com atrito", "Exame 2023 · 1.ª fase", false)]),
        concept("f-energia", "Energia e trabalho", .physicsChemistry, practice: 17, mastery: 0.55, [("Conservação da energia mecânica", "Exame 2022 · 1.ª fase", true)]),
        concept("f-ondas", "Ondas e luz", .physicsChemistry, practice: 10, mastery: 0.5, [("Refração e lei de Snell", "Ondas e luz", false)]),
        concept("f-circuitos", "Circuitos elétricos", .physicsChemistry, practice: 8, mastery: 0.34, [("Associação de resistências", "Exame 2023 · 1.ª fase", false)]),
        concept("f-estequiometria", "Estequiometria", .physicsChemistry, practice: 13, mastery: 0.68, [("Reagente limitante", "Exame 2022 · 1.ª fase", true)]),
        concept("f-equilibrio", "Equilíbrio químico", .physicsChemistry, practice: 11, mastery: 0.36, [("Quociente de reação", "Ficha — Equilíbrio", false), ("Princípio de Le Châtelier", "Exame 2023 · 1.ª fase", false)]),
        concept("f-acidobase", "Ácido-base", .physicsChemistry, practice: 9, mastery: 0.3, [("Cálculo do pH", "Ficha — Equilíbrio", false)]),
        concept("f-calor", "Calor e temperatura", .physicsChemistry, practice: 0, mastery: 0),
        // Biologia e Geologia
        concept("b-mitose", "Mitose", .biologyGeology, practice: 12, mastery: 0.82, [("Fases da mitose", "Exame 2022 · 2.ª fase", true)]),
        concept("b-meiose", "Meiose", .biologyGeology, practice: 9, mastery: 0.58, [("Crossing-over", "Exame 2023 · 1.ª fase", false)]),
        concept("b-proteinas", "Síntese proteica", .biologyGeology, practice: 15, mastery: 0.41, [("Transcrição e tradução", "Ficha — Síntese proteica", false)]),
        concept("b-heranca", "Hereditariedade", .biologyGeology, practice: 11, mastery: 0.63, [("Cruzamento di-híbrido", "Exame 2023 · 1.ª fase", true)]),
        concept("b-fotossintese", "Fotossíntese", .biologyGeology, practice: 10, mastery: 0.7, [("Fase luminosa", "Exame 2022 · 2.ª fase", true)]),
        concept("b-evolucao", "Evolução", .biologyGeology, practice: 6, mastery: 0.45),
        concept("b-tectonica", "Tectónica de placas", .biologyGeology, practice: 13, mastery: 0.84, [("Limites de placas", "Tectónica de placas", true)]),
        concept("b-metabolismo", "Metabolismo celular", .biologyGeology, practice: 7, mastery: 0.32, [("Respiração celular", "Exame 2023 · 1.ª fase", false)]),
        // Português
        concept("p-lusiadas", "Os Lusíadas", .portuguese, practice: 14, mastery: 0.62, [("Reflexões do poeta", "Os Lusíadas — canto IX", true)]),
        concept("p-mensagem", "Mensagem", .portuguese, practice: 10, mastery: 0.45, [("Simbolismo do Mostrengo", "Mensagem", false)]),
        concept("p-pessoa", "Pessoa ortónimo", .portuguese, practice: 8, mastery: 0.54),
        concept("p-sermao", "Sermão de Santo António", .portuguese, practice: 5, mastery: 0.3),
        concept("p-opiniao", "Texto de opinião", .portuguese, practice: 16, mastery: 0.77, [("Estrutura argumentativa", "Exame 2023 · 1.ª fase", true)]),
        concept("p-gramatica", "Orações subordinadas", .portuguese, practice: 6, mastery: 0.4, [("Classificar a oração", "Exame 2023 · 1.ª fase", false)]),
        // Filosofia
        concept("fi-argumentacao", "Argumentação", .philosophy, practice: 13, mastery: 0.64, [("Validade e solidez", "Ficha — Argumentação", true)]),
        concept("fi-logica", "Lógica proposicional", .philosophy, practice: 9, mastery: 0.5, [("Tabelas de verdade", "Exame 2022 · 1.ª fase", false)]),
        concept("fi-kant", "Ética de Kant", .philosophy, practice: 7, mastery: 0.38),
        concept("fi-utilitarismo", "Utilitarismo", .philosophy, practice: 6, mastery: 0.55),
        concept("fi-conhecimento", "Teoria do conhecimento", .philosophy, practice: 0, mastery: 0),
        concept("fi-livrearbitrio", "Livre-arbítrio", .philosophy, practice: 4, mastery: 0.24),
    ]

    static let links: [BrainLink] = {
        let pairs: [(String, String)] = [
            ("m-funcoes", "m-limites"), ("m-limites", "m-continuidade"), ("m-continuidade", "m-derivadas"),
            ("m-derivadas", "m-extremos"), ("m-funcoes", "m-exponenciais"), ("m-exponenciais", "m-logaritmos"),
            ("m-funcoes", "m-trigonometria"), ("m-funcoes", "m-sucessoes"), ("m-sucessoes", "m-limites"),
            ("m-trigonometria", "m-complexos"), ("m-estatistica", "m-funcoes"),
            ("f-cinematica", "f-newton"), ("f-newton", "f-energia"), ("f-ondas", "f-energia"),
            ("f-circuitos", "f-energia"), ("f-estequiometria", "f-equilibrio"), ("f-equilibrio", "f-acidobase"),
            ("f-calor", "f-energia"), ("f-calor", "f-estequiometria"),
            ("b-mitose", "b-meiose"), ("b-meiose", "b-heranca"), ("b-proteinas", "b-heranca"),
            ("b-heranca", "b-evolucao"), ("b-fotossintese", "b-metabolismo"), ("b-tectonica", "b-evolucao"),
            ("b-proteinas", "b-metabolismo"),
            ("p-lusiadas", "p-mensagem"), ("p-mensagem", "p-pessoa"), ("p-sermao", "p-opiniao"),
            ("p-opiniao", "p-gramatica"), ("p-lusiadas", "p-sermao"),
            ("fi-argumentacao", "fi-logica"), ("fi-kant", "fi-utilitarismo"), ("fi-conhecimento", "fi-livrearbitrio"),
            ("fi-argumentacao", "fi-kant"), ("fi-utilitarismo", "fi-livrearbitrio"),
            // across subjects
            ("m-derivadas", "f-cinematica"), ("m-funcoes", "f-cinematica"), ("m-logaritmos", "f-acidobase"),
            ("m-exponenciais", "f-equilibrio"), ("m-estatistica", "b-heranca"), ("f-energia", "b-metabolismo"),
            ("fi-argumentacao", "p-opiniao"), ("m-trigonometria", "f-ondas"), ("fi-logica", "m-funcoes"),
            ("b-fotossintese", "f-energia"),
        ]
        return pairs.map { BrainLink(from: $0.0, to: $0.1) }
    }()

    static func concept(id: String) -> BrainConcept? { concepts.first { $0.id == id } }

    static func neighbours(of id: String) -> Set<String> {
        var out: Set<String> = []
        for link in links {
            if link.from == id { out.insert(link.to) }
            if link.to == id { out.insert(link.from) }
        }
        return out
    }
}
