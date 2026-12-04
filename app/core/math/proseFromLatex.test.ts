import { describe, expect, it } from "vitest";
import { proseFromTextHeavyLatex } from "./formulaProse";

describe("a formula that is mostly words (Mac report 2026-11-23, B12)", () => {
  it("is written back as a sentence with its maths inline", () => {
    expect(
      proseFromTextHeavyLatex(
        String.raw`\text{Adicionou-se uma solução de ácido clorídrico a } 3{,}0\,\text{dm}^3 \text{ de uma solução de hidróxido de sódio.}`,
      ),
    ).toBe(
      String.raw`Adicionou-se uma solução de ácido clorídrico a $3{,}0$ dm$^3$ de uma solução de hidróxido de sódio.`,
    );
  });

  it("takes a lower bar for an answer: a sentence with one formula (live test 2026-11-24)", () => {
    const answer = String.raw`\text{Não existe solução não nula com } \lim_{t\to+\infty}\vec{x}(t)=\vec{0}`;
    expect(proseFromTextHeavyLatex(answer)).toBeNull();
    expect(proseFromTextHeavyLatex(answer, 0.4, 12)).toBe(
      String.raw`Não existe solução não nula com $\lim_{t\to+\infty}\vec{x}(t)=\vec{0}$`,
    );
    expect(proseFromTextHeavyLatex(String.raw`x = 2 \text{ ou } x = 3`, 0.4, 12)).toBeNull();
  });

  it("is left alone when the maths outweighs the words", () => {
    expect(proseFromTextHeavyLatex(String.raw`f(x) = \frac{e^{x-3} - 1}{x^2 - 9} \text{ se } x > 3`)).toBeNull();
    expect(proseFromTextHeavyLatex(String.raw`v = \frac{d}{t}`)).toBeNull();
  });
});
