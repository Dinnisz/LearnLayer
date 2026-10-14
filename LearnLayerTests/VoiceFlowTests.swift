import Foundation
import Testing
@testable import LearnLayer

/// The neighbours of a ringed glyph move as whole glyphs: the image is cut only
/// between glyphs, and on the way out no moved glyph comes within
/// `PenRing.glyphGap` of a glyph it moves away from, unless it started closer.
func expectWholeGlyphsMoveApart(own: InkMask, parts: PenRing.Parts, spread: PenRing.Spread) {
    let width = own.width
    var cuts: [String] = []
    for index in own.bits.indices {
        let row = index / width, column = index % width
        let side = parts.side(row: row, column: column)
        if own.bits[index] || parts.middle.bits[index], side != 0 { cuts.append("fixed ink at \(column), \(row)") }
        if parts.left.bits[index], side != -1 { cuts.append("a left glyph at \(column), \(row)") }
        if parts.right.bits[index], side != 1 { cuts.append("a right glyph at \(column), \(row)") }
    }
    // The blank between moved glyphs and their faint edges move with them, so their spacing holds.
    for row in 0..<own.height {
        let line = (row * width)..<((row + 1) * width)
        let fixed: [Int] = line.filter { own.bits[$0] || parts.middle.bits[$0] }.map { $0 - row * width }
        if parts.leftCut != nil, let last = line.last(where: { parts.left.bits[$0] }).map({ $0 - row * width }) {
            let through = (fixed.min() ?? width) >= last + 3 ? last + 1 : last
            if let column = (0...through).first(where: { parts.side(row: row, column: $0) != -1 }) {
                cuts.append("the left part at \(column), \(row)")
            }
        }
        if parts.rightCut != nil, let first = line.first(where: { parts.right.bits[$0] }).map({ $0 - row * width }) {
            let from = (fixed.max() ?? -1) <= first - 3 ? first - 1 : first
            if let column = (from..<width).first(where: { parts.side(row: row, column: $0) != 1 }) {
                cuts.append("the right part at \(column), \(row)")
            }
        }
    }
    #expect(cuts.isEmpty, "the cut goes through \(cuts.prefix(5))")
    for fraction in [0.25, 0.5, 0.75, 1] {
        let closing = PenRing.glyphGaps(own: own, parts: parts, spread: spread, fraction: fraction)
            .filter { $0.after < min(PenRing.glyphGap, $0.before) - 1e-9 }
        #expect(closing.isEmpty, "glyphs close in at \(fraction): \(closing.prefix(5))")
    }
}

/// The voice turn from the spoken words to the strokes: every mention lights its
/// mark, a mark stays long enough to be seen, the pauses in the audio time the
/// words, a ring keeps off the next glyph, and the orb sits above the ink.
@Suite @MainActor
struct VoiceFlowTests {
    private let newtonReply = """
    {"spoken":"A força é o [[0]]F, e a aceleração é o [[1]]a. Se a massa duplica, esse mesmo a fica a metade.","drawing":[
      {"op":"formula","term":null,"from":null,"to":null,"latex":"F = ma","expression":null,"variable":null,"xMin":null,"xMax":null,"segment":0,"anchor":null,"point":null},
      {"op":"circle","term":"a","from":null,"to":null,"latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null,"segment":null,"anchor":null,"point":null}
    ]}
    """

    @Test func aSymbolSaidAgainLightsAgain() throws {
        let reply = try VoiceTutorReply.decode(from: newtonReply)
        let spoken = reply.spoken as NSString
        let mentions = reply.drawing[1].mentionsUTF16
        #expect(mentions.count == 2)
        let first = try #require(reply.drawing[1].mentionUTF16)
        #expect(mentions.first == first)
        let again = try #require(mentions.last)
        #expect(spoken.substring(with: NSRange(location: again - 6, length: 7)) == "mesmo a")
        for article in SpeechSync.wordRanges(of: "a", in: reply.spoken) where article.location != first && article.location != again {
            #expect(!mentions.contains(article.location))
        }

        let cues = SpeechSync.schedule(spoken: reply.spoken, marks: reply.drawing.map(\.cueMark), alignment: nil)
        let circles = cues.filter { $0.index == 1 }
        #expect(circles.map(\.startUTF16) == [first, again])
        #expect(circles.allSatisfy { $0.endUTF16 == $0.startUTF16 + 1 })

        let length = spoken.length
        let lit = SpeechSync.activeCues(
            cues: cues, fraction: 0, duration: 0, spokenLength: length, throughUTF16: again + 1
        )
        #expect(lit.map(\.index) == [1])
        #expect(lit.first?.startUTF16 == again)
        let reported = VoiceCheckPlan.newlyStartedCues(
            cues: cues, spokenLength: length, fraction: 0, duration: 0, throughUTF16: length, already: [first]
        )
        #expect(reported.contains { $0.index == 1 && $0.startUTF16 == again })
        #expect(!reported.contains { $0.startUTF16 == first })
    }

    @Test func aRepeatedMarkerAndAnEnglishRepeatAreBothKept() throws {
        let marked = SpeechMarkers.extract("o [[1]]a cresce, e esse mesmo [[1]]a fica.")
        #expect(marked.mentions[1]?.count == 2)
        #expect(marked.offsets[1] == marked.mentions[1]?.first)

        let english = try VoiceTutorReply.decode(from: """
        {"spoken":"The [[0]]a is the acceleration. If the mass doubles, the same a halves.","drawing":[
          {"op":"circle","term":"a","segment":null,"anchor":null,"point":null}
        ]}
        """)
        #expect(english.drawing[0].mentionsUTF16.count == 2)

        let article = try VoiceTutorReply.decode(from: """
        {"spoken":"O [[0]]a cresce e a força também.","drawing":[
          {"op":"circle","term":"a","segment":null,"anchor":null,"point":null}
        ]}
        """)
        #expect(article.drawing[0].mentionsUTF16.count == 1)

        let named = try VoiceTutorReply.decode(from: """
        {"spoken":"A [[0]]aceleração aparece. Esse mesmo a muda.","drawing":[
          {"op":"circle","term":"a","segment":null,"anchor":null,"point":null}
        ]}
        """)
        #expect(named.drawing[0].mentionsUTF16.count == 2)

        #expect(SpeechMarkers.isShortSymbol("v_0"))
        #expect(SpeechMarkers.isShortSymbol("F"))
        #expect(!SpeechMarkers.isShortSymbol("força"))
    }

    @Test func aMarkStaysUntilTheNextOneStarts() {
        let cues = [
            SpeechCue(index: 0, startUTF16: 10, endUTF16: 11, startTime: nil, endTime: nil),
            SpeechCue(index: 1, startUTF16: 15, endUTF16: 16, startTime: nil, endTime: nil),
            SpeechCue(index: 0, startUTF16: 60, endUTF16: 61, startTime: nil, endTime: nil),
        ]
        let length = 100
        let duration = 10.0
        func lit(_ seconds: Double) -> [Int] {
            SpeechSync.activeCues(
                cues: cues, fraction: seconds / duration, duration: duration, spokenLength: length, throughUTF16: nil
            ).map(\.index)
        }
        #expect(lit(0.9).isEmpty)
        #expect(lit(1.2) == [0])
        #expect(lit(1.5) == [1])
        #expect(lit(2.6) == [1])
        #expect(lit(2.8).isEmpty)
        #expect(lit(6.05) == [0])
        #expect(lit(7.1) == [0])
        #expect(lit(7.3).isEmpty)

        func through(_ unit: Int) -> [Int] {
            SpeechSync.activeCues(cues: cues, fraction: 0, duration: 0, spokenLength: length, throughUTF16: unit).map(\.index)
        }
        #expect(through(12) == [0])
        #expect(through(15) == [1])
        #expect(through(33) == [1])
        #expect(through(34).isEmpty)

        let twice = [
            SpeechCue(index: 2, startUTF16: 0, endUTF16: 4, startTime: 0, endTime: 0.3),
            SpeechCue(index: 2, startUTF16: 0, endUTF16: 6, startTime: 0, endTime: 0.4),
        ]
        #expect(SpeechSync.active(cues: twice, fraction: 0.15, duration: 1, spokenLength: 6, throughUTF16: nil) == [2])
        #expect(SpeechSync.started(cues: twice, fraction: 0.15, duration: 1, spokenLength: 6, throughUTF16: nil) == [2])
    }

    @Test func pausesInTheAudioTimeTheSentences() throws {
        let rate = 1_000.0
        func tone(_ seconds: Double) -> [Float] {
            (0..<Int(seconds * rate)).map { Float(0.5 * sin(Double($0) * 2 * .pi / 10)) }
        }
        func quiet(_ seconds: Double) -> [Float] { [Float](repeating: 0, count: Int(seconds * rate)) }
        let samples = quiet(0.2) + tone(1.0) + quiet(0.4) + tone(1.0) + quiet(0.15) + tone(0.8) + quiet(0.3)
        let found = try #require(SpeechClock.pauses(samples, sampleRate: rate))
        #expect(abs(found.speechStart - 0.2) < 0.02)
        #expect(abs(found.speechEnd - 3.55) < 0.02)
        #expect(found.pauses.count == 2)
        #expect(abs(found.pauses[0].start - 1.2) < 0.02)
        #expect(abs(found.pauses[0].end - 1.6) < 0.02)
        #expect(SpeechClock.pauses(quiet(1), sampleRate: rate) == nil)

        let spoken = "First sentence here. Second one, with a comma."
        let pauses = SpeechPauses(
            speechStart: 0.2,
            speechEnd: 3.55,
            pauses: [.init(start: 1.2, end: 1.6), .init(start: 2.6, end: 2.75)]
        )
        let timed = try #require(SpeechClock.pauseAlignment(spoken: spoken, pauses: pauses))
        #expect(timed.anchors == 2)
        #expect(SpeechClock.timingBreaks(in: spoken) == 2)
        let ns = spoken as NSString
        let second = ns.range(of: "Second").location
        let clause = ns.range(of: "with").location
        #expect(abs(timed.alignment.startTimes[0] - 0.2) < 1e-9)
        #expect(abs(timed.alignment.endTimes[second - 1] - 1.2) < 1e-9)
        #expect(abs(timed.alignment.startTimes[second] - 1.6) < 1e-9)
        #expect(abs(timed.alignment.startTimes[clause] - 2.75) < 1e-9)
        #expect(abs((timed.alignment.endTimes.last ?? 0) - 3.55) < 1e-9)

        let early = SpeechPauses(speechStart: 0.2, speechEnd: 3.55, pauses: [.init(start: 3.3, end: 3.5)])
        let spread = try #require(SpeechClock.pauseAlignment(spoken: "First sentence here. Second one here.", pauses: early))
        #expect(spread.anchors == 0)
        #expect(abs(spread.alignment.startTimes[0] - 0.2) < 1e-9)
        #expect(VoiceCheckPlan.pausesLine(pauses: 2, anchors: 2, breaks: 2) == "pauses 2 anchored 2 of 2")
    }

    static let formulaAnswerRaw = "A fórmula diz que a força resultante sobre um corpo é igual à massa vezes a aceleração. [[1]]F é a força total, [[2]]m é a massa e [[3]]a é a aceleração. Com a mesma força, quanto maior a massa, menor a aceleração. Na tua página, o [[4]]a aparece na equação da posição, e é esta força que o produz. Queres que ligue as duas ideias com um exemplo?"

    static var formulaAnswerReply: String {
        """
        {"spoken":"\(formulaAnswerRaw)","drawing":[
          {"op":"formula","term":null,"latex":"F = ma","segment":0,"anchor":"A fórmula diz","point":null},
          {"op":"circle","term":"F","segment":null,"anchor":null,"point":null},
          {"op":"circle","term":"m","segment":null,"anchor":null,"point":null},
          {"op":"circle","term":"a","segment":null,"anchor":null,"point":null}
        ]}
        """
    }

    /// A voice that is not the syllable model: letters vary in length, the symbols are
    /// said as letter names, commas and sentence ends pause, and a few plosives leave
    /// short gaps inside words. The comma after "força total" pauses longer than the
    /// sentence end after it. Returns each unit's start and the pauses heard.
    private static func spokenTimeline(_ text: String) -> (starts: [Double], pauses: SpeechPauses) {
        let ns = text as NSString
        let commaPauses = [0.38, 0.22, 0.18, 0.26, 0.2]
        let sentencePauses = [0.42, 0.28, 0.48, 0.38]
        let plosives: Set<Int> = [
            ns.range(of: "força resultante").location + 3,
            ns.range(of: "aceleração").location + 5,
            ns.range(of: "exemplo").location + 3,
        ]
        let letterNames: Set<Int> = [ns.range(of: "F é").location, ns.range(of: "m é").location]
        var clock = 0.05
        var starts: [Double] = []
        var quiet: [SpeechPauses.Pause] = []
        var commas = 0, sentences = 0
        for unit in 0..<ns.length {
            starts.append(clock)
            let character = Character(UnicodeScalar(ns.character(at: unit))!)
            if letterNames.contains(unit) {
                clock += 0.3
            } else if character.isLetter {
                clock += 0.05 * (1 + 0.35 * sin(Double(unit) * 1.7))
            } else if character == " " {
                clock += 0.03
            }
            var pause = 0.0
            if character == ",", commas < commaPauses.count { pause = commaPauses[commas]; commas += 1 }
            if ".?".contains(character), sentences < sentencePauses.count, unit + 1 < ns.length {
                pause = sentencePauses[sentences]; sentences += 1
            }
            if plosives.contains(unit) { pause = 0.13 }
            if pause > 0 {
                quiet.append(.init(start: clock, end: clock + pause))
                clock += pause
            }
        }
        return (starts, SpeechPauses(speechStart: 0.05, speechEnd: clock, pauses: quiet))
    }

    @Test func theSymbolsOfAFormulaAreTimedWhereTheyAreSaid() throws {
        let reply = try VoiceTutorReply.decode(from: Self.formulaAnswerReply)
        let spoken = reply.spoken as NSString
        #expect(reply.spoken.hasPrefix("A fórmula diz"))
        #expect(!reply.spoken.contains("[["))
        let heard = Self.spokenTimeline(reply.spoken)
        let timed = try #require(SpeechClock.pauseAlignment(spoken: reply.spoken, pauses: heard.pauses))
        #expect(timed.anchors >= 6)
        let cues = SpeechSync.schedule(spoken: reply.spoken, marks: reply.drawing.map(\.cueMark), alignment: timed.alignment)

        let symbols = ["F é a força", "m é a massa", "a é a aceleração"].map { spoken.range(of: $0).location }
        var times: [Double] = []
        for (index, at) in zip([1, 2, 3], symbols) {
            #expect(reply.drawing[index].mentionUTF16 == at)
            let cue = try #require(cues.first { $0.index == index && $0.startUTF16 == at })
            let time = try #require(cue.startTime)
            #expect(abs(time - heard.starts[at]) < 0.25, "mark \(index) at \(time), said at \(heard.starts[at])")
            times.append(time)
        }
        #expect(times[1] - times[0] > 0.9)
        #expect(times[2] - times[1] > 0.6)

        let sentence = spoken.range(of: "Com a mesma").location
        #expect(abs(timed.alignment.startTimes[sentence] - heard.starts[sentence]) < 0.05)
        for unit in stride(from: 0, to: spoken.length, by: 7) {
            #expect(abs(timed.alignment.startTimes[unit] - heard.starts[unit]) < 0.5, "unit \(unit)")
        }
        let weights = SpeechClock.speechWeights("F é" as NSString)
        #expect(weights[0] > weights[2])
    }

    @Test func everyMarkerLightsEvenWithoutItsItem() throws {
        let reply = try VoiceTutorReply.decode(from: Self.formulaAnswerReply)
        let spoken = reply.spoken as NSString
        #expect(reply.markerCount == 4)
        #expect(reply.markerOffsets.count == 4)
        let cues = SpeechSync.schedule(spoken: reply.spoken, marks: reply.drawing.map(\.cueMark), alignment: nil)
        #expect(VoiceCheckPlan.markersCuedLine(cues: cues, markerOffsets: reply.markerOffsets) == "markers cued 4 of 4")
        let page = spoken.range(of: "o a aparece").location + 2
        #expect(reply.markerOffsets.contains(page))
        #expect(reply.drawing.count == 4)
        #expect(cues.filter { $0.startUTF16 == page }.map(\.index) == [3])

        let skipped = try VoiceTutorReply.decode(from: """
        {"spoken":"A força é o [[1]]F e a massa é o [[2]]m. A [[5]]velocidade muda, e [[6]]o m fica.","drawing":[
          {"op":"wiggle","term":"x"},
          {"op":"circle","term":"F","segment":null,"anchor":null,"point":null},
          {"op":"circle","term":"m","segment":null,"anchor":null,"point":null}
        ]}
        """)
        let text = skipped.spoken as NSString
        #expect(skipped.drawing.count == 3)
        #expect(skipped.drawing[0].term == "F")
        #expect(skipped.drawing[0].mentionUTF16 == text.range(of: "F e a").location)
        #expect(skipped.drawing[1].mentionsUTF16 == [text.range(of: "m. A").location, text.range(of: "o m fica").location])
        #expect(skipped.drawing[2].term == "velocidade")
        #expect(skipped.drawing[2].mentionUTF16 == text.range(of: "velocidade").location)
        let skippedCues = SpeechSync.schedule(spoken: skipped.spoken, marks: skipped.drawing.map(\.cueMark), alignment: nil)
        #expect(VoiceCheckPlan.markersCuedLine(cues: skippedCues, markerOffsets: skipped.markerOffsets) == "markers cued 4 of 4")
    }

    @Test func aQuestionAboutAFormulaUnderlinesItWhenTheAnswerNamesIt() throws {
        let asked = "explica a fórmula F = ma"
        #expect(VoiceCheckPlan.inlineEquation(in: asked) == "F = ma")
        #expect(VoiceCheckPlan.inlineEquation(in: "F=ma por favor") == "F=ma")
        #expect(VoiceCheckPlan.inlineEquation(in: "explica isto") == nil)

        let reply = try VoiceTutorReply.decode(from: Self.formulaAnswerReply).namingTheFormula(asked: asked)
        let opening = try #require(VoiceTutorReply.formulaWord(in: reply.spoken))
        #expect((reply.spoken as NSString).substring(with: NSRange(location: opening, length: 7)) == "fórmula")
        #expect(reply.drawing.count == 4)
        #expect(reply.drawing[0].mentionsUTF16 == [opening])
        let cues = SpeechSync.schedule(spoken: reply.spoken, marks: reply.drawing.map(\.cueMark), alignment: nil)
        #expect(cues.filter { $0.index == 0 }.map(\.startUTF16) == [opening])
        let marks = VoiceCanvasPlan.marks(
            on: "F = ma", drawing: reply.drawing, presented: "F = ma", spoken: reply.spoken, active: [0], fontSize: 22
        )
        #expect(marks.count == 1)
        #expect(marks.first?.stroke.kind == .underline)
        #expect(marks.first?.stroke.atoms.isEmpty == true)
        #expect(reply.namingTheFormula(asked: asked) == reply)

        let anchored = VoiceDrawingCommand.formula(latex: "F = ma", anchor: "A fórmula diz")
        let anchoredStrokes = SpeechMarkLayout.strokes(for: anchored, latex: "F = ma", text: reply.spoken)
        #expect(anchoredStrokes.map(\.kind) == [.underline])
        #expect(anchoredStrokes.allSatisfy { $0.onFormula })

        let circlesOnly = try VoiceTutorReply.decode(from: """
        {"spoken":"Esta fórmula liga a força à massa: o [[0]]F e o [[1]]m.","drawing":[
          {"op":"circle","term":"F","segment":null,"anchor":null,"point":null},
          {"op":"circle","term":"m","segment":null,"anchor":null,"point":null}
        ]}
        """)
        let named = circlesOnly.namingTheFormula(asked: asked)
        #expect(named.drawing.count == 3)
        #expect(named.drawing[2].kind == .formula(latex: "F = ma"))
        #expect(named.drawing[2].mentionsUTF16 == [VoiceTutorReply.formulaWord(in: named.spoken)].compactMap { $0 })
        #expect(circlesOnly.namingTheFormula(asked: "o que é a força?") == circlesOnly)

        let marked = try VoiceTutorReply.decode(from: """
        {"spoken":"A [[0]]fórmula diz que a força é a massa vezes o [[1]]a.","drawing":[
          {"op":"formula","term":null,"latex":"F = ma","segment":0,"anchor":null,"point":null},
          {"op":"circle","term":"a","segment":null,"anchor":null,"point":null}
        ]}
        """)
        #expect(marked.namingTheFormula(asked: asked) == marked)
    }

    static let samplePage = """
    2.3  Uniformly accelerated motion
    A car starts from position x₀ with initial velocity v₀ and speeds up with a constant
    acceleration a. Its position at time t is given by the equation below. The term in t² is
    what makes the graph of position against time a parabola rather than a straight line.
    x(t) = x₀ + v₀t + ½at²
    When a is positive the car speeds up and the curve bends upwards; when a is negative it
    slows down and the curve bends the other way. Doubling a doubles the extra distance
    covered at every instant.
    """

    @Test func explainingASymbolDrawsTheFormulaThatHoldsIt() throws {
        let reply = try VoiceTutorReply.decode(from: """
        {"spoken":"Na tua página, o [[0]]a é a aceleração do carro. Diz-nos com que rapidez a velocidade muda em cada segundo. Quando o [[0]]a é positivo, o carro acelera e a curva sobe. Quando é negativo, o carro trava. Queres que vejamos o que acontece ao termo com [[1]]a na fórmula?","drawing":[
          {"op":"circle","term":"a","segment":null,"anchor":null,"point":null},
          {"op":"highlight","term":"a","segment":null,"anchor":null,"point":null}
        ]}
        """)
        #expect(reply.presentedFormula(question: "") == nil)

        let drawn = reply.holdingTheSymbol(question: "", page: Self.samplePage)
            .namingTheFormula(asked: "o que significa a letra a\n")
        #expect(drawn.contextFormula == kinematics)
        #expect(drawn.drawing == reply.drawing)
        let presented = try #require(drawn.presentedFormula(question: ""))
        #expect(presented == kinematics)
        #expect(VoiceCheckPlan.formulaLine(presented) == "formula \(kinematics)")
        #expect(VoiceCheckPlan.formulaLine(nil) == "formula none")
        let cues = SpeechSync.schedule(spoken: drawn.spoken, marks: drawn.drawing.map(\.cueMark), alignment: nil)
        #expect(cues.count == 3)
        let letterA = try #require(FormulaTerms.atomIndex(for: "a", in: kinematics))
        for (index, cue) in zip([0, 0, 1], cues.sorted { $0.startUTF16 < $1.startUTF16 }) {
            #expect(cue.index == index)
            #expect(VoiceCanvasPlan.formulas(drawing: drawn.drawing, presented: presented, started: [cue.index]) == [kinematics])
            let marks = VoiceCanvasPlan.marks(
                on: kinematics, drawing: drawn.drawing, presented: presented, spoken: drawn.spoken, active: [cue.index], fontSize: 22
            )
            #expect(marks.count == 1)
            #expect(marks.first?.stroke.kind == .circle)
            #expect(marks.first?.stroke.atoms == [letterA])
        }

        let fromQuestion = reply.holdingTheSymbol(question: "x(t) = x₀ + v₀t + ½at²", page: "")
        #expect(fromQuestion.presentedFormula(question: "x(t) = x₀ + v₀t + ½at²") == kinematics)
        let runOn = Self.samplePage.replacingOccurrences(of: "line.\nx(t)", with: "line. x(t)")
            .replacingOccurrences(of: "at²\nWhen", with: "at² When")
        #expect(reply.holdingTheSymbol(question: "", page: runOn).contextFormula == kinematics)
        #expect(reply.holdingTheSymbol(question: "", page: "No formula on this page.").contextFormula == nil)
        #expect(reply.holdingTheSymbol(question: "", page: "Newton: F = m·g").contextFormula == nil)

        let written = try VoiceTutorReply.decode(from: """
        {"spoken":"O [[0]]a é a aceleração.","drawing":[
          {"op":"circle","term":"a","segment":null,"anchor":null,"point":null},
          {"op":"formula","term":null,"latex":"v = v_0 + a t","segment":0,"anchor":null,"point":null}
        ]}
        """).holdingTheSymbol(question: "", page: Self.samplePage)
        #expect(written.contextFormula == nil)
        #expect(written.presentedFormula(question: "") == "v = v_0 + a t")

        #expect(VoiceCheckPlan.writtenEquations(in: "Se v = v₀ − 9.8t, então\ns = ½gt² quando cai") == [
            "v = v_{0} - 9.8 t", "s = \\frac{1}{2} g t^{2}",
        ])
    }

    private static func inkMask(width: Int, height: Int, _ painted: (Double, Double) -> Bool) -> InkMask {
        let scale = 3.0
        var bits = [Bool](repeating: false, count: width * height * 9)
        for row in 0..<(height * 3) {
            for column in 0..<(width * 3) {
                bits[row * width * 3 + column] = painted((Double(column) + 0.5) / scale, (Double(row) + 0.5) / scale)
            }
        }
        return InkMask(width: width * 3, height: height * 3, scale: scale, bits: bits)
    }

    /// A round `a` at (`x`, `y`): a bowl and a stem on its right.
    private static func roundA(atX centreX: Double, y centreY: Double) -> (Double, Double) -> Bool {
        { x, y in
            let dx = (x - centreX) / 5.4, dy = (y - centreY) / 5
            let r = dx * dx + dy * dy
            return (r <= 1 && r >= 0.55) || (x >= centreX + 4 && x <= centreX + 5.4 && y >= centreY - 4.8 && y <= centreY + 5)
        }
    }

    private static func box(of mask: InkMask) -> MarkRect {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for row in 0..<mask.height {
            for column in 0..<mask.width where mask.bits[row * mask.width + column] {
                minX = min(minX, column); maxX = max(maxX, column)
                minY = min(minY, row); maxY = max(maxY, row)
            }
        }
        let size = 1 / mask.scale
        return MarkRect(
            x: Double(minX) * size, y: Double(minY) * size,
            width: Double(maxX - minX + 1) * size, height: Double(maxY - minY + 1) * size
        )
    }

    /// The ring goes round all of the glyph's ink with a margin, stays round, and,
    /// once the neighbours have moved aside, keeps its clearance from them.
    private func expectRoundRing(own: InkMask, others: InkMask, spreads: (left: Bool, right: Bool)) -> PenRing.Spread {
        let glyph = Self.box(of: own)
        let ring = PenRing.ring(around: glyph, own: own)
        #expect(PenRing.encloses(ring, ink: own), "the ring cuts the glyph")
        #expect(PenRing.encloses(ring, ink: own, margin: 1))
        #expect(PenRing.aspect(of: ring) <= PenRing.maximumAspect)
        let parts = PenRing.split(others, own: own, around: glyph)
        let leftCount: Int = parts.left.bits.filter { $0 }.count
        let middleCount: Int = parts.middle.bits.filter { $0 }.count
        let rightCount: Int = parts.right.bits.filter { $0 }.count
        let otherCount: Int = others.bits.filter { $0 }.count
        #expect(leftCount + middleCount + rightCount == otherCount)
        let fixed = InkMask(
            width: own.width, height: own.height, scale: own.scale,
            bits: zip(own.bits, parts.middle.bits).map { $0 || $1 }
        )
        var spread = PenRing.spread(ring: ring, left: parts.left, right: parts.right, fixed: fixed)
        spread = PenRing.refineSpread(
            ring: ring, left: parts.left, middle: parts.middle, right: parts.right, fixed: fixed, spread: spread
        )
        expectWholeGlyphsMoveApart(own: own, parts: parts, spread: spread)
        #expect((spread.left > 0) == spreads.left, "left \(spread.left)")
        #expect((spread.right > 0) == spreads.right, "right \(spread.right)")
        #expect(spread.left <= 6 && spread.right <= 6, "spread \(spread.left)/\(spread.right)")
        let gap = PenRing.gap(of: ring, left: parts.left, middle: parts.middle, right: parts.right, spread: spread)
        #expect(gap >= PenRing.clearance, "the ring is \(gap) pt from other ink")
        #expect(PenRing.gap(of: ring, to: others) < PenRing.clearance, "the neighbours were not in the way")
        return spread
    }

    @Test func aRingInMaIsRoundAndTheMMovesAside() {
        func italicM(_ x: Double, _ y: Double) -> Bool {
            guard y >= 8, y <= 18 else { return false }
            let slant = (18 - y) * 0.2
            let left = 9 + slant, right = 23.6 + slant
            guard x >= left, x <= right else { return false }
            let stems = [left, left + 6.6, right - 1.4]
            return stems.contains { x >= $0 && x <= $0 + 1.4 } || (y <= 9.6 && x <= right)
        }
        func equals(_ x: Double, _ y: Double) -> Bool {
            x >= 2 && x <= 7 && ((y >= 11.5 && y <= 12.3) || (y >= 14 && y <= 14.8))
        }
        let others = Self.inkMask(width: 48, height: 26) { italicM($0, $1) || equals($0, $1) }
        let own = Self.inkMask(width: 48, height: 26, Self.roundA(atX: 31, y: 13.2))
        let spread = expectRoundRing(own: own, others: others, spreads: (true, false))
        let ring = PenRing.ring(around: Self.box(of: own), own: own)
        let letterM = MarkRect(x: 9, y: 8, width: 16.6, height: 10)
        #expect(PenRing.gap(of: ring, to: others, within: letterM, offsetX: -spread.left) >= 1)
        let parts = PenRing.split(others, own: own, around: Self.box(of: own))
        let equalsSign = Self.inkMask(width: 48, height: 26, equals)
        #expect(zip(equalsSign.bits, parts.left.bits).allSatisfy { !$0 || $1 }, "the = moves with the m")

        // An m that touches the a cannot be cut free of it, so it stays put.
        let touching = Self.inkMask(width: 48, height: 26, Self.roundA(atX: 30, y: 13.2))
        let stuck = PenRing.split(others, own: touching, around: Self.box(of: touching))
        #expect(stuck.leftCut == nil)
        #expect(!stuck.left.bits.contains(true))
        #expect(PenRing.spread(ring: ring, left: stuck.left, right: stuck.right) == .none)

        let alone = Self.inkMask(width: 48, height: 26) { _, _ in false }
        let roomy = PenRing.split(alone, around: Self.box(of: own))
        #expect(PenRing.spread(ring: ring, left: roomy.left, right: roomy.right) == .none)
        #expect(PenRing.ring(around: MarkRect(x: 0, y: 0, width: 0, height: 4)) == MarkRect(x: 0, y: 0, width: 0, height: 4))
    }

    @Test func aRingOnTheAOfHalfATSquaredIsRoundAndBothSidesMoveAside() {
        func half(_ x: Double, _ y: Double) -> Bool {
            let one = x >= 3.6 && x <= 4.8 && y >= 2 && y <= 9
            let bar = x >= 1.5 && x <= 8.5 && y >= 11 && y <= 12
            let two = x >= 2.5 && x <= 7 && y >= 14 && y <= 21 && (y <= 15 || y >= 20 || abs((x - 2.5) - (21 - y) * 0.7) < 0.8)
            return one || bar || two
        }
        func tSquared(_ x: Double, _ y: Double) -> Bool {
            let stem = x >= 24 && x <= 25.3 && y >= 9 && y <= 21
            let cross = x >= 22.8 && x <= 27 && y >= 12 && y <= 13
            let square = x >= 27.6 && x <= 30.4 && y >= 6 && y <= 11 && (y <= 7 || y >= 10 || x >= 29.4)
            return stem || cross || square
        }
        let others = Self.inkMask(width: 36, height: 26) { half($0, $1) || tSquared($0, $1) }
        let own = Self.inkMask(width: 36, height: 26, Self.roundA(atX: 15.5, y: 16.2))
        let spread = expectRoundRing(own: own, others: others, spreads: (true, true))
        #expect(VoiceCheckPlan.ringLine(frame: "highlight-1.png", symbol: "a", gap: 1.6) == "ring highlight-1.png a gap 1.60")
        #expect(VoiceCheckPlan.ringLine(
            frame: "highlight-1.png", symbol: "a", gap: 1.6, aspect: 1.1, encloses: true, spread: spread
        ) == String(format: "ring highlight-1.png a gap 1.60 aspect 1.10 encloses spread %.2f/%.2f", spread.left, spread.right))
    }

    @Test func theOrbSitsAboveTheStrokeAndStaysHomeWithReduceMotion() {
        let ring = MarkRect(x: 40, y: -3, width: 16, height: 26)
        let spot = VoiceCanvasPlan.perch(over: ring, viewWidth: 120)
        #expect(abs(spot.x + spot.width / 2 - 48) < 1e-9)
        #expect(spot.y + spot.height <= -3 - 2 + 1e-9)
        #expect(spot.y >= -VoiceMascot.perchBand)
        let low = VoiceCanvasPlan.perch(over: MarkRect(x: 40, y: 30, width: 16, height: 12), viewWidth: 120)
        #expect(low.y + low.height <= -2 + 1e-9)
        let edge = VoiceCanvasPlan.perch(over: MarkRect(x: 0, y: 2, width: 10, height: 20), viewWidth: 120)
        #expect(edge.x == 0)
        let right = VoiceCanvasPlan.perch(over: MarkRect(x: 110, y: 2, width: 10, height: 20), viewWidth: 120)
        #expect(right.x + right.width <= 120)

        let moving = VoiceMascot.frame(phase: .presenting, speaking: true, level: 0.5, focus: 1, drawingCount: 2, reduceMotion: false)
        let still = VoiceMascot.frame(phase: .presenting, speaking: true, level: 0.5, focus: 1, drawingCount: 2, reduceMotion: true)
        let resting = VoiceMascot.frame(phase: .presenting, speaking: true, level: 0.5, focus: nil, drawingCount: 2, reduceMotion: false)
        #expect(VoiceMascot.travels(moving))
        #expect(!VoiceMascot.travels(still))
        #expect(!VoiceMascot.travels(resting))
    }

    @Test func theCanvasDrawsTheFormulaOnceAndLightsWhatIsSaid() throws {
        let reply = try VoiceTutorReply.decode(from: newtonReply)
        let presented = VoiceCheckPlan.presentedFormula(drawing: reply.drawing, question: "", spoken: reply.spoken)
        #expect(presented == "F = ma")
        #expect(VoiceCanvasPlan.formulas(drawing: reply.drawing, presented: presented, started: []).isEmpty)
        #expect(VoiceCanvasPlan.formulas(drawing: reply.drawing, presented: presented, started: [0, 1]) == ["F = ma"])

        let marks = VoiceCanvasPlan.marks(
            on: "F = ma", drawing: reply.drawing, presented: presented, spoken: reply.spoken, active: [1], fontSize: 22
        )
        #expect(marks.count == 1)
        let atom = try #require(FormulaTerms.atomIndex(for: "a", in: "F = ma"))
        #expect(marks[0].stroke.kind == .circle)
        #expect(marks[0].stroke.atoms == [atom])
        #expect(VoiceCanvasPlan.perchMark(for: 1, in: marks) == marks[0])
        #expect(VoiceCanvasPlan.perchMark(for: 0, in: marks) == nil)
        #expect(VoiceCanvasPlan.drawsOnFormula(1, drawing: reply.drawing, presented: presented, spoken: reply.spoken, fontSize: 22))

        let ink = MarkRect(x: 40, y: 2, width: 9, height: 10)
        let ring = MarkRect(x: 41, y: 1, width: 8, height: 12)
        let measured = VoiceCanvasPlan.placement(
            of: marks[0].stroke, measured: { $0 == [atom] ? (ink, ring) : nil },
            estimate: FormulaTerms.bounds(in: "F = ma", fontSize: 22), viewWidth: 100, viewHeight: 30, scale: 2, fontSize: 22
        )
        #expect(measured == MarkRect(x: 82, y: 2, width: 16, height: 24))
        let bounds = FormulaTerms.bounds(in: "F = ma", fontSize: 22)
        let unmeasured = VoiceCanvasPlan.placement(
            of: marks[0].stroke, measured: { _ in nil }, estimate: bounds,
            viewWidth: bounds.width, viewHeight: bounds.height, scale: 1, fontSize: 22
        )
        #expect(unmeasured == nil, "a ring is drawn only round measured ink, never the LaTeX estimate")
        let tintOnly = VoiceCanvasPlan.placement(
            of: marks[0].stroke, measured: { $0 == [atom] ? (ink, nil) : nil }, estimate: bounds,
            viewWidth: bounds.width, viewHeight: bounds.height, scale: 1, fontSize: 22
        )
        #expect(tintOnly == nil)

        let cues = SpeechSync.schedule(spoken: reply.spoken, marks: reply.drawing.map(\.cueMark), alignment: nil)
        let spans = VoiceCanvasPlan.caption(cues: cues.filter { $0.index == 1 }, spoken: reply.spoken)
        #expect(spans.count == 2)
        #expect(spans.allSatisfy { $0.length == 1 && $0.index == 1 })
        #expect(VoiceCanvasPlan.tintedAtoms(marks) == [atom])
    }

    private let kinematics = "x(t) = x_{0} + v_{0} t + \\frac{1}{2} a t^{2}"

    private var twoMarksOnAReply: String {
        """
        {"spoken":"Na equação da tua página, [[0]]o a é a aceleração. O [[1]]a diz quanto a velocidade muda, e esse mesmo a fica constante. Se o [[2]]a dobra, a curva sobe mais depressa. Quando o a é zero, a velocidade não muda.","drawing":[
          {"op":"formula","term":null,"latex":"\(kinematics.replacingOccurrences(of: "\\", with: "\\\\"))","segment":0,"anchor":null,"point":null},
          {"op":"circle","term":"a","segment":null,"anchor":null,"point":null},
          {"op":"highlight","term":"a","segment":null,"anchor":null,"point":null}
        ]}
        """
    }

    @Test func eachSpokenMentionLightsOneMarkInTheOrderTheyAreSaid() throws {
        let reply = try VoiceTutorReply.decode(from: twoMarksOnAReply)
        let spoken = reply.spoken as NSString
        let first = try #require(reply.drawing[1].mentionUTF16)
        let second = try #require(reply.drawing[2].mentionUTF16)
        let same = spoken.range(of: "esse mesmo a").location + "esse mesmo ".count
        let last = spoken.range(of: "Quando o a").location + "Quando o ".count
        #expect(reply.drawing[1].mentionsUTF16 == [first, same])
        #expect(reply.drawing[2].mentionsUTF16 == [second, last])
        #expect(reply.drawing[0].mentionsUTF16 == [reply.drawing[0].mentionUTF16].compactMap { $0 })

        let cues = SpeechSync.schedule(spoken: reply.spoken, marks: reply.drawing.map(\.cueMark), alignment: nil)
        #expect(Set(cues.map(\.startUTF16)).count == cues.count)
        #expect(cues.filter { $0.startUTF16 == last }.map(\.index) == [2])
        #expect(cues.filter { $0.startUTF16 == same }.map(\.index) == [1])
        func lit(through unit: Int) -> [Int] {
            SpeechSync.activeCues(
                cues: cues, fraction: 0, duration: 0, spokenLength: spoken.length, throughUTF16: unit
            ).map(\.index)
        }
        #expect(lit(through: last + 1) == [2])
        #expect(lit(through: same + 1) == [1])

        let owned = SpeechMarkers.repeats(
            symbols: [1: ["a"], 2: ["a"]], mentions: [1: [first], 2: [second]], in: reply.spoken
        )
        #expect(owned == [1: [same], 2: [last]])
        let swapped = SpeechMarkers.repeats(
            symbols: [2: ["a"], 1: ["a"]], mentions: [2: [first], 1: [second]], in: reply.spoken
        )
        #expect(swapped == [2: [same], 1: [last]])
    }

    @Test func aMarkerOnAnArticleUnderlinesTheWholeFormula() throws {
        let reply = try VoiceTutorReply.decode(from: twoMarksOnAReply)
        let spoken = reply.spoken as NSString
        let mark = reply.drawing[0]
        #expect(mark.mentioned == "o")
        let bounds = FormulaTerms.bounds(in: kinematics, fontSize: 22)

        let commands = [
            mark,
            {
                var phrase = VoiceDrawingCommand.highlight(term: "equação da tua página", anchor: nil)
                phrase.mentionUTF16 = mark.mentionUTF16
                phrase.mentioned = mark.mentioned
                return phrase
            }(),
            {
                var word = VoiceDrawingCommand.highlight(term: "aceleração", anchor: "o a")
                word.mentionUTF16 = mark.mentionUTF16
                word.mentioned = mark.mentioned
                return word
            }(),
        ]
        for command in commands {
            let strokes = SpeechMarkLayout.strokes(for: command, latex: kinematics, text: reply.spoken, fontSize: 22)
            #expect(strokes.count == 1)
            let stroke = try #require(strokes.first)
            #expect(stroke.kind == .underline)
            #expect(stroke.onFormula)
            #expect(stroke.atoms.isEmpty)
            #expect(abs(stroke.rect.width - bounds.width) < 0.01)
        }

        let cues = SpeechSync.schedule(spoken: reply.spoken, marks: reply.drawing.map(\.cueMark), alignment: nil)
        let cue = try #require(cues.first { $0.index == 0 })
        #expect(spoken.substring(with: NSRange(location: cue.startUTF16, length: cue.endUTF16 - cue.startUTF16)) == "o a")
        let span = try #require(VoiceCanvasPlan.caption(cues: [cue], spoken: reply.spoken).first)
        #expect(spoken.substring(with: NSRange(location: span.location, length: span.length)) == "o a")

        let presented = VoiceCheckPlan.presentedFormula(drawing: reply.drawing, question: "", spoken: reply.spoken)
        #expect(presented == kinematics)
        #expect(VoiceCanvasPlan.drawsOnFormula(0, drawing: reply.drawing, presented: presented, spoken: reply.spoken, fontSize: 22))
        let marks = VoiceCanvasPlan.marks(
            on: kinematics, drawing: reply.drawing, presented: presented, spoken: reply.spoken, active: [0], fontSize: 22
        )
        #expect(marks.map(\.stroke.kind) == [.underline])
        #expect(VoiceCanvasPlan.tintedAtoms(marks).isEmpty)
        let symbol = try #require(reply.drawing[1].mentionUTF16)
        #expect(SpeechSync.mentionRange(at: symbol, in: reply.spoken).length == 1)
    }

    @Test func eachThingCarriesOneHighlightStyle() throws {
        let commands: [VoiceDrawingCommand] = [
            .highlight(term: "a", anchor: nil),
            .circle(term: "a"),
            .highlight(term: "ma"),
            .highlight(term: "força é igual", anchor: "força é igual"),
            .highlight(term: "", segment: 0),
            .arrow(from: "F", to: "a", anchor: "força"),
            VoiceDrawingCommand(kind: .formula(latex: "F = ma"), segment: 0),
        ]
        for command in commands {
            for stroke in SpeechMarkLayout.strokes(for: command, latex: "F = ma", text: "a força", fontSize: 22)
            where stroke.onFormula {
                if stroke.kind == .underline { #expect(stroke.atoms.isEmpty, "\(command.kind) underlines a single glyph") }
                if stroke.atoms.count == 1 { #expect(stroke.kind != .underline) }
            }
        }

        let drawing: [VoiceDrawingCommand] = [
            .highlight(term: "", segment: 0),
            .circle(term: "a"),
            .arrow(from: "F", to: "a", anchor: "força"),
        ]
        let marks = VoiceCanvasPlan.marks(
            on: "F = ma", drawing: drawing, presented: "F = ma", spoken: "a força", active: [0, 1, 2], fontSize: 22
        )
        let rings = Set(marks.filter { $0.stroke.kind == .circle }.flatMap(\.stroke.atoms))
        let underlined = Set(marks.filter { $0.stroke.kind == .underline }.flatMap(\.stroke.atoms))
        let tinted = VoiceCanvasPlan.tintedAtoms(marks)
        #expect(!tinted.isEmpty)
        #expect(Set(tinted) == rings)
        #expect(underlined.isEmpty)
        #expect(marks.contains { $0.stroke.kind == .underline && $0.stroke.atoms.isEmpty })
        #expect(Set(tinted).count == tinted.count)
    }

    @Test func aSecondFormulaAndTheLatestPlotEachAppearOnce() {
        let drawing: [VoiceDrawingCommand] = [
            VoiceDrawingCommand(kind: .formula(latex: "F = ma"), segment: 0),
            VoiceDrawingCommand(kind: .plot(expression: "2*t", variable: "t", xMin: 0, xMax: 5), segment: 0, point: 2),
            VoiceDrawingCommand(kind: .formula(latex: "v = at"), segment: 1),
            VoiceDrawingCommand(kind: .plot(expression: "t^2", variable: "t", xMin: 0, xMax: 5), segment: 1),
        ]
        let presented = VoiceCheckPlan.presentedFormula(drawing: drawing, question: "", spoken: "")
        #expect(VoiceCanvasPlan.formulas(drawing: drawing, presented: presented, started: [0, 1]) == ["F = ma"])
        #expect(VoiceCanvasPlan.formulas(drawing: drawing, presented: presented, started: [0, 1, 2]) == ["F = ma", "v = at"])
        #expect(VoiceCanvasPlan.plot(drawing: drawing, started: [0]) == nil)
        #expect(VoiceCanvasPlan.plot(drawing: drawing, started: [0, 1]) == 1)
        #expect(VoiceCanvasPlan.plot(drawing: drawing, started: [0, 1, 2, 3]) == 3)
        #expect(VoiceCanvasPlan.target(of: drawing[2], presented: presented) == "v = at")
        #expect(VoiceCanvasPlan.target(of: drawing[1], presented: presented) == "F = ma")

        let arrow = [VoiceDrawingCommand.arrow(from: "F", to: "a", anchor: "força")]
        let marks = VoiceCanvasPlan.marks(on: "F = ma", drawing: arrow, presented: "F = ma", spoken: "a força", active: [0], fontSize: 22)
        #expect(marks.map(\.stroke.kind) == [.circle, .arrow, .circle])
        #expect(VoiceCanvasPlan.perchMark(for: 0, in: marks)?.stroke.kind == .arrow)
        #expect(Set(marks.map(\.key)).count == 3)
    }

    @Test func aReplyOfASymbolOrTwoIsAskedAgainAndNeverSpoken() async throws {
        let bare = try VoiceTutorReply.decode(from: #"{"spoken":"x","drawing":[]}"#)
        #expect(bare.isDegenerate)
        #expect(VoiceTutorReply.isDegenerate("Delta t."))
        #expect(VoiceTutorReply.isDegenerate("v = x / t"))
        #expect(!VoiceTutorReply.isDegenerate("O delta t é o tempo."))

        let wrapped = try VoiceTutorReply.decode(from: #"""
        {"spoken":"\\text{O } [[0]]\\Delta t \\text{ é o intervalo de tempo entre as duas posições.}","drawing":[
          {"op":"circle","term":"Δt","segment":null,"anchor":null,"point":null}
        ]}
        """#)
        #expect(wrapped.spoken == "O Delta t é o intervalo de tempo entre as duas posições.")
        #expect(!wrapped.isDegenerate)
        #expect(wrapped.markerCount == 1)
        #expect(SpokenText.sanitize(#"\textbf{Repara} no $\Delta x$ e no \mathrm{tempo}."#) == "Repara no e no tempo.")
        #expect(SpokenText.sanitize("\\(x = x_0 + v_0 t\\) metres") == "metres")
        #expect(SpokenText.sanitize("\\sqrt{\\frac{1}{2}}") == "")

        let replies = [
            #"{"spoken":"x","drawing":[]}"#,
            #"{"spoken":"O delta t é o tempo que passa entre as duas medições.","drawing":[]}"#,
        ]
        var asked: [Int] = []
        let retried = try await VoiceTutorReply.fetch { attempt in
            asked.append(attempt)
            return replies[attempt]
        }
        #expect(asked == [0, 1])
        #expect(retried.spoken.hasPrefix("O delta t"))

        var calls = 0
        await #expect(throws: VoiceTutorDecodeError.degenerate("x")) {
            _ = try await VoiceTutorReply.fetch { _ in
                calls += 1
                return replies[0]
            }
        }
        #expect(calls == 2)
        let first = try await VoiceTutorReply.fetch { _ in replies[1] }
        #expect(!first.isDegenerate)
    }

    @Test func greekLettersAndSingleSymbolsAreRingedOnTheirOwnGlyph() throws {
        let angular = "\\omega = \\frac{2\\pi}{T}"
        let atoms = FormulaTerms.atoms(in: angular)
        let omega = try #require(FormulaTerms.atomIndex(for: "ω", in: angular))
        #expect(atoms[omega].base == "omega" || atoms[omega].base == "\\omega")
        #expect(FormulaTerms.atomIndex(for: "omega", in: angular) == omega)
        let pi = try #require(FormulaTerms.atomIndex(for: "π", in: angular))
        #expect(pi != omega)
        #expect(FormulaTerms.atomIndex(for: "T", in: angular) != nil)
        #expect(FormulaTerms.atomIndex(for: "Δ", in: "v = \\frac{\\Delta x}{\\Delta t}") != nil)
        #expect(FormulaTerms.atomIndex(for: "θ", in: "s = r \\theta") != nil)
        #expect(VoiceCheckPlan.writtenEquations(in: "o que é Δt em v = Δx/Δt") == ["v = \\Delta x/\\Delta t"])
        #expect(VoiceCheckPlan.writtenEquations(in: "e em ω = 2π/T") == ["\\omega = 2 \\pi /T"])
        #expect(VoiceCheckPlan.writtenEquations(in: "o y em d = √(x² + y²)") == ["d = \\sqrt{x^{2} + y^{2}}"])
        let written = "v = \\Delta x/\\Delta t"
        #expect(FormulaTerms.atomIndex(for: "Δt", in: written) == nil, "Δt is two glyphs")
        #expect(FormulaTerms.atomIndex(for: "Δ", in: written) != nil)
        let radical = FormulaTerms.atoms(in: "d = \\sqrt{x^{2} + y^{2}}").map(\.base)
        #expect(radical == ["d", "x", "y"])
        let deltas = "\\delta E = \\Delta x"
        let small = FormulaTerms.atomIndex(for: "δ", in: deltas)
        let large = FormulaTerms.atomIndex(for: "Δ", in: deltas)
        #expect(small != nil && large != nil && small != large)

        let reply = try VoiceTutorReply.decode(from: """
        {"spoken":"O [[0]]ω é a velocidade angular, e o [[1]]π vem da volta completa.","drawing":[
          {"op":"circle","term":"ω","segment":null,"anchor":null,"point":null},
          {"op":"circle","term":"π","segment":null,"anchor":null,"point":null}
        ]}
        """)
        for (index, atom) in [(0, omega), (1, pi)] {
            let strokes = SpeechMarkLayout.strokes(for: reply.drawing[index], latex: angular, text: reply.spoken)
            #expect(strokes.count == 1)
            #expect(strokes.first?.kind == .circle)
            #expect(strokes.first?.atoms == [atom])
        }
    }

    @Test func aGreekLetterSaidByNameIsRingedOnItsGlyph() throws {
        let angular = "\\omega = \\frac{2\\pi}{T}"
        let omega = try #require(FormulaTerms.atomIndex(for: "ω", in: angular))
        #expect(FormulaTerms.greekName(of: "ómega") == "omega")
        #expect(FormulaTerms.greekName(of: "Ómega") == "omega")
        #expect(FormulaTerms.greekName(of: "teta") == "theta")
        #expect(FormulaTerms.greekName(of: "massa") == nil)
        #expect(FormulaTerms.atomIndex(for: "ómega", in: angular) == omega)
        #expect(FormulaTerms.atomIndex(for: "ómega", in: "ω = 2π/T") == 0, "the page writes ω itself")
        let reply = try VoiceTutorReply.decode(from: """
        {"spoken":"O [[0]]ómega diz quantas voltas por segundo, e o [[0]]ómega cresce quando T diminui.","drawing":[
          {"op":"highlight","term":"ω","segment":null,"anchor":null,"point":null}
        ]}
        """)
        let strokes = SpeechMarkLayout.strokes(for: reply.drawing[0], latex: angular, text: reply.spoken)
        #expect(strokes.map(\.kind) == [.circle])
        #expect(strokes.first?.atoms == [omega], "ómega is the ω glyph, not the whole formula")
        let cues = SpeechSync.schedule(spoken: reply.spoken, drawing: reply.drawing, alignment: nil)
        #expect(cues.count == 2 && cues.allSatisfy { $0.index == 0 })
    }

    @Test func aSymbolOfTwoGlyphsIsRingedWholeWhereItIsWritten() throws {
        let velocity = "v = \\frac{\\Delta x}{\\Delta t}"
        let atoms = FormulaTerms.atoms(in: velocity)
        #expect(atoms.map(\.base) == ["v", "Delta", "x", "Delta", "t"])
        #expect(FormulaTerms.symbolAtoms(for: "Δt", in: velocity) == [3, 4], "the denominator, not the Δ of Δx")
        #expect(FormulaTerms.symbolAtoms(for: "Δx", in: velocity) == [1, 2])
        #expect(FormulaTerms.symbolAtoms(for: "\\Delta t", in: velocity) == [3, 4])
        #expect(FormulaTerms.symbolAtoms(for: "t", in: velocity) == [4])
        #expect(FormulaTerms.symbolAtoms(for: "Δy", in: velocity) == nil)
        let reply = try VoiceTutorReply.decode(from: """
        {"spoken":"O [[0]]delta t é o tempo que passa, e [[1]]Δt fica em baixo.","drawing":[
          {"op":"highlight","term":"Δt","segment":null,"anchor":null,"point":null},
          {"op":"circle","term":"Δt","segment":null,"anchor":null,"point":null}
        ]}
        """)
        for command in reply.drawing {
            let strokes = SpeechMarkLayout.strokes(for: command, latex: velocity, text: reply.spoken)
            #expect(strokes.map(\.kind) == [.circle], "\(command.mentioned ?? "")")
            #expect(strokes.first?.atoms == [3, 4], "\(command.mentioned ?? ""): both glyphs of the denominator Δt")
        }
        let unsaid = SpeechMarkLayout.strokes(for: .circle(term: "Δt"), latex: velocity, text: "")
        #expect(unsaid.first?.atoms == [3, 4])
        let product = SpeechMarkLayout.strokes(for: .circle(term: "ma"), latex: "F = ma", text: "")
        #expect(product.first?.atoms == [2], "a product of plain letters still rings its last letter")

        let marks = [
            VoiceCanvasPlan.Mark(index: 0, part: 0, stroke: SpeechMarkLayout.Stroke(
                kind: .circle, rect: MarkRect(x: 0, y: 0, width: 1, height: 1), onFormula: true, atoms: [3, 4]
            )),
        ]
        #expect(VoiceCanvasPlan.ringedSymbols(marks) == [[3, 4]])
        #expect(VoiceCanvasPlan.tintedAtoms(marks) == [3, 4])
        let ring = MarkRect(x: 10, y: 20, width: 12, height: 10)
        let placed = VoiceCanvasPlan.placement(
            of: marks[0].stroke, measured: { $0 == [3, 4] ? (ring, ring) : nil },
            estimate: FormulaTerms.bounds(in: velocity), viewWidth: 100, viewHeight: 40, scale: 1, fontSize: 22
        )
        #expect(placed == ring, "the ring is the one measured round both glyphs")
        let spoken = "O delta t é o intervalo de tempo."
        let start = (spoken as NSString).range(of: "delta").location
        let range = SpeechSync.mentionRange(at: start, in: spoken, term: "Δt")
        #expect((spoken as NSString).substring(with: range) == "delta t")
    }

    @Test func onlyAMarkerLightsAMark() throws {
        let reply = try VoiceTutorReply.decode(from: """
        {"spoken":"Na tua página está a fórmula da força. Na fórmula, o [[1]]a é a aceleração.","drawing":[
          {"op":"formula","term":null,"from":null,"to":null,"latex":"F = ma","expression":null,"variable":null,"xMin":null,"xMax":null,"segment":0,"anchor":"Na tua página","point":null},
          {"op":"circle","term":"a","segment":1,"anchor":"Na fórmula","point":null},
          {"op":"highlight","term":"F","segment":0,"anchor":null,"point":null}
        ]}
        """)
        #expect(reply.drawing.count == 3)
        let cues = SpeechSync.schedule(spoken: reply.spoken, drawing: reply.drawing, alignment: nil)
        #expect(cues.map(\.index) == [1], "segment 0 and the anchors light nothing on their own")
        let at = (reply.spoken as NSString).range(of: "a é").location
        #expect(cues.first?.startUTF16 == at)
        let unmarked = SpeechSync.schedule(spoken: reply.spoken, drawing: [reply.drawing[0], reply.drawing[2]], alignment: nil)
        #expect(unmarked.isEmpty)
    }

    @Test func onlyACueOnTheSymbolItselfRingsIt() throws {
        let position = VoiceDrawingCommand.circle(term: "x", anchor: "position")
        let strokes = SpeechMarkLayout.strokes(for: position, latex: kinematics, text: "The position changes.")
        #expect(!strokes.contains { $0.kind == .circle && $0.onFormula }, "a plain word rang \(strokes)")

        let named = try VoiceTutorReply.decode(from: """
        {"spoken":"A [[0]]posição muda com o tempo.","drawing":[
          {"op":"circle","term":"x","segment":null,"anchor":null,"point":null}
        ]}
        """)
        let underline = SpeechMarkLayout.strokes(for: named.drawing[0], latex: kinematics, text: named.spoken)
        #expect(underline.map(\.kind) == [.underline])
        #expect(underline.allSatisfy { $0.onFormula && $0.atoms.isEmpty })

        let symbol = VoiceDrawingCommand.circle(term: "x", anchor: "x muda")
        let ring = SpeechMarkLayout.strokes(for: symbol, latex: kinematics, text: "O x muda.")
        #expect(ring.first?.kind == .circle)
        #expect(ring.first?.atoms.count == 1)
    }

    @Test func omegaRingSpreadsLeftAwayFromEquals() throws {
        func omega(_ x: Double, _ y: Double) -> Bool {
            let dx = (x - 6) / 3.5, dy = (y - 14) / 3.5
            let r = dx * dx + dy * dy
            return r <= 1 && r >= 0.35
        }
        func equals(_ x: Double, _ y: Double) -> Bool {
            (x >= 9.6 && x <= 10.6 && y >= 12.5 && y <= 15.5) || (x >= 10.6 && x <= 11.8 && y >= 13.2 && y <= 14.8)
        }
        func twoPi(_ x: Double, _ y: Double) -> Bool { x >= 14 && x <= 28 && y >= 11.5 && y <= 16.5 }
        let others = Self.inkMask(width: 36, height: 28) { equals($0, $1) || twoPi($0, $1) }
        let own = Self.inkMask(width: 36, height: 28, omega)
        let glyph = Self.box(of: own)
        var parts = PenRing.split(others, own: own, around: glyph)
        parts = PenRing.peelThinMiddle(parts, around: glyph)
        let equalsMask = Self.inkMask(width: 36, height: 28, equals)
        #expect(zip(equalsMask.bits, parts.right.bits).contains { $0.0 && $0.1 }, "the = is peeled onto the right")
        #expect(!zip(equalsMask.bits, parts.middle.bits).contains { $0.0 && $0.1 })
        let ring = PenRing.ring(around: glyph, own: own)
        let fixed = InkMask(
            width: own.width, height: own.height, scale: own.scale,
            bits: zip(own.bits, parts.middle.bits).map { $0 || $1 }
        )
        var spread = PenRing.spread(
            ring: ring, left: parts.left, right: parts.right, fixed: fixed, clearance: PenRing.ringGap
        )
        spread = PenRing.refineSpread(
            ring: ring, left: parts.left, middle: parts.middle, right: parts.right, fixed: fixed, spread: spread,
            minimumClearance: PenRing.ringGap
        )
        let placed = PenRing.nudgeRing(
            ring: ring, left: parts.left, middle: parts.middle, right: parts.right, fixed: fixed, spread: spread,
            minimumClearance: PenRing.ringGap
        )
        #expect(placed.spread.right > 0.5, "the = moves right with the ring, spread \(placed.spread.right)")
        #expect(placed.clear >= PenRing.ringGap, "the ring is \(placed.clear) pt from all ink")
        let stored = MarkRect(x: placed.ring.x, y: ring.y, width: ring.width, height: ring.height)
        let drawn = MarkRect(x: stored.x, y: stored.y, width: stored.width, height: stored.height)
        let toEquals = PenRing.gap(of: drawn, to: equalsMask, offsetX: placed.spread.right)
        #expect(toEquals >= PenRing.ringGap, "the stroked ring clears the = by \(toEquals) pt")
        #expect(placed.ring.x != ring.x || placed.spread.right > 0, "the ring nudges or spreads away from the =")
    }

    @Test func liftedGlyphRingCountsPlusOnTheLeft() throws {
        func plus(_ x: Double, _ y: Double) -> Bool {
            (x >= 8.5 && x <= 9.8 && y >= 13 && y <= 16.5) || (x >= 7 && x <= 10.5 && y >= 14.3 && y <= 15.2)
        }
        func glyph(_ x: Double, _ y: Double) -> Bool { x >= 22 && x <= 26 && y >= 14.5 && y <= 22 }
        let others = Self.inkMask(width: 36, height: 34, plus)
        let own = Self.inkMask(width: 36, height: 34, glyph)
        let box = Self.box(of: own)
        var parts = PenRing.peelThinMiddle(PenRing.split(others, own: own, around: box), around: box)
        let ring = PenRing.ring(around: box, own: own)
        let drawn = ring
        let fixed = InkMask(
            width: own.width, height: own.height, scale: own.scale,
            bits: zip(own.bits, parts.middle.bits).map { $0 || $1 }
        )
        var spread = PenRing.spread(
            ring: drawn, left: parts.left, right: parts.right, fixed: fixed, clearance: PenRing.ringGap
        )
        spread = PenRing.refineSpread(
            ring: drawn, left: parts.left, middle: parts.middle, right: parts.right, fixed: fixed, spread: spread,
            minimumClearance: PenRing.ringGap
        )
        let placed = PenRing.nudgeRing(
            ring: drawn, left: parts.left, middle: parts.middle, right: parts.right, fixed: fixed, spread: spread,
            minimumClearance: PenRing.ringGap
        )
        let plusMask = Self.inkMask(width: 36, height: 34, plus)
        #expect(zip(plusMask.bits, parts.left.bits).contains { $0.0 && $0.1 }, "the + is peeled onto the left")
        let gap = PenRing.gap(of: placed.ring, left: parts.left, middle: parts.middle, right: parts.right, spread: placed.spread)
        #expect(gap >= PenRing.ringGap && gap < 20, "the + counts in the gap, \(gap) pt with spread \(placed.spread.left)/\(placed.spread.right)")
    }

    @Test func aFractionBarHoldsTheGlyphsOverAndUnderIt() throws {
        func omega(_ x: Double, _ y: Double) -> Bool {
            let dx = (x - 4) / 3, dy = (y - 13) / 3
            let r = dx * dx + dy * dy
            return r <= 1 && r >= 0.4
        }
        func equals(_ x: Double, _ y: Double) -> Bool {
            x >= 10 && x <= 15 && ((y >= 11.5 && y <= 12.3) || (y >= 14 && y <= 14.8))
        }
        func bar(_ x: Double, _ y: Double) -> Bool { x >= 18 && x <= 32 && y >= 12 && y <= 12.8 }
        func twoPi(_ x: Double, _ y: Double) -> Bool { x >= 20 && x <= 30 && y >= 3 && y <= 10 && Int(x) % 3 != 0 }
        let others = Self.inkMask(width: 36, height: 34) { omega($0, $1) || equals($0, $1) || bar($0, $1) || twoPi($0, $1) }
        let own = Self.inkMask(width: 36, height: 34) { x, y in x >= 22 && x <= 28 && y >= 14.4 && y <= 22 && (y <= 15.4 || abs(x - 25) < 0.7) }
        let glyph = Self.box(of: own)
        let parts = PenRing.split(others, own: own, around: glyph)
        let barMask = Self.inkMask(width: 36, height: 34, bar)
        let numerator = Self.inkMask(width: 36, height: 34, twoPi)
        let left = Self.inkMask(width: 36, height: 34) { omega($0, $1) || equals($0, $1) }
        #expect(zip(barMask.bits, parts.middle.bits).allSatisfy { !$0 || $1 }, "the bar stays")
        #expect(zip(numerator.bits, parts.middle.bits).allSatisfy { !$0 || $1 }, "the numerator stays on its bar")
        #expect(zip(left.bits, parts.left.bits).allSatisfy { !$0 || $1 }, "ω = moves left")
        #expect(!parts.right.bits.contains(true))

        let ring = PenRing.ring(around: glyph, own: own)
        let fixed = InkMask(
            width: own.width, height: own.height, scale: own.scale,
            bits: zip(own.bits, parts.middle.bits).map { $0 || $1 }
        )
        let spread = PenRing.spread(ring: ring, left: parts.left, right: parts.right, fixed: fixed)
        let gap = PenRing.gap(of: ring, left: parts.left, middle: parts.middle, right: parts.right, spread: spread)
        #expect(gap < PenRing.glyphGap, "the bar is too close for a ring where the T stands")
        let lifted = try #require(PenRing.lift(ring: ring, own: own, parts: parts), "the T moves down off the bar")
        #expect(lifted.lift > 0 && lifted.lift <= PenRing.maximumLift, "lift \(lifted.lift)")
        let loweredRing = MarkRect(x: ring.x, y: ring.y + lifted.lift, width: ring.width, height: ring.height)
        let band = PenRing.liftMiddleBand(ring: loweredRing, middle: parts.middle)
        let clear = PenRing.gap(
            of: loweredRing, left: parts.left, middle: parts.middle, right: parts.right, spread: lifted.spread,
            middleBand: band
        )
        #expect(clear >= PenRing.ringGap, "the lowered ring is \(clear) pt from other ink")
        let lowered = PenRing.shifted(own, rows: Int((lifted.lift * own.scale).rounded()))
        #expect(PenRing.encloses(loweredRing, ink: lowered, margin: 1))
        #expect(PenRing.inkGap(own, offsetY: lifted.lift, to: others, upTo: 3) >= PenRing.inkGap(own, to: others, upTo: 3))
        let shorter = PenRing.lift(ring: ring, own: own, parts: parts, limit: lifted.lift - 1 / own.scale)
        #expect(shorter == nil, "the least lift that clears the bar")
        let boxed = Self.inkMask(width: 36, height: 34) { x, y in bar(x, y) || (x >= 18 && x <= 32 && y >= 30 && y <= 30.8) }
        let walled = PenRing.split(boxed, own: own, around: glyph)
        #expect(PenRing.lift(ring: ring, own: own, parts: walled) == nil, "a bar on both sides leaves no room, so only the tint")
        #expect(VoiceCheckPlan.ringLine(
            frame: "circle-1.png", symbol: "T", gap: gap, aspect: 1.1, encloses: true, spread: PenRing.Spread.none, ringed: false
        ).hasSuffix(" tint only"))
        #expect(VoiceCheckPlan.ringLine(
            frame: "x4.png", symbol: "y", gap: -PenRing.lineWidth / 2, spread: PenRing.Spread.none, ringed: false, nearest: "middle"
        ) == "ring x4.png y gap crosses at middle spread 0.00/0.00 tint only")
        #expect(VoiceCheckPlan.unmeasuredRingLine(frame: "circle-1.png", symbol: "y", reason: "no such atom")
            == "ring circle-1.png y unmeasured, no ring: no such atom")
    }
}
