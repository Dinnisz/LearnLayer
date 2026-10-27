//
//  ExplanationPlanner.swift
//  LearnLayer
//
//  The invisible reading of memory. Deterministic: the model receives the plan
//  and fills in steps. It does not choose the plan.
//

import Foundation

enum ExplanationKind: String, Codable, Sendable {
    case exercise, formula, text, code, proof
}

/// What the prompt is told to do. About 120–250 tokens, no student identifiers.
struct ExplanationPlan: Equatable, Sendable, Codable {
    var mode: String
    var depth: Int
    var maxSteps: Int
    var collapseRoutineSteps: Bool
    var hintFirst: Bool
    var revealFinalResult: String
    var checkQuestion: Bool
    var channel: String
    var voiceBudgetChars: Int
    var language: String
    var vocab: String
    var assume: [String]
    var anchors: [String]
    var standing: [String]
    var offerSimilar: Bool
    var emphasisAnalogy: Emphasis
    var emphasisVisual: Emphasis
    var emphasisAlgebra: Emphasis
    var pointer: Bool
    var voiceStyle: String
    var algebraSkills: [String]

    var cacheToken: String {
        [
            mode, String(depth), String(maxSteps), hintFirst ? "h" : "n", revealFinalResult,
            channel, String(voiceBudgetChars), emphasisAnalogy.rawValue, emphasisVisual.rawValue,
            emphasisAlgebra.rawValue, pointer ? "p" : "q", voiceStyle, language,
        ].joined(separator: "|")
    }

    /// The block that replaces "what the student studied recently".
    var promptBlock: String {
        """
        {"mode":"\(mode)","depth":\(depth),"maxSteps":\(maxSteps),"collapseRoutineSteps":\(collapseRoutineSteps),"hintFirst":\(hintFirst),"revealFinalResult":"\(revealFinalResult)","checkQuestion":\(checkQuestion),"channel":"\(channel)","voiceBudgetChars":\(voiceBudgetChars),"language":"\(language)","vocab":"\(vocab)","assume":\(json(assume)),"anchors":\(json(anchors)),"standing":\(json(standing)),"offerSimilar":\(offerSimilar),"emphasis":{"analogy":"\(emphasisAnalogy.promptValue)","visual":"\(emphasisVisual.promptValue)","algebra":"\(emphasisAlgebra.promptValue)"},"pointer":\(pointer),"voiceStyle":"\(voiceStyle)","algebraSkills":\(json(algebraSkills))}
        Follow this plan. Do not choose a different depth. When hintFirst is true, do not give the final result until the student asks. When emphasis.visual is more, put the graph before the algebra. When emphasis.analogy is more, one analogy in the first lines, tied to an anchor, and say where it fails on a new concept. When emphasis.analogy is less, no analogy. Tag nothing with a learning style.
        """
    }

    /// The same plan with anchors cleared, safe to send as an anonymous event.
    var withoutText: ExplanationPlan {
        var copy = self
        copy.anchors = []
        copy.standing = []
        copy.assume = assume.map { $0.split(separator: ":").first.map(String.init) ?? $0 }
        return copy
    }

    private func json(_ values: [String]) -> String {
        let body = values.map { "\"\($0.replacingOccurrences(of: "\"", with: "'"))\"" }.joined(separator: ",")
        return "[\(body)]"
    }
}

struct PlannerInput: Equatable, Sendable {
    var question: String = ""
    var kind: ExplanationKind = .exercise
    var state: ConceptBelief.State = .new
    /// How many times this concept has been explained. Fading uses this, except on exam eve.
    var encounter: Int = 1
    var examEve: Bool = false
    /// Many result-only questions in a row. More structure, no message to the student.
    var gaming: Bool = false
    var adaptationsEnabled: Bool = true
    var studentUsesVoice: Bool = false
    var language: String = "pt-PT"
    var vocab: String = "secondary"
    var anchors: [String] = []
    var assume: [String] = []
    var standing: [String] = []
    var utterance: String = ""
    var analogy: Emphasis = .default
    var visual: Emphasis = .default
    var algebra: Emphasis = .default
    var voice: Emphasis = .default
    var help: Emphasis = .default
    var algebraSkills: [String] = []
}

enum ExplanationPlanner {
    static func plan(_ input: PlannerInput) -> ExplanationPlan {
        let showAll = PedagogicalFloor.requestsFullReveal(input.utterance, standing: input.standing)
        var emphasis = emphases(input)
        if input.adaptationsEnabled {
            explore(&emphasis, question: input.question)
        }
        let exercise = input.kind == .exercise
        let fading = input.examEve ? 1 : max(1, input.encounter)

        var mode = "guided"
        var depth = 3
        var maxSteps = 4
        var collapse = false
        var hintFirst = exercise
        var reveal = exercise ? "on_tap" : "inline"
        var check = false
        var channel = "text"
        var voiceBudget = 0
        var offerSimilar = false

        switch input.state {
        case .new:
            depth = 4
            maxSteps = 6
            collapse = false
            channel = input.studentUsesVoice && emphasis.voice != .less ? "voice" : "text"
            voiceBudget = channel == "voice" ? 700 : 0
        case .learning:
            depth = 3
            maxSteps = fading >= 3 ? 4 : 5
            collapse = fading >= 2
            hintFirst = true
            reveal = "on_tap"
            check = exercise && !input.examEve && !input.gaming
            channel = emphasis.voice == .more ? "voice" : "text"
            voiceBudget = channel == "voice" ? 550 : 0
        case .fluent:
            mode = "direct"
            depth = 2
            maxSteps = 3
            collapse = true
            hintFirst = false
            reveal = "on_tap"
            channel = "text"
            voiceBudget = 0
        case .rusty:
            depth = 3
            maxSteps = 5
            collapse = false
            hintFirst = true
            reveal = "on_tap"
            channel = emphasis.voice == .less ? "text" : (input.studentUsesVoice ? "voice" : "text")
            voiceBudget = channel == "voice" ? 550 : 0
        }

        if fading >= 4 && !input.examEve && input.state != .new {
            depth = min(depth, 2)
            maxSteps = min(maxSteps, 3)
            collapse = true
        }

        if input.examEve && !showAll {
            depth = min(depth, 2)
            maxSteps = min(maxSteps, 3)
            check = false
            offerSimilar = false
            hintFirst = exercise || hintFirst
            reveal = exercise ? "on_tap" : reveal
        } else {
            offerSimilar = exercise && !input.gaming && input.state != .new && input.encounter > 0 && input.encounter % 5 == 0
        }

        if input.gaming && !showAll {
            hintFirst = true
            reveal = "on_tap"
            collapse = true
            check = false
        }

        if exercise && !showAll {
            hintFirst = true
            if reveal == "inline" { reveal = "on_tap" }
        }
        if !exercise && input.state == .fluent {
            hintFirst = false
        }
        if showAll {
            mode = "direct"
            hintFirst = false
            reveal = "inline"
            collapse = false
            check = false
            maxSteps = max(maxSteps, 6)
        }

        if emphasis.help == .more && !showAll {
            hintFirst = true
            mode = "guided"
        } else if emphasis.help == .less && !exercise {
            hintFirst = false
            reveal = "inline"
        }
        // A formula is there to be understood, so it opens straight away.
        if !exercise && emphasis.help != .more && !showAll {
            mode = "direct"
            hintFirst = false
            reveal = "inline"
            check = false
        }
        if emphasis.voice == .more {
            channel = "voice"
            voiceBudget = max(voiceBudget, 900)
        } else if emphasis.voice == .less {
            channel = "text"
            voiceBudget = 0
        }
        if emphasis.algebra == .less { collapse = true }
        if emphasis.algebra == .more { collapse = false }
        if input.state == .fluent && emphasis.algebra != .more { collapse = true }

        let voiceStyle: String
        if emphasis.visual == .more { voiceStyle = "pointing" }
        else if emphasis.analogy == .more { voiceStyle = "analogy-led" }
        else if emphasis.algebra == .more { voiceStyle = "derivation" }
        else if input.state == .fluent { voiceStyle = "brief" }
        else { voiceStyle = "derivation" }

        if channel != "voice" { voiceBudget = 0 }
        else { voiceBudget = min(voiceBudget, 900) }

        return ExplanationPlan(
            mode: mode,
            depth: depth,
            maxSteps: maxSteps,
            collapseRoutineSteps: collapse && !showAll,
            hintFirst: hintFirst,
            revealFinalResult: reveal,
            checkQuestion: check,
            channel: channel,
            voiceBudgetChars: voiceBudget,
            language: input.language,
            vocab: input.vocab,
            assume: input.assume,
            anchors: emphasis.analogy == .less ? [] : input.anchors,
            standing: Array(input.standing.prefix(8)),
            offerSimilar: offerSimilar,
            emphasisAnalogy: emphasis.analogy,
            emphasisVisual: emphasis.visual,
            emphasisAlgebra: emphasis.algebra,
            pointer: emphasis.visual == .more,
            voiceStyle: voiceStyle,
            algebraSkills: emphasis.algebra == .more ? input.algebraSkills : []
        )
    }

    /// Many questions, same rush to the result, almost no time on a step.
    static func looksLikeGaming(resultOnly: Int, withinSeconds: Int) -> Bool {
        resultOnly >= 4 && withinSeconds <= 600
    }

    static func examEve(now: Date, examDate: Date?, questionsInLast40Min: Int) -> Bool {
        if questionsInLast40Min > 8 { return true }
        guard let examDate else { return false }
        let delta = examDate.timeIntervalSince(now)
        return delta < 36 * 3_600 && delta > -12 * 3_600
    }

    private struct Emphases {
        var analogy: Emphasis
        var visual: Emphasis
        var algebra: Emphasis
        var voice: Emphasis
        var help: Emphasis
    }

    private static func emphases(_ input: PlannerInput) -> Emphases {
        guard input.adaptationsEnabled else {
            return Emphases(analogy: .default, visual: .default, algebra: .default, voice: .default, help: .default)
        }
        return Emphases(
            analogy: input.analogy, visual: input.visual, algebra: input.algebra,
            voice: input.voice, help: input.help
        )
    }

    /// About 12% of questions nudge one dimension, so a habit cannot become a cage.
    /// The bucket is a stable hash of the question, not `hashValue`.
    private static func explore(_ emphasis: inout Emphases, question: String) {
        let bucket = stableBucket(question)
        guard (10..<22).contains(bucket) else { return }
        switch bucket % 4 {
        case 0: emphasis.analogy = nudge(emphasis.analogy)
        case 1: emphasis.visual = nudge(emphasis.visual)
        case 2: emphasis.voice = nudge(emphasis.voice)
        default: emphasis.help = nudge(emphasis.help)
        }
    }

    private static func nudge(_ emphasis: Emphasis) -> Emphasis {
        switch emphasis {
        case .less: .default
        case .default: .more
        case .more: .default
        }
    }

    static func stableBucket(_ text: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in text.utf8 {
            hash = (hash ^ UInt32(byte)) &* 16_777_619
        }
        return Int(hash % 100)
    }
}

/// Checks a finished explanation against the plan. The app regenerates or cuts when this fails.
enum PlanValidator {
    struct Step: Equatable, Sendable {
        var kind: String
        var focus: String?
        var showsGraph: Bool = false
    }

    static func issues(plan: ExplanationPlan, steps: [Step], voiceCharacters: Int) -> [String] {
        var found: [String] = []
        if steps.count > plan.maxSteps { found.append("steps") }
        if steps.contains(where: { ($0.focus ?? "").isEmpty && $0.kind.isEmpty }) { found.append("focus") }
        if plan.hintFirst && plan.revealFinalResult == "on_tap" {
            let opensWithHelp = steps.first.map { ["question", "hint"].contains($0.kind) } ?? false
            if !steps.isEmpty && !opensWithHelp { found.append("hintFirst") }
        }
        if plan.emphasisAnalogy == .less && steps.contains(where: { $0.focus == StepFocus.analogy.rawValue }) {
            found.append("analogy")
        }
        if plan.emphasisAnalogy == .more && steps.filter({ $0.focus == StepFocus.analogy.rawValue }).count > 1 {
            found.append("analogy")
        }
        if plan.emphasisVisual == .more {
            let visual = steps.firstIndex { $0.focus == StepFocus.visual.rawValue || $0.showsGraph || $0.kind == "animation" }
            let algebra = steps.firstIndex { $0.focus == StepFocus.algebra.rawValue }
            if let algebra, let visual, algebra < visual { found.append("visualOrder") }
            if visual == nil && algebra != nil { found.append("visualOrder") }
        }
        if voiceCharacters > plan.voiceBudgetChars && plan.channel != "voice" && voiceCharacters > 0 && plan.voiceBudgetChars == 0 {
            found.append("voice")
        }
        if plan.voiceBudgetChars > 0 && voiceCharacters > plan.voiceBudgetChars { found.append("voice") }
        return found
    }
}
