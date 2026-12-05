import { describe, expect, it } from "vitest";
import { enumerationLines } from "./enumeration";

describe("an inline numbered list (Mac report D, point 2.8)", () => {
  it("is split into its lead and one line per item", () => {
    expect(
      enumerationLines("No excerto destacam-se: 1. Sensações visuais, como a luz; 2. Sensações auditivas, os sinos."),
    ).toEqual(["No excerto destacam-se:", "1. Sensações visuais, como a luz;", "2. Sensações auditivas, os sinos."]);
  });

  it("leaves a paragraph with no list, or a lone number, as it is", () => {
    for (const text of [
      "O narrador observa a cidade em 1755.",
      "Veja a linha 2. Depois a linha 7.",
      "Há 3. opções possíveis.",
    ])
      expect(enumerationLines(text), text).toEqual([text]);
  });
});
