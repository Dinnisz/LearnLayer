//
//  MemoryStore.swift
//  LearnLayer
//
//  On-device memory: questions, explanations, concepts and the links between them.
//  The map reads it. The planner reads it. Nothing here is a review queue.
//

import Foundation

struct MemoryNode: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var kind: String
    var data: String
    var createdAt: Int
    var updatedAt: Int
    var deletedAt: Int?
}

struct MemoryEdge: Codable, Equatable, Sendable {
    var src: String
    var dst: String
    var type: String
    var weight: Double?
    var source: String
    var updatedAt: Int
    var deletedAt: Int?
}

struct MemoryConsent: Codable, Equatable, Sendable {
    var memorySync = false
    var productAnalytics = false
    /// Observed habits. On until the student turns it off. Knowledge estimates stay either way.
    var adaptToHabits = true
}

struct NoticedHabit: Equatable, Sendable, Identifiable {
    var id: String
    var dimension: PreferenceDimension
    var context: String
    /// A recent behaviour, never an identity. The interface localises `phraseKey`.
    var phraseKey: String
    var area: String
}

struct QuestionRecord: Equatable, Sendable {
    var text: String
    var documentName: String?
    var page: Int?
    var concepts: [String]
    var kind: ExplanationKind
    var language: String
    var explanationJSON: String?
    var area: String
}

final class MemoryStore: @unchecked Sendable {
    struct Snapshot: Codable, Equatable {
        var nodes: [MemoryNode] = []
        var edges: [MemoryEdge] = []
        var beliefs: [ConceptBelief] = []
        var signals: [StoredSignal] = []
        var outcomes: [StoredOutcome] = []
        var skills: [SkillState] = []
        var levels: [String: String] = [:]
        var frozen: [String] = []
        var consent = MemoryConsent()
        var pseudoID = UUID().uuidString
        var pseudoIssued = Date()
        var migratedStudy = false
        var standing: [String] = []
    }

    private let fileURL: URL?
    /// Public methods call each other (a plan reads beliefs and habits). A recursive lock
    /// keeps those calls from deadlocking.
    private let lock = NSRecursiveLock()
    private var snapshot = Snapshot()

    init(fileURL: URL?) {
        self.fileURL = fileURL
        load()
    }

    static let shared: MemoryStore = {
        if runningTests { return MemoryStore(fileURL: nil) }
        let store = MemoryStore(fileURL: defaultFileURL)
        store.migrateStudyIfNeeded(studyURL: studyFileURL)
        return store
    }()

    static var defaultFileURL: URL? {
        applicationSupport?.appendingPathComponent("memory.json")
    }

    /// The review file written before memory existed. Read once, then left alone.
    static var studyFileURL: URL? {
        applicationSupport?.appendingPathComponent("study.json")
    }

    private static var applicationSupport: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LearnLayer", isDirectory: true)
    }

    static var runningTests: Bool {
        let environment = ProcessInfo.processInfo.environment
        if environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil {
            return true
        }
        return ProcessInfo.processInfo.arguments.contains { $0.contains(".xctest") || $0.contains("swift-testing") }
    }

    // MARK: Graph

    @discardableResult
    func record(_ question: QuestionRecord, now: Date = Date()) -> String {
        lock.lock()
        defer { saveAndUnlock() }
        let stamp = Int(now.timeIntervalSince1970)
        let text = question.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = snapshot.nodes.first(where: { $0.kind == "question" && $0.deletedAt == nil && questionText($0) == text }) {
            if let explanation = question.explanationJSON, !explanation.isEmpty {
                attachExplanation(to: existing.id, json: explanation, concepts: question.concepts, now: stamp)
            }
            ensureConcepts(question.concepts, area: question.area, questionID: existing.id, now: stamp)
            return existing.id
        }
        let id = UUID().uuidString
        let payload: [String: Any] = [
            "text": text,
            "document": question.documentName ?? "",
            "page": question.page ?? -1,
            "language": question.language,
            "kind": question.kind.rawValue,
            "area": question.area,
        ]
        snapshot.nodes.append(MemoryNode(
            id: id, kind: "question", data: json(payload), createdAt: stamp, updatedAt: stamp, deletedAt: nil
        ))
        if let name = question.documentName, !name.isEmpty {
            let documentID = ensureDocument(name, now: stamp)
            addEdge(src: id, dst: documentID, type: "from", source: "app", now: stamp)
        }
        ensureConcepts(question.concepts, area: question.area, questionID: id, now: stamp)
        if let explanation = question.explanationJSON, !explanation.isEmpty {
            attachExplanation(to: id, json: explanation, concepts: question.concepts, now: stamp)
        }
        for concept in question.concepts {
            upsert(beliefUnlocked(concept, now: stamp))
        }
        return id
    }

    func explanationJSON(forQuestion id: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard let edge = snapshot.edges.first(where: { $0.src == id && $0.type == "answered_by" && $0.deletedAt == nil }) else { return nil }
        return snapshot.nodes.first { $0.id == edge.dst && $0.deletedAt == nil }.flatMap { explanationBody($0) }
    }

    func delete(nodeID: String, now: Date = Date()) {
        lock.lock()
        defer { saveAndUnlock() }
        let stamp = Int(now.timeIntervalSince1970)
        if let index = snapshot.nodes.firstIndex(where: { $0.id == nodeID }) {
            snapshot.nodes[index].deletedAt = stamp
            snapshot.nodes[index].updatedAt = stamp
        }
        for index in snapshot.edges.indices where snapshot.edges[index].src == nodeID || snapshot.edges[index].dst == nodeID {
            snapshot.edges[index].deletedAt = stamp
            snapshot.edges[index].updatedAt = stamp
        }
    }

    var liveNodes: [MemoryNode] {
        lock.lock()
        defer { lock.unlock() }
        return snapshot.nodes.filter { $0.deletedAt == nil }
    }

    var liveEdges: [MemoryEdge] {
        lock.lock()
        defer { lock.unlock() }
        return snapshot.edges.filter { $0.deletedAt == nil }
    }

    // MARK: Beliefs and preferences

    func belief(for concept: String, now: Date = Date()) -> ConceptBelief {
        lock.lock()
        defer { lock.unlock() }
        let stamp = Int(now.timeIntervalSince1970)
        var item = beliefUnlocked(concept, now: stamp)
        item.decay(days: daysSince(item.lastEvidence, now: stamp))
        return item
    }

    /// `src` is the prerequisite of `concept`. A success on the concept lends a little evidence to it.
    func linkPrereq(_ prereq: String, of concept: String, now: Date = Date()) {
        lock.lock()
        defer { saveAndUnlock() }
        let stamp = Int(now.timeIntervalSince1970)
        let from = ensureConcept(prereq, area: "", now: stamp)
        let to = ensureConcept(concept, area: "", now: stamp)
        addEdge(src: from, dst: to, type: "prereq_of", source: "curated", now: stamp)
    }

    func observe(_ event: BeliefEvent, concept: String, difficulty: Int = 3, now: Date = Date()) {
        lock.lock()
        defer { saveAndUnlock() }
        let stamp = Int(now.timeIntervalSince1970)
        var item = beliefUnlocked(concept, now: stamp)
        item.decay(days: daysSince(item.lastEvidence, now: stamp))
        item.apply(event, difficulty: difficulty)
        item.lastEvidence = stamp
        if item.state == .fluent { item.reachedFluent = true }
        upsert(item)
        if event.confirmsSuccess {
            for edge in snapshot.edges where edge.dst == conceptID(concept) && edge.type == "prereq_of" && edge.deletedAt == nil {
                guard let prereq = snapshot.nodes.first(where: { $0.id == edge.src && $0.kind == "concept" }) else { continue }
                var prior = beliefUnlocked(slug(of: prereq), now: stamp)
                prior.alpha += event.delta.alpha * 0.3
                prior.lastEvidence = stamp
                upsert(prior)
            }
        }
    }

    func observe(_ signal: PreferenceSignal, area: String, state: ConceptBelief.State, kind: ExplanationKind, now: Date = Date()) {
        lock.lock()
        defer { saveAndUnlock() }
        let context = "\(area)|\(state.rawValue)|\(kind.rawValue)"
        for (dimension, direction, weight) in PreferenceEstimate.attributions(signal) {
            snapshot.signals.append(StoredSignal(
                dimension: dimension, context: context, direction: direction, weight: weight, at: now
            ))
            snapshot.signals.append(StoredSignal(
                dimension: dimension, context: "user", direction: direction, weight: weight, at: now
            ))
            refreshLevel(dimension, context: context, now: now)
        }
    }

    func observeSkill(_ id: String, correct: Bool) {
        lock.lock()
        defer { saveAndUnlock() }
        var skill = snapshot.skills.first { $0.id == id } ?? SkillState(id: id, wrong: 0, right: 0)
        if correct { skill.right += 1 } else { skill.wrong += 1 }
        if let index = snapshot.skills.firstIndex(where: { $0.id == id }) { snapshot.skills[index] = skill }
        else { snapshot.skills.append(skill) }
    }

    func observeOutcome(dimension: PreferenceDimension, emphasis: Emphasis, correct: Bool, now: Date = Date()) {
        lock.lock()
        defer { saveAndUnlock() }
        snapshot.outcomes.append(StoredOutcome(dimension: dimension, emphasis: emphasis, correct: correct, at: now))
        if PreferenceEstimate.shouldFreeze(outcomes: snapshot.outcomes, dimension: dimension) {
            let key = dimension.rawValue
            if !snapshot.frozen.contains(key) { snapshot.frozen.append(key) }
        }
    }

    func emphasis(_ dimension: PreferenceDimension, area: String, state: ConceptBelief.State, kind: ExplanationKind, now: Date = Date()) -> Emphasis {
        lock.lock()
        defer { lock.unlock() }
        guard snapshot.consent.adaptToHabits else { return .default }
        if dimension == .algebra { return algebraEmphasis() }
        if snapshot.frozen.contains(dimension.rawValue) { return .default }
        let context = "\(area)|\(state.rawValue)|\(kind.rawValue)"
        let estimated = PreferenceEstimate.value(signals: snapshot.signals, dimension: dimension, context: context, now: now)
        let previous = Emphasis(rawValue: snapshot.levels["\(dimension.rawValue)|\(context)"] ?? Emphasis.default.rawValue) ?? .default
        return PreferenceEstimate.level(
            x: estimated.x, previous: previous, events: estimated.events,
            frozen: snapshot.frozen.contains(dimension.rawValue)
        )
    }

    func plan(question: String, kind: ExplanationKind, area: String, concept: String, utterance: String = "", examDate: Date? = nil, usesVoice: Bool = false, now: Date = Date()) -> ExplanationPlan {
        let item = belief(for: concept, now: now)
        let encounters = liveEdges.filter { $0.dst == conceptID(concept) && $0.type == "asked_about" && $0.deletedAt == nil }.count
        let recent = questionsSince(now.addingTimeInterval(-40 * 60))
        let input = PlannerInput(
            question: question,
            kind: kind,
            state: item.state,
            encounter: max(1, encounters),
            examEve: ExplanationPlanner.examEve(now: now, examDate: examDate, questionsInLast40Min: recent),
            gaming: ExplanationPlanner.looksLikeGaming(resultOnly: resultOnlyRecently(now: now), withinSeconds: 600),
            adaptationsEnabled: consent.adaptToHabits,
            studentUsesVoice: usesVoice,
            anchors: anchors(around: concept, now: now),
            assume: ["\(concept): \(item.state.rawValue)"],
            standing: standingInstructions(),
            utterance: utterance,
            analogy: emphasis(.analogy, area: area, state: item.state, kind: kind, now: now),
            visual: emphasis(.visual, area: area, state: item.state, kind: kind, now: now),
            algebra: emphasis(.algebra, area: area, state: item.state, kind: kind, now: now),
            voice: emphasis(.voice, area: area, state: item.state, kind: kind, now: now),
            help: emphasis(.help, area: area, state: item.state, kind: kind, now: now),
            algebraSkills: weakSkills()
        )
        return ExplanationPlanner.plan(input)
    }

    // MARK: Consent, habits, export

    var consent: MemoryConsent {
        lock.lock()
        defer { lock.unlock() }
        return snapshot.consent
    }

    func setConsent(_ consent: MemoryConsent) {
        lock.lock()
        defer { saveAndUnlock() }
        snapshot.consent = consent
    }

    func standingInstructions() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return snapshot.standing
    }

    func addStanding(_ text: String) {
        let trimmed = String(text.prefix(200)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lock.lock()
        defer { saveAndUnlock() }
        snapshot.standing.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        snapshot.standing.append(trimmed)
        if snapshot.standing.count > 8 { snapshot.standing.removeFirst(snapshot.standing.count - 8) }
    }

    func noticedHabits(now: Date = Date()) -> [NoticedHabit] {
        lock.lock()
        defer { lock.unlock() }
        guard snapshot.consent.adaptToHabits else { return [] }
        var found: [NoticedHabit] = []
        let contexts = Set(snapshot.signals.map(\.context).filter { $0 != "user" })
        for context in contexts.sorted() {
            let area = context.split(separator: "|").first.map(String.init) ?? context
            let state = context.split(separator: "|").dropFirst().first.map(String.init) ?? "learning"
            let kind = context.split(separator: "|").dropFirst(2).first.map(String.init) ?? "exercise"
            let beliefState = ConceptBelief.State(rawValue: state) ?? .learning
            let explanationKind = ExplanationKind(rawValue: kind) ?? .exercise
            for dimension in PreferenceDimension.allCases where dimension != .algebra {
                let estimated = PreferenceEstimate.value(signals: snapshot.signals, dimension: dimension, context: context, now: now)
                let level = PreferenceEstimate.level(
                    x: estimated.x, previous: .default, events: estimated.events,
                    frozen: snapshot.frozen.contains(dimension.rawValue)
                )
                guard level != .default, let key = phraseKey(dimension, level: level) else { continue }
                let id = "\(dimension.rawValue)|\(context)"
                found.append(NoticedHabit(id: id, dimension: dimension, context: context, phraseKey: key, area: area))
                _ = beliefState
                _ = explanationKind
            }
        }
        if algebraEmphasis() == .more {
            found.append(NoticedHabit(
                id: "algebra|skill", dimension: .algebra, context: "skill",
                phraseKey: "Often wants the algebra written out", area: ""
            ))
        }
        return found
    }

    func forgetHabit(id: String) {
        lock.lock()
        defer { saveAndUnlock() }
        let parts = id.split(separator: "|", maxSplits: 1).map(String.init)
        guard let dimension = parts.first.flatMap(PreferenceDimension.init(rawValue:)) else { return }
        let context = parts.count > 1 ? parts[1] : ""
        snapshot.signals.removeAll { $0.dimension == dimension && ($0.context == context || context == "skill") }
        snapshot.levels = snapshot.levels.filter { !$0.key.hasPrefix(dimension.rawValue) }
        if dimension == .algebra { snapshot.skills = [] }
    }

    func exportData() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return try? JSONEncoder().encode(snapshot)
    }

    func resetMemory() {
        lock.lock()
        defer { saveAndUnlock() }
        let consent = snapshot.consent
        snapshot = Snapshot()
        snapshot.consent = consent
        snapshot.migratedStudy = true
    }

    func syncPackage(key: Data) -> MemorySyncPackage? {
        lock.lock()
        defer { lock.unlock() }
        guard snapshot.consent.memorySync else { return nil }
        return MemorySync.package(
            nodes: snapshot.nodes.filter { $0.deletedAt == nil },
            edges: snapshot.edges.filter { $0.deletedAt == nil },
            key: key
        )
    }

    /// Every node and edge, tombstones included, so a deletion reaches the other Macs.
    func syncGraph() -> BrainGraph {
        lock.lock()
        defer { lock.unlock() }
        return BrainGraph(nodes: snapshot.nodes, edges: snapshot.edges)
    }

    /// Takes what another Mac sent. The newer change wins per node and per edge.
    /// Returns how many records changed here.
    @discardableResult
    func mergeSynced(_ remote: BrainGraph) -> Int {
        lock.lock()
        defer { saveAndUnlock() }
        let merged = BrainMerge.merge(local: BrainGraph(nodes: snapshot.nodes, edges: snapshot.edges), remote: remote)
        snapshot.nodes = merged.graph.nodes
        snapshot.edges = merged.graph.edges
        return merged.changed
    }

    func analyticsEvent(area: String, concept: String?, kind: ExplanationKind, plan: ExplanationPlan, hintCount: Int, replayCount: Int) -> ExplainAnalyticsEvent? {
        lock.lock()
        defer { lock.unlock() }
        guard snapshot.consent.productAnalytics else { return nil }
        rotatePseudoIfNeeded()
        let state = snapshot.beliefs.first { $0.conceptID == concept }?.state.rawValue ?? "new"
        return MemorySync.event(
            pseudoID: snapshot.pseudoID, area: area, conceptID: concept, kind: kind.rawValue,
            state: state, plan: plan, hintCount: hintCount, replayCount: replayCount
        )
    }

    /// One-time copy of review cards into questions. Due dates and grades are dropped.
    func migrateStudyIfNeeded(studyURL: URL?) {
        lock.lock()
        let done = snapshot.migratedStudy
        lock.unlock()
        guard !done, let studyURL, FileManager.default.fileExists(atPath: studyURL.path) else { return }
        guard let data = try? Data(contentsOf: studyURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cards = root["cards"] as? [[String: Any]] else {
            lock.lock()
            snapshot.migratedStudy = true
            saveAndUnlock()
            return
        }
        for card in cards {
            let text = (card["equationText"] as? String) ?? (card["questionLabel"] as? String) ?? ""
            guard !text.isEmpty else { continue }
            let topic = card["topic"] as? String
            let subject = (card["subject"] as? String) ?? ""
            let concept = ConceptSlug.make(topic ?? text)
            var explanation: String?
            if let script = card["script"] {
                explanation = json(script)
            }
            record(QuestionRecord(
                text: text,
                documentName: card["documentName"] as? String,
                page: card["pageIndex"] as? Int,
                concepts: [concept],
                kind: card["solution"] == nil ? .formula : .exercise,
                language: "pt-PT",
                explanationJSON: explanation,
                area: ConceptSlug.area(subject)
            ))
        }
        lock.lock()
        snapshot.migratedStudy = true
        saveAndUnlock()
    }

    func questionsSince(_ date: Date) -> Int {
        lock.lock()
        defer { lock.unlock() }
        let stamp = Int(date.timeIntervalSince1970)
        return snapshot.nodes.filter { $0.kind == "question" && $0.deletedAt == nil && $0.createdAt >= stamp }.count
    }

    // MARK: Private

    private func beliefUnlocked(_ concept: String, now: Int) -> ConceptBelief {
        let id = concept
        if let found = snapshot.beliefs.first(where: { $0.conceptID == id }) { return found }
        return ConceptBelief(conceptID: id, lastEvidence: now)
    }

    private func upsert(_ belief: ConceptBelief) {
        if let index = snapshot.beliefs.firstIndex(where: { $0.conceptID == belief.conceptID }) {
            snapshot.beliefs[index] = belief
        } else {
            snapshot.beliefs.append(belief)
        }
    }

    private func algebraEmphasis() -> Emphasis {
        let skills = snapshot.skills
        if skills.contains(where: { $0.emphasis == .more }) { return .more }
        if !skills.isEmpty && skills.allSatisfy({ $0.emphasis == .less }) { return .less }
        return .default
    }

    private func weakSkills() -> [String] {
        snapshot.skills.filter { $0.emphasis == .more }.map(\.id)
    }

    private func refreshLevel(_ dimension: PreferenceDimension, context: String, now: Date) {
        let estimated = PreferenceEstimate.value(signals: snapshot.signals, dimension: dimension, context: context, now: now)
        let key = "\(dimension.rawValue)|\(context)"
        let previous = Emphasis(rawValue: snapshot.levels[key] ?? Emphasis.default.rawValue) ?? .default
        let level = PreferenceEstimate.level(
            x: estimated.x, previous: previous, events: estimated.events,
            frozen: snapshot.frozen.contains(dimension.rawValue)
        )
        snapshot.levels[key] = level.rawValue
    }

    private func anchors(around concept: String, now: Date) -> [String] {
        let id = conceptID(concept)
        let neighbours = snapshot.edges.filter { $0.deletedAt == nil && ($0.src == id || $0.dst == id) && $0.type == "related" }
        let ids = neighbours.map { $0.src == id ? $0.dst : $0.src }
        return ids.prefix(3).compactMap { nodeID in
            snapshot.nodes.first { $0.id == nodeID }?.data
        }.compactMap { data in
            (jsonObject(data)["name"] as? String)
        }
    }

    private func resultOnlyRecently(now: Date) -> Int {
        let stamp = Int(now.addingTimeInterval(-600).timeIntervalSince1970)
        return snapshot.signals.filter { $0.dimension == .help && $0.direction < 0 && $0.at.timeIntervalSince1970 >= Double(stamp) }.count
    }

    private func phraseKey(_ dimension: PreferenceDimension, level: Emphasis) -> String? {
        switch (dimension, level) {
        case (.visual, .more): "Often asks for graphs in %@"
        case (.visual, .less): "Prefers symbols first in %@"
        case (.analogy, .more): "Often asks for analogies in %@"
        case (.analogy, .less): "Prefers no analogies in %@"
        case (.voice, .more): "Often wants a slower voice in %@"
        case (.voice, .less): "Prefers reading in %@"
        case (.help, .more): "Often wants a hint first in %@"
        case (.help, .less): "Prefers the solution in %@"
        default: nil
        }
    }

    private func ensureConcepts(_ concepts: [String], area: String, questionID: String, now: Int) {
        var ids: [String] = []
        for concept in concepts where !concept.isEmpty {
            let id = ensureConcept(concept, area: area, now: now)
            ids.append(id)
            addEdge(src: questionID, dst: id, type: "asked_about", source: "derived", now: now)
        }
        if ids.count >= 2 {
            for pair in ids.dropFirst() {
                addEdge(src: ids[0], dst: pair, type: "related", source: "derived", now: now, weight: 1)
            }
        }
    }

    private func ensureConcept(_ slug: String, area: String, now: Int) -> String {
        if let existing = snapshot.nodes.first(where: { $0.kind == "concept" && $0.deletedAt == nil && self.slug(of: $0) == slug }) {
            return existing.id
        }
        let id = UUID().uuidString
        snapshot.nodes.append(MemoryNode(
            id: id, kind: "concept",
            data: json(["slug": slug, "name": ConceptSlug.displayName(slug), "area": area]),
            createdAt: now, updatedAt: now, deletedAt: nil
        ))
        return id
    }

    private func ensureDocument(_ name: String, now: Int) -> String {
        if let existing = snapshot.nodes.first(where: { $0.kind == "document" && $0.deletedAt == nil && (jsonObject($0.data)["title"] as? String) == name }) {
            return existing.id
        }
        let id = UUID().uuidString
        snapshot.nodes.append(MemoryNode(
            id: id, kind: "document", data: json(["title": name]),
            createdAt: now, updatedAt: now, deletedAt: nil
        ))
        return id
    }

    private func attachExplanation(to questionID: String, json body: String, concepts: [String], now: Int) {
        if snapshot.edges.contains(where: { $0.src == questionID && $0.type == "answered_by" && $0.deletedAt == nil && explanationBody(node(edgeDst: $0.dst)) == body }) {
            return
        }
        let id = UUID().uuidString
        snapshot.nodes.append(MemoryNode(
            id: id, kind: "explanation", data: self.json(["steps": body]),
            createdAt: now, updatedAt: now, deletedAt: nil
        ))
        addEdge(src: questionID, dst: id, type: "answered_by", source: "app", now: now)
        for concept in concepts {
            let conceptNode = ensureConcept(concept, area: "", now: now)
            addEdge(src: id, dst: conceptNode, type: "uses", source: "derived", now: now)
        }
    }

    private func node(edgeDst id: String) -> MemoryNode? {
        snapshot.nodes.first { $0.id == id }
    }

    private func addEdge(src: String, dst: String, type: String, source: String, now: Int, weight: Double? = nil) {
        if snapshot.edges.contains(where: { $0.src == src && $0.dst == dst && $0.type == type && $0.deletedAt == nil }) { return }
        snapshot.edges.append(MemoryEdge(
            src: src, dst: dst, type: type, weight: weight, source: source, updatedAt: now, deletedAt: nil
        ))
    }

    private func conceptID(_ slug: String) -> String {
        snapshot.nodes.first { $0.kind == "concept" && $0.deletedAt == nil && self.slug(of: $0) == slug }?.id ?? slug
    }

    private func slug(of node: MemoryNode) -> String {
        (jsonObject(node.data)["slug"] as? String) ?? ""
    }

    private func questionText(_ node: MemoryNode) -> String {
        (jsonObject(node.data)["text"] as? String) ?? ""
    }

    private func explanationBody(_ node: MemoryNode?) -> String? {
        guard let node else { return nil }
        return jsonObject(node.data)["steps"] as? String
    }

    private func daysSince(_ then: Int, now: Int) -> Double {
        guard then > 0, now > then else { return 0 }
        return Double(now - then) / 86_400
    }

    private func rotatePseudoIfNeeded() {
        if Date().timeIntervalSince(snapshot.pseudoIssued) > 90 * 86_400 {
            snapshot.pseudoID = UUID().uuidString
            snapshot.pseudoIssued = Date()
        }
    }

    private func json(_ object: Any) -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    private func jsonObject(_ text: String) -> [String: Any] {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object
    }

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        snapshot = decoded
    }

    private func saveAndUnlock() {
        let encoded = try? JSONEncoder().encode(snapshot)
        let url = fileURL
        lock.unlock()
        guard let url, let encoded else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? encoded.write(to: url, options: .atomic)
    }
}

enum ConceptSlug {
    static func make(_ text: String) -> String {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }.prefix(4)
        let joined = words.joined(separator: "-")
        return joined.isEmpty ? "local/question" : "local/\(joined)"
    }

    static func displayName(_ slug: String) -> String {
        slug.split(separator: "/").last.map { $0.replacingOccurrences(of: "-", with: " ") } ?? slug
    }

    static func area(_ subject: String) -> String {
        let folded = subject.folding(options: .diacriticInsensitive, locale: Locale(identifier: "pt_PT")).lowercased()
        if folded.contains("fisic") || folded.contains("quim") { return "physics" }
        if folded.contains("bio") { return "biology" }
        if folded.contains("portug") { return "portuguese" }
        if folded.contains("filo") { return "philosophy" }
        if folded.contains("info") || folded.contains("prog") { return "programming" }
        return "math"
    }
}
