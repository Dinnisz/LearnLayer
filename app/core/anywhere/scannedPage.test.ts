// Pages read from their picture alone (scans, photographs): live test of 2026-12-30 and the SAT and MatA pages.

import { describe, expect, it } from "vitest";
import { pageFromLines } from "../pdf/page";
import { readClick } from "./clickReading";
import { QuestionBand, type BandLine } from "./questionBand";
import { pageColumn, type GreyImage, type LocatorLine } from "./questionRegion";
import { ScreenQuestions } from "./screenQuestion";

const line = (text: string, x: number, y: number, width: number): BandLine & LocatorLine => ({
  text,
  rect: { x, y, width, height: 14 },
});

/** Glyphs as dark bars where the lines are. */
function drawn(lines: readonly LocatorLine[], width: number, height: number): GreyImage {
  const pixels = new Uint8Array(width * height).fill(255);
  for (const { rect } of lines)
    for (let y = rect.y + 2; y < rect.y + 12; y += 1)
      for (let x = rect.x; x < rect.x + rect.width; x += 1) if (x % 7 < 5) pixels[y * width + x] = 0;
  return { width, height, pixels };
}

/** A SAT-like page: numbers in a box over each question, two columns, a footer across both. */
const satPage = () => [
  line("1", 60, 60, 8),
  line("The line graph shows the estimated number", 60, 90, 330),
  line("of chipmunks in a state park on April 1", 60, 110, 320),
  line("of each year. In which year was it least?", 60, 130, 325),
  line("A) 1989", 60, 160, 60),
  line("B) 1994", 60, 185, 60),
  line("C) 1995", 60, 210, 60),
  line("D) 1998", 60, 235, 60),
  line("3", 460, 60, 8),
  line("Which expression is equivalent to the sum", 460, 90, 330),
  line("of the two given polynomials in the variable?", 460, 110, 335),
  line("A) 7x", 460, 140, 50),
  line("B) 17x", 460, 165, 50),
  line("4", 460, 260, 8),
  line("What is the solution to the given system", 460, 290, 320),
  line("of equations in the variables shown above?", 460, 310, 325),
  line("A) (15, 3)", 460, 340, 70),
  line("B) (16, 2)", 460, 365, 70),
  line("Unauthorized copying or reuse of any part of this page is illegal, whatever its purpose", 60, 480, 730),
];

const clicked = (lines: LocatorLine[], x: number, y: number) => {
  const frame = { x: 0, y: 0, width: 850, height: 520 };
  const outcome = readClick({
    point: { x, y },
    appName: "Preview",
    found: null,
    window: { frame, image: drawn(lines, 850, 520), lines },
    pdf: null,
  });
  return outcome.kind === "screen" ? outcome : null;
};

describe("a page of two columns read from its picture", () => {
  it("opens only the clicked question, numbered by a bare number", () => {
    const third = clicked(satPage(), 500, 95)!;
    expect(third.found.text).toContain("Which expression");
    expect(third.found.text).not.toMatch(/chipmunks|given system/u);
    const fourth = clicked(satPage(), 500, 345)!;
    expect(fourth.found.text).toContain("given system");
    expect(fourth.found.text).not.toMatch(/Which expression|Unauthorized/u);
    const first = clicked(satPage(), 100, 115)!;
    expect(first.found.text).toContain("chipmunks");
    expect(first.found.text).toContain("D) 1998");
    expect(first.found.text).not.toMatch(/expression|system/u);
  });

  it("is not seen in one column of text with a figure's words beside it", () => {
    const page = Array.from({ length: 12 }, (_, index) =>
      line(`Uma linha do enunciado ${index}`, 60, 40 + index * 25, 330),
    );
    const labels = ["R1", "R2", "R3", "Vs", "Is", "a", "b"].map((text, index) =>
      line(text, 480 + index * 40, 60 + index * 30, 14),
    );
    expect(pageColumn([...page, ...labels], { x: 100, y: 100 })).toBeNull();
  });
});

describe("an item's label read from a picture", () => {
  it("is known with its bracket or star misread", () => {
    for (const text of ["9.(AE2023)", "* 9.(AE2023]", "✶ 9. (AE2O23)", "» 9.(AE2023"])
      expect(QuestionBand.partLabel(text, 9), text).toEqual(QuestionBand.partLabel("9.(AE2023)", 9));
    expect(QuestionBand.partLabel("9.(AE2023)", 9)).not.toBeNull();
  });

  it("is not an option's value, nor a part named in a sentence", () => {
    expect(QuestionBand.partLabel("0.45.", 0)).toBeNull();
    expect(QuestionBand.partLabel("e 2.3. do item anterior", 2)).toBeNull();
  });
});

describe("a number in a grey pill, its end read as one more character", () => {
  it("still opens its own item", () => {
    for (const end of ["", ")", "]", ".", " ]"]) {
      expect(QuestionBand.anyPart(`* 9.(AE2023)${end}`)).toBe("9.(AE2023)");
    }
    expect(QuestionBand.anyPart("* 2.1.)")).toBe("2.1");
    expect(QuestionBand.label("* 1.)")).toBe("1.");
    expect(QuestionBand.anyPart("O item 9.(AE2023) integra-se nas Aprendizagens")).toBeNull();
    expect(QuestionBand.label("1.5 m")).toBeNull();
  });
});

describe("a SAT question whose neighbour's number was not read", () => {
  const upper = [
    line("3", 40, 40, 8),
    line("Which expression is equivalent to 12x3 - 5x3?", 60, 70, 300),
    line("A) 7x6", 60, 110, 60),
    line("B) 17x3", 60, 145, 60),
    line("C) 7x3", 60, 180, 60),
  ];
  const lower = [
    line("x + y = 18", 160, 400, 80),
    line("What is the solution (x, y) to the given system?", 60, 460, 300),
    line("A) (15, 3)", 60, 520, 60),
  ];

  it("ends with its four options", () => {
    const lines = [...upper, line("D) 17x6", 60, 215, 60), ...lower];
    const band = QuestionBand.selectBare(lines, { x: 100, y: 75 });
    expect(band?.label).toBe("3");
    expect(band?.text).toContain("D) 17x6");
    expect(band?.text).not.toContain("x + y = 18");
    expect(QuestionBand.selectBare(lines, { x: 100, y: 465 })).toBeNull();
  });

  it("is not cut where its last option was not read", () => {
    const lines = [...upper, line("23", 80, 270, 20), ...lower];
    expect(QuestionBand.selectBare(lines, { x: 100, y: 75 })?.text).toContain("23");
  });
});

describe("a scanned page in a PDF reader", () => {
  it("is transcribed from its picture, whatever text the reader exposes", () => {
    const lines = [
      line("2. Seja f a função, de domínio R, definida por", 60, 60, 400),
      line("2.1. Determine a equação reduzida da reta tangente ao gráfico", 60, 160, 430),
      line("2.2. Estude a função f quanto à monotonia em ]-1, 3[", 60, 300, 430),
    ];
    const frame = { x: 0, y: 0, width: 850, height: 520 };
    const outcome = readClick({
      point: { x: 200, y: 306 },
      appName: "Preview",
      found: ScreenQuestions.make({
        text: "2.2. Estude a função f quanto à monotonia em 1-o0, 3l",
        frame: { x: 60, y: 300, width: 430, height: 14 },
        appName: "Preview",
        hasImage: false,
        method: "block",
      }),
      window: { frame, image: drawn(lines, 850, 520), lines },
      pdf: { pages: [pageFromLines([])] },
    });
    expect(outcome.kind).toBe("screen");
    if (outcome.kind === "screen") expect(outcome.transcribes).toBe(true);
  });
});
