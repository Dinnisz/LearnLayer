import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// Topics and Brain are a prototype on sample data. These tests keep the sample data
/// honest (every link points somewhere, every number is in range), the layout repeatable,
/// the screenshot launch argument parsed the way the scripts spell it, and every visible
/// string translated into European Portuguese.
@Suite @MainActor
struct BrainTests {
    // MARK: Sample data

    @Test func theMapHasAboutFortyTopicsAcrossFiveSubjects() {
        let concepts = BrainSampleData.concepts
        #expect((38...44).contains(concepts.count))
        for subject in BrainSubject.inBrain {
            #expect(concepts.filter { $0.subject == subject }.count >= 5, "\(subject.name) is too thin to look like a cluster")
        }
        #expect(!concepts.contains { $0.subject == .english }, "English is a folder only")
    }

    @Test func conceptIdsAreUniqueAndValuesAreInRange() {
        let ids = BrainSampleData.concepts.map(\.id)
        #expect(Set(ids).count == ids.count)
        for c in BrainSampleData.concepts {
            #expect(c.questionCount >= 0, "\(c.id) questions")
            #expect(c.questions.count <= c.questionCount)
            if c.questionCount == 0 { #expect(c.questions.isEmpty, "\(c.id) has no questions") }
        }
    }

    @Test func everyLinkPointsAtTwoRealTopicsOnce() {
        let ids = Set(BrainSampleData.concepts.map(\.id))
        var seen = Set<Set<String>>()
        for link in BrainSampleData.links {
            #expect(ids.contains(link.from) && ids.contains(link.to), "\(link.from) → \(link.to)")
            #expect(link.from != link.to)
            #expect(seen.insert([link.from, link.to]).inserted, "duplicate link \(link.from) – \(link.to)")
        }
    }

    @Test func noTopicIsAnIslandAndSubjectsAreTiedTogether() {
        for c in BrainSampleData.concepts {
            #expect(!BrainSampleData.neighbours(of: c.id).isEmpty, "\(c.id) has no links")
        }
        let cross = BrainSampleData.links.filter {
            BrainSampleData.concept(id: $0.from)?.subject != BrainSampleData.concept(id: $0.to)?.subject
        }
        #expect(cross.count >= 6, "the map should show topics of different subjects reinforcing each other")
    }

    @Test func folderCountsAddUpFromTheirDocuments() {
        for subject in BrainSubject.allCases {
            let docs = BrainSampleData.documents(in: subject)
            let summary = BrainSampleData.summary(of: subject)
            #expect(summary.documents == docs.count)
            #expect(summary.exams == docs.filter { $0.kind == .exam }.count)
            #expect(summary.questions == docs.reduce(0) { $0 + $1.questions })
            #expect(summary.lastOpenedDaysAgo == (docs.map(\.addedDaysAgo).min() ?? 999))
        }
        #expect(BrainSampleData.documents(in: .english).isEmpty, "one folder stays empty to show the empty state")
        #expect(BrainSubject.allCases.filter { !BrainSampleData.documents(in: $0).isEmpty }.count == 5)
        let ids = BrainSampleData.documents.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func beliefStatesFollowTheirThresholds() {
        var fresh = ConceptBelief(conceptID: "local/teste")
        #expect(fresh.state == .new)
        fresh.alpha = 1.2
        fresh.beta = 4
        #expect(fresh.probability < 0.35)
        #expect(fresh.state == .new)
        var learning = ConceptBelief(conceptID: "local/teste", alpha: 3, beta: 2)
        #expect(learning.state == .learning)
        var fluent = ConceptBelief(conceptID: "local/teste", alpha: 12, beta: 1.2, confirmedSuccesses: 6, reachedFluent: true)
        #expect(fluent.probability > 0.75 && fluent.uncertainty < 0.05)
        #expect(fluent.state == .fluent)
        fluent.beta = 8
        #expect(fluent.reachedFluent && fluent.probability <= 0.75)
        #expect(fluent.state == .rusty)
    }

    // MARK: Layout

    @Test func theSettledLayoutIsTheSameEveryTimeAndNothingOverlaps() {
        let a = BrainGraphModel(), b = BrainGraphModel()
        #expect(a.nodes.count == BrainSampleData.concepts.count)
        for i in a.nodes.indices { #expect(a.nodes[i].base == b.nodes[i].base) }
        for i in a.nodes.indices {
            for j in (i + 1)..<a.nodes.count {
                let d = hypot(a.nodes[i].base.x - a.nodes[j].base.x, a.nodes[i].base.y - a.nodes[j].base.y)
                #expect(d > a.nodes[i].radius + a.nodes[j].radius, "\(a.nodes[i].concept.id) overlaps \(a.nodes[j].concept.id)")
            }
        }
    }

    @Test func theFittedMapIsCentredInTheFreeAreaAtAnyWindowSizeOrInset() {
        for (size, insets) in [
            (CGSize(width: 956, height: 760), BrainGraphModel.Insets()),
            (CGSize(width: 756, height: 640), BrainGraphModel.Insets(bottom: 176)),
            (CGSize(width: 956, height: 760), BrainGraphModel.Insets(right: 336)),
        ] {
            let model = BrainGraphModel()
            model.fit(in: size, insets: insets, animated: false)
            let lo = model.screen(CGPoint(x: model.bounds.minX, y: model.bounds.minY), size: size)
            let hi = model.screen(CGPoint(x: model.bounds.maxX, y: model.bounds.maxY), size: size)
            // Everything inside the free rectangle, and the middle within a few points of its middle.
            #expect(lo.x >= insets.left && hi.x <= size.width - insets.right)
            #expect(lo.y >= insets.top && hi.y <= size.height - insets.bottom)
            #expect(abs((lo.x + hi.x) / 2 - (insets.left + (size.width - insets.right)) / 2) < 3)
        }
    }

    @Test func noTwoDrawnLabelsOrALabelAndANodeTouchAtAnyZoom() {
        let model = BrainGraphModel()
        for size in [CGSize(width: 956, height: 760), CGSize(width: 756, height: 640)] {
            model.fit(in: size, animated: false)
            let points = model.nodes.indices.map { model.screen(model.nodes[$0].base, size: size) }
            let rects = model.visibleLabels(points: points, priority: model.nodes.indices.sorted { model.nodes[$0].concept.questionCount > model.nodes[$1].concept.questionCount }, focused: nil)
            #expect(rects.count >= model.nodes.count / 6, "a fair share of labels should fit at the fitted zoom")
            let list = Array(rects)
            for a in list.indices {
                for b in (a + 1)..<list.count { #expect(!list[a].value.intersects(list[b].value), "\(model.nodes[list[a].key].concept.id) / \(model.nodes[list[b].key].concept.id)") }
                for (i, p) in points.enumerated() where i != list[a].key {
                    #expect(!list[a].value.contains(p), "label of \(model.nodes[list[a].key].concept.id) covers a node")
                }
            }
        }
    }

    @Test func subjectsStayClusteredAfterSpreading() {
        let model = BrainGraphModel()
        var sums: [BrainSubject: (CGPoint, Int)] = [:]
        for n in model.nodes { let s = sums[n.concept.subject] ?? (.zero, 0); sums[n.concept.subject] = (CGPoint(x: s.0.x + n.base.x, y: s.0.y + n.base.y), s.1 + 1) }
        let centres = sums.mapValues { CGPoint(x: $0.0.x / CGFloat($0.1), y: $0.0.y / CGFloat($0.1)) }
        var own: CGFloat = 0, other: CGFloat = 0, ownN = 0, otherN = 0
        for n in model.nodes {
            for (subject, c) in centres {
                let d = hypot(n.base.x - c.x, n.base.y - c.y)
                if subject == n.concept.subject { own += d; ownN += 1 } else { other += d; otherN += 1 }
            }
        }
        #expect(own / CGFloat(ownN) < 0.6 * other / CGFloat(otherN))
    }

    @Test func nodeSizeGrowsWithQuestions() {
        let model = BrainGraphModel()
        let ordered = model.nodes.sorted { $0.concept.questionCount < $1.concept.questionCount }
        for (small, big) in zip(ordered, ordered.dropFirst()) { #expect(small.radius <= big.radius) }
    }

    @Test func hitTestingFindsTheNodeUnderThePointer() {
        let model = BrainGraphModel()
        let size = CGSize(width: 900, height: 700)
        model.fit(in: size, animated: false)
        let all = Set(BrainSubject.inBrain)
        let target = model.nodes.indices[7]
        let point = model.screen(model.position(target, time: 0, drift: false), size: size)
        #expect(model.hit(point, size: size, time: 0, drift: false, visible: all) == target)
        #expect(model.hit(point, size: size, time: 0, drift: false, visible: all.subtracting([model.nodes[target].concept.subject])) != target)
        #expect(model.hit(CGPoint(x: -500, y: -500), size: size, time: 0, drift: false, visible: all) == nil)
    }

    // MARK: Launch argument

    @Test func theLaunchArgumentNamesEachScreen() {
        #expect(BrainShot.parse(["LearnLayer", "-brainShot", "folders"])?.screen == .folders)
        #expect(BrainShot.parse(["LearnLayer", "-brainShot", "folder"])?.screen == .folder)
        #expect(BrainShot.parse(["LearnLayer", "-brainShot", "brain"])?.screen == .brain)
        #expect(BrainShot.parse(["LearnLayer", "-AppleLanguages", "(pt-PT)", "-brainShot", "brain-inspector"])?.screen == .brainInspector)
    }

    @Test func theDebugArgumentsForTheGuideAndTheMenuCheckAreParsed() {
        #expect(BrainShot.parseGuide(["-brainShotGuide", "eco"]) == .eco)
        #expect(BrainShot.parseGuide(["-brainShotGuide", "nobody"]) == nil)
        #expect(BrainShot.parseGuide([]) == nil)
    }

    @Test func theLaunchArgumentIgnoresWhatItDoesNotUnderstand() {
        #expect(BrainShot.parse([]) == nil)
        #expect(BrainShot.parse(["-brainShot"]) == nil)
        #expect(BrainShot.parse(["-brainShot", "galaxy"]) == nil)
        #expect(BrainShot.parse(["-settingsShot", "plan"]) == nil)
        #expect(BrainShot.parse(["-brainShot", "folder"])?.subject == .maths)
        #expect(BrainShot.parse(["-brainShot", "folder", "-brainShotSubject", "english"])?.subject == .english)
        #expect(BrainShot.parse(["-brainShot", "folder", "-brainShotSubject", "nope"])?.subject == .maths)
    }

    @Test func aShotOpensTheRightScreenState() {
        let nav = BrainNavigator()
        nav.apply(BrainShot(screen: .brainInspector, subject: .maths))
        #expect(nav.section == .brain && nav.selectedConcept == BrainShot.inspectedConceptID)
        #expect(BrainSampleData.concept(id: BrainShot.inspectedConceptID)?.questions.isEmpty == false)
        nav.apply(BrainShot(screen: .folder, subject: .philosophy))
        #expect(nav.section == .folders && nav.openFolder == .philosophy && nav.selectedConcept == nil)
        nav.apply(BrainShot(screen: .folders, subject: .maths))
        #expect(nav.section == .folders && nav.openFolder == nil)
    }

    // MARK: pt-PT

    private static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private static func catalog() throws -> [String: Any] {
        let url = repoRoot.appendingPathComponent("LearnLayer/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(json?["strings"] as? [String: Any])
    }

    /// The Portuguese text of an entry: a plain value, or every plural form of it.
    private static func portuguese(_ entry: Any?) -> [String] {
        guard let loc = ((entry as? [String: Any])?["localizations"] as? [String: Any])?["pt-PT"] as? [String: Any] else { return [] }
        if let unit = loc["stringUnit"] as? [String: Any], let value = unit["value"] as? String, (unit["state"] as? String) == "translated" {
            var out = [value]
            if let subs = loc["substitutions"] as? [String: Any] {
                for case let sub as [String: Any] in subs.values {
                    let forms = ((sub["variations"] as? [String: Any])?["plural"] as? [String: Any]) ?? [:]
                    for case let form as [String: Any] in forms.values { out.append(((form["stringUnit"] as? [String: Any])?["value"] as? String) ?? "") }
                }
            }
            return out
        }
        if let plural = (loc["variations"] as? [String: Any])?["plural"] as? [String: Any] {
            return plural.values.compactMap { (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String }
        }
        return []
    }

    @Test func theKeyScreensAndBadgeSpeakPortuguese() throws {
        let strings = try Self.catalog()
        let expected = [
            "In development": "Em desenvolvimento", "Topics": "Temas", "Brain": "Cérebro",
            "Memory": "Memória", "Documents": "Documentos",
            "Open in document": "Abrir no documento", "Nothing here yet": "Ainda não há nada aqui",
            "Your memory starts with the first question.": "A tua memória começa na primeira pergunta.",
        ]
        for (key, value) in expected { #expect(Self.portuguese(strings[key]) == [value], "\(key)") }
    }

    @Test func everyPrototypeEntryIsTranslatedIncludingAllPluralForms() throws {
        let strings = try Self.catalog()
        let mine = strings.filter { ($0.value as? [String: Any])?["comment"] as? String == "Brain prototype" }
        #expect(mine.count >= 70)
        for (key, entry) in mine {
            let values = Self.portuguese(entry)
            #expect(!values.isEmpty && values.allSatisfy { !$0.isEmpty }, "\(key) has no complete pt-PT text")
        }
    }

    @Test func everyLiteralTextInTheScreensIsInTheCatalog() throws {
        let strings = try Self.catalog()
        let dir = Self.repoRoot.appendingPathComponent("LearnLayer/Brain")
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        let pattern = try NSRegularExpression(pattern: #"(?:Text|Label|help|Button)\(\s*"((?:[^"\\]|\\.)*)""#)
        var checked = 0
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for match in pattern.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                var key = String(source[Range(match.range(at: 1), in: source)!])
                if key.isEmpty { continue }   // invisible shortcut buttons
                // interpolations become format specifiers; the screens only interpolate counts and the search text
                key = key.replacingOccurrences(of: #"\\\(query\)"#, with: "%@", options: .regularExpression)
                    .replacingOccurrences(of: #"\\\([^)]*\)"#, with: "%lld", options: .regularExpression)
                if key == "%lld" { continue }
                checked += 1
                #expect(!Self.portuguese(strings[key]).isEmpty, "“\(key)” in \(file.lastPathComponent) has no pt-PT entry")
            }
        }
        #expect(checked > 30)
    }
}
