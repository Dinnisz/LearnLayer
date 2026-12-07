// Port of LearnLayerTests/PassageTests.swift @ ref 2026-11-04
// (`MascotClearanceTests` in the same file is a layout constant, ported with the answer view in phase 3.)

import { describe, expect, it } from "vitest";
import {
  charactersIn,
  evidenceAnswer,
  fullPassage,
  locate,
  passageChunk,
  splittingFootnotes,
  type PassageLine,
} from "./passage";
import { decodeProblemSolution } from "./problemSolution";

describe("Passage", () => {
  it("finds a quote across hyphenation and line breaks", () => {
    const source = "o mar desbo-\ncadamente alto naquela tarde";
    const range = locate("o mar desbocadamente alto", source);
    expect(range).not.toBeNull();
    expect(charactersIn(source, range!)).toContain("desbo");
  });

  it("an invented quote is not found", () => {
    expect(locate("a montanha nevada no inverno", "O narrador descreve a praia ao entardecer.")).toBeNull();
  });

  it("a passage chunk joins a hyphenated line", () => {
    const chunk = passageChunk([
      { number: 5, text: "desbo-" },
      { number: 6, text: "cadamente" },
    ]);
    expect(chunk.text).toBe("desbocadamente");
    expect(chunk.markers).toContainEqual({ number: 5, offset: 0 });
  });

  it("a footnote digit glued to a word is split off as a mark", () => {
    const chunk = passageChunk([{ number: null, text: "Reluz, viscoso, o rio; apressam-se as obreiras5; E num" }]);
    expect(chunk.text).toBe("Reluz, viscoso, o rio; apressam-se as obreiras; E num");
    expect(chunk.footnotes).toEqual([{ offset: "Reluz, viscoso, o rio; apressam-se as obreiras".length, number: 5 }]);
  });

  it("footnote offsets follow earlier lines", () => {
    const chunk = passageChunk([
      { number: null, text: "uma linha" },
      { number: null, text: "e as pilastras6 de ferro" },
    ]);
    expect(chunk.text).toBe("uma linha\ne as pilastras de ferro");
    expect(chunk.footnotes).toEqual([{ offset: "uma linha\ne as pilastras".length, number: 6 }]);
  });

  // Port of PassageTests.passageChunkKeepsOneVersePerLine @ 5701363: the «Texto de apoio» shows a poem as printed,
  // one verse per line, its numbers at the start of theirs.
  it("keeps one verse per line", () => {
    const chunk = passageChunk([
      { number: 10, text: "Reluz, viscoso, o rio; apressam-se as obreiras5;" },
      { number: 11, text: "E num cardume negro, hercúleas, galhofeiras," },
      { number: 12, text: "Correndo com firmeza, assomam as varinas." },
    ]);
    expect(chunk.text.split("\n")).toEqual([
      "Reluz, viscoso, o rio; apressam-se as obreiras;",
      "E num cardume negro, hercúleas, galhofeiras,",
      "Correndo com firmeza, assomam as varinas.",
    ]);
    expect(chunk.markers).toEqual([{ offset: 0, number: 10 }]);
    // A quote over two verses is still found.
    expect(locate("galhofeiras, Correndo com firmeza", chunk.text)).not.toBeNull();
  });

  it("digits inside words and separate numbers stay", () => {
    expect(splittingFootnotes("H2O em 1880 e 12 homens").text).toBe("H2O em 1880 e 12 homens");
  });

  it("an answer shows the numbered lines around its quotes and only the quotes that exist", () => {
    const source: PassageLine[] = [
      { number: null, text: "Texto A" },
      { number: 1, text: "Era uma vez um mar" },
      { number: 2, text: "desbo-" },
      { number: 3, text: "cadamente alto naquela tarde," },
      { number: 4, text: "e a praia calava-se." },
      { number: 5, text: "Ninguém sabia porquê." },
    ];
    const part = decodeProblemSolution({
      parts: [
        {
          label: "1",
          answer: { text: "O mar é exagerado." },
          evidence: [
            { quote: "mar desbocadamente alto", point: "hipérbole", why: "exagera" },
            { quote: "uma montanha que não existe", point: "x", why: "y" },
          ],
        },
      ],
    }).parts[0]!;
    const answer = evidenceAnswer(part, source);
    expect(answer).not.toBeNull();
    expect(answer!.chunks).toHaveLength(1);
    // One line of the exam per line (the Mac's `PassageChunk` @ 5701363), the word split at a line end joined again.
    expect(answer!.chunks[0]!.text).toBe(
      "Era uma vez um mar\ndesbocadamente alto naquela tarde,\ne a praia calava-se.",
    );
    expect(answer!.located.map((item) => item.index)).toEqual([0]);
    expect(charactersIn(answer!.chunks[0]!.text, answer!.located[0]!.range)).toBe("mar\ndesbocadamente alto");
    expect(answer!.paragraphs).toEqual([{ text: "O mar é exagerado.", uses: [0] }]);
    expect(evidenceAnswer({ ...part, evidence: [part.evidence![1]!] }, source)).toBeNull();

    // The right column (Dinis, 2026-11-22): the whole text, its numbered lines only, every quote that exists in it.
    const full = fullPassage(part, source)!;
    expect(full.chunk.text).toBe(
      "Era uma vez um mar\ndesbocadamente alto naquela tarde,\ne a praia calava-se.\nNinguém sabia porquê.",
    );
    expect(full.chunk.markers).toEqual([{ offset: 75, number: 5 }]);
    expect(full.quotes.map((quote) => quote.index)).toEqual([0]);
    expect(charactersIn(full.chunk.text, full.quotes[0]!.range)).toBe("mar\ndesbocadamente alto");
    expect(fullPassage({ ...part, evidence: [part.evidence![1]!] }, source)).toBeNull();
  });

  it("an unnumbered poem: the right column shows the poem, not the whole page", () => {
    const page = [
      "E N G L I S H L I T E R AT U R E · P O E T RY",
      "Unit Test · Emily Dickinson",
      "Time allowed: 30 minutes Total: 24 points",
      "Name: Student ID:",
      "Show all your work. Answers without justification will not receive full credit.",
      "1. [24 points]",
      "Read the poem by Emily Dickinson (written c. 1861, published 1891) and answer the questions.",
      "“HOPE” IS THE THING WITH FEATHERS",
      "“Hope” is the thing with feathers —",
      "That perches in the soul —",
      "And sings the tune without the words —",
      "And never stops — at all —",
      "And sweetest — in the Gale — is heard —",
      "And sore must be the storm —",
      "That could abash the little Bird",
      "That kept so many warm —",
      "I’ve heard it in the chillest land —",
      "And on the strangest Sea —",
      "Yet — never — in Extremity,",
      "It asked a crumb — of Me.",
      "(a) The poem is built on one extended metaphor. Identify it and explain what it suggests about",
      "hope. Quote words from the text.",
      "(b) What do “the Gale” and “the storm” (stanza 2) represent?",
      "(c) Explain the meaning of the last two lines.",
      "E N D O F T E S T",
    ].map((text): PassageLine => ({ number: null, text }));
    const part = decodeProblemSolution({
      parts: [
        {
          label: "a",
          answer: { text: "Hope is a bird." },
          evidence: [
            { quote: "Hope is the thing with feathers", point: "x", why: "y" },
            { quote: "That kept so many warm", point: "x", why: "y" },
          ],
        },
      ],
    }).parts[0]!;
    const full = fullPassage(part, page)!;
    const shown = full.chunk.text.split("\n");
    expect(shown[0]).toBe("“Hope” is the thing with feathers —");
    expect(shown[shown.length - 1]).toBe("It asked a crumb — of Me.");
    expect(shown).toHaveLength(12);
    expect(full.quotes.map((quote) => quote.index)).toEqual([0, 1]);
  });

  it("a prose excerpt stops at the instruction above it and the parts below it", () => {
    const page = [
      "1. [30 points]",
      "Read the closing passage of F. Scott Fitzgerald’s The Great Gatsby (1925) and answer the questions.",
      "Gatsby believed in the green light, the orgastic future that year by year recedes before us.",
      "So we beat on, boats against the current, borne back ceaselessly into the past.",
      "(a) What does the green light symbolize in this passage?",
    ].map((text): PassageLine => ({ number: null, text }));
    const part = decodeProblemSolution({
      parts: [
        {
          label: "a",
          answer: { text: "The future." },
          evidence: [{ quote: "believed in the green light", point: "x", why: "y" }],
        },
      ],
    }).parts[0]!;
    expect(fullPassage(part, page)!.chunk.text.split("\n")).toHaveLength(2);
  });
});
