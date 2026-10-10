//
//  StudyStore.swift
//  LearnLayer
//

import AppKit
import Observation

/// What LearnLayer remembers about the student: the subject of each PDF and
/// a review card for every equation explained. Saved as JSON in the app's
/// container.
@Observable
final class StudyStore {
    /// The self-test keeps its own store so it never touches the student's data.
    static let shared: StudyStore = {
        guard ProcessInfo.processInfo.arguments.contains("-selfTest") else { return StudyStore() }
        // Each self-test starts with no cards.
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SelfTestStudy.json")
        try? FileManager.default.removeItem(at: url)
        return StudyStore(fileURL: url)
    }()

    private(set) var cards: [ReviewCard] = []
    /// Subject of each document, keyed by file name.
    private(set) var subjects: [String: String] = [:]
    /// The subject of the document the student is reading now.
    private(set) var currentSubject: String?

    /// A link to each PDF, keyed by file name, so a review can reopen it.
    private var documentLinks: [String: Data] = [:]

    private struct Saved: Codable {
        var cards: [ReviewCard]
        var subjects: [String: String]
        var documentLinks: [String: Data]?
    }

    private let fileURL: URL?

    init(fileURL: URL? = StudyStore.defaultFileURL) {
        self.fileURL = fileURL
        load()
    }

    static var defaultFileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LearnLayer", isDirectory: true)
            .appendingPathComponent("study.json")
    }

    var dueCards: [ReviewCard] {
        cards.filter { $0.isDue() }.sorted { $0.due < $1.due }
    }

    var reviewsDueToday: Int { dueCards.count }

    // MARK: Subjects

    func documentOpened(_ url: URL) {
        let name = url.lastPathComponent
        currentSubject = subjects[name]
        // A security-scoped link keeps access to the file after the app quits.
        if let link = (try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil))
            ?? (try? url.bookmarkData()), documentLinks[name] != link {
            documentLinks[name] = link
            save()
        }
    }

    /// The PDF a card came from, if the app can still reach it.
    func documentURL(named name: String) -> URL? {
        guard let link = documentLinks[name] else { return nil }
        var isStale = false
        return (try? URL(resolvingBookmarkData: link, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale))
            ?? (try? URL(resolvingBookmarkData: link, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale))
    }

    /// The tutor names the subject of the first equation explained in a PDF;
    /// that becomes the PDF's subject.
    func noteSubject(_ subject: String, forDocument name: String) {
        let subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !subject.isEmpty else { return }
        if subjects[name] == nil {
            subjects[name] = subject
            save()
        }
        currentSubject = subjects[name]
    }

    // MARK: Cards

    /// Called when an explanation closes. Adds a card the first time an
    /// equation is explained; how it went sets the first review.
    func recordExplanation(
        of script: ExplanationScript, equationText: String, image: NSImage, documentName: String, pageIndex: Int,
        usedHint: Bool, answeredCorrectly: Bool
    ) {
        guard !cards.contains(where: { $0.equationText == equationText && $0.documentName == documentName }) else { return }
        var card = ReviewCard(
            equationText: equationText,
            subject: subjects[documentName] ?? script.subject ?? "",
            documentName: documentName,
            pageIndex: pageIndex,
            script: script,
            due: Date()
        )
        card.record(answeredCorrectly && !usedHint ? .good : .hard)
        cards.append(card)
        saveImage(image, for: card)
        save()
    }

    /// Called when an exam question closes. A question the student needed
    /// help with comes back tomorrow; one they solved alone, in a few days.
    /// Opening it again later and needing help again brings it back sooner.
    func recordQuestion(
        label: String, statement: String, solution: ProblemSolution.Part, subject: String?, topic: String?,
        image: NSImage, documentName: String, pageIndex: Int, grade: ReviewCard.Grade
    ) {
        if let index = cards.firstIndex(where: {
            $0.questionLabel == label && $0.equationText == statement && $0.documentName == documentName
        }) {
            guard grade == .hard else { return }
            cards[index].solution = solution
            cards[index].topic = topic ?? cards[index].topic
            cards[index].record(.hard)
            save()
            return
        }
        var card = ReviewCard(
            equationText: statement,
            subject: subjects[documentName] ?? subject ?? "",
            topic: topic,
            documentName: documentName,
            pageIndex: pageIndex,
            script: nil,
            questionLabel: label,
            solution: solution,
            due: Date()
        )
        card.record(grade)
        cards.append(card)
        saveImage(image, for: card)
        save()
    }

    // MARK: Equation images

    /// The equation's white ink, saved next to the store for the review panel.
    func image(for card: ReviewCard) -> NSImage? {
        imageURL(for: card).flatMap { NSImage(contentsOf: $0) }
    }

    private func saveImage(_ image: NSImage, for card: ReviewCard) {
        guard let url = imageURL(for: card),
              let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? png.write(to: url)
    }

    private func imageURL(for card: ReviewCard) -> URL? {
        fileURL?.deletingLastPathComponent()
            .appendingPathComponent("Cards", isDirectory: true)
            .appendingPathComponent("\(card.id.uuidString).png")
    }

    func grade(_ cardID: ReviewCard.ID, _ grade: ReviewCard.Grade) {
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards[index].record(grade)
        save()
    }

    /// A few lines about what the student studied lately in a subject, so the
    /// tutor can build on it.
    func recentHistory(subject: String?, limit: Int = 5) -> String {
        let recent = cards
            .filter { subject == nil || $0.subject == subject }
            .sorted { $0.created > $1.created }
            .prefix(limit)
        return recent.map { card in
            let lastGrade = card.history.last?.rawValue ?? "new"
            return "- \(card.equationText) (last: \(lastGrade), lapses: \(card.lapses))"
        }
        .joined(separator: "\n")
    }

    // MARK: Weak spots

    /// How the student is doing on one topic.
    struct TopicStanding: Identifiable {
        var id: String { subject + "/" + topic }
        let subject: String
        let topic: String
        let cards: [ReviewCard]
        /// Cards the student needed help with, the first time or in a review since.
        var struggles: Int { cards.filter { [.again, .hard].contains($0.history.first) || $0.lapses > 0 }.count }
        var weakness: Double { Double(struggles) / Double(max(1, cards.count)) }
    }

    /// Topics the student found hardest first; only topics with a struggle.
    var weakSpots: [TopicStanding] {
        Dictionary(grouping: cards) { card in
            let topic = card.topic?.trimmingCharacters(in: .whitespaces) ?? ""
            return [card.subject, topic.isEmpty ? card.subject : topic]
        }
        .map { key, cards in TopicStanding(subject: key[0], topic: key[1], cards: cards) }
        .filter { $0.struggles > 0 }
        .sorted { ($0.weakness, $0.struggles) > ($1.weakness, $1.struggles) }
    }

    // MARK: Saving

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode(Saved.self, from: data)
        else { return }
        cards = saved.cards
        subjects = saved.subjects
        documentLinks = saved.documentLinks ?? [:]
    }

    private func save() {
        guard let fileURL, let data = try? JSONEncoder().encode(Saved(cards: cards, subjects: subjects, documentLinks: documentLinks)) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
