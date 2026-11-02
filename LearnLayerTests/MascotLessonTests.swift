//
//  MascotLessonTests.swift
//  LearnLayerTests
//

import AppKit
import Foundation
import Testing
@testable import LearnLayer

/// The mascot's lesson: what the app accepts from the model, where marks land on the question,
/// how it is played, and that one tap is one call. No network.
@Suite(.serialized) @MainActor
struct MascotLessonTests {
    // MARK: Decoding and guards

    private let reply = """
        Here you go:
        {"beats":[
          {"kind":"wrong","say":"Quase toda a gente pensa que a corrente se divide ao meio.","show":[{"op":"crossOut","option":"C","quote":null,"box":null,"note":null},{"op":"zoom","option":"C","quote":null,"box":null,"note":null}],"calc":null,"check":null},
          {"kind":"explain","say":"Imagina dois canos lado a lado.","show":[{"op":"wiggle","option":null,"quote":"12 V","box":null,"note":null}],"calc":null,"check":null},
          {"kind":"play","say":"Com números pequenos fica claro.","show":[],"calc":{"line":"6 ÷ 2 = 4 A","fly":"12 V"},"check":null},
          {"kind":"play","say":"Agora com a fonte a doze volts.","show":[],"calc":{"line":"12 ÷ 3 = 4 A","fly":null},"check":null},
          {"kind":"check","say":"Antes de continuarmos, diz-me:","show":[],"calc":null,"check":{"ask":"Mais resistência dá mais corrente?","options":["Sim","Não"],"correct":1,"right":"Isso mesmo.","wrong":"Não, dá menos."}},
          {"kind":"explain","say":"Por isso a resposta é a B.","show":[{"op":"circle","option":"B","quote":null,"box":null,"note":null}],"calc":null,"check":null}
        ],
        "summary":{"say":"Mais resistência, menos corrente.","key":"menos corrente"}}
        """

    @Test func aLessonIsReadFromTheModelsReplyEvenWithWordsAroundIt() throws {
        let lesson = try MascotLesson.decode(from: reply)
        #expect(lesson.beats.count == 6)
        #expect(lesson.beats[0].show.map(\.op) == ["crossOut", "zoom"])
        #expect(lesson.summary?.key == "menos corrente")
        #expect(throws: (any Error).self) { try MascotLesson.decode(from: "no json here") }
        #expect(throws: (any Error).self) { try MascotLesson.decode(from: #"{"beats":[{"say":"  "}],"summary":null}"#) }
    }

    @Test func theAppDropsWhatItCannotDrawOrTrust() throws {
        let lesson = try MascotLesson.decode(from: reply).sanitized()
        // "wiggle" is not a verb the app draws.
        #expect(lesson.beats[1].show.isEmpty)
        // 6 ÷ 2 is not 4: the line is not shown. 12 ÷ 3 = 4 is.
        #expect(lesson.beats[2].calc == nil)
        #expect(lesson.beats[3].calc?.line == "12 ÷ 3 = 4 A")
        // Six beats: the check stays.
        #expect(lesson.beats[4].check?.options.count == 2)
    }

    @Test func aCheckIsOnlyForLongLessonsAndOnlyOne() throws {
        var lesson = try MascotLesson.decode(from: reply)
        lesson.beats.removeLast(2)
        #expect(lesson.sanitized().beats.allSatisfy { $0.check == nil })
        var twice = try MascotLesson.decode(from: reply)
        twice.beats.insert(twice.beats[4], at: 5)
        #expect(twice.sanitized().beats.compactMap(\.check).count == 1)
        var broken = try MascotLesson.decode(from: reply)
        broken.beats[4].check?.options = ["só uma"]
        let cleaned = broken.sanitized()
        #expect(cleaned.beats[4].check == nil && cleaned.beats[4].kind == "explain")
    }

    @Test func theClosingKeyMustBeInTheClosingSentence() {
        let lesson = MascotLesson(
            beats: [.init(say: "Olá.")], summary: .init(say: "A ideia é simples.", key: "outra coisa")
        ).sanitized()
        #expect(lesson.summary?.key == nil)
    }

    @Test func aBeatThatRetellsTheSolutionIsDropped() {
        let solution = ["Associamos as resistências em paralelo e calculamos a resistência equivalente total do circuito"]
        let retold = "Associamos as resistências em paralelo e calculamos a resistência equivalente do circuito"
        #expect(RepeatGuard.overlap(of: retold, with: solution) > RepeatGuard.limit)
        #expect(RepeatGuard.overlap(of: "Imagina dois canos lado a lado, a água escolhe o caminho mais fácil.", with: solution) < 0.3)
        let lesson = MascotLesson(beats: [
            .init(say: retold),
            .init(say: "Imagina dois canos lado a lado, a água escolhe o caminho mais fácil."),
            .init(say: "Se uma das resistências fosse zero, a corrente fugia toda por ali."),
            .init(say: "Por isso o total é sempre menor do que a mais pequena."),
        ]).sanitized(solutionTexts: solution)
        #expect(lesson.beats.count == 3)
        #expect(!lesson.beats.contains { $0.say == retold })
    }

    @Test func aCalculationIsCheckedBeforeItIsShown() {
        #expect(CalcCheck.isSound("6 ÷ 2 = 3 A"))
        #expect(CalcCheck.isSound("I = 12 / 4 = 3 A"))
        #expect(CalcCheck.isSound("2 × (3 + 1) = 8"))
        #expect(CalcCheck.isSound("1,5 + 1,5 = 3 kΩ"))
        #expect(!CalcCheck.isSound("6 ÷ 2 = 4 A"))
        #expect(!CalcCheck.isSound("2 + 2 = 5"))
        #expect(CalcCheck.isSound("R = 2 Ω"))
    }

    // MARK: Where marks land

    private func sample() -> QuestionTranscription {
        QuestionTranscription(blocks: [
            .init(type: "text", text: "Questão 1 - Uma fonte de 12 V alimenta duas resistências de 3 kΩ em paralelo. A corrente total é:"),
            .init(type: "text", text: "A. 2 mA"),
            .init(type: "text", text: "B. 8 mA"),
            .init(type: "text", text: "C. 1,5 mA"),
            .init(type: "text", text: "D. Nenhuma das anteriores"),
        ])
    }

    @Test func optionsAndQuotesAreFoundOnTheTypesetQuestion() throws {
        let rendered = try #require(RenderedQuestion.make(sample(), picture: nil, detected: [], width: 520, pictureWidth: 520))
        let geometry = LessonGeometry.make(rendered: rendered)
        #expect(geometry.optionLetters == ["A", "B", "C", "D"])
        let c = try #require(geometry.region(for: .init(op: "zoom", option: "C")))
        let b = try #require(geometry.region(for: .init(op: "zoom", option: "b")))
        let value = try #require(geometry.region(for: .init(op: "highlight", quote: "12 V")))
        // C is below B, and both are below the sentence holding the 12 V.
        #expect(c.minY > b.minY && b.minY > value.minY)
        #expect(c.minX >= 0 && c.maxX <= 1 && c.maxY <= 1)
        // A quote the question does not have is dropped, not guessed.
        #expect(geometry.region(for: .init(op: "highlight", quote: "50 ohm")) == nil)
        #expect(geometry.region(for: .init(op: "circle", option: "F")) == nil)
    }

    @Test func anOptionIsGrownDownToTheNextOne() {
        let lines: [String: CGRect] = [
            "x1": CGRect(x: 10, y: 10, width: 200, height: 20), "x2": CGRect(x: 10, y: 40, width: 200, height: 20),
            "x3": CGRect(x: 10, y: 100, width: 200, height: 20),
        ]
        let geometry = LessonGeometry(
            size: CGSize(width: 400, height: 200), text: "A. x1\nB. x2\nC. x3", quoteRects: { lines[$0].map { [$0] } ?? [] }
        )
        // B ends where its line ends, plus the 8 points before C starts at 100? No: the gap is too big to be B's own.
        let b = geometry.region(for: .init(op: "zoom", option: "B"))!
        #expect(abs(b.maxY * 200 - 60) < 0.01)
        let a = geometry.region(for: .init(op: "zoom", option: "A"))!
        #expect(abs(a.maxY * 200 - 38) < 0.01)
    }

    @Test func anOptionWhoseFormulaIsSpelledDifferentlyOnThePageIsFoundByItsLetter() {
        // The page's text for "x+3y−33=0" is "x  3 y  33  0": no quote of it is found, but its line is.
        let line = CGRect(x: 20, y: 60, width: 150, height: 18)
        let geometry = LessonGeometry(
            size: CGSize(width: 400, height: 200), text: "A. 3x−y−9=0\nB. x+3y−33=0", quoteRects: { _ in [] },
            optionLabelRects: { $0 == "B" ? [line] : [] }
        )
        let found = geometry.region(for: .init(op: "zoom", option: "B"))
        #expect(found != nil)
        #expect(geometry.region(for: .init(op: "zoom", option: "A")) == nil)
        #expect(abs((found?.minX ?? 0) * 400 - 20) < 0.01)
    }

    @Test func aBoxMustBeBelievable() {
        let geometry = LessonGeometry(size: CGSize(width: 400, height: 300), text: "", quoteRects: { _ in [] })
        let good = geometry.region(for: .init(op: "arrow", box: .init(x: 0.5, y: 0.2, w: 0.1, h: 0.1)))
        #expect(good != nil && abs(good!.minX - 0.5) < 1e-9 && abs(good!.width - 0.1) < 1e-9)
        #expect(geometry.region(for: .init(op: "arrow", box: .init(x: 0, y: 0, w: 1, h: 1))) == nil)
        #expect(geometry.region(for: .init(op: "arrow", box: .init(x: 0.2, y: 0.2, w: 0.001, h: 0.2))) == nil)
        #expect(geometry.region(for: .init(op: "arrow", box: .init(x: .nan, y: 0.2, w: 0.1, h: 0.2))) == nil)
        #expect(geometry.region(for: .init(op: "arrow", box: .init(x: 1.2, y: 0.2, w: 0.1, h: 0.2))) == nil)
    }

    @Test func aBoxOnEmptySpaceIsDroppedAndOneThatIsOffIsSnappedToTheInk() {
        // 10 × 10 cells; ink in cells x 2...3, y 2...3 only.
        var alpha = [UInt8](repeating: 0, count: 100)
        for y in 2...3 { for x in 2...3 { alpha[y * 10 + x] = 255 } }
        var geometry = LessonGeometry(size: CGSize(width: 100, height: 100), text: "", quoteRects: { _ in [] })
        geometry.ink = QuestionInkMap(width: 10, height: 10, alpha: alpha)
        // Far from any ink.
        #expect(geometry.region(for: .init(op: "zoom", box: .init(x: 0.6, y: 0.5, w: 0.2, h: 0.2))) == nil)
        // A wide box around the ink shrinks to it (plus a hair).
        let snapped = geometry.region(for: .init(op: "zoom", box: .init(x: 0.1, y: 0.1, w: 0.4, h: 0.4)))
        #expect(snapped != nil && snapped!.width < 0.25 && snapped!.minX > 0.1 && snapped!.minX < 0.2)
    }

    @Test func anEnlargedFormulaIsShownWholeButAFigureBoxIsNot() {
        // 20 × 10 cells; one line of ink in row 2, cells x 3...15, and a separate row 6 at x 3...5.
        var alpha = [UInt8](repeating: 0, count: 200)
        for x in 3...15 { alpha[2 * 20 + x] = 255 }
        for x in 3...5 { alpha[6 * 20 + x] = 255 }
        var geometry = LessonGeometry(size: CGSize(width: 200, height: 100), text: "", quoteRects: { _ in [] })
        geometry.ink = QuestionInkMap(width: 20, height: 10, alpha: alpha)
        let part = CGRect(x: 0.3, y: 0.2, width: 0.2, height: 0.1)
        let whole = geometry.lineAround(part)
        #expect(whole.minX < 0.17 && whole.maxX > 0.78 && abs(whole.minY - part.minY) < 1e-9 && abs(whole.height - part.height) < 1e-9)
        // Another line is not let in: the band is the box's own height.
        #expect(geometry.lineAround(CGRect(x: 0.1, y: 0.6, width: 0.2, height: 0.1)).maxX < 0.4)
        geometry.figureRects = [CGRect(x: 0, y: 0, width: 200, height: 40)]
        #expect(geometry.lineAround(part) == part)
    }

    @Test func theQuestionInkMapSeesTheQuestionsOwnPicture() throws {
        let image = NSImage(size: CGSize(width: 200, height: 100), flipped: false) { _ in
            NSColor.white.setFill()
            NSRect(x: 20, y: 10, width: 40, height: 20).fill()
            return true
        }
        let mask = try #require(QuestionInkMap(image))
        // y is from the top: the square is in the bottom third of the picture.
        #expect(mask.tightBounds(in: CGRect(x: 0, y: 0, width: 1, height: 0.5)) == nil)
        let found = try #require(mask.tightBounds(in: CGRect(x: 0, y: 0.5, width: 0.6, height: 0.5)))
        #expect(abs(found.minX - 0.1) < 0.02 && abs(found.width - 0.2) < 0.03)
    }

    @Test func aWordPrintedInAFigureIsFoundExactlyOrNotAtAll() {
        let geometry = LessonGeometry(
            size: CGSize(width: 400, height: 200), text: "", quoteRects: { _ in [] },
            figureLabels: [
                ("3", CGRect(x: 100, y: 50, width: 8, height: 12)), ("mA", CGRect(x: 110, y: 50, width: 16, height: 12)),
                ("1 k", CGRect(x: 200, y: 20, width: 20, height: 12)),
                ("2 k", CGRect(x: 30, y: 90, width: 20, height: 12)), ("2 k", CGRect(x: 250, y: 120, width: 20, height: 12)),
            ]
        )
        // Two neighbouring pieces on one line read as one word.
        let joined = geometry.region(for: .init(op: "zoom", label: "3 mA"))
        #expect(joined != nil && abs(joined!.minX - 0.25) < 1e-9 && joined!.width > 0.05)
        // The Ω is not in the figure's text; the model's "1 kΩ" still finds "1 k".
        #expect(geometry.region(for: .init(op: "circle", label: "1 kΩ")) != nil)
        // Two "2 k" in the figure: not guessed.
        #expect(geometry.region(for: .init(op: "circle", label: "2 kΩ")) == nil)
        #expect(geometry.region(for: .init(op: "circle", label: "9 V")) == nil)
    }

    @Test func aVectorFigureReportsWhereItsWordsAreDrawn() throws {
        let transcription = QuestionTranscription(blocks: [.init(type: "text", text: "Dado o circuito:")])
        let rendered = try #require(RenderedQuestion.make(transcription, picture: nil, detected: [], width: 400, pictureWidth: 400))
        // No figure, so no labels, and nothing breaks.
        #expect(rendered.figureLabels.isEmpty)
    }

    @Test func optionLinesAreOnlyAListWhenThereAreSeveral() {
        #expect(LessonGeometry.optionLines(in: "Texto.\nA. um\nB) dois\n(C) três").keys.sorted() == ["A", "B", "C"])
        #expect(LessonGeometry.optionLines(in: "a. única linha").isEmpty)
        let inline = LessonGeometry.optionLines(in: "Prova.\n(A) 6,5   (B) 2,4   (C) 0,41   (D) 0,15")
        #expect(inline == ["A": "6,5", "B": "2,4", "C": "0,41", "D": "0,15"])
        #expect(LessonGeometry.optionLines(in: "Ver (A) e depois (C) do texto").isEmpty)
        #expect(LessonGeometry.optionLines(in: "é\n(A)\n6,5 (B) 2,4 (C) 0,41 (D) 0,15")["B"] == "2,4")
    }

    @Test func anOptionTakesItsLetterInAndStaysOffItsNeighbour() {
        let lines: [String: CGRect] = [
            "x1": CGRect(x: 60, y: 10, width: 80, height: 16), "x2": CGRect(x: 60, y: 40, width: 80, height: 16),
            "x3": CGRect(x: 160, y: 40, width: 80, height: 16),
        ]
        let geometry = LessonGeometry(
            size: CGSize(width: 400, height: 200), text: "A. x1\nB. x2\nC. x3", quoteRects: { lines[$0].map { [$0] } ?? [] }
        )
        // A's letter lies about two lines and a half left of its words.
        let a = geometry.region(for: .init(op: "zoom", option: "A"))!
        #expect(abs(a.minX * 400 - 21.6) < 0.01 && abs(a.maxX * 400 - 140) < 0.01)
        // C sits right of B on the same row: its letter does not reach into B.
        let c = geometry.region(for: .init(op: "zoom", option: "C"))!
        #expect(c.minX * 400 >= 142 - 0.01)
    }

    @Test func aTallOptionIsGrownOnlyWhenItsInkReachesTheLineEdge() {
        let lines: [String: CGRect] = ["x1": CGRect(x: 10, y: 10, width: 100, height: 20), "x2": CGRect(x: 10, y: 44, width: 100, height: 20)]
        // Ink down to row 16 (y 32): past the 30 where the line ends, so the first option is taller than its line.
        var alpha = [UInt8](repeating: 0, count: 100 * 100)
        for row in 5..<17 { for column in 5..<55 { alpha[row * 100 + column] = 255 } }
        for row in 22..<32 { for column in 5..<55 { alpha[row * 100 + column] = 255 } }
        var geometry = LessonGeometry(
            size: CGSize(width: 200, height: 200), text: "A. x1\nB. x2", quoteRects: { lines[$0].map { [$0] } ?? [] }
        )
        geometry.ink = QuestionInkMap(width: 100, height: 100, alpha: alpha)
        let a = geometry.region(for: .init(op: "zoom", option: "A"))!
        #expect(a.maxY * 200 > 30.5)
    }

    @Test func aPlainOptionIsNotGrownIntoAnEmptyGap() {
        let lines: [String: CGRect] = ["x1": CGRect(x: 10, y: 10, width: 100, height: 20), "x2": CGRect(x: 10, y: 44, width: 100, height: 20)]
        // Ink only where the two lines are: 100 × 100 grid, rows 5–13 (words end at y 26, above the line edge) and 22–32 (the lines at 10–30 and 44–64 of a 200-high picture).
        var alpha = [UInt8](repeating: 0, count: 100 * 100)
        for row in 5..<13 { for column in 5..<55 { alpha[row * 100 + column] = 255 } }
        for row in 22..<32 { for column in 5..<55 { alpha[row * 100 + column] = 255 } }
        var geometry = LessonGeometry(
            size: CGSize(width: 200, height: 200), text: "A. x1\nB. x2", quoteRects: { lines[$0].map { [$0] } ?? [] }
        )
        geometry.ink = QuestionInkMap(width: 100, height: 100, alpha: alpha)
        let a = geometry.region(for: .init(op: "zoom", option: "A"))!
        #expect(abs(a.maxY * 200 - 30) < 0.01)
    }

    @Test func theLensGrowsTheThingAndStaysInsideTheQuestion() {
        let bounds = CGSize(width: 500, height: 300)
        let near = LessonLens.make(region: CGRect(x: 440, y: 250, width: 50, height: 20), in: bounds)
        #expect(near.scale >= 1 && near.scale <= 2.6)
        #expect(near.center.x + near.size.width / 2 <= bounds.width && near.center.y + near.size.height / 2 <= bounds.height)
        // A mark on the enlarged part follows it; one elsewhere stays.
        let inside = near.placed(CGRect(x: 445, y: 255, width: 20, height: 10))
        #expect(inside.width == 20 * near.scale)
        let elsewhere = CGRect(x: 10, y: 10, width: 20, height: 10)
        #expect(near.placed(elsewhere) == elsewhere)
    }

    @Test func theLensStandsInTheFreeRoomBesideTheQuestionWhenThereIsSome() {
        let bounds = CGSize(width: 500, height: 300)
        let room = CGRect(x: 528, y: 0, width: 420, height: 400)
        let region = CGRect(x: 20, y: 120, width: 60, height: 24)
        let side = LessonLens.make(region: region, in: bounds, room: room)
        #expect(side.detached)
        #expect(side.rect.minX >= room.minX && side.rect.maxX <= room.maxX && side.rect.minY >= room.minY && side.rect.maxY <= room.maxY)
        #expect(side.scale >= 1.6 && side.scale <= 4.5)
        // A short word is magnified enough to read in a question drawn small, but the lens stays a lens.
        let word = LessonLens.make(region: CGRect(x: 20, y: 120, width: 28, height: 14), in: bounds, room: room)
        #expect(word.scale >= 3 && word.scale <= 4.5 && word.size.width <= 320)
        // A mark on the part follows it into the lens, centred as the part is.
        let moved = side.placed(CGRect(x: 40, y: 124, width: 10, height: 10))
        #expect(moved.minX > room.minX)
        // No room, or a strip too narrow to read from: the lens stays over the question, inside it.
        let narrow = LessonLens.make(region: region, in: bounds, room: CGRect(x: 528, y: 0, width: 120, height: 400))
        #expect(!narrow.detached && narrow.center.x - narrow.size.width / 2 >= 0)
        #expect(!LessonLens.make(region: region, in: bounds, room: nil).detached)
    }

    @Test func theLensIsNeverCutAtTheWindowEdgeAndShowsTheCircuitAroundAFigureWord() {
        // Clamped: a lens whose centre is near the top-left corner moves in, with a margin.
        let stage = CGRect(x: -40, y: -10, width: 1000, height: 700)
        let corner = LessonLens(region: CGRect(x: 0, y: 0, width: 40, height: 14), scale: 2, center: CGPoint(x: -60, y: -20)).clamped(to: stage)
        #expect(corner.rect.minX >= stage.minX + 14 - 0.001 && corner.rect.minY >= stage.minY + 14 - 0.001)
        let far = LessonLens(region: CGRect(x: 0, y: 0, width: 40, height: 14), scale: 2, center: CGPoint(x: 2000, y: 2000)).clamped(to: stage)
        #expect(far.rect.maxX <= stage.maxX - 14 + 0.001 && far.rect.maxY <= stage.maxY - 14 + 0.001)
        // A word printed in a figure is enlarged with its neighbourhood, not alone; a wide part is left as it is.
        let geometry = LessonGeometry(size: CGSize(width: 400, height: 300), text: "", quoteRects: { _ in [] })
        let word = CGRect(x: 0.5, y: 0.5, width: 0.05, height: 0.04)
        let around = geometry.figureContext(word, namedAsLabel: true)
        #expect(around.width > word.width * 4 && around.contains(word))
        #expect(geometry.figureContext(word) == word)
        let wide = CGRect(x: 0.1, y: 0.1, width: 0.6, height: 0.1)
        #expect(geometry.figureContext(wide, namedAsLabel: true) == wide)
    }

    @Test func theLensRoomNeverTakesWhatThePanelOccupies() {
        let strip = CGRect(x: 0, y: 200, width: 500, height: 300)
        // An Answer box and the steps fill the left of the strip: the room is what is left of them.
        let answer = CGRect(x: 0, y: 190, width: 300, height: 130)
        let free = LessonLens.free(strip, avoiding: [answer])
        #expect(free != nil && !free!.intersects(answer))
        // The steps take the whole strip: there is no room, so no lens.
        #expect(LessonLens.free(strip, avoiding: [CGRect(x: -10, y: 190, width: 600, height: 400)]) == nil)
        #expect(LessonLens.free(strip, avoiding: []) == strip)
    }

    // MARK: The prompt

    @Test func thePromptForbidsRetellingAndNamesPortugalPortuguese() {
        let pt = MascotLessonPrompt.system(language: .pt)
        #expect(pt.contains("European Portuguese (pt-PT)"))
        #expect(pt.contains("TEACH THE WRITTEN SOLUTION, IN YOUR OWN WORDS") && pt.contains("\"step\""))
        #expect(pt.contains("physically exact"))
        #expect(MascotLesson.minimumBeats == 3)
        #expect(pt.contains("crossOut") && pt.contains("\"option\"") && pt.contains("\"quote\"") && pt.contains("\"box\""))
        let en = MascotLessonPrompt.system(language: .en)
        #expect(!en.contains("pt-PT") && !en.contains("você"))
        let user = MascotLessonPrompt.user(
            doubt: "porque não é a C?", question: "Q", options: ["A": "2 mA"], optionLetters: ["A", "B"], subject: "Circuitos",
            work: "Step 1: parallel", hasPicture: true
        )
        #expect(user.contains("porque não é a C?") && user.contains("ON THE STUDENT'S SCREEN") && user.contains("A: 2 mA"))
        let tap = MascotLessonPrompt.user(doubt: nil, question: "Q", options: [:], optionLetters: [], subject: nil, work: nil, hasPicture: false)
        #expect(tap.contains("Explica-me") && tap.contains("no written solution yet"))
        #expect(JSONSerialization.isValidJSONObject(MascotLessonPrompt.schema))
    }

    @Test func aSolvedWalkIsTaughtByTheStrongModelADoubtByTheCheapOneAndAnUnsolvedByItsRoute() {
        func request(work: String?, strong: Bool) -> LessonRequest {
            LessonRequest(
                doubt: nil, questionText: "q", optionLines: [:], optionLetters: [], subject: nil, work: work, solutionTexts: [],
                picture: nil, language: .pt, needsStrongModel: strong
            )
        }
        #expect(request(work: "steps", strong: false).modelID == AISettings.strongModel)
        var doubtful = request(work: "steps", strong: true)
        doubtful.doubt = "porquê?"
        #expect(doubtful.modelID == AISettings.defaultModel)
        #expect(request(work: nil, strong: true).modelID == AISettings.strongModel)
        #expect(request(work: nil, strong: false).modelID == AISettings.defaultModel)
        // The solution is part of what is taught: a new one is a new lesson; the route is not.
        #expect(request(work: "a", strong: false).key == request(work: "a", strong: true).key)
        #expect(request(work: "a", strong: false).key != request(work: "b", strong: false).key)
        var asked = request(work: "a", strong: false)
        asked.doubt = " Porque não é a C? "
        #expect(asked.key != request(work: "a", strong: false).key)
    }

    // MARK: Playing it

    private func playedLesson() throws -> MascotLesson {
        try MascotLesson.decode(from: reply).sanitized()
    }

    @Test func eachBeatShowsItsOwnMarksWhileItsWordsAreSaid() async throws {
        let rendered = try #require(RenderedQuestion.make(sample(), picture: nil, detected: [], width: 520, pictureWidth: 520))
        let geometry = LessonGeometry.make(rendered: rendered)
        let run = LessonRun()
        run.pace = 0.01
        var said: [(String, [String])] = []
        let lesson = try playedLesson()
        let checking = Task { @MainActor in
            while run.check == nil { try? await Task.sleep(for: .milliseconds(5)) }
            run.answerCheck(1)
        }
        await run.play(lesson, geometry: geometry, voiceIsOn: true, narrate: { text in
            said.append((text, run.marks.map(\.op)))
        }, prepare: { _ in })
        checking.cancel()
        // The first beat is said with option C struck out and enlarged.
        #expect(said[0].1 == ["crossOut", "zoom"])
        // Beat two's wiggle was dropped; beat three has no marks but a flying 12 V.
        #expect(said[1].1.isEmpty)
        #expect(run.history.first?.ops == ["crossOut", "zoom"])
        // The check was asked, the right answer was said after the tap, then the rest and the summary.
        #expect(said.map(\.0).contains("Mais resistência dá mais corrente?"))
        #expect(said.map(\.0).contains("Isso mesmo."))
        #expect(!said.map(\.0).contains("Não, dá menos."))
        #expect(said.last?.0 == "Mais resistência, menos corrente.")
        // Over, the question is clean.
        #expect(run.marks.isEmpty && run.calcLines.isEmpty && !run.isPlaying)
    }

    @Test func oneThingIsEnlargedAtATime() async throws {
        let lesson = MascotLesson(beats: [.init(say: "x", show: [
            .init(op: "zoom", quote: "12 V"), .init(op: "zoom", option: "B"), .init(op: "circle", option: "A"),
        ])])
        let rendered = try #require(RenderedQuestion.make(sample(), picture: nil, detected: [], width: 520, pictureWidth: 520))
        let run = LessonRun()
        run.pace = 0.01
        var seen: [String] = []
        await run.play(lesson, geometry: .make(rendered: rendered), voiceIsOn: true, narrate: { _ in seen = run.marks.map(\.op) }, prepare: { _ in })
        #expect(seen.filter { $0 == "zoom" }.count == 1)
        #expect(seen.contains("circle"))
    }

    @Test func stoppingEndsTheLessonAndAnUnansweredCheckDoesNotHangIt() async throws {
        let run = LessonRun()
        run.pace = 0.01
        var count = 0
        let lesson = MascotLesson(beats: (0..<5).map { .init(say: "beat \($0)") })
        await run.play(lesson, geometry: nil, voiceIsOn: true, narrate: { _ in
            count += 1
            if count == 2 { run.stop() }
        }, prepare: { _ in })
        #expect(count == 2)
        #expect(!run.isPlaying)
    }

    // MARK: One tap, one call

    private func session() -> QuestionSession {
        let text = "1. Calcula 12 e 30 no circuito."
        let question = ExamQuestion(label: "1", group: "1", pageIndex: 0, labelBounds: .zero, bounds: .zero, text: text, groupText: text, groupLabels: ["1"])
        return QuestionSession(question: question, images: [], isPicture: false, subject: "")
    }

    @Test func theSameRequestIsBoughtOnceEvenWhenAskedTogether() async throws {
        let session = session()
        var calls = 0
        MascotLessonProvider.override = { _ in
            calls += 1
            try await Task.sleep(for: .milliseconds(80))
            return MascotLesson(beats: [.init(say: "Imagina dois canos.")])
        }
        defer { MascotLessonProvider.override = nil }
        let request = LessonRequest(
            doubt: nil, questionText: "q \(UUID())", optionLines: [:], optionLetters: [], subject: nil, work: "steps",
            solutionTexts: [], picture: nil, language: .pt, needsStrongModel: false
        )
        async let first = session.lesson(for: request)
        async let second = session.lesson(for: request)
        let both = try await [first, second]
        let again = try await session.lesson(for: request)
        #expect(calls == 1)
        #expect(both[0] == both[1] && both[0] == again)
    }

    @Test func aLessonThatCannotBeMadeLetsTheStepsBeReadTheOldWay() async {
        let session = session()
        // No source (the question is not drawn yet): it cannot teach, and says so.
        let taught = await session.teach(doubt: nil, voice: nil)
        #expect(!taught)
        #expect(!session.isGuiding)
    }

    #if DEBUG
    @Test func theLessonIsOnlyOfferedOnceTheSolutionExistsAndIsAskedWithIt() async throws {
        let session = session()
        let ink = NSImage(size: CGSize(width: 200, height: 80))
        session.lessonSource = {
            LessonSource(geometry: LessonGeometry(size: ink.size, text: "q", quoteRects: { _ in [] }), ink: ink)
        }
        var calls = 0
        MascotLessonProvider.override = { request in
            calls += 1
            #expect(request.work?.isEmpty == false && !request.solutionTexts.isEmpty)
            return MascotLesson(beats: (0..<4).map { .init(say: "beat \($0) com algumas palavras") })
        }
        defer { MascotLessonProvider.override = nil }
        // No solution yet: no lesson, no call, and the doubt/tap falls back to the old way.
        #expect(!session.canTeachWithLesson)
        session.lessonLoading = true
        #expect(await session.teach(doubt: nil, voice: nil) == false)
        #expect(!session.lessonLoading, "a refused lesson must not leave the button on «stop»")
        #expect(calls == 0)
        let json = #"{"subject":"Física","parts":[{"label":"1","asks":"x","hint":"h","answer":"22 m/s","cards":[{"title":"Dados","note":"Os dados.","latex":""}]}]}"#
        session.debugShow(try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8)))
        #expect(session.canTeachWithLesson)
        #expect(await session.teach(doubt: nil, voice: nil))
        #expect(calls == 1)
    }
    #endif

    @Test func tappingTheMascotStopsALessonThatIsPlaying() async throws {
        let session = session()
        let ink = NSImage(size: CGSize(width: 200, height: 80))
        session.lessonSource = {
            LessonSource(geometry: LessonGeometry(size: ink.size, text: "q", quoteRects: { _ in [] }), ink: ink)
        }
        MascotLessonProvider.override = { _ in MascotLesson(beats: (0..<4).map { .init(say: "beat \($0) com algumas palavras") }) }
        defer { MascotLessonProvider.override = nil }
        session.explainWithLesson(voice: nil) {}
        #expect(session.isGuiding)
        session.stopGuide()
        #expect(!session.isGuiding && session.lessonRun == nil)
    }

    // MARK: Streamed

    @Test func theStreamedGuardsKeepWhatTheWholeLessonKeeps() throws {
        let raw = try MascotLesson.decode(from: reply)
        // No solution, and one the first beat only says again.
        for texts in [[], ["Quase toda a gente pensa que a corrente se divide ao meio."]] {
            for count in [2, 4, 5, 6] {
                let lesson = MascotLesson(beats: Array(raw.beats.prefix(count)), summary: raw.summary)
                var stream = MascotLesson.Stream(solutionTexts: texts)
                let streamed = lesson.beats.flatMap { stream.add($0) } + stream.finish()
                #expect(streamed == lesson.sanitized(solutionTexts: texts).beats, "\(count) beats, solution \(texts.count)")
            }
        }
        // A plain first beat is let through at once, before the rest has arrived.
        var stream = MascotLesson.Stream(solutionTexts: ["outra coisa"])
        #expect(stream.add(raw.beats[0]).count == 1)
    }

    @Test func theFirstBeatIsSaidBeforeTheLessonHasFinishedArriving() async throws {
        let session = session()
        let says = (0..<4).map { "Passo \($0): os dois canos levam a corrente." }
        let beats = says.map { #"{"kind":"explain","say":"\#($0)","show":[],"calc":null,"check":null}"# }
        let whole = #"{"angle":"canos","mistake":"metade","beats":["# + beats.joined(separator: ",")
            + #"],"summary":{"say":"Mais caminhos, mais corrente.","key":"mais corrente"}}"#
        var said: [String] = []
        var ended = false
        var saidBeforeTheEnd: [String] = []
        var calls = 0
        MascotLessonProvider.streamOverride = { _, onContent in
            calls += 1
            // Beat 0 and the start of beat 1 arrive, then the stream waits until something was said.
            let first = whole.distance(from: whole.startIndex, to: whole.range(of: beats[1])!.lowerBound) + 12
            onContent(String(whole.prefix(first)))
            for _ in 0..<300 where said.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
            // The rest, in small pieces.
            var length = first
            while length < whole.count {
                length = min(whole.count, length + 17)
                onContent(String(whole.prefix(length)))
                try await Task.sleep(for: .milliseconds(2))
            }
            ended = true
            return whole
        }
        defer { MascotLessonProvider.streamOverride = nil }
        let request = LessonRequest(
            doubt: nil, questionText: "q \(UUID())", optionLines: [:], optionLetters: [], subject: nil, work: "steps",
            solutionTexts: [], picture: nil, language: .pt, needsStrongModel: false
        )
        let run = LessonRun()
        run.pace = 0.01
        await run.play(session.lessonFeed(for: request), geometry: nil, voiceIsOn: true, narrate: { text in
            said.append(text)
            if !ended { saidBeforeTheEnd.append(text) }
        }, prepare: { _ in })
        #expect(saidBeforeTheEnd.first == says[0], "beat 0 must be said while the reply is still arriving")
        #expect(ended)
        #expect(said == says + ["Mais caminhos, mais corrente."])
        // The whole lesson is kept: asked again, it is played from memory without a second call.
        let again = try await session.lesson(for: request)
        #expect(again.beats.map(\.say) == says && again.summary?.key == "mais corrente" && calls == 1)
    }

    @Test func stoppingWhileTheNextBeatIsStillComingEndsTheLesson() async throws {
        let feed = LessonFeed()
        feed.append(.init(say: "O primeiro."))
        let run = LessonRun()
        run.pace = 0.01
        var said: [String] = []
        await run.play(feed, geometry: nil, voiceIsOn: true, narrate: { text in
            said.append(text)
            // Stopped once the run is waiting for a beat that never comes.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(80))
                run.stop()
            }
        }, prepare: { _ in })
        #expect(said == ["O primeiro."] && !run.isPlaying)
    }
}

@Suite struct MascotLessonSolutionStepTests {
    @Test @MainActor func aShowCanPointAtALineOfTheWrittenSolution() throws {
        let json = #"{"beats":[{"kind":"explain","say":"Este passo escolhe a fórmula porque a pergunta fala de átomos.","show":[{"op":"highlight","step":2},{"op":"underline","quote":"átomos"}]}],"summary":null}"#
        let lesson = try MascotLesson.decode(from: json)
        let shows = lesson.beats[0].show
        #expect(shows[0].isStepOnly && shows[0].hasTarget && !shows[1].isStepOnly)
        #expect(LessonRun.steps(of: shows) == [1])
        // A step-only show is no place on the question: nothing is drawn or dropped for it.
        let run = LessonRun()
        run.pose(lesson, beat: 0, geometry: LessonGeometry(size: CGSize(width: 100, height: 50), text: "átomos", quoteRects: { _ in [] }))
        #expect(run.step == 1 && run.droppedMarks == 1)
    }

    @Test @MainActor func aBoxOnTheStatementFigureMarksTheStatementNotTheQuestion() throws {
        let json = #"{"beats":[{"kind":"explain","say":"Repara na entrada do flip-flop.","show":[{"op":"arrow","box":{"x":0.4,"y":0.3,"w":0.2,"h":0.3},"note":"K decide","on":"statement"}]}],"summary":null}"#
        let lesson = try MascotLesson.decode(from: json)
        #expect(lesson.beats[0].show[0].isOnStatement)
        let question = LessonGeometry(size: CGSize(width: 100, height: 50), text: "q", quoteRects: { _ in [] })
        let statement = LessonGeometry(size: CGSize(width: 200, height: 100), text: "", quoteRects: { _ in [] })
        let run = LessonRun()
        run.pose(lesson, beat: 0, geometry: question, statement: statement)
        #expect(run.marks.count == 1 && run.marks[0].onStatement && run.marks[0].op == "circle" && run.marks[0].note == nil && run.droppedMarks == 0)
        #expect(run.primaryOnStatement)
        // No statement picture: the mark is dropped, never drawn on the question's own picture.
        let alone = LessonRun()
        alone.pose(lesson, beat: 0, geometry: question)
        #expect(alone.marks.isEmpty && alone.droppedMarks == 1)
    }

    @Test func aBeatAboutAStepIsNotDroppedForSharingWordsWithIt() {
        let solution = ["Substituir valores: usam-se as percentagens como massas relativas e as massas molares do hidrogénio e do oxigénio."]
        let line = "Usam-se as percentagens como massas relativas e as massas molares do hidrogénio e do oxigénio."
        let pointing = MascotLesson.Beat(say: line, show: [.init(op: "highlight", step: 1)])
        let plain = MascotLesson.Beat(say: line)
        let others = (0..<3).map { MascotLesson.Beat(say: "Outra ideia diferente número \($0) sobre pesos e bolas.") }
        let kept = MascotLesson(beats: [pointing, plain] + others).sanitized(solutionTexts: solution)
        #expect(kept.beats.contains { $0.say == line && !$0.show.isEmpty })
        #expect(!kept.beats.contains { $0.say == line && $0.show.isEmpty })
    }
}

@Suite struct MascotLessonRoundEightTests {
    private func lesson(_ beats: [MascotLesson.Beat]) -> MascotLesson { MascotLesson(beats: beats) }

    @Test func theCorrectOptionIsNeverMarkedAndAnInventedUnitDropsTheCalc() {
        var wrong = MascotLesson.Beat(kind: "explain", say: "Olha para as duas.", show: [
            .init(op: "zoom", option: "B"), .init(op: "zoom", option: "C"),
        ])
        wrong.calc = MascotLesson.Calc(line: "65 ÷ 16 ≈ 4 átomos por grama", fly: nil)
        let cleaned = lesson([wrong]).sanitized(withholding: "B")
        #expect(cleaned.beats[0].show.map(\.option) == ["C"])
        #expect(cleaned.beats[0].calc == nil)
        #expect(lesson([wrong]).sanitized().beats[0].show.count == 2)
    }

    @Test func theOptionLetterComesFromTheWrittenAnswer() {
        #expect(QuestionSession.optionLetter(in: "(b) 2,4") == "B")
        #expect(QuestionSession.optionLetter(in: "x = 3") == nil)
    }
}

@Suite struct MascotLessonQuoteLengthTests {
    @Test func aLongQuoteIsCutToItsFirstSixWords() {
        let long = "átomos de hidrogénio e o número de átomos de oxigénio"
        let beat = MascotLesson.Beat(say: "Repara.", show: [.init(op: "zoom", quote: long)])
        let cleaned = MascotLesson(beats: [beat]).sanitized()
        #expect(cleaned.beats[0].show[0].quote == "átomos de hidrogénio e o número")
        #expect(long.hasPrefix(cleaned.beats[0].show[0].quote ?? "?"))
    }
}

@Suite struct MascotLessonNineTests {
    @Test func aQuestionWithoutOptionsLosesBeatsThatTalkAboutOptionsAndLatexQuotes() {
        let beats = [
            MascotLesson.Beat(say: "Repara no termo A barra B.", show: [.init(op: "zoom", quote: "AB\\bar{C}"), .init(op: "underline", quote: "ABC")]),
            MascotLesson.Beat(say: "A opção B tem um C negado.", show: [.init(op: "crossOut", option: "B")]),
            MascotLesson.Beat(say: "Imagina B desligado."),
        ]
        let cleaned = MascotLesson(beats: beats).sanitized(hasOptions: false)
        #expect(cleaned.beats.map(\.say) == ["Repara no termo A barra B.", "Imagina B desligado."])
        #expect(cleaned.beats[0].show.map(\.quote) == ["ABC"])
        #expect(MascotLesson(beats: beats).sanitized().beats.count == 3)
    }

    @Test func theVoiceNeverReadsLatex() {
        #expect(MascotLesson.spokenWithoutLatex("o termo A\\bar{B}, e o que sobra?") == "o termo A B negado, e o que sobra?")
        #expect(MascotLesson.spokenWithoutLatex("sem comandos") == "sem comandos")
    }
}

@Suite struct InkCoverageTests {
    @Test func coverageIsTheShareOfInkInABox() {
        // 4x2 grid, ink only in the left half.
        let map = QuestionInkMap(width: 4, height: 2, alpha: [255, 255, 0, 0, 255, 255, 0, 0])
        #expect(map.coverage(of: CGRect(x: 0, y: 0, width: 0.5, height: 1)) == 1)
        #expect(map.coverage(of: CGRect(x: 0.5, y: 0, width: 0.5, height: 1)) == 0)
        #expect(map.coverage(of: CGRect(x: 0, y: 0, width: 1, height: 1)) == 0.5)
        // Outside the picture there is nothing written.
        #expect(map.coverage(of: CGRect(x: 2, y: 2, width: 1, height: 1)) == 0)
    }
}
