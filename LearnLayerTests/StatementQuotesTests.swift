import Foundation
import SwiftUI
import Testing
@testable import LearnLayer

@Suite @MainActor
struct StatementQuotesTests {
    private let statement = "Um carro parte com v0 = 12 m/s e acelera com a = 2 m/s² durante t = 5 s."

    private func text(_ range: NSRange, in source: String) -> String {
        (source as NSString).substring(with: range)
    }

    // MARK: Matching

    @Test func findsAnExactQuote() {
        let ranges = StatementQuotes.ranges(of: "v0 = 12 m/s", in: statement)
        #expect(ranges.count == 1)
        #expect(ranges.first.map { text($0, in: statement) } == "v0 = 12 m/s")
    }

    @Test func ohmAndMicroSignsMatchWhatTheSymbolFontGivesOut() {
        let sheet = "1 kW\n2 kW\nR1 = 15 kW e C = 100 F"
        #expect(StatementQuotes.ranges(of: "1 kΩ", in: sheet).map { text($0, in: sheet) } == ["1 kW"])
        #expect(StatementQuotes.ranges(of: "15 kΩ", in: sheet).count == 1)
        #expect(StatementQuotes.ranges(of: "100 µF", in: sheet).map { text($0, in: sheet) } == ["100 F"])
        #expect(StatementQuotes.ranges(of: "100 µF", in: "C = 100 µF").count == 1)
        #expect(StatementQuotes.ranges(of: "3 kΩ", in: sheet).isEmpty)
    }

    @Test func plainLettersMatchTheMathItalicOnesAPDFPrints() {
        let page = "A. \u{1D445}\u{1D447}\u{210E} = 3 \u{1D458}Ω \u{1D452} \u{1D449}\u{1D447}\u{210E} = 6 \u{1D449}\nB. other"
        let found = StatementQuotes.ranges(of: "RTℎ = 3 kΩ e VTℎ = 6 V", in: page)
        #expect(found.count == 1)
        // Plain letters still match plain letters, and a different letter does not match.
        #expect(StatementQuotes.ranges(of: "RTℎ = 3", in: "RTℎ = 3").count == 1)
        #expect(StatementQuotes.ranges(of: "XTℎ = 3", in: page).isEmpty)
    }

    @Test func aQuoteNotInTheStatementIsNotFound() {
        #expect(StatementQuotes.ranges(of: "v0 = 15 m/s", in: statement).isEmpty)
        #expect(StatementQuotes.ranges(of: "12 metros por segundo", in: statement).isEmpty)
        #expect(StatementQuotes.ranges(of: "", in: statement).isEmpty)
        #expect(StatementQuotes.ranges(of: "   ", in: statement).isEmpty)
        #expect(StatementQuotes.ranges(of: "v0", in: "").isEmpty)
    }

    @Test func aQuoteIsNotFoundInsideALongerNumberOrWord() {
        #expect(StatementQuotes.ranges(of: "12", in: "a massa é 120 kg").isEmpty)
        #expect(StatementQuotes.ranges(of: "car", in: "o carro").isEmpty)
        #expect(StatementQuotes.ranges(of: "120 kg", in: "a massa é 120 kg.").count == 1)
    }

    @Test func spacesAndLineBreaksMatchAnyRunOfThem() {
        let broken = "parte com v0 =\n12  m/s e"
        let ranges = StatementQuotes.ranges(of: "v0 = 12 m/s", in: broken)
        #expect(ranges.count == 1)
        #expect(ranges.first.map { text($0, in: broken) } == "v0 =\n12  m/s")
    }

    @Test func everyOccurrenceIsFoundButOnlyTheFirstIsUnderlined() {
        let source = "t = 2 s depois, e de novo t = 2 s depois."
        let ranges = StatementQuotes.ranges(of: "t = 2 s", in: source)
        #expect(ranges.count == 2)
        #expect(ranges[0].location < ranges[1].location)
        let lines = StatementQuotes.underlines(steps: [["t = 2 s"]], step: 0, statement: source)
        #expect(lines.count == 1)
        #expect(lines.first?.range == ranges[0])
    }

    @Test func unicodeQuotesKeepTheirUTF16Ranges() {
        let source = "Sabe-se que 𝑣₀ = 3 m/s, θ = 30° e a = 2 m/s²; ângulo reto."
        for quote in ["𝑣₀ = 3 m/s", "θ = 30°", "a = 2 m/s²", "ângulo"] {
            let ranges = StatementQuotes.ranges(of: quote, in: source)
            #expect(ranges.count == 1, "\(quote)")
            #expect(ranges.first.map { text($0, in: source) } == quote)
        }
        // The subscript is part of the symbol: "𝑣" alone is not the quote "𝑣₀"'s start of a word.
        #expect(StatementQuotes.ranges(of: "𝑣", in: source).isEmpty)
        // A regex character in a quote is matched literally.
        #expect(StatementQuotes.ranges(of: "(x+1)", in: "seja f(x) = (x+1)^2").count == 1)
    }

    @Test func signsMatchDoubledUnicodeOrPlainAndSuperscriptsTheirDigits() {
        // A page set in a math font gives out each sign twice; the model copies whichever text it was given.
        let doubled = "1. Find the local maxima and minima of f(x) == x³ −− 3x² −− 9x ++ 5."
        let plain = "1. Find the local maxima and minima of f(x) = x3 - 3x2 - 9x + 5."
        let caret = "f(x) = x^3 − 3x^2 − 9x + 5"
        let tight = "f(x)=x³−3x²−9x+5"
        for quote in ["x³ −− 3x² −− 9x ++", "x³ − 3x² − 9x +"] {
            for source in [doubled, plain, caret, tight] {
                #expect(StatementQuotes.ranges(of: quote, in: source).count == 1, "\(quote) in \(source)")
            }
        }
        for source in [doubled, plain, tight] {
            #expect(StatementQuotes.ranges(of: "x3 - 3x2 - 9x +", in: source).count == 1, "x3 - 3x2 - 9x + in \(source)")
        }
        #expect(StatementQuotes.ranges(of: "x³ −− 3x² −− 9x ++", in: doubled).map { text($0, in: doubled) } == ["x³ −− 3x² −− 9x ++"])
        #expect(StatementQuotes.ranges(of: "x³ − 3x²", in: plain).map { text($0, in: plain) } == ["x3 - 3x2"])
        #expect(StatementQuotes.ranges(of: "f(x) == x³", in: plain).count == 1)
        // A match neither starts nor ends on the spaces round a sign.
        #expect(StatementQuotes.ranges(of: "−− 9x ++", in: doubled).map { text($0, in: doubled) } == ["−− 9x ++"])
        // Tolerant of how a sign is printed, not of which sign or digit it is.
        #expect(StatementQuotes.ranges(of: "x³ + 3x²", in: plain).isEmpty)
        #expect(StatementQuotes.ranges(of: "x² − 3x²", in: plain).isEmpty)
        #expect(StatementQuotes.ranges(of: "9x − 5", in: plain).isEmpty)
        #expect(StatementQuotes.ranges(of: "−−", in: "   ").isEmpty)
    }

    // MARK: Colours

    @Test func coloursFollowFirstUseAndSkipQuotesNotInTheStatement() {
        let steps = [["v0 = 12 m/s", "não existe"], ["a = 2 m/s²", "v0 = 12 m/s"], ["t = 5 s"]]
        let colors = StatementQuotes.palette(steps: steps, statement: statement)
        #expect(colors == ["v0 = 12 m/s": 0, "a = 2 m/s²": 1, "t = 5 s": 2])
    }

    @Test func coloursAreStableAcrossCallsAndSpacing() {
        let steps = [["a = 2 m/s²"], ["v0  =  12 m/s"], ["t = 5 s", "a = 2 m/s²"]]
        let first = StatementQuotes.palette(steps: steps, statement: statement)
        let again = StatementQuotes.palette(steps: steps, statement: statement)
        #expect(first == again)
        #expect(first["v0 = 12 m/s"] == 1)
        // The same quote has the same colour whichever step is open.
        let fromStep0 = StatementQuotes.underlines(steps: steps, step: 0, statement: statement)
        let fromStep2 = StatementQuotes.underlines(steps: steps, step: 2, statement: statement)
        #expect(fromStep0.first { $0.quote == "a = 2 m/s²" }?.color == fromStep2.first { $0.quote == "a = 2 m/s²" }?.color)
    }

    @Test func everyDatumKeepsItsOwnPlaceWithoutWrapping() {
        let source = (0..<8).map { "x\($0) = \($0)" }.joined(separator: ", ")
        let steps = [(0..<8).map { "x\($0) = \($0)" }]
        let colors = StatementQuotes.palette(steps: steps, statement: source)
        #expect(colors["x0 = 0"] == 0)
        #expect(colors["x5 = 5"] == 5)
        #expect(colors["x6 = 6"] == 6)
        #expect(Set(colors.values).count == 8)
    }

    /// One accent only (CLAUDE.md): every datum is underlined in the system blue.
    @Test func everyDatumIsDrawnInTheAccent() {
        #expect((0..<8).allSatisfy { QuoteColor.color($0) == .accentColor })
    }

    // MARK: Decoding

    @Test func aCardWithoutQuotesStillDecodes() throws {
        let json = #"{"title":"Velocidade","note":"Usa a lei.","latex":"v=v_0+at"}"#
        let card = try JSONDecoder().decode(ProblemSolution.Card.self, from: Data(json.utf8))
        #expect(card.quotes == nil)
        #expect(card.title == "Velocidade")
    }

    @Test func aCardWithQuotesDecodesAndRoundTrips() throws {
        let json = #"{"title":"Velocidade","note":null,"latex":"","branches":null,"quotes":["v0 = 12 m/s","t = 5 s"]}"#
        let card = try JSONDecoder().decode(ProblemSolution.Card.self, from: Data(json.utf8))
        #expect(card.quotes == ["v0 = 12 m/s", "t = 5 s"])
        let again = try JSONDecoder().decode(ProblemSolution.Card.self, from: JSONEncoder().encode(card))
        #expect(again.quotes == card.quotes)
    }

    @Test func badQuotesDoNotLoseTheCard() throws {
        let json = #"{"title":"Passo","latex":"x=1","quotes":"v0 = 12 m/s"}"#
        let card = try JSONDecoder().decode(ProblemSolution.Card.self, from: Data(json.utf8))
        #expect(card.title == "Passo")
        #expect(card.quotes == nil)
    }

    @Test func aWholeSolutionDecodesWithAndWithoutQuotes() throws {
        let json = #"""
        {"subject":"Física","parts":[{"label":"1","asks":"v?","hint":"h","steps":[],"answer":"22 m/s","uses":[],
         "cards":[{"title":"Dados","latex":"","quotes":["v0 = 12 m/s"]},{"title":"Lei","latex":"v=v_0+at"}]}]}
        """#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let part = try #require(solution.parts.first)
        #expect(part.stepQuotes == [["v0 = 12 m/s"], []])
    }

    @Test func plainStepsHaveNoQuotes() throws {
        let json = #"{"subject":"","parts":[{"label":"1","asks":"","hint":"","steps":["a","b"],"answer":"x","uses":[]}]}"#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        #expect(solution.parts.first?.stepQuotes == [[], []])
    }

    @Test func theSchemaAsksForQuotesOnEveryCard() {
        let part = (ProblemPrompt.schema["properties"] as? [String: Any])?["parts"] as? [String: Any]
        let partItems = part?["items"] as? [String: Any]
        let cards = (partItems?["properties"] as? [String: Any])?["cards"] as? [String: Any]
        let card = cards?["items"] as? [String: Any]
        #expect((card?["required"] as? [String])?.contains("quotes") == true)
        #expect((card?["properties"] as? [String: Any])?["quotes"] != nil)
        #expect(ProblemPrompt.system(language: "English").contains("\"quotes\""))
    }

    // MARK: Active step → underlines

    @Test func theOpenStepComesFromTheMode() {
        // The whole solution: the clicked step, nothing when none is.
        #expect(StatementQuotes.openStep(isSolution: true, isHint: false, selected: 1, current: 4, count: 3) == 1)
        #expect(StatementQuotes.openStep(isSolution: true, isHint: false, selected: nil, current: 4, count: 3) == nil)
        #expect(StatementQuotes.openStep(isSolution: true, isHint: false, selected: 7, current: 4, count: 3) == nil)
        // After a hint: the step reached; none before the first or on the answer.
        #expect(StatementQuotes.openStep(isSolution: false, isHint: true, selected: nil, current: 2, count: 3) == 1)
        #expect(StatementQuotes.openStep(isSolution: false, isHint: true, selected: nil, current: 0, count: 3) == nil)
        #expect(StatementQuotes.openStep(isSolution: false, isHint: true, selected: nil, current: 4, count: 3) == nil)
        // Any other mode shows no steps.
        #expect(StatementQuotes.openStep(isSolution: false, isHint: false, selected: 1, current: 2, count: 3) == nil)
    }

    @Test func hoverWinsOverTheOpenStep() {
        #expect(StatementQuotes.shownStep(active: 0, hovered: 2) == 2)
        #expect(StatementQuotes.shownStep(active: 0, hovered: nil) == 0)
        #expect(StatementQuotes.shownStep(active: nil, hovered: nil) == nil)
    }

    @Test func theActiveStepUnderlinesOnlyItsOwnData() {
        let steps = [["v0 = 12 m/s", "a = 2 m/s²"], ["t = 5 s"], []]
        let first = StatementQuotes.underlines(steps: steps, step: 0, statement: statement)
        #expect(first.map(\.quote) == ["v0 = 12 m/s", "a = 2 m/s²"])
        #expect(first.map(\.color) == [0, 1])
        #expect(first.allSatisfy { text($0.range, in: statement) == $0.quote })
        let second = StatementQuotes.underlines(steps: steps, step: 1, statement: statement)
        #expect(second.map(\.quote) == ["t = 5 s"])
        #expect(second.first?.color == 2)
        #expect(StatementQuotes.underlines(steps: steps, step: 2, statement: statement).isEmpty)
        #expect(StatementQuotes.underlines(steps: steps, step: nil, statement: statement).isEmpty)
        #expect(StatementQuotes.underlines(steps: steps, step: 9, statement: statement).isEmpty)
    }

    @Test func anInventedQuoteIsSkippedSilently() {
        let steps = [["v0 = 13 m/s", "a = 2 m/s²"]]
        let lines = StatementQuotes.underlines(steps: steps, step: 0, statement: statement)
        #expect(lines.map(\.quote) == ["a = 2 m/s²"])
        #expect(lines.first?.color == 0)
    }

    @Test func thePartAndItsGroupShareTheGroupsColours() {
        let group = "Um carro parte com v0 = 12 m/s. 1.1 Ao fim de t = 5 s, qual é a velocidade?"
        let part = "1.1 Ao fim de t = 5 s, qual é a velocidade?"
        let steps = [["v0 = 12 m/s"], ["t = 5 s"]]
        let colors = StatementQuotes.palette(steps: steps, statement: group)
        let onPart = StatementQuotes.underlines(steps: steps, step: 1, statement: part, colors: colors)
        #expect(onPart.map(\.quote) == ["t = 5 s"])
        #expect(onPart.first?.color == 1)
        // The group's value is not in the part's text, so nothing is drawn there.
        #expect(StatementQuotes.underlines(steps: steps, step: 0, statement: part, colors: colors).isEmpty)
    }

    @Test func theSentenceBeingSaidUnderlinesTheDataItNames() {
        let steps = [["v0 = 12 m/s"], ["t = 5 s"]]
        let spoken = "Primeiro lemos os dados. A velocidade inicial é v0 = 12 m/s. Depois usamos o tempo."
        let saying = StatementQuotes.sentence(at: 40, in: spoken)
        #expect(saying?.contains("v0 = 12 m/s") == true)
        let lines = StatementQuotes.underlines(steps: steps, step: nil, spoken: saying, statement: statement)
        #expect(lines.map(\.quote) == ["v0 = 12 m/s"])
        // The step's own data and the spoken data together, each once.
        let both = StatementQuotes.underlines(steps: steps, step: 1, spoken: saying, statement: statement)
        #expect(both.map(\.quote) == ["t = 5 s", "v0 = 12 m/s"])
        let first = StatementQuotes.sentence(at: 0, in: spoken)
        #expect(StatementQuotes.underlines(steps: steps, step: nil, spoken: first, statement: statement).isEmpty)
        #expect(StatementQuotes.sentence(at: 500, in: spoken) == nil)
        #expect(StatementQuotes.sentence(at: -1, in: spoken) == nil)
    }

    // MARK: One evidence per target

    @Test func aMagnifiedQuoteIsNotAlsoUnderlined() throws {
        let source = "Se eu investir 1000 € a 5% ao ano, com juros compostos anualmente, quanto terei ao fim de 10 anos?"
        let steps = [["1000 € a 5% ao ano,", "5% ao ano, com juros compostos", "10 anos"]]
        let lines = StatementQuotes.underlines(steps: steps, step: 0, statement: source)
        #expect(lines.map(\.quote) == ["1000 € a 5% ao ano,", "5% ao ano, com juros compostos", "10 anos"])
        let lens = try #require(lines.first)
        let left = StatementQuotes.excluding(lens, from: lines)
        // The magnified quote and the one that runs into the same words are dropped; the rest stay.
        #expect(left.map(\.quote) == ["10 anos"])
        #expect(!left.contains { NSIntersectionRange($0.range, lens.range).length > 0 })
        // Nothing magnified: every underline is kept.
        #expect(StatementQuotes.excluding(nil, from: lines) == lines)
    }
}
