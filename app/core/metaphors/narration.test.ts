import { describe, expect, it } from "vitest";
import { sentenceAt, mentions, held, holdPoint } from "./narration";
const say =
  "Imagina três balões brancos presos pelo mesmo nó. Cada um representa uma ligação. O balão maior representa o par livre do azoto.";
describe("narration", () => {
  it("finds the sentence being said", () => {
    expect(sentenceAt(say, 0).text).toBe("Imagina três balões brancos presos pelo mesmo nó.");
    expect(sentenceAt(say, 0.9).text).toBe("O balão maior representa o par livre do azoto.");
    expect(sentenceAt(say, 0.9).start).toBe(say.indexOf("O balão"));
  });
  it("names a piece by its label, or by a word of it with another ending", () => {
    const last = sentenceAt(say, 0.9).text;
    expect(mentions(last, [{ key: "lone", label: "Balão maior" }])).toEqual([{ key: "lone", from: 2, to: 13 }]);
    const first = sentenceAt(say, 0).text;
    const [m] = mentions(first, [{ key: "lone", label: "Balão maior" }]);
    expect(first.slice(m.from, m.to)).toBe("balões");
  });
  it("names a letter only as a word, with its case", () => {
    const text = "Tira 3 dos dois lados: fica 2x = 4, logo x = 2.";
    const [m] = mentions(text, [], [{ key: "bag", symbol: "x" }]);
    expect(text.slice(m.from, m.to)).toBe("x");
    expect(m.from).toBe(text.indexOf("logo x") + 5);
    expect(mentions("Resistência total", [], [{ key: "r", symbol: "R" }])).toEqual([]);
  });
  it("holds at a phase boundary and still starts and ends on time", () => {
    expect(held(0, 0.33, 0.2)).toBe(0);
    expect(held(1, 0.33, 0.2)).toBe(1);
    expect(held(0.45, 0.33, 0.2)).toBe(0.33);
    expect(held(0.2, 0.33, 0.2)).toBe(0.2);
    expect(held(0.6, 0.33, 0.2)).toBeGreaterThan(0.33);
    expect(holdPoint(0.6)).toBe(0.67);
    expect(holdPoint(0.1, [0, 1])).toBe(0.5);
  });
});
