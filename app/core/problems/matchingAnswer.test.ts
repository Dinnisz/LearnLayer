import { describe, expect, it } from "vitest";
import { compareMatching, matchingPairs, typedPairs, typographicDashes } from "./matchingAnswer";

const answer = "(a) -- (3); (b) -- (2); (c) -- (3); (d) -- (1)";

describe("an answer pairing blanks with numbers (review of 2026-11-23, B22)", () => {
  it("is read as its pairs", () => {
    expect(matchingPairs(answer)).toEqual([
      { blank: "a", choice: "3" },
      { blank: "b", choice: "2" },
      { blank: "c", choice: "3" },
      { blank: "d", choice: "1" },
    ]);
    expect(matchingPairs("(a) 3, mortalidade; (b) 2, natalidade")).toEqual([
      { blank: "a", choice: "3" },
      { blank: "b", choice: "2" },
    ]);
    expect(matchingPairs("A resposta é (B).")).toBeNull();
    expect(matchingPairs("f(x) = 2 e g(x) = 3")).toBeNull();
  });

  it("checks what the student types", () => {
    const pairs = matchingPairs(answer)!;
    const blanks = pairs.map((pair) => pair.blank);
    expect(compareMatching(pairs, typedPairs("3 2 3 1", blanks)!)).toBe("matches");
    expect(compareMatching(pairs, typedPairs("a3, b2, c3, d1", blanks)!)).toBe("matches");
    expect(compareMatching(pairs, typedPairs("(d) 1 (a) 3", blanks)!)).toBe("partial");
    expect(compareMatching(pairs, typedPairs("3 2 1 1", blanks)!)).toBe("differs");
    expect(typedPairs("3 2", blanks)).toBeNull();
  });

  it("sets a double hyphen as a dash", () => {
    expect(typographicDashes(answer)).toBe("(a) – (3); (b) – (2); (c) – (3); (d) – (1)");
    expect(typographicDashes("i--")).toBe("i--");
  });
});
