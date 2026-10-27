//
//  BrainSampleData.swift
//  LearnLayer
//

import SwiftUI

// Prototype data for "Disciplinas" and "Cérebro". Everything here is made up so the screens can be
// judged before any real model, store or sync exists. Names are the official Portuguese curriculum
// names, so they are data, not interface text.

/// The school subjects a folder belongs to. The same blue for every one: a subject is a name, not a colour.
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

    /// One accent. Subject is told by the name and the cluster, not by a hue.
    var color: Color { Color.accentColor }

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
    /// Questions the student asked in this document. A memory, not a task list.
    let questions: Int
    let addedDaysAgo: Int
}

/// A question that was asked about a concept. Reopening it reads the explanation again.
struct BrainQuestion: Hashable, Sendable {
    let title: String
    /// Where it comes from, e.g. "Exame 2023 · 1.ª fase".
    let source: String

    var daysAgo: Int { abs(title.stableSeed) % 48 }
}

struct BrainConcept: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subject: BrainSubject
    /// Questions linked to this concept. Drives the size of the node.
    let questionCount: Int
    let questions: [BrainQuestion]
    /// Touched in the last session. A soft highlight, never a score.
    let touchedRecently: Bool
}

struct BrainLink: Hashable, Sendable {
    let from: String
    let to: String
}

enum BrainSampleData {
    // MARK: Documents

    private static func doc(
        _ id: String, _ subject: BrainSubject, _ title: String, _ detail: String, _ kind: BrainDocumentKind,
        pages: Int, questions: Int, days: Int
    ) -> BrainDocument {
        BrainDocument(
            id: id, subject: subject, title: title, detail: detail, kind: kind, pages: pages,
            questions: questions, addedDaysAgo: days
        )
    }

    static let documents: [BrainDocument] = [
        doc("mat-ex23-1", .maths, "Exame Nacional 2023", "1.ª fase · 635", .exam, pages: 12, questions: 14, days: 2),
        doc("mat-ex22-2", .maths, "Exame Nacional 2022", "2.ª fase · 635", .exam, pages: 12, questions: 13, days: 9),
        doc("mat-ex21-1", .maths, "Exame Nacional 2021", "1.ª fase · 635", .exam, pages: 12, questions: 14, days: 31),
        doc("mat-derivadas", .maths, "Ficha — Derivadas e extremos", "Professora Ana Sousa", .worksheet, pages: 4, questions: 11, days: 4),
        doc("mat-exp", .maths, "Ficha — Exponenciais e logaritmos", "11.º ano", .worksheet, pages: 3, questions: 9, days: 14),
        doc("mat-comp", .maths, "Números complexos", "Apontamentos da aula", .notes, pages: 6, questions: 5, days: 40),
        doc("mat-prob", .maths, "Probabilidades — resumo", "Apontamentos", .notes, pages: 2, questions: 4, days: 52),
        doc("fq-ex23-1", .physicsChemistry, "Exame Nacional 2023", "1.ª fase · 715", .exam, pages: 16, questions: 16, days: 6),
        doc("fq-ex22-1", .physicsChemistry, "Exame Nacional 2022", "1.ª fase · 715", .exam, pages: 16, questions: 16, days: 20),
        doc("fq-cinematica", .physicsChemistry, "Ficha — Cinemática", "Movimentos retilíneos", .worksheet, pages: 4, questions: 10, days: 11),
        doc("fq-equilibrio", .physicsChemistry, "Ficha — Equilíbrio químico", "12.º ano", .worksheet, pages: 5, questions: 8, days: 3),
        doc("fq-ondas", .physicsChemistry, "Ondas e luz", "Apontamentos", .notes, pages: 7, questions: 6, days: 45),
        doc("bg-ex23-1", .biologyGeology, "Exame Nacional 2023", "1.ª fase · 702", .exam, pages: 14, questions: 12, days: 8),
        doc("bg-ex22-2", .biologyGeology, "Exame Nacional 2022", "2.ª fase · 702", .exam, pages: 14, questions: 12, days: 26),
        doc("bg-proteinas", .biologyGeology, "Síntese proteica", "Ficha formativa", .worksheet, pages: 3, questions: 7, days: 5),
        doc("bg-tectonica", .biologyGeology, "Tectónica de placas", "Apontamentos", .notes, pages: 5, questions: 3, days: 60),
        doc("pt-ex23-1", .portuguese, "Exame Nacional 2023", "1.ª fase · 639", .exam, pages: 10, questions: 9, days: 12),
        doc("pt-lusiadas", .portuguese, "Os Lusíadas — canto IX", "Análise e questionário", .worksheet, pages: 4, questions: 6, days: 17),
        doc("pt-mensagem", .portuguese, "Mensagem, de Fernando Pessoa", "Apontamentos", .notes, pages: 8, questions: 5, days: 33),
        doc("fi-ex22-1", .philosophy, "Exame Nacional 2022", "1.ª fase · 714", .exam, pages: 8, questions: 8, days: 19),
        doc("fi-argumentacao", .philosophy, "Ficha — Argumentação", "Falácias e validade", .worksheet, pages: 3, questions: 6, days: 24),
    ]

    static func documents(in subject: BrainSubject) -> [BrainDocument] { documents.filter { $0.subject == subject } }

    struct FolderSummary: Sendable {
        let exams: Int
        let questions: Int
        let documents: Int
        /// Smaller is more recent.
        let lastOpenedDaysAgo: Int
    }

    static func summary(of subject: BrainSubject) -> FolderSummary {
        let docs = documents(in: subject)
        return FolderSummary(
            exams: docs.filter { $0.kind == .exam }.count,
            questions: docs.reduce(0) { $0 + $1.questions },
            documents: docs.count,
            lastOpenedDaysAgo: docs.map(\.addedDaysAgo).min() ?? 999
        )
    }

    // MARK: Concepts

    private static let recentIDs: Set<String> = ["m-derivadas", "f-cinematica", "b-fotossintese"]

    private static func concept(
        _ id: String, _ title: String, _ subject: BrainSubject, questions count: Int,
        _ questions: [(String, String, Bool)] = []
    ) -> BrainConcept {
        BrainConcept(
            id: id, title: title, subject: subject, questionCount: count,
            questions: questions.map { BrainQuestion(title: $0.0, source: $0.1) },
            touchedRecently: recentIDs.contains(id)
        )
    }

    static let concepts: [BrainConcept] = [
        // Matemática A
        concept("m-funcoes", "Funções", .maths, questions: 34, [("Zeros e sinal de f", "Exame 2021 · 1.ª fase", true), ("Função composta", "Ficha — Funções", true)]),
        concept("m-limites", "Limites", .maths, questions: 22, [("Limite com indeterminação ∞ − ∞", "Exame 2022 · 2.ª fase", true), ("Assíntotas do gráfico", "Exame 2023 · 1.ª fase", false)]),
        concept("m-continuidade", "Continuidade", .maths, questions: 12, [("Continuidade em x = 2", "Exame 2023 · 1.ª fase", false)]),
        concept("m-derivadas", "Derivadas", .maths, questions: 31, [("Derivada do quociente", "Ficha — Derivadas", true), ("Reta tangente em x = 1", "Exame 2022 · 2.ª fase", true), ("Taxa de variação média", "Exame 2023 · 1.ª fase", false)]),
        concept("m-extremos", "Extremos e monotonia", .maths, questions: 18, [("Estudo da monotonia de f", "Ficha — Derivadas", false), ("Máximo da função", "Exame 2021 · 1.ª fase", true)]),
        concept("m-exponenciais", "Funções exponenciais", .maths, questions: 20, [("Equação exponencial", "Ficha — Exponenciais", true)]),
        concept("m-logaritmos", "Logaritmos", .maths, questions: 16, [("Propriedades dos logaritmos", "Ficha — Exponenciais", false), ("Inequação logarítmica", "Exame 2022 · 2.ª fase", false)]),
        concept("m-sucessoes", "Sucessões", .maths, questions: 14, [("Progressão aritmética", "Exame 2021 · 1.ª fase", true)]),
        concept("m-trigonometria", "Trigonometria", .maths, questions: 15, [("Equação trigonométrica", "Exame 2023 · 1.ª fase", true)]),
        concept("m-complexos", "Números complexos", .maths, questions: 7, [("Forma trigonométrica", "Números complexos", false)]),
        concept("m-estatistica", "Probabilidades", .maths, questions: 9, [("Probabilidade condicionada", "Resumo — Probabilidades", true)]),
        // Física e Química A
        concept("f-cinematica", "Cinemática", .physicsChemistry, questions: 26, [("Movimento uniformemente acelerado", "Ficha — Cinemática", true), ("Gráfico v(t)", "Exame 2022 · 1.ª fase", true)]),
        concept("f-newton", "Leis de Newton", .physicsChemistry, questions: 19, [("Plano inclinado com atrito", "Exame 2023 · 1.ª fase", false)]),
        concept("f-energia", "Energia e trabalho", .physicsChemistry, questions: 17, [("Conservação da energia mecânica", "Exame 2022 · 1.ª fase", true)]),
        concept("f-ondas", "Ondas e luz", .physicsChemistry, questions: 10, [("Refração e lei de Snell", "Ondas e luz", false)]),
        concept("f-circuitos", "Circuitos elétricos", .physicsChemistry, questions: 8, [("Associação de resistências", "Exame 2023 · 1.ª fase", false)]),
        concept("f-estequiometria", "Estequiometria", .physicsChemistry, questions: 13, [("Reagente limitante", "Exame 2022 · 1.ª fase", true)]),
        concept("f-equilibrio", "Equilíbrio químico", .physicsChemistry, questions: 11, [("Quociente de reação", "Ficha — Equilíbrio", false), ("Princípio de Le Châtelier", "Exame 2023 · 1.ª fase", false)]),
        concept("f-acidobase", "Ácido-base", .physicsChemistry, questions: 9, [("Cálculo do pH", "Ficha — Equilíbrio", false)]),
        concept("f-calor", "Calor e temperatura", .physicsChemistry, questions: 0),
        // Biologia e Geologia
        concept("b-mitose", "Mitose", .biologyGeology, questions: 12, [("Fases da mitose", "Exame 2022 · 2.ª fase", true)]),
        concept("b-meiose", "Meiose", .biologyGeology, questions: 9, [("Crossing-over", "Exame 2023 · 1.ª fase", false)]),
        concept("b-proteinas", "Síntese proteica", .biologyGeology, questions: 15, [("Transcrição e tradução", "Ficha — Síntese proteica", false)]),
        concept("b-heranca", "Hereditariedade", .biologyGeology, questions: 11, [("Cruzamento di-híbrido", "Exame 2023 · 1.ª fase", true)]),
        concept("b-fotossintese", "Fotossíntese", .biologyGeology, questions: 10, [("Fase luminosa", "Exame 2022 · 2.ª fase", true)]),
        concept("b-evolucao", "Evolução", .biologyGeology, questions: 6),
        concept("b-tectonica", "Tectónica de placas", .biologyGeology, questions: 13, [("Limites de placas", "Tectónica de placas", true)]),
        concept("b-metabolismo", "Metabolismo celular", .biologyGeology, questions: 7, [("Respiração celular", "Exame 2023 · 1.ª fase", false)]),
        // Português
        concept("p-lusiadas", "Os Lusíadas", .portuguese, questions: 14, [("Reflexões do poeta", "Os Lusíadas — canto IX", true)]),
        concept("p-mensagem", "Mensagem", .portuguese, questions: 10, [("Simbolismo do Mostrengo", "Mensagem", false)]),
        concept("p-pessoa", "Pessoa ortónimo", .portuguese, questions: 8),
        concept("p-sermao", "Sermão de Santo António", .portuguese, questions: 5),
        concept("p-opiniao", "Texto de opinião", .portuguese, questions: 16, [("Estrutura argumentativa", "Exame 2023 · 1.ª fase", true)]),
        concept("p-gramatica", "Orações subordinadas", .portuguese, questions: 6, [("Classificar a oração", "Exame 2023 · 1.ª fase", false)]),
        // Filosofia
        concept("fi-argumentacao", "Argumentação", .philosophy, questions: 13, [("Validade e solidez", "Ficha — Argumentação", true)]),
        concept("fi-logica", "Lógica proposicional", .philosophy, questions: 9, [("Tabelas de verdade", "Exame 2022 · 1.ª fase", false)]),
        concept("fi-kant", "Ética de Kant", .philosophy, questions: 7),
        concept("fi-utilitarismo", "Utilitarismo", .philosophy, questions: 6),
        concept("fi-conhecimento", "Teoria do conhecimento", .philosophy, questions: 0),
        concept("fi-livrearbitrio", "Livre-arbítrio", .philosophy, questions: 4),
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
